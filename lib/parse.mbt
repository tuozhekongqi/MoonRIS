///|
/// Records in source order and any diagnostics encountered while reading.
pub struct Document {
  priv input : String
  records : ReadOnlyArray[Record]
  rejected : ReadOnlyArray[Rejected]
  diagnostics : ReadOnlyArray[Diagnostic]
}

///|
/// A quarantined source range with its first structural error.
pub struct Rejected {
  source : Source
  error : Diagnostic
}

///|
priv enum State {
  Outside
  Reading(Pending)
  Broken(Line, Diagnostic)
}

///|
fn span(record : Int32, first : Line, end_line : Int32, stop : Int32) -> Source {
  let input = first.text.data()
  {
    record,
    start_line: first.number,
    end_line,
    raw: input[first.text.start_offset():stop],
  }
}

///|
priv struct Pending {
  first : Line
  kind : String
  fields : Array[Field]
  mut active : (Line, Header)?
  mut single_space : Bool
  seen : Map[String, Unit]
}

///|
// The next header delimits the whole value, including empty continuation lines.
// Slice it once even if the abstract contains thousands of lines.
fn Pending::flush(self : Pending, record : Int32, next : Line) -> Unit {
  guard self.active is Some((first, h)) else { return }
  let input = first.text.data()
  let stop = next.text.start_offset()
  let raw = input[first.text.start_offset():stop]
  let value = if next.number == first.number + 1 {
    h.value.to_owned()
  } else {
    let body = input[h.value.start_offset():stop]
    let end = if body.has_suffix("\r\n") { 2 } else { 1 }
    logical_text(body[:body.length() - end])
  }
  self.fields.push({
    tag: h.tag,
    value,
    source: Some({
      record,
      start_line: first.number,
      end_line: next.number - 1,
      raw,
    }),
  })
  self.active = None
}

///|
// An open vocabulary: recognition affects warnings only.
fn known_type(kind : StringView) -> Bool {
  match kind {
    "ABST"
    | "ADVS"
    | "AGGR"
    | "ANCIENT"
    | "ART"
    | "BILL"
    | "BLOG"
    | "BOOK"
    | "CASE"
    | "CHAP"
    | "CHART"
    | "CLSWK"
    | "COMP"
    | "CONF"
    | "CPAPER"
    | "CTLG"
    | "DATA"
    | "DBASE"
    | "DICT"
    | "EBOOK"
    | "ECHAP"
    | "EDBOOK"
    | "EJOUR"
    | "ELEC"
    | "ENCYC"
    | "EQUA"
    | "FIGURE"
    | "GEN"
    | "GOVDOC"
    | "GRNT"
    | "HEAR"
    | "ICOMM"
    | "INPR"
    | "INTV"
    | "JFULL"
    | "JOUR"
    | "LEGAL"
    | "MANSCPT"
    | "MAP"
    | "MGZN"
    | "MPCT"
    | "MULTI"
    | "MUSIC"
    | "NEWS"
    | "PAMP"
    | "PAT"
    | "PCOMM"
    | "RPRT"
    | "SER"
    | "SLIDE"
    | "SOUND"
    | "STAND"
    | "STAT"
    | "THES"
    | "UNBILL"
    | "UNPB"
    | "UNPD"
    | "VIDEO"
    | "WEB" => true
    _ => false
  }
}

///|
/// Stop at the first structural error. A successful document has no rejections.
pub fn parse(input : String) -> Result[Document, Diagnostic] {
  let doc = read(input, fail_fast=true)
  match doc.diagnostics.last() {
    Some(d) if d.is_error() => Err(d)
    _ => Ok(doc)
  }
}

///|
/// Quarantine damaged spans, resuming at the next TY or after an empty ER.
pub fn recover(input : String) -> Document {
  read(input, fail_fast=false)
}

