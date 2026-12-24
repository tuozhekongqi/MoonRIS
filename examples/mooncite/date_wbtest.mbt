///|
test "calendar precision is never expanded" {
  for year in ["2026", "2026/", "2026//", "2026///"] {
    assert_eq(date_parts(year), Some([2026]))
  }
  for month in ["2024/05", "2024/05/", "2024/05//", "2024-05"] {
    assert_eq(date_parts(month), Some([2024, 5]))
  }
  assert_eq(date_parts("2000/02/29/"), Some([2000, 2, 29]))
  assert_eq(date_parts("2024-02-29"), Some([2024, 2, 29]))
}

///|
test "reject holes, invalid Gregorian dates and ambiguous components" {
  for
    bad in [
      "", "0000", "2023/02/29", "1900/02/29", "2020/04/31", "2020/13", "2020/00",
      "2020/01/00", "2020//09/", "2020/01/02/x", "2020/3/1", "2024-01/21", "2024-05-",
      "2024////", "20x4", "0012/+1", "2024/Jan",
    ] {
    assert_eq(date_parts(bad), None)
  }
}
