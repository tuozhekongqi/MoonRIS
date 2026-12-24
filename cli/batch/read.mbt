///|
/// File and recovery result share a single source. Keep bytes for exact extraction.
pub struct Batch {
  doc : @moonris.Document
  priv input : Bytes
}

///|
fn decode_text(input : Bytes) -> String raise {
  @utf8.decode(input, ignore_bom=false) catch {
    _ =>
      fail("Invalid UTF-8. Convert the source file to UTF-8 before importing.")
  }
}

///|
fn decode(input : Bytes) -> Batch raise {
  { input, doc: @moonris.recover(decode_text(input)), }
}

///|
/// Decode strictly before creating any output.
pub async fn read(path : String) -> Batch {
  decode(@fs.read_binary(path))
}

///|
/// Stop at the first structural error. Decoding and I/O errors still raise.
pub async fn check_strict(path : String) -> Result[String, String] {
  let input = @fs.read_binary(path)
  match @moonris.parse(decode_text(input)) {
    Ok(doc) => Ok(Batch::{ input, doc, }.summary())
    Err(d) => Err(problem(d))
  }
}

///|
/// Report command errors on stderr, keeping stdout suitable for JSON.
pub async fn error(message : String) -> Unit {
  @stdio.stderr.write(@utf8.encode(message + "\n"))
}

///|
/// A completed recovery uses exit status 1 if it quarantined any source span.
pub fn Batch::status(self : Batch) -> Int32 {
  if self.doc.rejected.is_empty() {
    0
  } else {
    1
  }
}
