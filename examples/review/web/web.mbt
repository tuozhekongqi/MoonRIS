///|
// Use the browser's native JSON encoder for the two high-volume tables. The
// bridge only receives primitive values computed from the MoonBit document.
#external
priv type Entry

///|
extern "js" fn gap(input_offset : Int32, byte_length : Int32) -> Entry =
  #| (input_offset, byte_length) => ({ input_offset, byte_length, status: "gap" })

///|
extern "js" fn span(
  input_offset : Int32,
  byte_length : Int32,
  record : Int32,
  start_line : Int32,
  end_line : Int32,
  rejected_offset : Int32,
) -> Entry =
  #| (input_offset, byte_length, record, start_line, end_line, rejected_offset) =>
  #|   rejected_offset < 0 ?
  #|     { input_offset, byte_length, record, start_line, end_line, status: "valid" } :
  #|     { input_offset, byte_length, record, start_line, end_line, status: "rejected", rejected_offset }

///|
extern "js" fn diagnostic(
  record : Int32,
  line : Int32,
  severity : String,
  code : String,
  message : String,
) -> Entry =
  #| (record, line, severity, code, message) => ({record, line, severity, code, message})

///|
extern "js" fn serialize(
  spans : FixedArray[Entry],
  titles : FixedArray[String],
  rejections : Int32,
  diagnostics : FixedArray[Entry],
  advisories : String,
  proposal : String,
  writable : Bool,
  valid : String,
) -> String =
  #| (spans, titles, rejections, diagnostics, advisories, proposal, writable, valid) =>
  #|   JSON.stringify({spans, count: titles.length, titles, rejections, diagnostics,
  #|     advisories: JSON.parse(advisories), proposal: JSON.parse(proposal),
  #|     valid: writable ? valid : null})

///|
// Source offsets are UTF-16. Count disjoint UTF-8 chunks before handing any
// offset to a browser that will slice the original file bytes.
fn spans(doc : @moonris.Document) -> FixedArray[Entry] {
  let mut offset = 0
  let mut rejected = 0
  let parts = doc.parts()
  FixedArray::makei(parts.length(), i => {
    let part = parts[i]
    let length = @utf8.encode(part.raw()).length()
    let start = offset
    offset += length
    match part {
      Gap(_) => gap(start, length)
      Accepted(s) => span(start, length, s.record, s.start_line, s.end_line, -1)
      Quarantined(s) => {
        let at = rejected
        rejected += length
        span(start, length, s.record, s.start_line, s.end_line, at)
      }
    }
  })
}

///|
fn proposal(review : @review.Review) -> Json {
  guard review.preview() is Some(p) else { return Json::null() }
  {
    "record": @json.to_json(p.record),
    "line": @json.to_json(p.line),
    "byte_offset": @json.to_json(p.byte_offset),
    "insert": Json::string(p.insert),
  }
}

///|
fn title(record : @moonris.Record) -> String {
  for tag in ["TI", "T1"] {
    for field in record.fields {
      if field.tag == tag &&
        !field.value.trim_by(Char::is_whitespace).is_empty() {
        return field.value
      }
    }
  }
  record.kind
}

///|
#export_name("inspect_ris")
pub fn inspect_ris(input : String, demo : Bool) -> String {
  let review = @review.inspect(input)
  let doc = review.doc
  let diagnostics = FixedArray::makei(doc.diagnostics.length(), i => {
    let issue = doc.diagnostics[i]
    diagnostic(
      issue.record,
      issue.line,
      if issue.is_error() {
        "error"
      } else {
        "warning"
      },
      @debug.to_string(issue.code),
      issue.message(),
    )
  })
  let valid = @moonris.write(doc.records)
  serialize(
    spans(doc),
    FixedArray::makei(doc.records.length(), i => title(doc.records[i])),
    doc.rejected.length(),
    diagnostics,
    @json.to_json(review.advisories).stringify(),
    if demo {
      proposal(review).stringify()
    } else {
      "null"
    },
    valid is Ok(_),
    valid.unwrap_or(""),
  )
}

///|
#export_name("asreview_ris")
pub fn asreview_ris(input : String) -> String {
  let plan = @review.inspect(input).asreview(make_copies=true)
  let result : Json = {
    "report": plan.report,
    "copies": @json.to_json(plan.copies),
  }
  result.stringify()
}

///|
#export_name("confirm_ris")
pub fn confirm_ris(previewed : String, current : String) -> String {
  guard previewed == current &&
    @review.inspect(previewed).preview() is Some(p) &&
    p.confirm(current) is Some(copy) &&
    p.undo(copy) == Some(current) else {
    return ""
  }
  copy
}
