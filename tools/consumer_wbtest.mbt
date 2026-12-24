///|
test "public API from an installed dependency" {
  let bad = "TY  - BOOK\r\nTI  - Missing end\r\n"
  let good = "TY  - JOUR\r\nAU  - Lee, May\r\nAU  - 王明\r\nER  -\r\n"
  let text = "\u{feff}" + bad + good
  let failure = @moonris.parse(text).unwrap_err()
  assert_true(failure.code is MissingER)
  assert_eq(failure.record, 1)
  assert_eq(failure.line, 3)
  let doc = @moonris.recover(text)
  assert_eq(doc.original(), text)
  assert_eq(doc.rejected.length(), 1)
  assert_eq(doc.rejected[0].error, failure)
  assert_eq(doc.records.length(), 1)
  assert_eq(doc.records[0].values("AU"), ["Lee, May", "王明"])
  assert_true(doc.normalize() is Err(RejectedInput(1)))
  let output = @moonris.write(doc.records).unwrap()
  assert_eq(output, good.replace_all(old="\r\n", new="\n"))
  assert_eq(@moonris.parse(output).unwrap().normalize().unwrap(), output)
}
