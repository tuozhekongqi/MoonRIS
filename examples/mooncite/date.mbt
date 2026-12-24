///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    2 =>
      if year % 400 == 0 || (year % 4 == 0 && year % 100 != 0) {
        29
      } else {
        28
      }
    4 | 6 | 9 | 11 => 30
    _ => 31
  }
}

///|
// Allow empty trailing RIS components and an empty fourth (free-text) slot.
// Never move a day across an empty month, guess text dates or fill missing parts.
fn date_parts(value : StringView) -> Array[Int32]? {
  guard value.length() >= 4 && value.length() <= 11 else { return None }
  let iso = value.contains_char('-')
  let fields = value.split(if iso { "-" } else { "/" }).collect()
  guard fields.length() <= 3 ||
    (!iso && fields.length() == 4 && fields[3].is_empty()) else {
    return None
  }
  let parts = []
  for i, field in fields {
    if !iso && i > 0 && field.is_empty() {
      continue
    }
    guard i == parts.length() &&
      field.length() == (if i == 0 { 4 } else { 2 }) &&
      field.all(c => c.is_ascii_digit()) else {
      return None
    }
    let number = @string.parse_int(field, radix=10) catch { _ => return None }
    guard number > 0 else { return None }
    if i == 1 && number > 12 {
      return None
    }
    if i == 2 && number > days_in_month(parts[0], parts[1]) {
      return None
    }
    parts.push(number)
  }
  Some(parts)
}
