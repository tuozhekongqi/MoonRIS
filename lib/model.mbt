///|
/// Origin in a single document. Record and inclusive line numbers start at 1.
/// The view retains the input and includes the final line ending, if present.
pub struct Source {
  record : Int32
  start_line : Int32
  end_line : Int32
  raw : StringView
}

///|
/// A single tag occurrence. Logical lines in the value are separated by LF.
pub struct Field {
  tag : String
  value : String
  source : Source?
}

///|
/// Create a field without source metadata. Encoding validates the tag and value.
pub fn Field::Field(tag : String, value : String) -> Field {
  { tag, value, source: None, }
}

///|
/// An ordered list of fields between a TY and an ER. The record kind is the TY value.
pub struct Record {
  kind : String
  fields : ReadOnlyArray[Field]
  source : Source?
}

///|
/// Create a record from a snapshot of the supplied fields.
pub fn Record::Record(kind : String, fields : ArrayView[Field]) -> Record {
  { kind, fields: ReadOnlyArray::from_array(fields), source: None, }
}

///|
/// Return every value of the exact tag in input order, including duplicates.
pub fn Record::values(self : Record, tag : String) -> Array[String] {
  let result = []
  for field in self.fields {
    if field.tag == tag {
      result.push(field.value)
    }
  }
  result
}
