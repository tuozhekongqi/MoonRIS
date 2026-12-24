///|
test "new TY closes only the damaged span, without borrowing the next record" {
  let a = "TY  - JOUR\nTI  - 城市鸟类观察\nAU  - 王明\nAU  - 林月\nKW  - 城市\nKW  - 鸟类\nAB  - 正文中的 ER 只是文字。\n  第二行摘要。\nER  -\n"
  let b = "TY  - JOUR\nTI  - 这条缺少结束标记\nAU  - 陈舟\n"
  let c = "TY  - JOUR\nTI  - 湿地监测\nAU  - 示例实验室\nPY  - 2026//\nER  -\n"
  let text = a + b + c
  let doc = @moonris.recover(text)
  assert_eq(doc.records.length(), 2)
  assert_eq(doc.rejected.length(), 1)
  let bad = doc.rejected[0]
  assert_eq(bad.source.raw.to_owned(), b)
  assert_eq(bad.source.start_line, 10)
  assert_eq(bad.source.end_line, 12)
  assert_eq(bad.error.record, 2)
  assert_eq(bad.error.line, 13)
  assert_true(bad.error.code is MissingER)
  assert_eq(@moonris.parse(text).unwrap_err(), bad.error)
  assert_eq(doc.records[0].values("AU"), ["王明", "林月"])
  let third = doc.records[1]
  assert_eq(third.source.unwrap().record, 3)
  assert_eq(third.values("TI"), ["湿地监测"])
  assert_eq(third.values("AU"), ["示例实验室"])
  assert_eq(third.source.unwrap().raw.to_owned(), c)
}

///|
test "quarantine successive failures through the next boundary and EOF" {
  let cases : Array[(String, @moonris.Code)] = [
    ("TI  - no type\r\nAU  - lost\r\nER  -\r\n", MissingTY),
    ("ER  -\n", UnexpectedER),
    ("TY  - \nTI  - bad\n", EmptyType),
    ("TY  - BOOK\nER  - not empty\nAU  - extra\nER  -\n", InvalidEnd),
    ("TY  - JOUR\nbad text\nER  -\n", MalformedField),
    ("TY  - JOUR\nTI  - open", MissingER),
  ]
  let valid = "TY  - JOUR\nTI  - OK\nER  -\n"
  let doc = @moonris.recover(cases.map(c => c.0).join(""))
  assert_eq(doc.rejected.length(), cases.length())
  assert_true(doc.records.is_empty())
  for i, bad in doc.rejected {
    let (chunk, code) = cases[i]
    assert_eq(bad.error.code, code)
    assert_eq(bad.error.record, i + 1)
    assert_eq(bad.source.raw.to_owned(), chunk)
    let batch = chunk + "\n" + valid
    let result = @moonris.recover(batch)
    assert_eq(result.records.length(), 1)
    assert_eq(result.records[0].values("TI"), ["OK"])
    assert_eq(result.rejected[0].error, @moonris.parse(batch).unwrap_err())
  }
}

///|
test "a warning cannot mask the first error; orphan text is not attached to TY" {
  let input = "TY  -JOUR\nAU  -x\nTY  -\nER  -\n \t\norphan\nTY  - GEN\nER  -"
  let doc = @moonris.recover(input)
  assert_eq(doc.rejected.length(), 3)
  assert_eq(doc.records[0].source.unwrap().record, 4)
  assert_eq(doc.rejected[0].error, @moonris.parse(input).unwrap_err())
  assert_eq(doc.rejected[2].source.raw.to_owned(), "orphan\n")
  assert_true(doc.rejected[2].error.code is MissingTY)
}
