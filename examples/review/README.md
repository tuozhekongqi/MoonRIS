# MoonRIS 文献复核

[中文使用说明](../../README.zh-CN.md) · [English quick start](../../README.md) · [Verification](../../tools/README.md)

[直接下载离线页](https://github.com/tuozhekongqi/MoonRIS/releases/latest/download/MoonRIS.html)。以下命令从仓库根目录执行。复核示例使用本地 [MoonRIS](../../lib)、[文件与日期处理](../../cli)和 MoonBit 标准库，命令行和离线页面共用[复核逻辑](repair.mbt)及[兼容性检查](asreview.mbt)。

## 运行命令行示例

```sh
moon -C examples/review run cmd --target wasm
moon -C examples/review run cmd --target wasm -- --confirm
moon -C examples/review run cmd --target wasm -- --inspect ../../fixtures/ambiguous.ris
```

第一条命令在[内置样例](../../fixtures/missing-er.ris)中找到第 2 段，第 10–12 行缺少 `ER`。第 13 行的 `TY` 属于下一条文献。在此之前只插入一行，差异显示为 `+ ER  -`。第二条命令确认后在标准输出中展示 3 条文献的完整副本。两条命令只读文件，成功返回 0。

第三条命令可将末尾路径换为自己的 UTF-8 文件。`--inspect` 遇到隔离段返回 1，参数、读取或解码错误返回 2。第 3 行 `ER - prose` 是一条有歧义的摘要续行，`layooo-lyers/ris 0.2.0` 会在此处提前结束文献。此类导出提示保留原文，单独出现时返回 0。导出完整字节索引请用[文件命令](../../cli/README.md)。

## 运行离线页面

使用 `moonc 1.0.0-rc3` 或更高版本及 Python 3.10+。执行以下命令后，在文件管理器中双击 `examples/review/_build/MoonRIS.html`。页面可单独复制和离线使用。源码模板 `ui/index.html` 由[构建脚本](../../tools/build_review.py)填入 MoonBit 编译结果、样本、字体、图标与许可证。

```sh
python -X utf8 tools/build_review.py
```

1. 默认选中 `MissingER`，点击记录列表中的第 2 项可重新定位第 10–12 行。窄屏按原文、记录、操作的顺序排列。
2. 点击“预览修复”，核对第 13 行之前高亮的新增行。选择“确认修复”，观察有效文献数从 2 变成 3。点击“撤销”返回原文。
3. 切换至“筛选标签”，核对 A、B、C 的 `ID` 和两条 `N1` 笔记。也可打开“跨工具歧义”“完整文献”“期刊与图书”检查导出提示和人工复核路径。

| 下载文件 | 生成依据 |
|---|---|
| `valid.ris` | 初次导入时接受的记录。保留字段顺序，按 LF、无 BOM 写出。 |
| `rejected.raw` | 初次导入时的隔离区间。按输入顺序连接原始字节，不增加分隔符。 |
| `repaired.ris` | 确认且复核成功后出现。保留原文的 BOM、换行风格及末尾换行状态，仅插入 `ER  -` 和同样的行尾。 |

空结果隐藏对应下载项。切换示例或文件会清除旧预览及副本。“打开文件”支持至多 2 MiB、50,000 行的本地 UTF-8 文本，提供查看、定位和分流。只在两个内置样例提供确认修复。所有内容留在页面内存中，页面不上传文件、不请求远端资源、不写入本地存储。页面关闭后请保留原文件及所需下载。点击左上角 MoonRIS 查看开源许可。

文件达到 128 KiB 或 2,000 行时，支持 Worker 的浏览器会在本地后台读取。可以取消或直接切换文件。发布版的许可面板还显示源码提交。

## ASReview LAB 3.3 预检

切换到「ASReview 预检」示例，点击「ASReview」。选择「年份格式」并点击第 13 行，可回到原文的 `2014/09/12`。同一批次第 2 条的 `T1` 和 `N2` 可能同时被忽略，汇总只计一条。按提示类型翻页可逐项定位。预览期间请先确认或取消，再检查当前显示的版本。

命令行可先只读检查，再写入一个新目录。无需安装 ASReview。

```sh
moon -C examples/review run cmd --target wasm -- --inspect ../../fixtures/asreview.ris
moon -C examples/review run cmd --target wasm -- --asreview ../../fixtures/asreview.ris lab-copy
```

目录 `examples/review/lab-copy/` 仍包含原有的 `valid.ris`、`rejected.raw`、`report.json`。另外检查以下文件。

| 文件 | 用途 |
|---|---|
| `asreview.json` | `records` 按导出顺序列出原始记录号，`issues` 记录字段、行号和处理方式，`advisories` 记录跨工具风险。`column_risks` 对题名、摘要风险去重，`formats` 列出可用格式。 |
| `asreview.ris` | 只取有效记录。将 `T1/N2/A1` 映射到 `TI/AB/AU`，保持作者顺序。完整原始日期仍可在 `valid.ris` 查看。 |
| `asreview.csv` | 仅供导入 LAB，包含题名、摘要、作者、关键词、年份、DOI、首个网址与标签。作者、关键词用分号分隔。RIS 的 `UR` 不进入 LAB 网址列。 |

1. 同一文件出现主标签和别名时，LAB 会按整列选择。副本按文献选非空值，移除重复空项。`DO` 取去除首尾空白后的首个非空值，忽略相同值。不同题名、ID、摘要、DOI 或筛选标签需要人工核对。遇到这些冲突、可疑跨工具拆分或无有效记录时只输出分流与清单。
2. 优先看 `PY`，其次 `Y1`，两者都没有时才看 `DA`。可识别日期仅取年份，矛盾或无法识别的年份留空，清单会提示。`10 15` 不会被猜成年份。
3. 保留 `N1` 原文。按 LAB 的首个匹配规则处理 `ASReview_relevant`、`ASReview_irrelevant` 与 `ASReview_not_seen`，正文含标签时提示。全标注 RIS 在 pandas 3.1.2 下可能触发 `included` 转换错误，实测 pandas 2.3.3 或 CSV 可用。独立的 `1.` 等序号仍隔离，清单注明可能的来源。
4. CSV 对列表中的分号、空值标记和自动类型识别敏感，使用前请复核。单列超过 LAB 默认的 131,072 字符上限时只生成完整 RIS 副本。原始分流文件始终保留。详见[真实建项测试](../../tools/README.md#asreview-lab)。

在[「跨行字段与 DOI」](../../fixtures/asreview-wrap.ris)中，预检提示可以直接跳转到字段起始行。

| 提示 | 专用副本中的处理 |
|---|---|
| `UnknownContinuation` | LAB 使用的 rispy 0.9.0 会跳过未知标签。RIS 副本将该字段的多行内容收在同一行，防止续行串入前一字段。已识别的题名和摘要保持原有换行。 |
| `WrappedList` | 同一作者或关键词的非空行按顺序用一个空格连接，分别出现的字段仍是独立条目。原始行和缩进保存在 `valid.ris`。 |
| `RedundantField` / `ConflictingValue` | 示例中第 11 行为空，第 13 行与第 12 行相同，两种副本都只取第 12 行。将第 13 行改为不同 DOI 后，报告会指出冲突的两行。 |

只读预检和导出均沿用结构检查退出码。若有隔离段则返回 1，兼容性提示不改变它。自动化脚本请读取 `formats` 后再取文件。复核层只检查字段第二行起第一列的 `ER -`、`TY -` 和常见字段前缀。缩进、行中正文与完全缺失的分隔符仍可能有不同解释，工具不会据此拆分或合并。

## 何时提供预览

整份输入只允许一个 `MissingER`，紧接标准 `TY`。首尾类型行须清楚，行尾须一致。试插入后，隔离段必须独立解析为一条无警告记录，含且只含一个非空 `TI` 或 `T1` 题名，并具备非空 `AU`、`A1`、`ID` 或 `DO` 之一。未知类型、重复题名、歧义续行、其他警告、多个隔离段或文件末尾截断均留给人工判断。

题名和身份字段的首个物理行须有内容，下一行的说明文字不能单独作为修复依据。预览前整篇严格解析，原有效文献的类型、字段、顺序和原始文本须保持一致。新增文献须与独立复核的片段一致。插入范围以外的每个 UTF-8 字节须保持一致。确认时再次校验输入，撤销仅接受原先复核过的副本。详见[测试](repair_test.mbt)与[文件对照](../../tools/test_review_web.py)。

## English

Choose **ASReview 预检** and click **ASReview** for a preflight of the current version. Filter by issue, click a row to locate its source, or download the change log. The CLI command `--asreview FILE NEW_DIRECTORY` writes the original split and `asreview.json` together. Read `formats` before consuming the RIS or CSV copy. Conflicts can withhold both. Uncertain years are blank. The CSV projection includes the first URL and uses semicolon-delimited lists. Oversized cells withhold CSV, preserving the entire author list in RIS. See the [LAB import tests](../../tools/README.md#asreview-lab) for tested versions and limits.

In **跨行字段与 DOI**, the LAB projection folds each wrapped author or keyword into a single item. It keeps unknown field continuations on the same RIS line as their tag, leaving the preceding field intact. Both formats use the first nonblank DOI after trimming. Conflicting nonblank DOI values withhold both copies. The report points to the conflicting source lines.

Build the single-file page from the repository root with `python -X utf8 tools/build_review.py`. Open `examples/review/_build/MoonRIS.html` locally. In the default example select **预览修复** to preview, **确认修复** to confirm, **下载修复副本** to save a copy, or **撤销** to undo. The original split downloads refer to the first import throughout.

The command-line demo previews by default. `--confirm` prints the verified copy. `--inspect FILE` checks a user file without writing it. Browser imports are read-only, with a limit of 2 MiB and 50,000 physical lines. Only the built-in missing-end and screening examples allow a single confirmed insertion. The browser uses [MoonBit JS exports](web/web.mbt) for the same analysis and verification as the CLI. No server is required.
