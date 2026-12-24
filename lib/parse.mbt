///|
/// Records in source order and any diagnostics encountered while reading.
pub struct Document {
  records : ReadOnlyArray[Record]
  diagnostics : ReadOnlyArray[Diagnostic]
}

///|
fn span(record : Int32, first : Line, last : Line) -> Source {
  let input = first.text.data()
  {
    record,
    start_line: first.number,
    end_line: last.number,
    raw: input[first.text.start_offset():last.stop],
  }
}

///|
priv struct Pending {
  first : Line
  kind : String
  fields : Array[Field]
  mut active : (Line, Header)?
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
    body[:body.length() - end]
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
    .to_owned()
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
/// Parse a complete string, stopping at the first structural error.
pub fn parse(input : String) -> Result[Document, Diagnostic] {
  let records = []
  let diagnostics : Array[Diagnostic] = []
  let mut current : Pending? = None
  let mut last_line = 0
  for line in lines(input) {
    let record = records.length() + 1
    last_line = line.number
    let issue = (code : Code) => Diagnostic::{
      code,
      record,
      line: line.number,
    }
    match (current, header(line.text)) {
      (Some(_), Some({ tag: "TY", .. })) => return Err(issue(MissingER))
      (None, Some({ tag: "TY", value, missing_space, })) => {
        let kind = value.trim(chars=" \t")
        if kind.is_empty() {
          return Err(issue(EmptyType))
        }
        if missing_space {
          diagnostics.push(issue(MissingSpace))
        }
        if !known_type(kind) {
          diagnostics.push(issue(UnknownType))
        }
        current = Some({
          first: line,
          kind: kind.to_owned(),
          fields: [],
          active: None,
          seen: {},
        })
      }
      (None, Some({ tag: "ER", .. })) => return Err(issue(UnexpectedER))
      (None, _) =>
        if !line.text.trim(chars=" \t").is_empty() {
          return Err(issue(MissingTY))
        }
      (Some(p), Some({ tag: "ER", value, .. })) => {
        if !value.trim(chars=" \t").is_empty() {
          return Err(issue(InvalidEnd))
        }
        p.flush(record, line)
        if p.fields.is_empty() {
          diagnostics.push(issue(EmptyRecord))
        }
        records.push(Record::{
          kind: p.kind,
          fields: ReadOnlyArray::from_array(p.fields),
          source: Some(span(record, p.first, line)),
        })
        current = None
      }
      (Some(p), Some(h)) => {
        if h.missing_space {
          diagnostics.push(issue(MissingSpace))
        }
        if h.tag is ("TI" | "DO" | "PY") {
          if p.seen.contains(h.tag) {
            diagnostics.push(issue(RepeatedField))
          }
          p.seen[h.tag] = ()
        }
        p.flush(record, line)
        p.active = Some((line, h))
      }
      (Some(p), None) =>
        if p.active is None && !line.text.trim(chars=" \t").is_empty() {
          return Err(issue(MalformedField))
        }
    }
  }
  if current is Some(_) {
    return Err({
      code: MissingER,
      record: records.length() + 1,
      line: last_line,
    })
  }
  Ok({
    records: ReadOnlyArray::from_array(records),
    diagnostics: ReadOnlyArray::from_array(diagnostics),
  })
}
