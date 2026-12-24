///|
test "byte-exact UTF-8 replay and contiguous origin views" {
  let original = "\u{feff}\t\r\nTY  - JOUR\nTI  - 🐋\rER  -\r\n\nER  -\nTY  - BOOK\nTI  - 坏\nTY  - GEN\nER  -\n \n"
  let bytes = @utf8.encode(original)
  let doc = @moonris.recover(@utf8.decode(bytes))
  assert_eq(@utf8.encode(doc.original()), bytes)
  let parts = doc.parts()
  assert_true(
    parts
    is [
      Gap(_),
      Accepted(_),
      Gap(_),
      Quarantined(_),
      Quarantined(_),
      Accepted(_),
      Gap(_),
    ],
  )
  let mut pos = 0
  for part in parts {
    let raw = part.raw()
    assert_eq(raw.start_offset(), pos)
    assert_false(raw.is_empty())
    pos += raw.length()
  }
  assert_eq(pos, original.length())
  assert_eq(@utf8.encode(parts.map(p => p.raw()).join("")), bytes)
}

///|
test "input with only gaps or only damaged text still has a complete partition" {
  for s in ["", "\u{feff}", " \r\n", "noise", "\u{feff}TI  - 孤立\nER  -\n"] {
    let doc = @moonris.recover(s)
    assert_true(doc.records.is_empty())
    assert_eq(doc.parts().map(p => p.raw()).join(""), s)
  }
}

///|
test "strict UTF-8 decoding rejects a broken sequence before parsing" {
  let bytes : Bytes = b"TY  - GEN\nTI  - \xff\nER  -"
  let decoded = Some(@utf8.decode(bytes)) catch { _ => None }
  assert_true(decoded is None)
}
