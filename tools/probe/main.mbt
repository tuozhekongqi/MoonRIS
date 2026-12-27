///|
fn stable(doc : @moonris.Document) -> Bool {
  guard @moonris.write(doc.records) is Ok(text) else { return false }
  if doc.rejected.is_empty() {
    guard doc.normalize() is Ok(all) && all == text else { return false }
  } else {
    guard doc.normalize() is Err(RejectedInput(n)) && n == doc.rejected.length() else {
      return false
    }
  }
  guard @moonris.parse(text) is Ok(again) else { return false }
  guard again.records.length() == doc.records.length() else { return false }
  for i, record in doc.records {
    let result = again.records[i]
    if record.kind != result.kind ||
      record.fields.length() != result.fields.length() {
      return false
    }
    for j, field in record.fields {
      let other = result.fields[j]
      if field.tag != other.tag || field.value != other.value {
        return false
      }
    }
  }
  again.normalize() is Ok(normalized) && normalized == text
}

///|
fn probe(raw : String) -> Json {
  let doc = @moonris.recover(raw)
  let restored = StringBuilder()
  for part in doc.parts() {
    restored.write_view(part.raw())
  }
  let records : Array[Json] = []
  for record in doc.records {
    records.push({
      "record": @json.to_json(record.source.unwrap().record),
      "kind": Json::string(record.kind),
      "fields": @json.to_json([ for f in record.fields => (f.tag, f.value) ]),
    })
  }
  let codes = [ for d in doc.diagnostics => @debug.to_string(d.code) ]
  let strict = match @moonris.parse(raw) {
    Ok(parsed) =>
      doc.rejected.is_empty() && parsed.records.length() == doc.records.length()
    Err(e) => !doc.rejected.is_empty() && e == doc.rejected[0].error
  }
  {
    "records": Json::array(records),
    "rejected": @json.to_json(doc.rejected.length()),
    "codes": @json.to_json(codes),
    "exact": @json.to_json(doc.original() == raw && restored.to_string() == raw),
    "stable": @json.to_json(stable(doc)),
    "strict": @json.to_json(strict),
  }
}

///|
fn main {
  let inputs : Array[String] = try! @json.from_json(
    @json.parse(corpus.replace_all(old="\n", new="")),
  )
  println(Json::array(inputs.map(probe)).stringify())
}
