///|
/// The report is available even when a structural ambiguity prevents export.
pub struct Projection {
  report : Json
  issues : ReadOnlyArray[Advisory]
  copies : Map[String, String]
}

///|
priv struct Checks {
  titles : Bool
  abstracts : Bool
  issues : Array[Advisory]
  column_risks : Array[Int32]
  mut blocked : Bool
  mut csv : Bool
  mut labelled : Int32
  mut first_label : @moonris.Source?
}

///|
fn Checks::note(
  self : Checks,
  field : @moonris.Field,
  target : String,
  code : String,
  message : String,
) -> Unit {
  let src = field.source.unwrap()
  self.issues.push({
    record: src.record,
    line: src.start_line,
    tag: field.tag,
    target,
    code,
    message,
  })
  if code is ("TitleColumn" | "AbstractColumn") &&
    self.column_risks.last() != Some(src.record) {
    self.column_risks.push(src.record)
  }
}

///|
fn numbered_separator(bad : @moonris.Rejected) -> Bool {
  guard bad.error.code is MissingTY &&
    bad.source.raw.trim(chars=" \t\r\n").strip_suffix(".") is Some(number) else {
    return false
  }
  !number.is_empty() && number.all(c => c.is_ascii_digit())
}

///|
/// Simulate ASReview's file-wide column selection over accepted records only.
/// Preflight and export share decisions, but inspection needs no serialized copy.
pub fn Review::asreview(
  self : Review,
  make_copies~ : Bool = false,
) -> Projection {
  let records = self.doc.records
  let checks : Checks = {
    titles: records.any(r => r.fields.any(f => f.tag == "TI")),
    abstracts: records.any(r => r.fields.any(f => f.tag == "AB")),
    issues: [],
    column_risks: [],
    blocked: records.is_empty() || !self.advisories.is_empty(),
    csv: true,
    labelled: 0,
    first_label: None,
  }
  for bad in self.doc.rejected {
    if numbered_separator(bad) {
      checks.issues.push({
        record: bad.source.record,
        line: bad.source.start_line,
        tag: "",
        target: "TY",
        code: "NumberedSeparator",
        message: "独立编号可能来自 RISWriter，原字节已单独隔离。",
      })
    }
  }
  let rows = []
  let output = if make_copies { Some(Output::new()) } else { None }
  for record in records {
    rows.push(record.source.unwrap().record)
    checks.project(record, output)
  }
  if checks.labelled == records.length() && checks.first_label is Some(src) {
    checks.issues.push({
      record: src.record,
      line: src.start_line,
      tag: "N1",
      target: "included",
      code: "AllLabelled",
      message: "全部记录已标注。pandas 3.1.2 可能拒收 RIS，建议使用 pandas 2.3.3 或可用的 CSV 副本。",
    })
  }
  let copies : Map[String, String] = Map([])
  if !checks.blocked && output is Some(out) {
    match @moonris.write(out.records) {
      Ok(text) => {
        copies["ris"] = text
        if checks.csv {
          copies["csv"] = out.csv.to_string()
        }
      }
      Err(_) => checks.blocked = true
    }
  }
  let by_code : Map[String, Int32] = Map([])
  for issue in checks.issues {
    by_code[issue.code] = by_code.get(issue.code).unwrap_or(0) + 1
  }
  let report : Json = {
    "target": "ASReview LAB 3.3",
    "records": @json.to_json(rows),
    "column_risks": @json.to_json(checks.column_risks),
    "available": @json.to_json(!checks.blocked),
    "formats": @json.to_json(
      if checks.blocked {
        []
      } else if checks.csv {
        ["ris", "csv"]
      } else {
        ["ris"]
      },
    ),
    "by_code": @json.to_json(by_code),
    "issues": @json.to_json(checks.issues),
    "advisories": @json.to_json(self.advisories),
  }
  { report, issues: ReadOnlyArray::from_array(checks.issues), copies, }
}

///|
// Only strip known date statuses. A fourth component might itself be a
// conflicting year, so arbitrary annotations require manual review.
fn year_of(text : StringView) -> String? {
  let value = if text.contains_char('/') && text.split("/").count() == 4 {
    let (date, status) = text.rev_split_once("/").unwrap()
    guard status.to_lower() is ("" | "received" | "accepted") else {
      return None
    }
    date
  } else {
    text
  }
  if @date.parts(value) is Some(_) {
    Some(value[:4].to_owned())
  } else if value.split_once("/") is Some((year, month)) &&
    month.to_lower()
    is ("january"
    | "february"
    | "march"
    | "april"
    | "may"
    | "june"
    | "july"
    | "august"
    | "september"
    | "october"
    | "november"
    | "december") &&
    year.length() == 4 &&
    @date.parts(year) is Some(_) {
    Some(year.to_owned())
  } else {
    None
  }
}

///|
fn Checks::year(self : Checks, record : @moonris.Record) -> (Int32, String)? {
  let mut year = ""
  let mut line = 0
  let mut invalid = false
  let mut conflict = false
  // A malformed or contradictory preferred year needs human review.
  for tag in ["PY", "Y1", "DA"] {
    if tag == "DA" && line != 0 {
      break
    }
    for f in record.fields {
      if f.tag != tag {
        continue
      }
      let text = f.value.trim_by(Char::is_whitespace)
      if text.is_empty() {
        continue
      }
      if line == 0 {
        line = f.source.unwrap().start_line
      }
      match year_of(text) {
        Some(parsed) => {
          if !year.is_empty() && year != parsed {
            conflict = true
            self.note(
              f, "PY", "YearConflict", "同一条文献的年份冲突，专用副本留空。",
            )
          }
          year = parsed
        }
        None =>
          if tag == "PY" || year.is_empty() {
            invalid = true
            self.note(
              f, "PY", "UnknownYear", "年份无法确定，专用副本留空，请核对原文。",
            )
          }
      }
    }
  }
  if invalid || conflict || year.is_empty() {
    None
  } else {
    Some((line, year))
  }
}
