///|
test "decode keeps a leading BOM and location metadata across Unicode lines" {
  let raw = "\u{feff}TY  - JOUR\r\nAU  - 王🚲\r\nAU  - L\nU9  - x\n  ↳\nER  -"
  let batch = decode(@utf8.encode(raw))
  assert_eq(batch.doc.original(), raw)
  assert_eq(batch.status(), 0)
  guard batch.inspect_json()
    is {
      "records": [
        {
          "record": 1,
          "fields": [
            { "tag": "AU", "value": "王🚲", .. },
            { "tag": "AU", "value": "L", .. },
            {
              "tag": "U9",
              "value": "x\n  ↳",
              "start_line": 4,
              "end_line": 5,
              ..
            },
          ],
          ..
        },
      ],
      ..
    } else {
    fail("lost a field or location")
  }
}

///|
test "warnings alone keep a successful status" {
  let batch = decode(b"TY  - JOUR\nTI  -first\nTI  - second\nER  -")
  assert_eq(batch.status(), 0)
  assert_true(
    batch.inspect_json()
    is {
      "counts": { "valid": 1, "warnings": 2, .. },
      "diagnostics": [
        { "severity": "warning", "code": "MissingSpace", "line": 2, .. },
        { "severity": "warning", "code": "RepeatedField", "line": 3, .. },
      ],
      ..
    },
  )
}
