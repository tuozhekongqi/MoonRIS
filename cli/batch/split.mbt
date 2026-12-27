///|
// Source views use UTF-16 code units. Convert each disjoint part once and
// index the original UTF-8 bytes, including any BOM and inter-record gaps.
async fn partition(batch : Batch, file : @fs.File) -> Json {
  defer file.close()
  let spans : Array[Json] = []
  let rejected = @io.BufferedWriter(file, size=65536)
  let mut rejected_offset = 0
  let mut offset = 0
  for part in batch.doc.parts() {
    let chunk = @utf8.encode(part.raw())
    let end = offset + chunk.length()
    guard end <= batch.input.length() &&
      batch.input[offset:end].equal_to_bytes(chunk) else {
      fail("UTF-8 source does not match the parsed span")
    }
    let span : Map[String, Json] = {
      "input_offset": @json.to_json(offset),
      "byte_length": @json.to_json(chunk.length()),
    }
    match part {
      Gap(_) => span["status"] = "gap"
      Accepted(s) | Quarantined(s) => {
        span["record"] = @json.to_json(s.record)
        span["start_line"] = @json.to_json(s.start_line)
        span["end_line"] = @json.to_json(s.end_line)
        if part is Quarantined(_) {
          span["status"] = "rejected"
          span["rejected_offset"] = @json.to_json(rejected_offset)
          rejected.write(batch.input[offset:end])
          rejected_offset += chunk.length()
        } else {
          span["status"] = "valid"
        }
      }
    }
    spans.push(Json::object(span))
    offset = end
  }
  guard offset == batch.input.length() else { fail("Unaccounted input bytes") }
  rejected.flush()
  {
    "input_bytes": @json.to_json(offset),
    "counts": counts(batch.doc),
    "spans": Json::array(spans),
    "diagnostics": diagnostics(batch.doc),
  }
}

///|
// Normalize complete records together, without building a second full-size
// UTF-16 document and its UTF-8 encoding. A single large record stays intact.
async fn write_valid(
  records : ReadOnlyArray[@moonris.Record],
  file : @fs.File,
) -> Unit {
  defer file.close()
  let mut start = 0
  let mut size = 0
  for i, record in records {
    size += record.source.unwrap().raw.length()
    if size >= 262144 || i + 1 == records.length() {
      guard @moonris.write(records[start:i + 1]) is Ok(text) else {
        fail("Cannot normalize the accepted records")
      }
      file.write(@utf8.encode(text))
      start = i + 1
      size = 0
    }
  }
}

///|
/// Write a complete batch to a fresh directory. Callers may attach additional
/// text files (e.g. a bibliography), published together with the three RIS files.
pub async fn Batch::split(
  self : Batch,
  output : String,
  extra~ : Map[String, String] = {},
) -> Unit {
  let separators = if @path.sep == '\\' { "/\\" } else { "/" }
  let target = output.trim_end(chars=separators)
  guard !target.is_empty() && !@fs.exists(target) else {
    fail(
      "Use a new output directory. Destination already exists or is empty: \{output}",
    )
  }
  guard @env.rand(12) is Some(random) else {
    fail("Cannot name the temporary directory")
  }
  let staging = "\{target}.moonris-\{@hex.encode(random)}.tmp"
  let created = []
  async fn create(name : String) -> @fs.File {
    guard name != "" &&
      name != "." &&
      name != ".." &&
      !name.contains_any(chars="/\\:\u{0}") else {
      fail("Expected a simple output file name")
    }
    let path = "\{staging}/\{name}"
    let file = @fs.open(path, mode=WriteOnly, create_mode=CreateNew)
    created.push(path)
    file
  }
  async fn save(name : String, bytes : Bytes) -> Unit {
    let file = create(name)
    defer file.close()
    file.write(bytes)
  }

  @fs.mkdir(staging, permission=0o700)
  errdefer {
    for path in created {
      @fs.remove(path, allow_missing=true) catch {
        _ => ()
      }
    }
    // Nonrecursive removal leaves unexpected files alone.
    @fs.remove(staging, allow_missing=true)
  }
  write_valid(self.doc.records, create("valid.ris"))
  let report = partition(self, create("rejected.raw"))
  save("report.json", @utf8.encode(report.stringify(indent=2) + "\n"))
  for name, text in extra {
    save(name, @utf8.encode(text))
  }
  // The earlier existence check is advisory. This also covers racing writers.
  @fs.rename(staging, target, replace=false)
}
