///|
/// Locations are one-based within the supplied records, fields and value lines.
/// RejectedInput carries the number of quarantined spans.
#derive(Eq, @debug.Debug)
pub(all) enum WriteError {
  InvalidType(Int32)
  InvalidTag(Int32, Int32)
  AmbiguousContinuation(Int32, Int32, Int32)
  RejectedInput(Int32)
}

///|
/// Write ordered records as UTF-8-ready text with LF and no BOM.
/// Refuse ambiguous continuations rather than introduce new fields or records.
pub fn write(records : ArrayView[Record]) -> Result[String, WriteError] {
  let output = StringBuilder()
  for i, record in records {
    let kind = record.kind
    if kind.is_empty() ||
      kind.contains_any(chars="\r\n") ||
      kind.trim(chars=" \t").length() != kind.length() {
      return Err(InvalidType(i + 1))
    }
    output.write_string("TY  - ")
    output.write_string(kind)
    output.write_char('\n')
    for j, field in record.fields {
      if !valid_tag(field.tag) || field.tag is ("TY" | "ER") {
        return Err(InvalidTag(i + 1, j + 1))
      }
      let mut line = 0
      for part in field.value.split("\n") {
        line += 1
        if line > 1 && header(part) is Some(h) && !h.weak_field() {
          return Err(AmbiguousContinuation(i + 1, j + 1, line))
        }
      }
      output.write_string(field.tag)
      output.write_string("  - ")
      output.write_string(field.value)
      output.write_char('\n')
    }
    output.write_string("ER  -\n")
  }
  Ok(output.to_string())
}

///|
/// Normalize the complete document. To export only good records after recovery,
/// inspect the rejections and explicitly call write(doc.records).
pub fn Document::normalize(self : Document) -> Result[String, WriteError] {
  if self.rejected.is_empty() {
    write(self.records)
  } else {
    Err(RejectedInput(self.rejected.length()))
  }
}
