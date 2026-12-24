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
  missing_space : Bool
}

///|
// A header must begin in column one. Never strip leading whitespace from prose.
fn header(text : StringView) -> Header? {
  if text.length() < 5 ||
    !valid_tag(text[:2]) ||
    text[2] != ' ' ||
    text[3] != ' ' ||
    text[4] != '-' {
    return None
  }
  let tail = text[5:]
  let value = tail.strip_prefix(" ").unwrap_or(tail)
  Some({
    tag: text[:2].to_owned(),
    value,
    missing_space: !tail.is_empty() && !tail.has_prefix(" "),
  })
}
