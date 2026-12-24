///|
/// A disjoint range of the original input. Gaps include any initial BOM
/// and whitespace outside records.
pub(all) enum Part {
  Gap(StringView)
  Accepted(Source)
  Quarantined(Source)
}

///|
/// The exact text of a part, including its line endings.
pub fn Part::raw(self : Part) -> StringView {
  match self {
    Gap(text) => text
    Accepted(s) | Quarantined(s) => s.raw
  }
}

///|
/// Return the unmodified input, including rejected content.
pub fn Document::original(self : Document) -> String {
  self.input
}

///|
/// Partition the input in source order, without copying any text.
/// Joining the parts reproduces the input even when no records were accepted.
pub fn Document::parts(self : Document) -> Array[Part] {
  let result = []
  let mut pos = 0
  let mut bad = 0
  for i in 0..<(self.records.length() + self.rejected.length()) {
    let part = match self.rejected.get(bad) {
      Some(r) if r.source.record == i + 1 => {
        bad += 1
        Quarantined(r.source)
      }
      // Only the parser constructs documents, so every record has an origin.
      _ => Accepted(self.records[i - bad].source.unwrap())
    }
    let raw = part.raw()
    let start = raw.start_offset()
    if start > pos {
      result.push(Gap(self.input[pos:start]))
    }
    result.push(part)
    pos = start + raw.length()
  }
  if pos < self.input.length() {
    result.push(Gap(self.input[pos:]))
  }
  result
}
