///|
test "a damaged entry and a book do not renumber the next article" {
  let doc = @moonris.recover(
    (
      #|TY  - JOUR
      #|TI  - Damaged
      #|TY  - BOOK
      #|TI  - Valid but unsupported
      #|ER  -
      #|TY  - JOUR
      #|T1  - 中文 "ER"
      #|A1  - 机构, 研究组
      #|AU  - 王明
      #|AU  - Someone, Jr., A.
      #|Y1  - 2024/05//
      #|JF  - Journal
      #|SP  - e10
      #|EP  - e20
      #|KW  - sample
      #|U9  - extra
      #|ER  -
    ),
  )
  let result = convert(doc)
  assert_eq(doc.rejected.length(), 1)
  assert_eq(doc.records.length(), 2)
  assert_true(
    result.items
    is [
      {
        "id": "ris-3",
        "type": "article-journal",
        "title": "中文 \"ER\"",
        "container-title": "Journal",
        "page": "e10-e20",
        "issued": { "date-parts": [[2024, 5]], .. },
        "author": [
          { "literal": "机构, 研究组", .. },
          { "literal": "王明", .. },
          { "literal": "Someone, Jr., A.", .. },
        ],
        ..
      },
    ],
  )
  assert_true(
    result.report()
    is {
      "counts": { "converted": 1, "skipped": 1, "warnings": 0, "info": 3, .. },
      "by_code": {
        "PartialDate": 1,
        "UnmappedField": 2,
        "UnsupportedType": 1,
        ..
      },
      "notices": [
        {
          "severity": "skipped",
          "code": "UnsupportedType",
          "record": 2,
          "line": 3,
          ..
        },
        { "code": "PartialDate", "tag": "Y1", "line": 11, .. },
        { "code": "UnmappedField", "tag": "KW", "line": 15, .. },
        { "code": "UnmappedField", "tag": "U9", "line": 16, .. },
      ],
      ..
    },
  )
}

///|
test "scalar priority, blank values, duplicates and invalid primary date" {
  let result = convert(
    @moonris.recover(
      (
        #|TY  - JOUR
        #|T1  - Earlier
        #|TI  -
        #|TI  - Preferred
        #|TI  - Preferred
        #|T2  - Journal 2
        #|JF  - Journal F
        #|JO  - Journal
        #|Y1  - 2024/05//
        #|PY  - 2023/02/29
        #|EP  - 9
        #|ER  -
      ),
    ),
  )
  assert_true(
    result.items is [{ "title": "Preferred", "container-title": "Journal", .. }],
  )
  assert_false(result.items[0] is { "issued": _, .. })
  assert_false(result.items[0] is { "page": _, .. })
  assert_true(
    @json.to_json(result.notices)
    is [
      { "line": 2, "code": "ConflictingField", .. },
      { "line": 3, "code": "EmptyField", .. },
      { "line": 5, "code": "DuplicateField", .. },
      { "line": 6, "code": "ConflictingField", .. },
      { "line": 7, "code": "ConflictingField", .. },
      { "line": 9, "code": "ConflictingField", .. },
      { "line": 10, "code": "InvalidDate", .. },
      { "line": 11, "code": "EndWithoutStart", .. },
    ],
  )
}

///|
test "missing title skips, missing journal and date only warn, existing range wins" {
  let doc = @moonris.recover(
    "TY  - JOUR\nAU  - A\nER  -\nTY  - JOUR\nTI  - T\nSP  - 10–20\nEP  - 21\nER  -",
  )
  let result = convert(doc)
  assert_eq(result.skipped, 1)
  assert_true(result.items is [{ "id": "ris-2", "page": "10–20", .. }])
  assert_true(
    @json.to_json(result.notices)
    is [
      { "severity": "skipped", "code": "MissingTitle", "line": 1, .. },
      { "code": "PageRange", "line": 7, .. },
      { "code": "MissingJournal", "line": 4, .. },
      { "code": "MissingDate", "line": 4, .. },
    ],
  )
}

///|
test "MoonCite consumes the serialized numeric date and preserves literals and order" {
  let result = convert(
    @moonris.recover(
      (
        #|TY  - JOUR
        #|AU  - Research Group, East
        #|AU  - 张华
        #|TI  - "ER" & Δ
        #|PY  - 2024/02/29/
        #|JO  - Journal
        #|VL  - 3
        #|IS  - 5
        #|SP  - 4
        #|EP  - 8
        #|DO  - 10.0000/example
        #|ER  -
        #|TY  - JOUR
        #|TI  - Undated
        #|ER  -
      ),
    ),
  )
  let data = Json::array(result.items).stringify(indent=2)
  let parsed = @mooncite.parse_items_json(data).unwrap()
  let date = parsed[0].dates.get("issued").unwrap()
  assert_eq([date.year, date.month, date.day], [2024, 2, 29])
  assert_eq(
    bibliography(data),
    "Research Group, East; 张华. \"ER\" & Δ. Journal, 2024, 3(5): 4-8. https://doi.org/10.0000/example\nUndated",
  )
}

///|
test "author padding is preserved in CSL and removed only for punctuation" {
  let doc = @moonris.recover(
    "TY  - JOUR\nAU  -  机构, 分部 \nTI  - T\nER  -",
  )
  let result = convert(doc)
  assert_true(
    result.items is [{ "author": [{ "literal": " 机构, 分部 ", .. }], .. }],
  )
  let json = Json::array(result.items).stringify()
  assert_eq(bibliography(json), "机构, 分部. T")
  assert_eq(doc.records[0].values("AU"), [" 机构, 分部 "])
}
