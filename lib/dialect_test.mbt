///|
test "a nonstandard TY must never silently merge two records" {
  for ty in ["TY - BOOK", "TY\t- BOOK", "\u{feff}TY  - BOOK"] {
    let input = "TY  - JOUR\nTI  - First\n" + ty + "\nAU  - Second\nER  -"
    let d = @moonris.recover(input)
    assert_eq(d.rejected.length(), 1)
    assert_true(d.rejected[0].error.code is MissingER)
    assert_eq(d.rejected[0].error.line, 3)
    assert_eq(d.records[0].kind, "BOOK")
    assert_eq(d.records[0].values("AU"), ["Second"])
    assert_true(d.records[0].values("TI").is_empty())
    assert_eq(d.records[0].source.unwrap().start_line, 3)
    assert_eq(d.parts().map(p => p.raw()).join(""), input)
    assert_eq(d.diagnostics.length(), 2)
    assert_false(d.diagnostics[1].is_error())
    let record = @moonris.Record("GEN", [@moonris.Field("AB", "Title\n" + ty)])
    assert_true(@moonris.write([record]) is Err(AmbiguousContinuation(1, 1, 2)))
  }
}

///|
test "nonstandard padding is reported and corrected without changing indented prose" {
  let input = "TY  - GEN\nAU - A\nA1\t- B\nID \t- 3\nAB  - text\n ER - not a marker\nER -"
  let d = @moonris.parse(input).unwrap()
  assert_eq(d.diagnostics.length(), 4)
  assert_eq(d.records[0].values("AU"), ["A"])
  assert_eq(d.records[0].values("A1"), ["B"])
  assert_eq(d.records[0].values("ID"), ["3"])
  assert_eq(d.records[0].values("AB"), ["text\n ER - not a marker"])
  let fixed = @moonris.parse(d.normalize().unwrap()).unwrap()
  assert_true(fixed.diagnostics.is_empty())
}

///|
test "ER followed by prose does not end an abstract" {
  let input = "TY  - GEN\nAB  - first\nER - prose\nUS -China\nlast\nER  -"
  let doc = @moonris.parse(input).unwrap()
  assert_eq(doc.records[0].values("AB"), ["first\nER - prose\nUS -China\nlast"])
  assert_eq(doc.normalize().unwrap(), input + "\n")
}

///|
test "single-space prose in a canonical abstract stays text, even after writing" {
  let input = "TY  - JOUR\nAB  - Migration\nUS - China\nAI - based\nAU  - Lee\nER  -"
  let d = @moonris.parse(input).unwrap()
  assert_eq(d.records[0].values("AB"), ["Migration\nUS - China\nAI - based"])
  assert_eq(d.records[0].fields.length(), 2)
  assert_eq(d.diagnostics[0].line, 3)
  assert_false(d.diagnostics[0].is_error())
  assert_eq(d.normalize().unwrap(), input + "\n")
}

///|
test "a single-space record establishes its dialect without affecting the next record" {
  let text = "TY - JOUR\nAU - Lee\nAU - B\nER -\nTY  - GEN\nAB  - text\nUS - China\nER  -"
  let d = @moonris.parse(text).unwrap()
  assert_eq(d.records[0].values("AU"), ["Lee", "B"])
  assert_eq(d.records[1].values("AB"), ["text\nUS - China"])
  let again = @moonris.parse(d.normalize().unwrap()).unwrap()
  assert_eq(again.records[0].values("AU"), ["Lee", "B"])
  assert_eq(again.records[1].values("AB"), ["text\nUS - China"])
}
