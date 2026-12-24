///|
test "replay, first error and record order for mixed three-line inputs" {
  let atoms = [
    "", " ", "\u{feff}TY  - BOOK", "TY  - JOUR", "TY - GEN", "TY  -", "ER  -", "ER  - x",
    "TI  -Title", "AB  -", "😀 text", " ER  -", "AU\t- A",
  ]
  for a in atoms {
    for b in atoms {
      for c in atoms {
        for eol in ["\n", "\r\n", "\r"] {
          let s = a + eol + b + eol + c
          let d = @moonris.recover(s)
          assert_eq(d.parts().map(p => p.raw()).join(""), s)
          let errors = d.diagnostics.filter(e => e.is_error())
          assert_eq(errors.length(), d.rejected.length())
          match @moonris.parse(s) {
            Err(e) => assert_eq(e, errors[0])
            Ok(parsed) => {
              assert_true(errors.is_empty())
              assert_eq(parsed.records.length(), d.records.length())
            }
          }
          let valid = @moonris.write(d.records).unwrap()
          let back = @moonris.parse(valid).unwrap()
          assert_eq(back.records.length(), d.records.length())
          assert_eq(back.normalize().unwrap(), valid)
        }
      }
    }
  }
}

///|
test "structured text either round-trips as one field or reports the ambiguous line" {
  let atoms = [
    "", "😀", "A", " ", "\n", "\r", "\r\n", "\n\n", "AU  - X", "ER  -", "\u{feff}TY  - GEN",
  ]
  for a in atoms {
    for b in atoms {
      for c in atoms {
        let f = @moonris.Field("AB", a + b + c)
        match @moonris.write([@moonris.Record("GEN", [f])]) {
          Err(AmbiguousContinuation(1, 1, n)) => {
            assert_true(n > 1)
            let row = f.value.split("\n").collect()[n - 1]
            assert_true(row.contains("  -"))
          }
          Err(_) => fail("unexpected write error")
          Ok(text) => {
            let d = @moonris.parse(text).unwrap()
            assert_eq(d.records.length(), 1)
            assert_eq(d.records[0].fields.length(), 1)
            assert_eq(d.records[0].values("AB"), [f.value])
            assert_eq(d.normalize().unwrap(), text)
          }
        }
      }
    }
  }
}

///|
test "one MiB field, thousands of continuation lines and a non-BMP suffix" {
  let title = "a".repeat(1024 * 1024) + "🦉"
  let lines = "  next\r\n".repeat(4096)
  let input = "TY  - JOUR\r\nTI  - " +
    title +
    "\r\nAB  - head\r\n" +
    lines +
    "ER  -"
  let d = @moonris.parse(input).unwrap()
  let item = d.records[0]
  assert_eq(item.values("TI")[0], title)
  assert_eq(item.values("AB")[0], "head" + "\n  next".repeat(4096))
  assert_eq(item.fields[1].source.unwrap().end_line, 4099)
  let back = @moonris.parse(d.normalize().unwrap()).unwrap()
  assert_eq(back.records[0].values("TI")[0], title)
}

///|
test "7,456 ordered authors survive an intervening damaged record" {
  let authors = Array::makei(7456, i => "Author \{i}")
  let fields = authors.map(name => @moonris.Field("AU", name))
  let text = @moonris.write([@moonris.Record("JOUR", fields)]).unwrap()
  let d = @moonris.recover(text + "TY  - GEN\nAU  - damaged\n" + text)
  assert_eq(d.rejected.length(), 1)
  assert_eq(d.records.length(), 2)
  for r in d.records {
    assert_eq(r.values("AU"), authors)
  }
  assert_eq(@moonris.write(d.records).unwrap(), text + text)
}
