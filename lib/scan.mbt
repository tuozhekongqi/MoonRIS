///|
priv struct Line {
  number : Int32
  text : StringView
  // Exclusive offset including the line terminator.
  stop : Int32
}

///|
// Consume only ASCII boundaries. Both offsets are UTF-16 indices into input.
fn lines(input : String) -> Iter[Line] {
  let mut pos = if input.has_prefix("\u{feff}") { 1 } else { 0 }
  let mut number = 0
  Iter(fn() {
    if pos == input.length() {
      return None
    }
    let start = pos
    while pos < input.length() && input[pos] != '\n' && input[pos] != '\r' {
      pos += 1
    }
    let text = input[start:pos]
    if input.get(pos) == Some('\r') {
      pos += 1
    }
    if input.get(pos) == Some('\n') {
      pos += 1
    }
    number += 1
    Some({ number, text, stop: pos, })
  })
}

///|
fn valid_tag(tag : StringView) -> Bool {
  tag.length() == 2 &&
  tag[0] >= 'A' &&
  tag[0] <= 'Z' &&
  ((tag[1] >= 'A' && tag[1] <= 'Z') || (tag[1] >= '0' && tag[1] <= '9'))
}

///|
priv struct Header {
  tag : String
  value : StringView
  warning : Code?
  single_space : Bool
}

///|
// In a standard record "US - China" can be ordinary unindented prose.
fn Header::weak_field(self : Header) -> Bool {
  self.single_space && self.tag != "TY" && self.tag != "ER"
}

///|
// Concatenated exports may contain a new BOM before TY. A BOM anywhere
// else is ordinary content. Never trim indentation from continuation lines.
fn header(line : StringView) -> Header? {
  let joined = line.has_prefix("\u{feff}TY")
  let text = if joined { line[1:] } else { line }
  if text.length() < 4 || !valid_tag(text[:2]) {
    return None
  }
  let rest = text[2:]
  let sep = rest.trim_start(chars=" \t")
  let width = rest.length() - sep.length()
  if width == 0 || !sep.has_prefix("-") {
    return None
  }
  let tail = sep[1:]
  let tag = text[:2].to_owned()
  let canonical = width == 2 && rest.has_prefix("  ")
  let tight = !tail.is_empty() && !tail.has_prefix(" ")
  // Do not interpret ordinary "ER - prose" or "US -China" as a loose tag.
  if !canonical &&
    (tight || (tag == "ER" && !tail.trim(chars=" \t").is_empty())) {
    return None
  }
  let warning = if joined || !canonical {
    Some(NonstandardHeader)
  } else if tight {
    Some(MissingSpace)
  } else {
    None
  }
  Some({
    tag,
    value: tail.strip_prefix(" ").unwrap_or(tail),
    warning,
    single_space: width == 1 && rest[0] == ' ',
  })
}
