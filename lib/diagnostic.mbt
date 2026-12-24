///|
/// Stable categories for programmatic diagnostics.
#derive(Eq, @debug.Debug)
pub(all) enum Code {
  MissingTY
  MissingER
  EmptyType
  UnexpectedER
  InvalidEnd
  MalformedField
  MissingSpace
  NonstandardHeader
  AmbiguousLine
  EmptyRecord
  UnknownType
  RepeatedField
}

///|
/// One-based source record and detection line. At EOF, line is the last physical line.
#derive(Eq, @debug.Debug)
pub struct Diagnostic {
  code : Code
  record : Int32
  line : Int32
}

///|
/// Warnings retain their record in strict and recovery modes.
pub fn Diagnostic::is_error(self : Diagnostic) -> Bool {
  match self.code {
    MissingSpace
    | NonstandardHeader
    | AmbiguousLine
    | EmptyRecord
    | UnknownType
    | RepeatedField => false
    _ => true
  }
}

///|
/// Human-readable reason. Use the code for application logic.
pub fn Diagnostic::message(self : Diagnostic) -> String {
  match self.code {
    MissingTY => "Content outside a record; expected TY"
    MissingER => "Missing ER before the next TY or end of input"
    EmptyType => "TY requires a non-empty record type"
    UnexpectedER => "ER without an open record"
    InvalidEnd => "ER must have an empty value"
    MalformedField => "Expected a field before continuation text"
    MissingSpace => "Missing space after the tag separator"
    NonstandardHeader => "Nonstandard tag spacing or BOM before TY"
    AmbiguousLine =>
      "Single-space tag in a standard record kept as continuation text"
    EmptyRecord => "Record has no fields"
    UnknownType => "Unrecognized TY value preserved"
    RepeatedField =>
      "Repeated TI, DO or PY preserved; check for a missing record boundary"
  }
}
