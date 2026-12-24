# MoonRIS

[English](README.md) · [公开接口](lib/pkg.generated.mbti) · [差分测试](tools/README.md)

MoonRIS 是纯 MoonBit 实现的 RIS 文献读写库。批量文件中某条记录缺少 `ER` 时，库会保留这段原文，从下一个 `TY` 继续读取。多作者、多关键词、未知标签和重复字段按原顺序保存。

## 快速运行

安装 [MoonBit](https://www.moonbitlang.com/download/) 后，在本仓库根目录执行。工作区已连接本地库，无需登录或安装第三方包。

```sh
moon check --deny-warn
moon build --deny-warn
moon test --deny-warn
moon run examples/recovery
```

[示例](examples/recovery/main.mbt) 使用三条合成记录。运行后先显示以下结果，再分别输出两条有效记录和隔离原文。

```text
读取 3 条，有效 2 条，异常 1 条
记录 1 有效
记录 2 已隔离，原文第 10–12 行
记录 3 有效
第 13 行，记录 2，缺少 ER 结束标记
```

## 本地接入

当前本地版本为 `0.1.0`，尚未发布。要在独立项目试用，准备包含 `app/` 应用模块的新目录，在该目录执行 `moon work init /path/to/MoonRIS/lib app`，把路径替换为实际目录。在应用的 [moon.mod](examples/recovery/moon.mod) 声明 `"tuozhekongqi/moonris@0.1.0"`，在 [moon.pkg](examples/recovery/moon.pkg) 导入 `"tuozhekongqi/moonris"`。

```moonbit
fn main {
  let doc = @moonris.recover("TY  - JOUR\nAU  - 王明\nAU  - 陈舟\nER  -")
  for record in doc.records {
    for author in record.values("AU") {
      println(author)
    }
  }
}
```

| 操作 | 接口 |
|---|---|
| 严格导入 | `parse(input)` 在首个结构错误处返回 `Err(Diagnostic)` |
| 尽量继续导入 | `recover(input)` 返回有效记录、隔离段和诊断 |
| 读取同一标签的全部值 | `record.values("AU")` 按原顺序返回新数组 |
| 逐段核对 | `doc.parts()` 依次返回间隔、有效段或隔离段 |
| 原样写回 | `doc.original()` 返回原始输入，保留 BOM、换行及异常内容 |
| 整体规范化 | `doc.normalize()` 遇到隔离段返回 `RejectedInput` |
| 只导出有效记录 | 核对 `doc.rejected` 后显式调用 `write(doc.records)` |
| 新建数据 | `Record(kind, fields)`、`Field(tag, value)`，写回时统一校验 |

## 兼容范围

- 核心接收内存字符串。字节输入使用标准库 `@utf8.decode` 严格解码，保留文件开头的 BOM。支持 LF、CRLF、CR、混合换行及无末尾换行。`Source.raw` 是原字符串视图，不应把其偏移当作 UTF-8 字节偏移。
- 标签从第一列开始，第一位为大写英文字母，第二位为大写字母或数字。标准分隔为两个空格、短横线、一个空格。少了值前的空格会保留首字符并警告。缩进正文不作为标签。
- 若 `TY` 或首个字段使用单空格分隔，后续字段可沿用这一风格。标准记录中类似 `US - China` 的歧义续行保留在原字段并提示。制表符等非标准分隔也会提示。下一条记录重新判定。
- 仅空值 `ER` 关闭记录。标准格式的带值 `ER` 导致隔离。错误位置和源区间从 1 开始。新 `TY` 暴露缺失的 `ER` 时，错误行属于下一条记录，隔离范围止于上一行。文件末尾缺 `ER` 时报告最后一条物理行。
- 记录外的非空文字、序号或尾注也会形成隔离段。因此实际批次中隔离段数和损坏文献数可能不同。形如标准标签的无缩进正文与真标签无法完全区分。若相邻两条同时缺 `ER` 和 `TY`，库不猜测分界。需要审计时请保留原文。
- 规范输出统一为 LF、无 BOM、每条一个 `ER`，保留字段顺序、重复值和续行缩进。只读原文快照与结构化写入相互独立。详见[接口与写入错误说明](lib/README.md)。

## 测试与来源

运行 `moon fmt --check` 检查格式，`moon info` 更新接口文件。可用 `uv run --no-project --with rispy==0.10.0 python -X utf8 tools/corpus.py` 联网复现 [51 份样本对照](tools/README.md)。日常单测离线运行。

本库使用 [MIT 许可证](LICENSE)，仅依赖 [MoonBit 标准库](https://github.com/moonbitlang/core)（Apache-2.0）。设计时参考 [Zotero RIS 翻译器](https://github.com/zotero/translators/blob/3ed79c547b036191edc0ae79a05c5d38f1a43c93/RIS.js)（AGPL-3.0-or-later）的标签与边界行为，未复制源码。rispy（MIT）用于差分测试。外部数据来源、固定版本及许可见[测试报告](tools/README.md)。
