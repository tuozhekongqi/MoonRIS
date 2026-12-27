///|
// The last two inputs are our synthetic screening and split-record examples.
// Emit only counts for third-party data.
fn main {
  let inputs : Array[String] = try! @json.from_json(
    @json.parse(corpus.replace_all(old="\n", new="")),
  )
  let output : Array[Json] = []
  for i, input in inputs {
    let rows = @ris.parse(input).document.records
    if i < inputs.length() - 2 {
      output.push(@json.to_json(rows.length()))
      continue
    }
    let details = []
    for row in rows {
      let ids = [ for tag in row.extra_tags if tag.tag == "ID" => tag.value ]
      details.push(@json.to_json((row.title, row.authors, ids, row.notes)))
    }
    output.push(Json::array(details))
  }
  println(Json::array(output).stringify())
}
