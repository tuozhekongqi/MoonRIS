///|
fn consistent(a : Array[Int32], b : Array[Int32]) -> Bool {
  for i in 0..<a.length().min(b.length()) {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
// Refine the first preferred date only if every supplied component agrees.
// Two conflicting days do not turn a year into an arbitrarily chosen date.
fn refine_date(
  record : @moonris.Record,
  preferred : @moonris.Field,
) -> @moonris.Field {
  guard @date.parts(preferred.value.trim_by(Char::is_whitespace)) is Some(base) else {
    return preferred
  }
  let mut best = preferred
  let mut parts = base
  for field in record.fields {
    if field.tag is ("PY" | "Y1" | "DA") {
      let text = field.value.trim_by(Char::is_whitespace)
      if text.is_empty() {
        continue
      }
      guard @date.parts(text) is Some(other) && consistent(parts, other) else {
        return preferred
      }
      if other.length() > parts.length() {
        best = field
        parts = other
      }
    }
  }
  best
}

///|
// Preserve JO priority unless another journal tag corroborates the long or
// short form. No expansion is inferred from punctuation alone.
fn journal_titles(
  record : @moonris.Record,
  selected : Map[String, @moonris.Field],
) -> Unit {
  guard selected.get("container-title") is Some(jo) && jo.tag == "JO" else {
    return
  }
  let short = jo.value.trim_by(Char::is_whitespace)
  for field in record.fields {
    if field.tag != "JF" {
      continue
    }
    let full = field.value.trim_by(Char::is_whitespace)
    if full.is_empty() {
      continue
    }
    let confirmed = record.fields.any(f => {
      let name = f.value.trim_by(Char::is_whitespace)
      (f.tag == "T2" && name == full) ||
      (f.tag is ("JA" | "J2") && name == short)
    })
    if confirmed && full.length() > short.length() {
      selected["container-title"] = field
      selected["container-title-short"] = jo
    }
    break
  }
}

///|
fn is_range(start : StringView) -> Bool {
  if start.contains_any(chars="–—") {
    return true
  }
  guard start.split_once("-") is Some((left, right)) else { return false }
  // S-1 is a single prefixed page. S1-S9 and S-1-S-9 are already ranges.
  !(left.all(Char::is_ascii_alphabetic) &&
  !left.is_empty() &&
  right.all(Char::is_ascii_digit) &&
  !right.is_empty())
}

///|
priv enum Pages {
  NoStart
  Single(String)
  Range(String)
  Joined(String)
}

///|
fn pages(selected : Map[String, @moonris.Field]) -> Pages {
  guard selected.get("page") is Some(first) else { return NoStart }
  let start = first.value.trim_by(Char::is_whitespace)
  if is_range(start) {
    return Range(start.to_owned())
  }
  if selected.get("end-page") is Some(last) {
    let end = last.value.trim_by(Char::is_whitespace)
    if start != end {
      return Joined("\{start}-\{end}")
    }
  }
  Single(start.to_owned())
}
