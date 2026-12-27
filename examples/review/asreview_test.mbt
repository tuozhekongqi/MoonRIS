///|
test "preflight and projected copies refer to accepted source numbers only" {
  let input = "1.\r\nTY  - JOUR\r\nTI  - One\r\nAB  - A\r\nER  -\r\n2.\r\nTY  - JOUR\r\nT1  - Two\r\nN2  - B\r\nY1  - 2024/02/29\r\nER  -\r\n"
  let analysis = @moonris_review.inspect(input)
  let check = analysis.asreview()
  let copy = analysis.asreview(make_copies=true)
  assert_true(check.copies.is_empty())
  assert_eq(check.report.stringify(), copy.report.stringify())
  assert_true(
    copy.report
    is {
      "available": true,
      "formats": ["ris", "csv"],
      "records": [2, 4],
      "column_risks": [4],
      "by_code": {
        "NumberedSeparator": 2,
        "TitleColumn": 1,
        "AbstractColumn": 1,
        "DerivedYear": 1,
        ..
      },
      ..
    },
  )
  assert_eq(
    copy.copies["ris"],
    "TY  - JOUR\nTI  - One\nAB  - A\nER  -\nTY  - JOUR\nTI  - Two\nAB  - B\nPY  - 2024\nY1  - 2024/02/29\nER  -\n",
  )
  assert_eq(analysis.doc.original(), input)
}

///|
test "a quarantined primary column never suppresses an accepted alias" {
  let input = "TY  - JOUR\nTI  - Lost\nAB  - Lost\nTY  - JOUR\nT1  - Kept\nN2  - Kept\nER  -\n"
  let plan = @moonris_review.inspect(input).asreview(make_copies=true)
  assert_true(
    plan.report
    is {
      "records": [2],
      "column_risks": [],
      "by_code": { "TitleAlias": 1, "AbstractAlias": 1, .. },
      ..
    },
  )
  assert_false(plan.copies["csv"].contains("Lost"))
}

///|
test "suspicious source boundaries and conflicting labels withhold both copies" {
  for
    fields in [
      "ID  - a\nID  - b", "TI  - second", "AB  - X\nN2  - Y", "N1  - ASReview_not_seen\nN1  - ASReview_relevant",
      "AB  - prose\nAU -second", "AB  - X\nTY -JOUR",
    ] {
    let input = "TY  - JOUR\nTI  - First\n\{fields}\nER  -"
    let review = @moonris_review.inspect(input)
    let plan = review.asreview(make_copies=true)
    assert_true(plan.copies.is_empty(), msg=fields)
    assert_true(plan.report is { "available": false, "formats": [], .. })
    assert_true(review.doc.rejected.is_empty())
    assert_eq(review.doc.original(), input)
  }
}

///|
test "fold unknown continuations only in the LAB copy and preserve known fields" {
  let input = "TY  - JOUR\r\nTI  - Title\r\nZZ  - note\r\n  extra\r\nPY  - 2023\r\nM2  - archive\r\nmore\r\nC1  - known\r\n  keep\r\nAB  - First\r\nSecond\r\nER  -\r\n"
  let review = @moonris_review.inspect(input)
  let plan = review.asreview(make_copies=true)
  assert_eq(review.doc.original(), input)
  assert_eq(review.asreview().report.stringify(), plan.report.stringify())
  assert_true(
    plan.report
    is {
      "available": true,
      "by_code": { "UnknownContinuation": 2, .. },
      "issues": [{ "line": 3, "tag": "ZZ", .. }, { "line": 6, "tag": "M2", .. }],
      ..
    },
  )
  assert_eq(
    plan.copies["ris"],
    "TY  - JOUR\nTI  - Title\nZZ  - note extra\nPY  - 2023\nM2  - archive more\nC1  - known\n  keep\nAB  - First\nSecond\nER  -\n",
  )
  assert_false(plan.copies["csv"].contains("extra"))
}

///|
test "DOI selection skips blanks, deduplicates and blocks disagreement" {
  let start = "TY  - JOUR\nTI  - Article\nDO  - \nDO  -  10.1000/a  \n"
  let input = start + "DO  - 10.1000/a\nER  -\n"
  let plan = @moonris_review.inspect(input).asreview(make_copies=true)
  assert_eq(
    plan.copies["ris"],
    "TY  - JOUR\nTI  - Article\nDO  - 10.1000/a\nER  -\n",
  )
  assert_true(plan.copies["csv"].contains("\"10.1000/a\""))
  assert_true(plan.report is { "by_code": { "RedundantField": 2, .. }, .. })
  let conflict = @moonris_review.inspect(start + "DO  - 10.1000/b\nER  -\n")
  let blocked = conflict.asreview(make_copies=true)
  assert_eq(blocked.report.stringify(), conflict.asreview().report.stringify())
  assert_true(blocked.copies.is_empty())
  assert_true(
    blocked.report
    is {
      "available": false,
      "formats": [],
      "issues": [_, { "code": "ConflictingValue", "line": 5, "tag": "DO", .. }],
      ..
    },
  )
}

///|
test "one wrapped author or keyword stays one ordered list item in both copies" {
  let input = "TY  - JOUR\nTI  - A\nAU  - \nA1  - Open  Data\n  Research\n\n Group\nAU  - 陈, 甲\nKW  - alpha\n  beta\nKW  - \nKW  - 数据\n共享\nER  -\n"
  let plan = @moonris_review.inspect(input).asreview(make_copies=true)
  assert_true(
    plan.report
    is { "by_code": { "WrappedList": 3, "RedundantField": 2, .. }, .. },
  )
  assert_eq(
    plan.copies["ris"],
    "TY  - JOUR\nTI  - A\nAU  - Open  Data Research Group\nAU  - 陈, 甲\nKW  - alpha beta\nKW  - 数据 共享\nER  -\n",
  )
  assert_true(
    plan.copies["csv"].contains(
      "\"Open  Data Research Group;陈, 甲\",\"alpha beta;数据 共享\"",
    ),
  )
}

///|
test "derive a year only from a validated date or a stated month" {
  for
    (tag, text, value) in [
      ("PY", "2000/02/29/received", "2000"),
      ("PY", "2001/02/29", ""),
      ("Y1", "2015/october", "2015"),
      ("Y1", "2021//09", ""),
      ("DA", "2021-01-31", "2021"),
      ("PY", "10 15", ""),
      ("PY", "2022/02/15/2024", ""),
      ("PY", "2020/02/29/accepted", "2020"),
    ] {
    let input = "TY  - JOUR\nTI  - Date\n\{tag}  - \{text}\nER  -\n"
    let plan = @moonris_review.inspect(input).asreview(make_copies=true)
    let expected = if value.is_empty() { "" } else { "PY  - \{value}\n" }
    let preserved = if tag == "PY" { "" } else { "\{tag}  - \{text}\n" }
    assert_eq(
      plan.copies["ris"],
      "TY  - JOUR\nTI  - Date\n\{expected}\{preserved}ER  -\n",
      msg=text,
    )
  }
}
