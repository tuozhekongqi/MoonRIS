///|
async test "a late attachment error leaves neither a destination nor staging files" {
  let parent = @fs.tmpdir(prefix="moonris")
  defer @fs.remove(parent)
  let batch = decode(b"TY  - JOUR\nTI  - X\nER  -")
  for name in ["report.json", "../outside", "child\\nested", ""] {
    let extra : Map[String, String] = Map([])
    extra[name] = "collision"
    @test.assert_raise_async <| () => { batch.split("\{parent}/out", extra~) }
    assert_true(@fs.readdir(parent, include_hidden=true).is_empty())
  }
}
