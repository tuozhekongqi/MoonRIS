///|
const FIRST = "TY  - JOUR\nTI  - A\nID  - review-A\nN1  - note\nN1  - keep\nER  -\n"

///|
const MIDDLE = "TY  - JOUR\nTI  - 骑行 🚲\nID  - review-B\nN1  - 审核\nN1  - B\n"

///|
const LAST = "TY  - JOUR\nTI  - C\nAU  - 研究组\nN1  - C\nER  -"

///|
test "twelve byte-preserving repairs, stale confirmation, undo and idempotence" {
  for bom in ["", "\u{feff}"] {
    for ending in ["\n", "\r\n", "\r"] {
      for final_lf in ["", ending] {
        let prefix = bom + (FIRST + MIDDLE).replace_all(old="\n", new=ending)
        let suffix = LAST.replace_all(old="\n", new=ending) + final_lf
        let original = prefix + suffix
        let before = @moonris_review.inspect(original)
        let change = before.preview().unwrap()
        assert_eq(change.record, 2)
        assert_eq(change.line, 12)
        assert_eq(change.insert, "ER  -" + ending)
        assert_eq(change.byte_offset, @utf8.encode(prefix).length())
        assert_true(change.confirm(original + ending) is None)
        let after = change.confirm(original).unwrap()
        assert_eq(after, prefix + "ER  -" + ending + suffix)
        assert_eq(change.confirm(original), Some(after))
        assert_eq(change.undo(after), Some(original))
        assert_true(change.undo(after + " ") is None)
        assert_true(change.confirm(after) is None)
        let checked = @moonris_review.inspect(after)
        assert_eq(checked.doc.records.length(), 3)
        assert_true(checked.doc.diagnostics.is_empty())
        assert_eq(checked.doc.records[0].values("N1"), ["note", "keep"])
        assert_eq(checked.doc.records[1].values("N1"), ["审核", "B"])
        assert_eq(checked.doc.records[2].values("N1"), ["C"])
        assert_true(checked.preview() is None)
        assert_eq(before.doc.original(), original)
      }
    }
  }
}

///|
test "preview accepts a first segment and alternative title and author tags" {
  let input = "TY  - JOUR\nT1  - A\nA1  - X\n" + LAST
  let change = @moonris_review.inspect(input).preview().unwrap()
  assert_eq(change.line, 4)
  assert_eq(change.record, 1)
  assert_true(change.confirm(input) is Some(_))
}

///|
test "withhold recommendations for ambiguous content, warnings or weak boundaries" {
  let missing = "TY  - JOUR\nTI  - T\nAU  - X\n"
  for
    text in [
      "",
      LAST,
      FIRST + missing,
      FIRST + missing + missing + LAST,
      "TY  - JOUR\n" + LAST,
      "TY  - JOUR\nTI  - T\n" + LAST,
      "TY  - JOUR\nTI  - 　\nAU  - X\n" + LAST,
      "TY  - JOUR\nTI  - T\nAU  - \u{a0}\n" + LAST,
      "TY  - JOUR\nTI  - T\nAU  - \nNote outside\n" + LAST,
      "TY  - JOUR\nTI  - T\nID  - \nNote outside\n" + LAST,
      "TY  - JOUR\nTI  - \nNote outside\nAU  - X\n" + LAST,
      missing + "ID  - X\nID  - Y\n" + LAST,
      missing + "AB  - First\nTY -JOUR\n" + LAST,
      missing + "AB  - First\nER -prose\n" + LAST,
      "TY  - JOUR\nID  - Y\n" + LAST,
      "TY  - WHAT\nTI  - T\nAU  - Y\n" + LAST,
      "TY - JOUR\nTI  - T\nAU  - X\n" + LAST,
      missing + "TI  - T\n" + LAST,
      missing + "T1  - \n" + LAST,
      missing + "AB  - First\nER - prose\n" + LAST,
      missing + "AB  - First\nUS - China\n" + LAST,
      missing + "ER  - invalid\n" + LAST,
      missing + "\u{feff}" + LAST,
      missing + LAST.replace_all(old="\n", new="\r\n"),
      missing + "TY - JOUR\nTI  - X\nER  -\n",
      missing + "TY  - JOUR\nER  -",
      FIRST + "outside\n" + LAST,
      "TY  - JOUR\nAB  - first\nER - prose\nER  -\n" + missing + LAST,
    ] {
    assert_true(@moonris_review.inspect(text).preview() is None, msg=text)
  }
}
