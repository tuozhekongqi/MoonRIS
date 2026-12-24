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
        current = Some({ first: line, kind: kind.to_owned(), fields: [], })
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
        p.fields.push({
          tag: h.tag,
          value: h.value.to_owned(),
          source: Some(span(record, line, line)),
        })
      }
      (Some(_), None) => return Err(issue(MalformedField))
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
