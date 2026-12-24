///|
fn counts(doc : @moonris.Document) -> Json {
  let valid = doc.records.length()
  let rejected = doc.rejected.length()
  {
    "total": @json.to_json(valid + rejected),
    "valid": @json.to_json(valid),
    "rejected": @json.to_json(rejected),
    "warnings": @json.to_json(
      doc.diagnostics.filter(d => !d.is_error()).length(),
    ),
  }
}

///|
fn diagnostics(doc : @moonris.Document) -> Json {
  let issues : Array[Json] = []
  for d in doc.diagnostics {
    issues.push({
      "record": @json.to_json(d.record),
      "line": @json.to_json(d.line),
      "severity": if d.is_error() {
        "error"
      } else {
        "warning"
      },
      "code": Json::string(@debug.to_string(d.code)),
      "message": Json::string(d.message()),
    })
  }
  Json::array(issues)
}

///|
/// Include all tag occurrences in source order. Records keep their original IDs.
pub fn Batch::inspect_json(self : Batch) -> Json {
  let records : Array[Json] = []
  for record in self.doc.records {
    let source = record.source.unwrap()
    let fields : Array[Json] = []
    for field in record.fields {
      let location = field.source.unwrap()
      fields.push({
        "tag": Json::string(field.tag),
        "value": Json::string(field.value),
        "start_line": @json.to_json(location.start_line),
        "end_line": @json.to_json(location.end_line),
      })
    }
    records.push({
      "record": @json.to_json(source.record),
      "start_line": @json.to_json(source.start_line),
      "end_line": @json.to_json(source.end_line),
      "kind": Json::string(record.kind),
      "fields": Json::array(fields),
    })
  }
  {
    "input_bytes": @json.to_json(self.input.length()),
    "counts": counts(self.doc),
    "records": Json::array(records),
    "diagnostics": diagnostics(self.doc),
  }
}

///|
fn problem(d : @moonris.Diagnostic) -> String {
  let reason = if d.code is MissingER {
    "缺少 ER 结束标记"
  } else {
    d.message()
  }
  "异常 #\{d.record}，第 \{d.line} 行发现 [\{@debug.to_string(d.code)}] \{reason}"
}

///|
/// Text for humans. A detection line can fall just after the damaged span.
pub fn Batch::summary(self : Batch) -> String {
  let valid = self.doc.records.length()
  let rejected = self.doc.rejected.length()
  let out = StringBuilder()
  out.write_string(
    "读取 \{valid + rejected} 条，有效 \{valid} 条，异常 \{rejected} 条",
  )
  for d in self.doc.diagnostics {
    if !d.is_error() {
      out.write_string(
        "\n警告 #\{d.record}，第 \{d.line} 行 [\{@debug.to_string(d.code)}] \{d.message()}",
      )
    }
  }
  for bad in self.doc.rejected {
    let s = bad.source
    out.write_string(
      "\n\{problem(bad.error)}（原文第 \{s.start_line}–\{s.end_line} 行）",
    )
  }
  out.to_string()
}
