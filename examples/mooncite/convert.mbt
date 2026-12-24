///|
#derive(ToJson)
priv struct Notice {
  record : Int32
  line : Int32
  tag : String
  severity : String
  code : String
  message : String
}

///|
priv struct Conversion {
  items : Array[Json]
  notices : Array[Notice]
  skipped : Int32
  warnings : Int32
}

///|
fn Conversion::report(self : Conversion) -> Json {
  let by_code : Map[String, Int32] = Map([])
  for n in self.notices {
    by_code[n.code] = by_code.get(n.code).unwrap_or(0) + 1
  }
  {
    "counts": {
      "converted": @json.to_json(self.items.length()),
      "skipped": @json.to_json(self.skipped),
      "warnings": @json.to_json(self.warnings),
      "info": @json.to_json(
        self.notices.length() - self.skipped - self.warnings,
      ),
    },
    "by_code": @json.to_json(by_code),
    "notices": @json.to_json(self.notices),
  }
}

///|
// Each scalar maps to a slot and a priority. Authors are deliberately multivalued.
fn slot(tag : String) -> (String, Int32)? {
  match tag {
    "TI" => Some(("title", 0))
    "T1" => Some(("title", 1))
    "JO" => Some(("container-title", 0))
    "JF" => Some(("container-title", 1))
    "T2" => Some(("container-title", 2))
    "PY" => Some(("issued", 0))
    "Y1" => Some(("issued", 1))
    "DO" => Some(("DOI", 0))
    "VL" => Some(("volume", 0))
    "IS" => Some(("issue", 0))
    "SP" => Some(("page", 0))
    "EP" => Some(("end-page", 0))
    _ => None
  }
}

///|
// Pick once, then report ignored values in source order with the actual winner.
fn selections(record : @moonris.Record) -> Map[String, @moonris.Field] {
  let result : Map[String, @moonris.Field] = Map([])
  for f in record.fields {
    guard slot(f.tag) is Some((key, priority)) && !f.value.trim().is_empty() else {
      continue
    }
    if result.get(key) is Some(prev) &&
      slot(prev.tag) is Some((_, rank)) &&
      rank <= priority {
      continue
    }
    result[key] = f
  }
  result
}

///|
fn journal(record : @moonris.Record, notices : Array[Notice]) -> Json? {
  let source = record.source.unwrap()
  fn note(line : Int32, tag : String, code : String, message : String) -> Unit {
    let severity = match code {
      "UnmappedField" | "PartialDate" | "DuplicateField" => "info"
      _ => "warning"
    }
    notices.push({ record: source.record, line, tag, severity, code, message, })
  }
  fn skip(code : String, message : String) -> Json? {
    notices.push({
      record: source.record,
      line: source.start_line,
      tag: "TY",
      severity: "skipped",
      code,
      message,
    })
    None
  }
  guard record.kind == "JOUR" else {
    return skip(
      "UnsupportedType",
      "Only JOUR is supported. Found \{record.kind}.",
    )
  }

  let chosen = selections(record)
  let item : Map[String, Json] = {
    "id": Json::string("ris-\{source.record}"),
    "type": "article-journal",
  }
  let authors : Array[Json] = []
  for field in record.fields {
    let tag = field.tag
    let value = field.value.trim()
    let line = field.source.unwrap().start_line
    if value.is_empty() {
      note(line, tag, "EmptyField", "Empty value omitted.")
      continue
    }
    if tag == "AU" || tag == "A1" {
      // A comma alone cannot distinguish a personal name from an organization.
      authors.push({ "literal": Json::string(field.value) })
      continue
    }
    guard slot(tag) is Some((key, _)) else {
      note(
        line, tag, "UnmappedField", "Outside the JOUR mapping. Kept in valid.ris.",
      )
      continue
    }
    let winner = chosen.get(key).unwrap()
    let kept = winner.source.unwrap().start_line
    if kept != line {
      let code = if winner.value.trim() == value {
        "DuplicateField"
      } else {
        "ConflictingField"
      }
      note(line, tag, code, "Used \{winner.tag} at line \{kept} for \{key}.")
      continue
    }
    match key {
      "issued" =>
        match date_parts(value) {
          None =>
            note(
              line, tag, "InvalidDate", "Unsupported or invalid calendar date. Omitted issued.",
            )
          Some(parts) => {
            if parts.length() < 3 {
              let precision = if parts.length() == 1 {
                "year"
              } else {
                "year and month"
              }
              note(
                line,
                tag,
                "PartialDate",
                "Only the \{precision} supplied. Preserved that precision.",
              )
            }
            item[key] = { "date-parts": @json.to_json([parts]) }
          }
        }
      "end-page" =>
        if !chosen.contains("page") {
          note(line, tag, "EndWithoutStart", "EP without SP. Omitted page.")
        }
      _ => item[key] = Json::string(value.to_owned())
    }
  }
  guard item.contains("title") else {
    return skip("MissingTitle", "JOUR needs a nonempty TI or T1.")
  }
  if !item.contains("container-title") {
    note(
      source.start_line,
      "TY",
      "MissingJournal",
      "No journal name in JO, JF or T2.",
    )
  }
  if !chosen.contains("issued") {
    note(source.start_line, "TY", "MissingDate", "No date in PY or Y1.")
  }
  if chosen.get("page") is Some(first) && chosen.get("end-page") is Some(last) {
    let start = first.value.trim()
    let end = last.value.trim()
    if start.contains_any(chars="-–—") {
      note(
        last.source.unwrap().start_line,
        last.tag,
        "PageRange",
        "SP already looks like a range. Omitted EP.",
      )
    } else if start != end {
      item["page"] = Json::string("\{start}-\{end}")
    }
  }
  if !authors.is_empty() {
    item["author"] = Json::array(authors)
  }
  Some(Json::object(item))
}

///|
fn convert(doc : @moonris.Document) -> Conversion {
  let items = []
  let notices = []
  for record in doc.records {
    if journal(record, notices) is Some(item) {
      items.push(item)
    }
  }
  let mut warnings = 0
  for n in notices {
    if n.severity == "warning" {
      warnings += 1
    }
  }
  { items, notices, skipped: doc.records.length() - items.length(), warnings, }
}
