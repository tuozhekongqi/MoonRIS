///|
// Source views use UTF-16 code units. Convert each disjoint part once and
// index the original UTF-8 bytes, including any BOM and inter-record gaps.
fn partition(batch : Batch) -> (Bytes, Json) raise {
  let spans : Array[Json] = []
  let rejected = @buffer.Buffer()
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
          span["rejected_offset"] = @json.to_json(rejected.length())
          rejected.write_bytesview(batch.input[offset:end])
        } else {
          span["status"] = "valid"
        }
      }
    }
    spans.push(Json::object(span))
    offset = end
  }
  guard offset == batch.input.length() else { fail("Unaccounted input bytes") }
  let report : Json = {
    "input_bytes": @json.to_json(offset),
    "counts": counts(batch.doc),
    "spans": Json::array(spans),
    "diagnostics": diagnostics(batch.doc),
  }
  (rejected.to_bytes(), report)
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
  guard @moonris.write(self.doc.records) is Ok(valid) else {
    fail("Cannot normalize the accepted records")
  }
  let (rejected, report) = partition(self)
  guard @env.rand(12) is Some(random) else {
    fail("Cannot name the temporary directory")
  }
  let staging = "\{target}.moonris-\{@hex.encode(random)}.tmp"
  let created = []
  async fn save(name : String, bytes : Bytes) -> Unit {
    guard name != "" &&
      name != "." &&
      name != ".." &&
      !name.contains_any(chars="/\\:\u{0}") else {
      fail("Expected a simple output file name")
    }
    let path = "\{staging}/\{name}"
    let file = @fs.open(path, mode=WriteOnly, create_mode=CreateNew)
    defer file.close()
    created.push(path)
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
  save("valid.ris", @utf8.encode(valid))
  save("rejected.raw", rejected)
  save("report.json", @utf8.encode(report.stringify(indent=2) + "\n"))
  for name, text in extra {
    save(name, @utf8.encode(text))
  }
  // The earlier existence check is advisory. This also covers racing writers.
  @fs.rename(staging, target, replace=false)
}
