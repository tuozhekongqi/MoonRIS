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
    "JA" => Some(("container-title-short", 0))
    "J2" => Some(("container-title-short", 1))
    "PY" => Some(("issued", 0))
    "Y1" => Some(("issued", 1))
    "DA" => Some(("issued", 2))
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
    guard slot(f.tag) is Some((key, priority)) &&
      !f.value.trim_by(Char::is_whitespace).is_empty() else {
      continue
    }
    if result.get(key) is Some(prev) &&
      slot(prev.tag) is Some((_, rank)) &&
      rank <= priority {
      continue
    }
    result[key] = f
  }
  if result.get("issued") is Some(date) {
    result["issued"] = refine_date(record, date)
  }
  journal_titles(record, result)
  result
}

///|
// Parse the URL layer only for resolver URLs. In a bare DOI, "?" and "#"
// are identifier characters and even a literal "%23" must survive a round trip.
fn doi_link(value : StringView) -> String? {
  let lower = value.to_lower()
  let mut doi = value
  for
    prefix in [
      "doi:", "doi.org/", "dx.doi.org/", "https://doi.org/", "http://doi.org/", "https://dx.doi.org/",
      "http://dx.doi.org/",
    ] {
    if lower.has_prefix(prefix) {
      doi = value[prefix.length():].trim_by(Char::is_whitespace)
      if prefix != "doi:" {
        doi = doi.before("?").unwrap_or(doi)
        doi = doi.before("#").unwrap_or(doi)
        let decoded = @percent.decode(doi) catch { _ => return None }
        doi = decoded[:]
      }
      break
    }
  }
  guard doi.has_prefix("10.") &&
    doi.find("/") is Some(slash) &&
    slash >= 7 &&
    slash <= 12 &&
    slash + 1 < doi.length() &&
    doi[3:slash].iter().all(Char::is_ascii_digit) &&
    !doi.iter().any(fn(c) { c.is_whitespace() || c.is_ascii_control() }) else {
    return None
  }
  let path = StringBuilder()
  path.write_string("https://doi.org/")
  let mut separator = ""
  for segment in doi.split("/") {
    // A browser collapses literal dot segments before requesting the DOI.
    if segment == "." || segment == ".." {
      path.write_string("%2F")
    } else {
      path.write_string(separator)
    }
    path.write_string(
      @percent.encode(segment)
      .replace_all(old="%28", new="(")
      .replace_all(old="%29", new=")")
      .replace_all(old="%3A", new=":")
      .replace_all(old="%3B", new=";"),
    )
    separator = "/"
  }
  Some(path.to_string())
}

///|
fn valid_prefix(name : String) -> Bool {
  fn alphanumeric(c : Char) {
    c.is_ascii_alphabetic() || c.is_ascii_digit()
  }
  name.length() >= 1 &&
  name.length() <= 64 &&
  alphanumeric(name.iter().next().unwrap()) &&
  name.all(c => alphanumeric(c) || "-_.".contains_char(c))
}

///|
fn journal(
  record : @moonris.Record,
  notices : Array[Notice],
  prefix : String,
) -> Json? {
  let source = record.source.unwrap()
  fn note(line : Int32, tag : String, code : String, message : String) -> Unit {
    let severity = match code {
      "UnmappedField"
      | "PartialDate"
      | "DuplicateField"
      | "DatePrecision"
      | "SamePage" => "info"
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
  let page = pages(chosen)
  let item : Map[String, Json] = {
    "id": Json::string("\{prefix}ris-\{source.record}"),
    "type": "article-journal",
  }
  let authors : Array[Json] = []
  for field in record.fields {
    let tag = field.tag
    let value = field.value.trim_by(Char::is_whitespace)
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
    guard slot(tag) is Some((slot_name, _)) else {
      note(
        line, tag, "UnmappedField", "Outside the JOUR mapping. Kept in valid.ris.",
      )
      continue
    }
    let key = if tag == "JO" &&
      chosen.get("container-title-short") is Some(short) &&
      short.tag == "JO" {
      "container-title-short"
    } else {
      slot_name
    }
    if key == "end-page" {
      match page {
        NoStart => {
          note(line, tag, "EndWithoutStart", "EP without SP. Omitted page.")
          continue
        }
        Range(_) => {
          note(
            line, tag, "PageRange", "SP already looks like a range. Omitted EP.",
          )
          continue
        }
        Single(start) => {
          if start[:] == value {
            note(
              line, tag, "SamePage", "EP equals SP. Kept the single start page.",
            )
          } else {
            note(
              line, tag, "ConflictingField", "First EP equals SP. Kept the single start page.",
            )
          }
          continue
        }
        Joined(_) => ()
      }
    }
    let winner = chosen.get(key).unwrap()
    let kept = winner.source.unwrap().start_line
    if kept != line {
      let chosen_value = winner.value.trim_by(Char::is_whitespace)
      let code = if chosen_value == value {
        "DuplicateField"
      } else if key == "issued" &&
        @date.parts(chosen_value) is Some(used) &&
        @date.parts(value) is Some(alt) &&
        used.length() >= alt.length() &&
        consistent(used, alt) {
        "DatePrecision"
      } else {
        "ConflictingField"
      }
      let message = if key == "issued" && @date.parts(chosen_value) is None {
        "Omitted issued. Selected \{winner.tag} at line \{kept} is invalid. No fallback."
      } else {
        "Used \{winner.tag} at line \{kept} for \{key}."
      }
      note(line, tag, code, message)
      continue
    }
    match key {
      "issued" =>
        match @date.parts(value) {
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
      "DOI" => {
        if doi_link(value) is None {
          note(
            line, tag, "UnrecognizedDOI", "Unrecognized DOI format. Kept the supplied value without adding a link.",
          )
        }
        item[key] = Json::string(value.to_owned())
      }
      "page" =>
        match page {
          Joined(p) | Single(p) | Range(p) => item[key] = Json::string(p)
          NoStart => ()
        }
      "end-page" => ()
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
    note(source.start_line, "TY", "MissingDate", "No date in PY, Y1 or DA.")
  }
  if !authors.is_empty() {
    item["author"] = Json::array(authors)
  }
  Some(Json::object(item))
}

///|
fn convert(doc : @moonris.Document, prefix~ : String = "") -> Conversion {
  let items = []
  let notices = []
  for record in doc.records {
    if journal(record, notices, prefix) is Some(item) {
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
