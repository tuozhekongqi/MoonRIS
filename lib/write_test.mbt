///|
test "constructed records round-trip without reordering, trimming or folding values" {
  let record = @moonris.Record("JOUR", [
    @moonris.Field("TI", "ER  -"),
    @moonris.Field("AU", "张, 三"),
    @moonris.Field("AB", "😀\r\n ER  -\r\n\rnext\n"),
    @moonris.Field("ZZ", ""),
    @moonris.Field("AU", " A "),
    @moonris.Field("TI", "β"),
  ])
  let text = @moonris.write([record]).unwrap()
  let doc = @moonris.parse(text).unwrap()
  assert_eq(doc.records.length(), 1)
  let parsed = doc.records[0]
  assert_eq(parsed.kind, record.kind)
  assert_eq(parsed.fields.length(), record.fields.length())
  for i, f in parsed.fields {
    assert_eq(f.tag, record.fields[i].tag)
    assert_eq(f.value, record.fields[i].value)
  }
  assert_eq(doc.normalize().unwrap(), text)
}

///|
test "canonical form has one ER per record, no BOM and stable separators" {
  let input = "\u{feff}\nTY  -  GEN \r\nTI  -T\r\nAB  - A\r  B\nER  - \t\r\n\nTY  - BOOK\nER  -"
  let expected = "TY  - GEN\nTI  - T\nAB  - A\n  B\nER  -\nTY  - BOOK\nER  -\n"
  let doc = @moonris.parse(input).unwrap()
  assert_eq(doc.normalize().unwrap(), expected)
  assert_eq(@moonris.parse(expected).unwrap().normalize().unwrap(), expected)
  assert_eq(doc.original(), input)
  assert_eq(@moonris.write([]).unwrap(), "")
}

///|
test "do not discard a rejection through whole-document normalization" {
  let input = "TY  - JOUR\nTI  - broken\nTY  - BOOK\nTI  - A\nER  -\n"
  let doc = @moonris.recover(input)
  assert_true(doc.normalize() is Err(RejectedInput(1)))
  assert_eq(
    @moonris.write(doc.records).unwrap(),
    "TY  - BOOK\nTI  - A\nER  -\n",
  )
  assert_eq(doc.original(), input)
}

///|
test "reserved tags and injected headers fail with precise positions" {
  let good = @moonris.Record("GEN", [])
  for kind in ["", " ", " GEN", "GEN\t", "JOUR\nER  -", "GEN\rTI  - x"] {
    assert_true(
      @moonris.write([good, @moonris.Record(kind, [])]) is Err(InvalidType(2)),
    )
  }
  for tag in ["ER", "TY", "TI ", "a1", "1A", "T", "XY\n", "文献"] {
    let bad = @moonris.Record("BOOK", [@moonris.Field(tag, "x")])
    assert_true(@moonris.write([bad]) is Err(InvalidTag(1, 1)))
  }
  for eol in ["\n", "\r", "\r\n"] {
    for s in ["TY  - GEN", "ER  -", "AU  -Other", "ZZ  - value"] {
      let bad = @moonris.Record("BOOK", [
        @moonris.Field("TI", "title"),
        @moonris.Field("AB", "text\nline" + eol + s),
      ])
      assert_true(
        @moonris.write([good, bad]) is Err(AmbiguousContinuation(2, 2, 3)),
      )
    }
  }
}
