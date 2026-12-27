///|
const JOURNAL =
  #|<group delimiter=", ">
  #|  <text variable="container-title"/>
  #|  <date variable="issued"><date-part name="year"/></date>
  #|  <group delimiter=": ">
  #|    <group delimiter="">
  #|      <text variable="volume"/>
  #|      <text variable="issue" prefix="(" suffix=")"/>
  #|    </group>
  #|    <text variable="page"/>
  #|  </group>
  #|</group>

///|
fn processor(layout : String) -> @mooncite.Processor raise {
  let style =
    $|<style xmlns="http://purl.org/net/xbiblio/csl" version="1.0" class="in-text">
    $|  <info>
    $|    <title>MoonRIS journal example</title>
    $|    <id>urn:moonris:journal-example</id>
    $|    <updated>2026-12-27T00:00:00Z</updated>
    $|  </info>
    $|  <citation><layout><text variable="title"/></layout></citation>
    $|  <bibliography><layout>\{layout}</layout></bibliography>
    $|</style>
  match @mooncite.Processor::from_style(style) {
    Ok(p) => p
    Err(e) => fail("MoonCite style: " + e.message())
  }
}

///|
fn render(p : @mooncite.Processor, item : @mooncite.Item) -> String raise {
  match p.render_bibliography([item]) {
    Ok(text) => text
    Err(e) => fail("MoonCite bibliography: " + e.message())
  }
}

///|
// Keep source punctuation intact. Only add separators at known field boundaries.
fn reference_line(parts : Array[String]) -> String {
  let out = StringBuilder()
  let mut separator = ""
  for part in parts {
    let text = part.trim_by(Char::is_whitespace)
    if text.is_empty() {
      continue
    }
    out.write_string(separator)
    let mut wrap = false
    for ch in text {
      if "\r\n\u{b}\u{c}\u{1c}\u{1d}\u{1e}\u{85}\u{2028}\u{2029}".contains_char(
          ch,
        ) {
        wrap = true
      } else if !wrap || !ch.is_whitespace() {
        if wrap {
          out.write_char(' ')
          wrap = false
        }
        out.write_char(ch)
      }
    }
    separator = if ".?!。！？…".contains_char(
        text.rev_iter().next().unwrap(),
      ) {
      " "
    } else {
      ". "
    }
  }
  out.to_string()
}

///|
fn bibliography(data : String) -> String raise {
  let authors = processor(
    "<names variable=\"author\"><name delimiter=\"; \"/></names>",
  )
  let journal = processor(JOURNAL)
  let items = match @mooncite.parse_items_json(data) {
    Ok(parsed) => parsed
    Err(e) => fail("MoonCite input: " + e.message())
  }
  let lines = []
  for item in items {
    for name in item.name("author") {
      name.literal = name.literal.trim_by(Char::is_whitespace).to_owned()
    }
    lines.push(
      reference_line([
        render(authors, item),
        item.title,
        render(journal, item),
        doi_link(item.doi[:]).unwrap_or(item.doi),
      ]),
    )
  }
  lines.join("\n")
}

///|
async fn run(args : ArrayView[String]) -> Int32 {
  let (input, output, prefix) = match args {
    [file, dir] if file != "--id-prefix" => (file, dir, "")
    ["--id-prefix", name, file, dir] if valid_prefix(name) =>
      (file, dir, name + "-")
    _ => {
      @batch.error(
        "Usage: moonris-cite [--id-prefix NAME] <input.ris> <new-directory>",
      )
      return 2
    }
  }
  let batch = @batch.read(input)
  let result = convert(batch.doc, prefix~)
  let data = Json::array(result.items).stringify(indent=2) + "\n"
  let text = if result.items.is_empty() {
    ""
  } else {
    bibliography(data) + "\n"
  }
  batch.split(output, extra={
    "items.json": data,
    "bibliography.txt": text,
    "conversion.json": result.report().stringify(indent=2) + "\n",
  })
  println(batch.summary())
  let info = result.notices.length() - result.skipped - result.warnings
  println(
    "MoonCite 排版 \{result.items.length()} 条，跳过 \{result.skipped} 条，警告 \{result.warnings} 项，提示 \{info} 项",
  )
  println("结果已写入 \{output}，逐项说明见 conversion.json")
  if result.skipped > 0 {
    1
  } else {
    batch.status()
  }
}

///|
async fn main {
  let status = run(@env.args()[1:]) catch {
    e => {
      @batch.error("moonris-cite: \{e}")
      2
    }
  }
  if status != 0 {
    @env.exit(status)
  }
}
