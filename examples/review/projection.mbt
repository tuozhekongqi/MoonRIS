///|
priv struct Output {
  records : Array[@moonris.Record]
  csv : StringBuilder
}

///|
fn Output::new() -> Output {
  let csv = StringBuilder()
  csv.write_string("title,abstract,authors,keywords,year,doi,url,included\r\n")
  { records: [], csv, }
}

///|
fn csv_row(out : StringBuilder, cells : Array[String]) -> Unit {
  for i, cell in cells {
    if i != 0 {
      out.write_char(',')
    }
    out.write_char('"')
    out.write_string(cell.replace_all(old="\"", new="\"\""))
    out.write_char('"')
  }
  out.write_string("\r\n")
}

///|
fn first(record : @moonris.Record, tags : Array[String]) -> @moonris.Field? {
  for tag in tags {
    for f in record.fields {
      if f.tag == tag && !f.value.trim_by(Char::is_whitespace).is_empty() {
        return Some(f)
      }
    }
  }
  None
}

///|
fn field_text(field : @moonris.Field?) -> String {
  match field {
    Some(f) => f.value.trim_by(Char::is_whitespace).to_owned()
    None => ""
  }
}

///|
// LAB 3.3 reads with rispy 0.9.0 and skip_unknown_tags=True. Skipping a
// header leaves the previous tag active, so its continuation can leak into
// a title, a year or even a screening note. Keep known scalar fields intact.
fn lab_knows_tag(tag : String) -> Bool {
  match tag {
    "A1" | "A2" | "A3" | "A4" | "AB" | "AD" | "AN" | "AU" => true
    "C1" | "C2" | "C3" | "C4" | "C5" | "C6" | "C7" | "C8" => true
    "CA" | "CN" | "CY" | "DA" | "DB" | "DO" | "DP" => true
    "EP" | "ER" | "ET" | "ID" | "IS" | "J2" | "JA" | "JF" | "JO" => true
    "KW" | "L1" | "L2" | "L4" | "LA" | "LB" | "M1" | "M3" => true
    "N1" | "N2" | "NV" | "OP" | "PB" | "PY" | "RI" | "RN" | "RP" => true
    "SE" | "SN" | "SP" | "ST" | "T1" | "T2" | "T3" | "TA" => true
    "TI" | "TT" | "TY" | "UK" | "UR" | "VL" | "Y1" | "Y2" => true
    _ => false
  }
}

///|
fn Checks::project_value(self : Checks, f : @moonris.Field) -> String {
  guard f.value.contains_char('\n') else { return f.value }
  match f.tag {
    "AU" | "A1" | "A2" | "A3" | "A4" | "KW" =>
      self.note(
        f,
        if f.tag == "A1" {
          "AU"
        } else {
          f.tag
        },
        "WrappedList",
        "\{f.tag} 续行合并为一项，避免导入时拆成多项。",
      )
    _ if !lab_knows_tag(f.tag) =>
      self.note(
        f,
        f.tag,
        "UnknownContinuation",
        "LAB 忽略 \{f.tag} 标签。RIS 副本已合并续行，避免拼入前一字段。",
      )
    _ => return f.value
  }
  let parts = []
  for line in f.value.split("\n") {
    let part = line.trim_by(Char::is_whitespace)
    if !part.is_empty() {
      parts.push(part.to_owned())
    }
  }
  parts.join(" ")
}

///|
fn Checks::scalar(
  self : Checks,
  field : @moonris.Field,
  selected : @moonris.Field?,
  target : String,
) -> Bool {
  guard selected is Some(chosen) &&
    field.source.unwrap().start_line == chosen.source.unwrap().start_line else {
    let text = field.value.trim_by(Char::is_whitespace)
    if selected is Some(first) &&
      !text.is_empty() &&
      text != first.value.trim_by(Char::is_whitespace) {
      self.blocked = true
      let at = first.source.unwrap().start_line
      self.note(
        field,
        target,
        "ConflictingValue",
        "\{target} 与第 \{at} 行的值冲突，请核对原文。",
      )
    } else {
      self.note(
        field, target, "RedundantField", "专用副本忽略空值或重复值。",
      )
    }
    return false
  }
  match field.tag {
    "T1" =>
      if self.titles {
        self.note(
          field, target, "TitleColumn", "同批次出现 TI，当前 T1 题名会变空。专用副本统一用 TI。",
        )
      } else {
        self.note(
          field, target, "TitleAlias", "专用副本将 T1 统一用 TI，便于合并。",
        )
      }
    "N2" =>
      if self.abstracts {
        self.note(
          field, target, "AbstractColumn", "同批次出现 AB，当前 N2 摘要会变空。专用副本统一用 AB。",
        )
      } else {
        self.note(
          field, target, "AbstractAlias", "专用副本将 N2 统一用 AB，便于合并。",
        )
      }
    _ => ()
  }
  true
}

