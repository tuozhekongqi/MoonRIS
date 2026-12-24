///|
test "record snapshots fields and preserves occurrence order" {
  let fields = [
    @moonris.Field("AU", "林"),
    @moonris.Field("AD", "Institute"),
    @moonris.Field("AU", "Ada"),
    @moonris.Field("AU", "林"),
    @moonris.Field("U9", "local"),
  ]
  let record = @moonris.Record("JOUR", fields)
  fields.clear()
  let values = record.values("AU")
  values.clear()
  assert_eq(record.values("AU"), ["林", "Ada", "林"])
  assert_eq(record.fields[1].tag, "AD")
  assert_eq(record.values("U9"), ["local"])
  assert_true(record.values("au").is_empty())
}
