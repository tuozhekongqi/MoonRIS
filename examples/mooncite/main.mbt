///|
// A small original style for this example. Show the year in the bibliography,
// keeping all supplied date components in the CSL-JSON file.
const STYLE =
  #|<style xmlns="http://purl.org/net/xbiblio/csl" version="1.0" class="in-text">
  #|  <info>
  #|    <title>MoonRIS journal example</title>
  #|    <id>urn:moonris:journal-example</id>
  #|    <updated>2026-12-24T13:04:00Z</updated>
  #|  </info>
  #|  <citation><layout><text variable="title"/></layout></citation>
  #|  <bibliography><layout>
  #|    <group delimiter=". ">
  #|      <names variable="author"><name delimiter="; "/></names>
  #|      <text variable="title"/>
  #|      <group delimiter=", ">
  #|        <text variable="container-title"/>
  #|        <date variable="issued"><date-part name="year"/></date>
  #|        <group delimiter=": ">
  #|          <group delimiter="">
  #|            <text variable="volume"/>
  #|            <text variable="issue" prefix="(" suffix=")"/>
  #|          </group>
  #|          <text variable="page"/>
  #|        </group>
  #|      </group>
  #|      <text variable="DOI" prefix="doi:"/>
  #|    </group>
  #|  </layout></bibliography>
  #|</style>

///|
fn bibliography(data : String) -> String raise {
  let processor = match @mooncite.Processor::from_style(STYLE) {
    Ok(p) => p
    Err(e) => fail("MoonCite style: " + e.message())
  }
  let items = match @mooncite.parse_items_json(data) {
    Ok(parsed) => parsed
    Err(e) => fail("MoonCite input: " + e.message())
  }
  // Some exports pad AU with spaces. Trim only the renderer's private copy,
  // leaving the JSON literals and the source fields untouched.
  for item in items {
    if item.names.get("author") is Some(names) {
      for name in names {
        name.literal = name.literal.trim().to_owned()
      }
    }
  }
  match processor.render_bibliography(items) {
    Ok(text) => text
    Err(e) => fail("MoonCite bibliography: " + e.message())
  }
}

///|
async fn run(args : ArrayView[String]) -> Int32 {
  guard args is [input, output] else {
    @batch.error("Usage: moonris-cite <input.ris> <new-directory>")
    return 2
  }
  let batch = @batch.read(input)
  let result = convert(batch.doc)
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
