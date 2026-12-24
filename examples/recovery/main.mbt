///|
// Synthetic input. The second record lacks ER just before line 13.
const SAMPLE =
  #|TY  - JOUR
  #|TI  - 城市鸟类观察
  #|AU  - 王明
  #|AU  - 林月
  #|KW  - 城市
  #|KW  - 鸟类
  #|AB  - 正文中的 ER 只是文字。
  #|  第二行摘要。
  #|ER  -
  #|TY  - JOUR
  #|TI  - 这条缺少结束标记
  #|AU  - 陈舟
  #|TY  - JOUR
  #|TI  - 湿地监测
  #|AU  - 示例实验室
  #|PY  - 2026//
  #|ER  -

///|
fn main {
  let doc = @moonris.recover(SAMPLE)
  let good = doc.records.length()
  let bad = doc.rejected.length()
  println("读取 \{good + bad} 条，有效 \{good} 条，异常 \{bad} 条")
  for part in doc.parts() {
    match part {
      Gap(_) => ()
      Accepted(s) => println("记录 \{s.record} 有效")
      Quarantined(s) =>
        println(
          "记录 \{s.record} 已隔离，原文第 \{s.start_line}–\{s.end_line} 行",
        )
    }
  }
  for issue in doc.diagnostics {
    let reason = match issue.code {
      MissingER => "缺少 ER 结束标记"
      _ => issue.message()
    }
    println("第 \{issue.line} 行，记录 \{issue.record}，\{reason}")
  }
  match @moonris.write(doc.records) {
    Ok(text) => {
      println("\n有效记录")
      println(text)
    }
    Err(_) => abort("The sample should be writable")
  }
  for bad in doc.rejected {
    println("隔离原文")
    println(bad.source.raw)
  }
}
