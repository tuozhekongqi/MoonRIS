///|
test "physical lines cover original mixed terminators and non-BMP characters" {
  let input = "\u{feff}😀\r\n\n文\rabc"
  let rows = lines(input).collect()
  assert_eq(rows.map(r => r.text.to_owned()), ["😀", "", "文", "abc"])
  assert_eq(rows.map(r => r.text.start_offset()), [1, 5, 6, 8])
  assert_eq(rows.map(r => r.stop), [5, 6, 8, 11])
  assert_eq(rows[3].number, 4)
  assert_eq(lines("\u{feff}").count(), 0)
  assert_eq(lines("a\n").count(), 1)
  assert_eq(lines("\n\n").count(), 2)
}

///|
test "recognize only anchored tags and consume at most one value separator" {
  for
    s in [
      "", "ER", "ER  ", " ER  -", "A😀  -", "1A  -", "Ti  -", "AB text ER  -",
    ] {
    assert_true(header(s) is None)
  }
  let h = header("U9  -  note").unwrap()
  assert_eq(h.tag, "U9")
  assert_eq(h.value.to_owned(), " note")
  assert_true(h.warning is None)
  let tight = header("TI  -Alpha").unwrap()
  assert_true(tight.warning is Some(MissingSpace))
  assert_eq(tight.value.to_owned(), "Alpha")
  assert_true(header("ER  -").unwrap().value.is_empty())
}
