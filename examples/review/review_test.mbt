///|
test "warn on a valued ER with a single space in a continuation only" {
  let text = "TY  - JOUR\r\nAB  - First\r\nER - prose\r\nAU  - Y\r\nER  -"
  let review = @moonris_review.inspect(text)
  assert_eq(review.doc.records.length(), 1)
  assert_eq(review.doc.records[0].values("AU"), ["Y"])
  assert_eq(review.doc.diagnostics.length(), 0)
  assert_eq(review.advisories.length(), 1)
  let issue = review.advisories[0]
  assert_eq(issue.record, 1)
  assert_eq(issue.line, 3)
  assert_eq(issue.tag, "AB")
  for normal in ["  ER - prose", "The ER - prose", "ER  -", "ER -"] {
    let changed = text.replace_all(old="ER - prose", new=normal)
    assert_true(@moonris_review.inspect(changed).advisories.is_empty())
  }
}

///|
test "peer parser boundaries at column one and field promotion are distinct" {
  let split = [
    "ER - prose", "ER -prose", "ER -\tprose", "ER -\t", "TY -JOUR", "TY -\tJOUR",
    "ER -\u{a0}", "ER -  prose", "TY -JOUR extra",
  ]
  let fields = [
    "AU -Alice", "N1 -ASReview_relevant", "ID -another", "DO -10.1000/1",
  ]
  let controls = [
    "US - China", "  ER - prose", "ER\t- prose", "ER   - prose", "ER  - prose", "ER -",
    "TY - JOUR", "text ER - prose",
  ]
  for lines in [split, fields, controls] {
    for line in lines {
      let text = "TY  - JOUR\nTI  - T\nAB  - Start\n\{line}\nAU  - Y\nN1  - audit\nER  -\n"
      let review = @moonris_review.inspect(text)
      assert_eq(review.doc.original(), text)
      if controls.contains(line) {
        assert_true(review.advisories.is_empty(), msg=line)
      } else {
        assert_eq(review.doc.records.length(), 1)
        assert_eq(review.doc.rejected.length(), 0)
        assert_eq(review.advisories.length(), 1, msg=line)
        assert_eq(review.advisories[0].line, 4)
        assert_eq(review.advisories[0].tag, "AB")
        let expected = if fields.contains(line) {
          "ExtraField"
        } else if line.has_prefix("ER") {
          "EarlyEnd"
        } else {
          "NewRecord"
        }
        assert_eq(review.advisories[0].code, expected)
        assert_eq(review.advisories[0].target, line[:2].to_owned())
      }
    }
  }
}

///|
test "a missing ER plus tight TY keeps the source and shows conflicting identities" {
  let text = "TY  - JOUR\nTI  - First\nID  - A\nN1  - ASReview_relevant\nTY -JOUR\nT1  - Second\nID  - B\nN1  - ASReview_irrelevant\nER  -\n"
  let review = @moonris_review.inspect(text)
  assert_eq(review.doc.records.length(), 1)
  assert_eq(review.doc.original(), text)
  assert_eq([ for a in review.advisories => a.line ], [5, 6, 7, 8])
  assert_eq([ for a in review.advisories => a.code ], [
    "NewRecord", "ConflictingTitle", "ConflictingID", "ConflictingLabel",
  ])
  assert_true(review.preview() is None)
}
