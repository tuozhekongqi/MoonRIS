///|
const USAGE = "Usage: review [--confirm | --inspect <file.ris> | --asreview <file.ris> <new-directory>]"

///|
async fn run(args : ArrayView[String]) -> Int32 {
  let (path, demo, confirm, output) = match args {
    [] => ("../../fixtures/missing-er.ris", true, false, None)
    ["--confirm"] => ("../../fixtures/missing-er.ris", true, true, None)
    ["--inspect", file] => (file, false, false, None)
    ["--asreview", file, directory] => (file, false, false, Some(directory))
    ["--help"] => {
      println(USAGE)
      return 0
    }
    _ => fail(USAGE)
  }
  let batch = @batch.read(path)
  let review = @review.from_document(batch.doc)
  let doc = review.doc
  println(
    "有效文献 \{doc.records.length()} 条，隔离 \{doc.rejected.length()} 段",
  )
  for bad in doc.rejected {
    let s = bad.source
    let code = @debug.to_string(bad.error.code)
    println(
      "隔离段 #\{s.record}，原文第 \{s.start_line}–\{s.end_line} 行，第 \{bad.error.line} 行发现 [\{code}]",
    )
  }
  for issue in doc.diagnostics {
    if !issue.is_error() {
      println(
        "记录 \{issue.record}，第 \{issue.line} 行 [\{@debug.to_string(issue.code)}] \{issue.message()}",
      )
    }
  }
  for a in review.advisories {
    println("记录 \{a.record}，第 \{a.line} 行 [\{a.code}] \{a.message}")
  }
  if !demo {
    let plan = review.asreview(make_copies=output is Some(_))
    println("ASReview LAB 3.3 · \{plan.issues.length()} 项提示")
    for issue in plan.issues {
      println(
        "记录 \{issue.record}，第 \{issue.line} 行 [\{issue.code}] \{issue.message}",
      )
    }
    if output is Some(directory) {
      let extra = { "asreview.json": plan.report.stringify(indent=2) + "\n" }
      for extension, text in plan.copies {
        extra["asreview.\{extension}"] = text
      }
      batch.split(directory, extra~)
      if plan.copies.is_empty() {
        println(
          "无有效记录或存在歧义，仅保存分流文件与预检报告。",
        )
      } else if !plan.copies.contains("csv") {
        println("已另存 asreview.ris 和 asreview.json。")
      } else {
        println("已另存 asreview.ris、asreview.csv 和 asreview.json。")
      }
    }
    return batch.status()
  }
  guard review.preview() is Some(change) else {
    fail("The example no longer has a single verified repair.")
  }
  println("在原文第 \{change.line} 行前插入一行")
  println("+ \{change.insert.trim_end(chars="\r\n")}")
  if confirm {
    let input = doc.original()
    guard change.confirm(input) is Some(copy) &&
      change.undo(copy) == Some(input) else {
      fail("Input changed.")
    }
    println(
      "复核通过，\{doc.records.length() + 1} 条有效文献。以下为修复副本",
    )
    @stdio.stdout.write(@utf8.encode(copy))
  } else {
    println(
      "使用 --confirm 查看复核后的副本。原文件保持只读。",
    )
  }
  0
}

///|
async fn main {
  let status = run(@env.args()[1:]) catch {
    error => {
      @stdio.stderr.write(@utf8.encode("review: \{error}\n"))
      2
    }
  }
  if status != 0 {
    @env.exit(status)
  }
}
