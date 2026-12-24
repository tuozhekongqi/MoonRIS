///|
test "strict batch: source locations survive BOM, blanks, mixed endings and no final LF" {
  let first = "TY  - JOUR\r\nTI  - 雪と😀\nDO  - 10.0/x\r\nER  -  \n"
  let second = "TY  - BOOK\nPY  - 2026\nER  -"
  let doc = @moonris.parse("\u{feff}" + first + " \t\n" + second).unwrap()
  assert_eq(doc.records.length(), 2)
  assert_true(doc.diagnostics.is_empty())
  let r = doc.records[0]
  assert_eq(r.kind, "JOUR")
  assert_eq(r.values("TI"), ["雪と😀"])
  assert_eq(r.source.unwrap().raw.to_owned(), first)
  assert_eq(r.fields[0].source.unwrap().raw.to_owned(), "TI  - 雪と😀\n")
  let source = doc.records[1].source.unwrap()
  assert_eq(source.record, 2)
  assert_eq(source.start_line, 6)
  assert_eq(source.end_line, 8)
  assert_eq(source.raw.to_owned(), second)
}

///|
test "empty input and inter-record whitespace" {
  for s in ["", "\u{feff}", " \t\r\n\n"] {
    assert_true(@moonris.parse(s).unwrap().records.is_empty())
  }
}

///|
test "strict mode reports the first structural problem and its location" {
  let valid = "TY  - BOOK\nTI  - A\nER  -\n"
  let cases : Array[(String, @moonris.Code, Int32)] = [
    ("TI  - orphan\nER  -", MissingTY, 4),
    ("ER  -", UnexpectedER, 4),
    ("TY  - \t\n", EmptyType, 4),
    ("TY  - JOUR\nTI  - Lost\n", MissingER, 5),
    ("TY  - JOUR\n" + valid, MissingER, 5),
    ("TY  - JOUR\nbad text\nER  -", MalformedField, 5),
    ("TY  - JOUR\nER  - data\nER  -", InvalidEnd, 5),
  ]
  for case_ in cases {
    let (text, code, line) = case_
    let e = @moonris.parse(valid + text).unwrap_err()
    assert_eq(e.code, code)
    assert_eq(e.record, 2)
    assert_eq(e.line, line)
    assert_true(e.is_error())
    assert_false(e.message().is_empty())
  }
}

///|
test "keep missing-space values intact and report non-fatal diagnostics" {
  let doc = @moonris.parse("TY  -JOUR\nTI  -Alpha\nER  -\nTY  - GEN\nER  -").unwrap()
  assert_eq(doc.records[0].values("TI"), ["Alpha"])
  assert_eq(doc.diagnostics.length(), 3)
  assert_true(doc.diagnostics[0].code is MissingSpace)
  assert_true(doc.diagnostics[2].code is EmptyRecord)
  assert_true(doc.diagnostics.all(d => !d.is_error()))
}
