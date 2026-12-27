///|
/// One insertion into one immutable input. The offset counts original UTF-8 bytes.
pub struct Repair {
  record : Int32
  line : Int32
  byte_offset : Int32
  insert : String
  priv before : String
  priv after : String
}

///|
/// Apply only to the exact input that was previewed. Never edit a file in place.
pub fn Repair::confirm(self : Repair, original : String) -> String? {
  if self.before == original {
    Some(self.after)
  } else {
    None
  }
}

///|
/// Reject undo if the caller has changed the verified copy.
pub fn Repair::undo(self : Repair, copy : String) -> String? {
  if self.after == copy {
    Some(self.before)
  } else {
    None
  }
}

///|
// Refuse to choose a line ending for a mixed file. Ignore a missing final newline.
fn line_ending(text : String) -> String? {
  let mut ending = ""
  let mut i = 0
  while i < text.length() {
    if text[i] != '\r' && text[i] != '\n' {
      i += 1
      continue
    }
    let start = i
    if text[i] == '\r' {
      i += 1
    }
    if text.get(i) == Some('\n') {
      i += 1
    }
    if ending.is_empty() {
      ending = text[start:i].to_owned()
    } else if text[start:i] != ending[:] {
      return None
    }
  }
  if ending.is_empty() {
    None
  } else {
    Some(ending)
  }
}

///|
fn identifiable(record : @moonris.Record) -> Bool {
  let mut titles = 0
  let mut has_identity = false
  for field in record.fields {
    // Prose on the following line is not evidence of a title or identity.
    let first = field.value.before("\n").unwrap_or(field.value[:])
    let nonempty = !first.trim_by(Char::is_whitespace).is_empty()
    match field.tag {
      "TI" | "T1" => {
        if !nonempty {
          return false
        }
        titles += 1
      }
      "AU" | "A1" | "ID" | "DO" => if nonempty { has_identity = true }
      _ => ()
    }
  }
  titles == 1 && has_identity
}

///|
fn unchanged(a : @moonris.Record, b : @moonris.Record) -> Bool {
  guard a.kind == b.kind &&
    a.source.unwrap().raw == b.source.unwrap().raw &&
    a.fields.length() == b.fields.length() else {
    return false
  }
  for i, field in a.fields {
    let other = b.fields[i]
    if field.tag != other.tag || field.value != other.value {
      return false
    }
  }
  true
}

///|
/// Recommend a single ER only after independently parsing the isolated segment
/// and the whole copy. EOF, mixed endings, other diagnostics and weak IDs abstain.
pub fn Review::preview(self : Review) -> Repair? {
  let doc = self.doc
  guard doc.rejected.length() == 1 &&
    doc.diagnostics.length() == 1 &&
    self.advisories.is_empty() else {
    return None
  }
  let bad = doc.rejected[0]
  let s = bad.source
  let at = s.record - 1
  let offset = s.raw.start_offset() + s.raw.length()
  let before = doc.original()
  guard bad.error.code is MissingER &&
    bad.error.line == s.end_line + 1 &&
    doc.records.get(at) is Some(next) &&
    next.source.unwrap().raw.start_offset() == offset &&
    s.raw.has_prefix("TY  - ") &&
    before[offset:].has_prefix("TY  - ") &&
    line_ending(before) is Some(ending) &&
    s.raw.has_suffix(ending) else {
    return None
  }
  let insert = "ER  -" + ending
  guard @moonris.parse(s.raw.to_owned() + insert) is Ok(piece) &&
    piece.diagnostics.is_empty() &&
    piece.records.length() == 1 &&
    identifiable(piece.records[0]) &&
    advisories(piece).is_empty() else {
    return None
  }
  let prefix = before[:offset]
  let after = "\{prefix}\{insert}\{before[offset:]}"
  guard @moonris.parse(after) is Ok(checked) &&
    checked.diagnostics.is_empty() &&
    checked.records.length() == doc.records.length() + 1 &&
    unchanged(piece.records[0], checked.records[at]) else {
    return None
  }
  for i, original in doc.records {
    let saved = checked.records[if i < at { i } else { i + 1 }]
    guard unchanged(original, saved) else { return None }
  }
  // Only ASCII delimiters are inserted. Check both sides in the original encoding.
  let bytes = @utf8.encode(before)
  let copy = @utf8.encode(after)
  let byte_offset = @utf8.encode(prefix).length()
  let end = byte_offset + insert.length()
  guard copy.length() == bytes.length() + insert.length() &&
    copy[:byte_offset] == bytes[:byte_offset] &&
    copy[byte_offset:end].equal_to_bytes(@utf8.encode(insert)) &&
    copy[end:] == bytes[byte_offset:] else {
    return None
  }
  Some({
    record: s.record,
    line: bad.error.line,
    byte_offset,
    insert,
    before,
    after,
  })
}
