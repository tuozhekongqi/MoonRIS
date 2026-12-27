///|
/// An export advisory does not change the parser's diagnostics or output.
#derive(ToJson)
pub struct Advisory {
  record : Int32
  line : Int32
  tag : String
  target : String
  code : String
  message : String
}

///|
pub struct Review {
  doc : @moonris.Document
  advisories : ReadOnlyArray[Advisory]
}

///|
// ASReview 3.3 recognizes these case-sensitive substrings anywhere in an N1.
fn markers(text : String) -> Array[String] {
  [
    for
      label in ["ASReview_relevant", "ASReview_irrelevant", "ASReview_not_seen"] if text.contains(
      label,
    ) => label
  ]
}

///|
// Only consider continuations at column one. Do not treat ordinary pairs
// like "US - China" as a new bibliographic field.
fn continuation(line : StringView) -> (String, String, String)? {
  guard line.length() >= 4 && line[2] == ' ' && line[3] == '-' else {
    return None
  }
  let tag = line[:2].to_owned()
  match tag {
    "ER" => Some((tag, "EarlyEnd", "提前结束记录，拆开后续字段"))
    "TY" => Some((tag, "NewRecord", "开始新记录，拆开后续字段"))
    "AU"
    | "A1"
    | "A2"
    | "A3"
    | "A4"
    | "ID"
    | "DO"
    | "N1"
    | "N2"
    | "TI"
    | "T1"
    | "T2"
    | "T3"
    | "AB"
    | "KW"
    | "PY"
    | "Y1"
    | "DA"
    | "UR"
    | "JO"
    | "JF"
    | "JA"
    | "J2"
    | "SP"
    | "EP"
    | "IS"
    | "VL"
    | "SN"
    | "PB"
    | "CY"
    | "LA"
    | "AN" => Some((tag, "ExtraField", "新增 \{tag} 字段"))
    _ => None
  }
}

///|
fn advisories(doc : @moonris.Document) -> Array[Advisory] {
  let issues = []
  for record in doc.records {
    let mut title = ""
    let mut id = ""
    let mut label = ""
    for field in record.fields {
      let source = field.source.unwrap()
      fn warn(line, target, code, message) {
        issues.push(Advisory::{
          record: source.record,
          line,
          tag: field.tag,
          target,
          code,
          message,
        })
      }
      let value = field.value.trim_by(Char::is_whitespace)
      match field.tag {
        "TI" | "T1" if !value.is_empty() =>
          if title.is_empty() {
            title = value.to_owned()
          } else if title[:] != value {
            warn(
              source.start_line,
              "TI",
              "ConflictingTitle",
              "同一条记录中出现不同题名，请核对文献边界。",
            )
          }
        "ID" if !value.is_empty() =>
          if id.is_empty() {
            id = value.to_owned()
          } else if id[:] != value {
            warn(
              source.start_line,
              "ID",
              "ConflictingID",
              "同一条记录中出现不同 ID，请核对文献边界。",
            )
          }
        "N1" =>
          for marker in markers(field.value) {
            if label.is_empty() {
              label = marker
            } else if label != marker {
              warn(
                source.start_line,
                "N1",
                "ConflictingLabel",
                "同一条记录中出现冲突的 ASReview 筛选标签，请核对原文。",
              )
              break
            }
          }
        _ => ()
      }
      if source.start_line == source.end_line {
        continue
      }
      let mut line = source.start_line
      for part in field.value.split("\n") {
        if line > source.start_line &&
          continuation(part) is Some((target, code, action)) {
          warn(
            line,
            target,
            code,
            "\{field.tag} 续行中的 \{target} - 可能让 layooo-lyers/ris 0.2.0 \{action}。",
          )
        }
        line += 1
      }
    }
  }
  issues
}

///|
/// Recover the original records and identify downstream import ambiguities.
pub fn inspect(text : String) -> Review {
  from_document(@moonris.recover(text))
}

///|
pub fn from_document(doc : @moonris.Document) -> Review {
  { doc, advisories: ReadOnlyArray::from_array(advisories(doc)), }
}
