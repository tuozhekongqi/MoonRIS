///|
test "multiple lines, blank continuations and apparent markers remain in their field" {
  let summary = "AB  - ER is text\r\n    ER  -\r\n\nline 4  \r"
  let doc = @moonris.parse("TY  - JOUR\n\n" + summary + "KW  - a\n\nER  -").unwrap()
  let record = doc.records[0]
  assert_eq(record.values("AB"), ["ER is text\n    ER  -\n\nline 4  "])
  let source = record.fields[0].source.unwrap()
  assert_eq(source.start_line, 3)
  assert_eq(source.end_line, 6)
  assert_eq(source.raw.to_owned(), summary)
  assert_eq(record.values("KW"), ["a\n"])
}

///|
test "unknown and repeated tags keep their positions, spaces and punctuation" {
  let doc = @moonris.parse(
    (
      #|TY  - CUSTOM
      #|AU  - 王明
      #|AD  - Lab
      #|U9  -  local
      #|AU  - Research, Inc.
      #|TI  - One
      #|KW  - 文献
      #|ZZ  -
      #|TI  - Two
      #|U9  - more
      #|KW  - β
      #|UR  - https://example.org/a;b
      #|ER  -
    ),
  ).unwrap()
  let r = doc.records[0]
  assert_eq(r.kind, "CUSTOM")
  assert_eq(
    r.fields.map(f => f.tag).join(","),
    "AU,AD,U9,AU,TI,KW,ZZ,TI,U9,KW,UR",
  )
  assert_eq(r.values("AU"), ["王明", "Research, Inc."])
  assert_eq(r.values("KW"), ["文献", "β"])
  assert_eq(r.values("U9"), [" local", "more"])
  assert_eq(r.values("ZZ"), [""])
  assert_eq(r.values("UR"), ["https://example.org/a;b"])
  assert_eq(r.values("TI"), ["One", "Two"])
  assert_eq(doc.diagnostics.length(), 2)
  assert_true(doc.diagnostics[0].code is UnknownType)
  assert_true(doc.diagnostics[1].code is RepeatedField)
  assert_eq(doc.diagnostics[1].line, 9)
}

///|
test "an unterminated field cannot borrow the previous record's state" {
  let result = @moonris.parse(
    "TY  - GEN\nTI  - Title\nER  -\nTY  - BOOK\n\ntext\nER  -",
  )
  assert_true(result.unwrap_err().code is MalformedField)
}
