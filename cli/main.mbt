///|
const USAGE =
  #|Usage: moonris inspect <input.ris>
  #|       moonris check <input.ris>
  #|       moonris split <input.ris> <new-directory>

///|
async fn run(args : ArrayView[String]) -> Int32 {
  match args {
    ["--help"] | ["-h"] => {
      println(USAGE)
      0
    }
    ["inspect" | "check" as command, input] => {
      let batch = @batch.read(input)
      if command == "inspect" {
        println(batch.inspect_json().stringify(indent=2))
      } else {
        println(batch.summary())
      }
      batch.status()
    }
    ["split", input, output] => {
      let batch = @batch.read(input)
      batch.split(output)
      println(batch.summary())
      println("已写入 \{output}（valid.ris、rejected.raw、report.json）")
      batch.status()
    }
    _ => {
      @batch.error(USAGE)
      2
    }
  }
}

///|
async fn main {
  let status = run(@env.args()[1:]) catch {
    e => {
      @batch.error("moonris: \{e}")
      2
    }
  }
  if status != 0 {
    @env.exit(status)
  }
}