///|
fn Checks::project(
  self : Checks,
  record : @moonris.Record,
  output : Output?,
) -> Unit {
  let title = first(record, ["TI", "T1"])
  let abstract_text = first(record, ["AB", "N2"])
  let doi = first(record, ["DO"])
  let doi_text = field_text(doi)
  let url = first(record, ["UR"])
  let year = self.year(record)
  let fields = []
  let authors = []
  let keywords = []
  let mut included = ""
  let mut seen_label = false
  let mut author_length = 0
  let mut keyword_length = 0
  for f in record.fields {
    let line = f.source.unwrap().start_line
    if f.tag == "DO" && !self.scalar(f, doi, "DO") {
      continue
    }
    let value = if f.tag == "DO" { doi_text } else { self.project_value(f) }
    let text = value.trim_by(Char::is_whitespace)
    let mut tag = f.tag
    // Python's default CSV reader limit is in Unicode characters, not UTF-16
    // code units or bytes. Count separators in the two list-valued columns.
    if !text.is_empty() &&
      tag is ("TI" | "T1" | "AB" | "N2" | "UR" | "DO" | "AU" | "A1" | "KW") {
      let size = text.iter().count()
      let length = match tag {
        "AU" | "A1" => {
          author_length += size + (if author_length == 0 { 0 } else { 1 })
          author_length
        }
        "KW" => {
          keyword_length += size + (if keyword_length == 0 { 0 } else { 1 })
          keyword_length
        }
        _ => size
      }
      if length > 131072 && self.csv {
        self.csv = false
        self.note(
          f, "CSV", "CSVLimit", "单列超过 131,072 个字符，LAB 默认无法读取 CSV，请用完整 RIS 副本。",
        )
      }
    }
    match f.tag {
      "TI" | "T1" => {
        if !self.scalar(f, title, "TI") {
          continue
        }
        tag = "TI"
      }
      "AB" | "N2" => {
        if !self.scalar(f, abstract_text, "AB") {
          continue
        }
        tag = "AB"
      }
      "PY" | "Y1" | "DA" => {
        if year is Some((at, value)) && line == at {
          if f.tag != "PY" {
            self.note(
              f,
              "PY",
              "DerivedYear",
              "\{f.tag} 不进入年份列，专用副本另加 PY \{value}。",
            )
          } else if text != value[:] {
            self.note(
              f,
              "PY",
              "YearFormat",
              "PY 不是整数，专用副本仅保留年份 \{value}。",
            )
          }
          if output is Some(_) {
            fields.push(@moonris.Field("PY", value))
          }
        } else if f.tag == "PY" && year is Some(_) {
          self.note(
            f, "PY", "RedundantYear", "专用副本仅保留一项有效年份。",
          )
        }
        if f.tag == "PY" {
          continue
        }
      }
      "A1" | "AU" | "KW" => {
        if text.is_empty() {
          self.note(
            f, tag, "RedundantField", "专用副本忽略空白列表项。",
          )
          continue
        }
        if f.tag == "A1" {
          self.note(
            f, "AU", "AuthorAlias", "ASReview 将 AU 排在 A1 前，专用副本按原顺序统一用 AU。",
          )
          tag = "AU"
        }
        if text.contains_char(';') {
          self.note(
            f, tag, "ListDelimiter", "CSV 中的分号会拆分列表，建议使用 RIS 副本。",
          )
        }
        if output is Some(_) {
          if tag == "KW" {
            keywords.push(text.to_owned())
          } else {
            authors.push(text.to_owned())
          }
        }
      }
      "UR" if !text.is_empty() =>
        if url is Some(first_url) &&
          first_url.source.unwrap().start_line == line {
          self.note(
            f, "url", "URLColumn", "RIS 的 UR 不进入网址列，CSV 保留首个网址。",
          )
        } else {
          self.note(
            f, "url", "ExtraURL", "附加网址保留在 RIS，CSV 仅使用首个网址。",
          )
        }
      "N1" =>
        for marker in markers(f.value) {
          if text != marker[:] {
            self.note(
              f,
              "included",
              "LabelInNote",
              "备注正文含 \{marker}，ASReview 会把它当作标签，请核对。",
            )
          }
          if !seen_label {
            seen_label = true
            included = match marker {
              "ASReview_relevant" => "1"
              "ASReview_irrelevant" => "0"
              _ => ""
            }
            if !included.is_empty() {
              self.labelled += 1
              if self.first_label is None {
                self.first_label = f.source
              }
            }
          }
        }
      _ => ()
    }
    if output is Some(_) {
      fields.push(
        if tag == f.tag && value == f.value {
          f
        } else {
          @moonris.Field(tag, value)
        },
      )
    }
  }
  if output is Some(out) {
    out.records.push(@moonris.Record(record.kind, fields))
    if !self.csv {
      return
    }
    csv_row(out.csv, [
      field_text(title),
      field_text(abstract_text),
      authors.join(";"),
      keywords.join(";"),
      match year {
        Some((_, value)) => value
        None => ""
      },
      doi_text,
      field_text(url),
      included,
    ])
  }
}
