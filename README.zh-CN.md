# MoonRIS

[English](README.md) · [公开接口](lib/pkg.generated.mbti) · [文件命令](cli/README.md) · [离线复核](examples/review/README.md) · [MoonCite](examples/mooncite/README.md) · [测试报告](tools/README.md) · [来源与许可](THIRD_PARTY.md)

MoonRIS 是纯 MoonBit 实现的 RIS 文献读写库。批量文件中某条记录缺少 `ER` 时，库会保留这段原文，从下一个 `TY` 继续读取。多作者、多关键词、未知标签和重复字段按原顺序保存。

[核心库](lib/)、[文件命令](cli/)、[复核引擎](examples/review/)和[引文转换](examples/mooncite/)均由 MoonBit 实现。[tools/](tools/) 中的 Python 脚本负责打包和验证。

**[下载离线复核页 MoonRIS.html](https://github.com/tuozhekongqi/MoonRIS/releases/latest/download/MoonRIS.html)** · [版本与 SHA-256 校验值](https://github.com/tuozhekongqi/MoonRIS/releases/latest) · [自动测试](https://github.com/tuozhekongqi/MoonRIS/actions/workflows/core.yml)

在 Chrome 或 Edge 中打开下载的单个 HTML，依次点「预览修复 → 确认修复 → 下载修复副本 → 撤销」。切换到「ASReview 预检」示例，点「ASReview」核对混用的题名、摘要和年份。页面离线运行，用户文件只在本地读取。点击左上角 MoonRIS 可查看发布页对应的源码提交与许可。

## 先看一条损坏的记录

使用 [MoonBit](https://www.moonbitlang.com/download/) 的 `moonc 1.0.0-rc3` 或更高版本。实测 `v1.0.0-rc3+59b6157b9`。取得仓库后，第一条示例命令即可离线运行。

```sh
git clone https://github.com/tuozhekongqi/MoonRIS.git
cd MoonRIS
moon run examples/recovery
```

[示例输入](fixtures/missing-er.ris)中，第 2 条缺少 `ER`。程序保留第 1、3 条，先显示以下结果，再分别打印规范化的有效记录和隔离原文。

```text
有效文献 2 条，隔离 1 段
记录 1 有效
隔离段 #2，原文第 10–12 行
记录 3 有效
第 13 行，#2，缺少 ER 结束标记
```

用 `moon -C examples/review run cmd --target wasm` 查看单行差异。加 `-- --confirm` 后展示复核通过的 3 条文献，原文件保持只读。

安装 Python 3.10+ 后运行 `python -X utf8 tools/build_review.py`，双击生成的 `examples/review/_build/MoonRIS.html`。在[离线复核页](examples/review/README.md)预览新增行，确认、下载或撤销。自行打开的文件可检查、导出和隔离，补写仅对内置样例开放。

## 从 Mooncakes 安装

在本仓库以外的 MoonBit 应用目录中安装 [MoonRIS 0.1.0](https://mooncakes.io/docs/tuozhekongqi/moonris@0.1.0)。发布包只包含独立核心库，CLI、离线复核和 MoonCite 联动示例随本仓库提供。

```sh
moon update
moon add tuozhekongqi/moonris@0.1.0
```

在 [`moon.pkg`](examples/recovery/moon.pkg) 中导入 `"tuozhekongqi/moonris"`。可直接使用[包内完整示例](lib/README.md#install-and-run)，也可把[多作者示例](#读取多位作者)保存为 `main.mbt`，执行 `moon run .`。

## 一次运行三个场景

在仓库根目录运行以下命令。Windows 也可把 `python` 换成 `py -3`。

```sh
python -X utf8 tools/demo.py
```

脚本会打印新建的临时目录。也可加 `--output <新目录>` 指定位置。Python 负责调用程序并核对结果，文件处理、格式转换和排版都由 MoonBit 执行。首次运行联动示例需要从 Mooncakes 获取 MoonCite。缺少注册表索引时，脚本会执行一次 `moon update` 后重试。

| 场景 | 自动核验的结果 |
|---|---|
| `01-import` 批量导入 | 两条中英文记录的 4 个作者、4 个关键词和 2 段摘要按原序保留，包括空行、缩进和未知字段 `U9`。 |
| `02-recovery` 错误恢复 | 第 2 条原文在第 10–12 行，第 13 行发现缺少 `ER`。隔离文件逐字节匹配原文，第 1、3 条重新严格导入成功。 |
| `03-citations` 期刊排版 | 有效文献 3 条，隔离 1 段。排版 2 条期刊文献，跳过 1 条有效的书籍记录。`ris-1` 和 `ris-3` 转为 CSL-JSON，逐字比对 MoonCite 排版结果。 |

前两组小样本为合成数据。第三组含 [Tidy Data](https://www.jstatsoft.org/article/view/v059i10) 的真实书目信息和测试用例。详见[数据来源](fixtures/README.md)。使用真实数据库导出样本复查的命令见下文。

## 直接处理 RIS 文件

文件命令采用 MoonBit 的 `wasm` 目标，只使用标准库和本地 MoonRIS。下列命令从仓库根目录分别执行。`-C` 会切换工作目录，文件相对路径也从该目录计算。处理自己的文件时可以传入绝对路径。

```sh
moon -C cli run . --target wasm -- inspect ../fixtures/import.ris
moon -C cli run . --target wasm -- check ../fixtures/missing-er.ris
moon -C cli run . --target wasm -- check --strict ../fixtures/import.ris
moon -C cli run . --target wasm -- split ../fixtures/missing-er.ris recovered
```

`inspect` 输出 JSON，包含有效记录、字段、源行号、计数和诊断。`check` 汇总全部问题，`check --strict` 允许警告，在首个结构错误处停止。`split` 在 `cli/recovered/` 生成三个文件。

| 文件 | 内容 |
|---|---|
| `valid.ris` | 按原序规范写出全部有效记录，使用 LF、无 BOM。重新解析此文件时会连续编号。 |
| `rejected.raw` | 顺序拼接每个隔离段的原始字节，不添加分隔符。没有异常时为空文件。 |
| `report.json` | `counts` 为统计，`diagnostics` 列出检测行、错误码和原因，`spans` 按原序列出有效段、隔离段和间隔。 |

`counts.total` 是有效文献数与隔离段数之和，不含 `gap`。前言、编号和结尾附注也可能被隔离。`record`、`start_line`、`end_line`、`line` 从 1 开始，行区间包含首尾。`input_offset` 和 `rejected_offset` 分别是输入文件和隔离文件里的 UTF-8 字节偏移，从 0 开始。长度用 `byte_length`。检测行可以落在坏段之后。原始 BOM、间隔空白等属于 `gap`，需要完整原文时请保留输入文件。

**退出码**为 0 时可有警告或提示。1 表示出现结构错误或联动示例跳过了记录，`split` 和排版命令此时已经写完结果。2 表示用法、编码、读写或转换执行失败。非法 UTF-8 会明确报错。输出目录必须尚不存在且父目录已存在。程序先在同级临时目录写入全部文件，再以禁止覆盖的方式改名。遇到受控失败时清理本次创建的文件，强制终止进程可能留下 `.tmp` 目录。

## 从 JOUR 到 MoonCite

首次使用前在新安装的工具链上执行 `moon update`。以下两条命令可单独复现联动。

```sh
moon -C examples/mooncite update
moon -C examples/mooncite run . --target wasm -- ../../fixtures/journal.ris references
```

示例直接读取恢复后的文档，保留批次中的源编号。输出在 `examples/mooncite/references/`。除上述三个文件外，还会生成 `items.json`、`bibliography.txt` 和 `conversion.json`。该样例预期退出码为 1。

- 只排版有题名的 `JOUR`。按 `TI/T1`、`JO/JF/T2`、`PY/Y1/DA` 选择非空值。另有标签印证刊名全称与缩写时分别保留。卷、期、DOI 对应 `VL`、`IS`、`DO`。页码由 `SP` 和 `EP` 组合，保留 `S-1` 这类前缀页码。
- `AU`、`A1` 按原序写为 `author[].literal`，保留机构名、中文名和带逗号的完整原文。仅排版时清理作者首尾空白。全角空格、NBSP 和制表符单独组成的值视为空白。
- 每条引文只占一行。已有句末标点的作者或题名只补空格，保留 `A..B` 这样的内部标点。排版副本将可识别的 DOI 显示为 `https://doi.org/…`，无法识别时保留原值并给出 `UnrecognizedDOI` 提示。
- 日期一致时使用更精确的日期，单独的 `2024/05//` 只输出 `[[2024,5]]`。日期矛盾时保留首选精度并标注冲突。首选日期非法时省略 `issued` 并警告。排版样式仅显示年份。
- 合并多份 `items.json` 时，在两个路径前传入 `--id-prefix batch01`，每批使用不同名称。第三条的默认键 `ris-3` 会变成 `batch01-ris-3`，重复 DOI 仍保留。
- `conversion.json` 用 `by_code` 汇总原因，用 `notices` 定位记录、行号和标签。`info` 包括日期精度、同值重复和未映射字段，`warning` 标明冲突、无效日期、缺少刊名等情况，`skipped` 表示整条跳过。跳过的有效 RIS 仍在 `valid.ris` 中。若没有可排版条目，CSL 数组为 `[]`，参考文献文件为空。

详见[映射规则与实际输出](examples/mooncite/README.md)。[MoonCite 0.1.2](https://github.com/yujieMamba/mooncite/tree/83716d9c61e399eaea1f81c1402d8fc51eb7fed6) 使用 Apache-2.0 许可证，只有这个独立示例依赖它。

## 核对筛选标签和导出歧义

```sh
moon -C cli run . --target wasm -- split ../fixtures/screening.ris screening
moon -C examples/review run cmd --target wasm -- --inspect ../../fixtures/ambiguous.ris
moon -C examples/review run cmd --target wasm -- --asreview ../../fixtures/asreview.ris lab-copy
```

第一条命令返回 1。打开 `cli/screening/valid.ris` 可见 A 和 C 各自的 `ID`、普通笔记及 `N1` 筛选标签。B 的未读标签仅在 `rejected.raw` 中。第二条命令返回 0，并提示第 1 条的 `AB` 续行在第 3 行含 `ER - prose`。MoonRIS 与 rispy 把它读作一条记录，`layooo-lyers/ris 0.2.0` 会把作者拆到第二条。复核提示保留原文与核心诊断码。

第三条命令把专用副本保存到 `examples/review/lab-copy/`。在 `asreview.json` 中核对源编号、行号和处理方式。`asreview.ris` 统一题名、摘要、作者标签并单独处理年份，`asreview.csv` 还能保留首个网址。遇到无法消解的文献边界或冲突标签，只提供原始分流和报告。详见[预检与导出规则](examples/review/README.md)。

在离线页选择[「跨行字段与 DOI」](fixtures/asreview-wrap.ris)，再点「ASReview」。专用副本把跨行团体作者和关键词各保留为一项，避免未知字段续行串入题名、摘要或年份。重复 DOI 取首个非空值。若有不同的非空 DOI，清单会标出冲突行，暂停两种专用导出。

[ASReview LAB 实际建项测试](tools/README.md#asreview-lab)覆盖 51 份固定输入，46 份非空 RIS 副本共导入 390 条。将原先可建项的 377 条合并，数据库中有 34 个题名、26 个摘要变空，涉及 39 条文献。预检逐条命中，专用副本恢复了这些字段。

## 离线检查核心库

```sh
moon check --deny-warn
moon build --deny-warn
moon test --deny-warn
```

## 读取多位作者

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

要核对已发布的版本，可在干净的 Git 工作副本中执行 `python -X utf8 tools/verify_package.py --published`。脚本在独立空项目中从 Mooncakes 安装指定版本，逐文件比对内容，运行 [API 测试](tools/consumer_wbtest.mbt)和[包内示例](lib/README.md#install-and-run)。省略 `--published` 时使用[本地测试源](tools/README.md#package-preflight)验证本机打包结果。

如需联调本地源码，在包含应用模块 `app/` 的目录中执行 `moon work init /path/to/MoonRIS/lib app`，将路径替换为实际库目录。[工作区](moon.work)中的应用沿用相同的[模块导入](examples/recovery/moon.mod)。

运行 `moon fmt --check` 检查格式，`moon info` 更新接口文件。下面的检查使用 [uv](https://docs.astral.sh/uv/) 管理测试依赖，后两项通过 curl 下载固定版本的公开样本。

```sh
uv run --no-project --with jsonschema==4.25.1 python -X utf8 tools/demo.py --schema
uv run --no-project --with rispy==0.10.0 --with jsonschema==4.25.1 python -X utf8 tools/public_demo.py
uv run --no-project --with rispy==0.10.0 --with jsonschema==4.25.1 python -X utf8 tools/corpus.py --cli --peer --cite
```

第二项核验 ASReview 的 100 条记录、实际渲染的 100 条参考文献和另一份样本的 7,456 个作者。第三项对照 51 份样本，核对 390 条文献的 15,404 个有序字段、23,849 个隔离字节、两种下游解析器的回读条数和 267 行期刊引文。8 段摘要与 rispy 的差异仅涉及续行空白，详见[测试报告](tools/README.md)。[固定版本的 CSL-JSON Schema](tools/schema/README.md) 和 jsonschema 仅用于测试，均为 MIT 许可。

本库使用 [MIT 许可证](LICENSE)，仅依赖 [MoonBit 标准库](https://github.com/moonbitlang/core)（Apache-2.0）。设计时参考 [Zotero RIS 翻译器](https://github.com/zotero/translators/blob/3ed79c547b036191edc0ae79a05c5d38f1a43c93/RIS.js)（AGPL-3.0-or-later）的标签与边界行为，未复制源码。rispy（MIT）用于差分测试。外部数据来源、固定版本及许可见[测试报告](tools/README.md)。