///|
fn read(input : String, fail_fast~ : Bool) -> Document {
  let records : Array[Record] = []
  let rejected : Array[Rejected] = []
  let diagnostics : Array[Diagnostic] = []
  let mut state = Outside
  let mut last_line = 0

  fn note(code : Code, line : Int32) -> Diagnostic {
    let d = Diagnostic::{
      code,
      record: records.length() + rejected.length() + 1,
      line,
    }
    diagnostics.push(d)
    d
  }

  // A new TY belongs to the next record, even when it exposes a missing ER.
  fn cut(end_line : Int32, stop : Int32, detection : Int32) -> Unit {
    let (first, error) = match state {
      Outside => return
      Reading(p) => (p.first, note(MissingER, detection))
      Broken(first, error) => (first, error)
    }
    rejected.push({ source: span(error.record, first, end_line, stop), error, })
    state = Outside
  }

  for line in lines(input) {
    let h = header(line.text)
    let n = line.number
    last_line = n
    if h is Some({ tag: "TY", .. }) {
      cut(n - 1, line.text.start_offset(), n)
      if fail_fast && !rejected.is_empty() {
        break
      }
    }
    let record = records.length() + rejected.length() + 1
    match (state, h) {
      (Outside, Some({ tag: "TY", value, warning, single_space, })) => {
        let kind = value.trim(chars=" \t")
        if kind.is_empty() {
          state = Broken(line, note(EmptyType, n))
        } else {
          if warning is Some(code) {
            ignore(note(code, n))
          }
          if !known_type(kind) {
            ignore(note(UnknownType, n))
          }
          state = Reading({
            first: line,
            kind: kind.to_owned(),
            fields: [],
            active: None,
            single_space,
            seen: {},
          })
        }
      }
      (Outside, Some({ tag: "ER", .. })) => {
        state = Broken(line, note(UnexpectedER, n))
        cut(n, line.stop, n)
      }
      (Outside, _) =>
        if !line.text.trim(chars=" \t").is_empty() {
          state = Broken(line, note(MissingTY, n))
        }
      (Broken(_, _), Some({ tag: "ER", value, .. })) if value
        .trim(chars=" \t")
        .is_empty() => cut(n, line.stop, n)
      (Broken(_, _), _) => ()
      (Reading(p), Some({ tag: "ER", value, warning, .. })) =>
        if !value.trim(chars=" \t").is_empty() {
          state = Broken(p.first, note(InvalidEnd, n))
        } else {
          if warning is Some(code) {
            ignore(note(code, n))
          }
          p.flush(record, line)
          if p.fields.is_empty() {
            ignore(note(EmptyRecord, n))
          }
          records.push({
            kind: p.kind,
            fields: ReadOnlyArray::from_array(p.fields),
            source: Some(span(record, p.first, n, line.stop)),
          })
          state = Outside
        }
      (Reading(p), Some(field)) if field.weak_field() &&
        !p.single_space &&
        p.active is Some(_) => ignore(note(AmbiguousLine, n))
      (Reading(p), Some(field)) => {
        // The TY or first field can establish a single-space dialect.
        if p.active is None && field.single_space {
          p.single_space = true
        }
        if field.warning is Some(code) {
          ignore(note(code, n))
        }
        if field.tag is ("TI" | "DO" | "PY") {
          if p.seen.contains(field.tag) {
            ignore(note(RepeatedField, n))
          }
          p.seen[field.tag] = ()
        }
        p.flush(record, line)
        p.active = Some((line, field))
      }
      (Reading(p), None) =>
        if p.active is None && !line.text.trim(chars=" \t").is_empty() {
          state = Broken(p.first, note(MalformedField, n))
        }
    }
    if fail_fast && (state is Broken(_, _) || !rejected.is_empty()) {
      break
    }
  } nobreak {
    cut(last_line, input.length(), last_line)
  }
  {
    input,
    records: ReadOnlyArray::from_array(records),
    rejected: ReadOnlyArray::from_array(rejected),
    diagnostics: ReadOnlyArray::from_array(diagnostics),
  }
}
