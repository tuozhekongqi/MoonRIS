const reader = createReader(engine);
const byId = id => document.getElementById(id);
const linePage = 80;
const recordPage = 5;
const maxBytes = 2 * 1024 * 1024;
let session;
let generation = 0;

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

function icon(name) {
  const span = element("span", "icon");
  span.setAttribute("aria-hidden", "true");
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("viewBox", "0 0 24 24");
  const use = document.createElementNS(ns, "use");
  use.setAttribute("href", "#icon-" + name);
  svg.append(use);
  span.append(svg);
  return span;
}

function button(text, className, run, symbol) {
  const node = element("button", className, text);
  node.type = "button";
  node.addEventListener("click", run);
  if (symbol) node.append(icon(symbol));
  return node;
}

function pager(container, start, total, size, move) {
  container.replaceChildren();
  if (total <= size) return;
  const back = button("", "", () => move(Math.max(0, start - size)), "ChevronLeft");
  const next = button("", "", () => move(start + size), "ChevronRight");
  const label = container.id === "linesPager" ? "原文" : container.id === "rowsPager" ? "记录" : "提示";
  back.setAttribute("aria-label", "上一页" + label);
  next.setAttribute("aria-label", "下一页" + label);
  back.disabled = !start;
  next.disabled = start + size >= total;
  const range = (start + 1) + "–" + Math.min(start + size, total) + " / " + total;
  container.append(back, element("span", "", range), next);
}

function makeView(view) {
  const lines = view.source.replace(/^\uFEFF/, "").split(/\r\n?|\n/);
  if (lines.at(-1) === "") lines.pop();
  const rows = view.spans.filter(span => span.record);
  let good = 0;
  for (const row of rows) {
    row.issues = [];
    if (row.status === "valid") row.title = view.titles[good++];
  }
  for (const issue of [...view.diagnostics, ...view.advisories]) {
    const row = rows[issue.record - 1];
    row.issues.push(issue);
    if (issue.severity === "error") row.title = issue.code;
  }
  const flagged = rows.filter(r => r.issues.length);
  return { ...view, lines, rows, flagged };
}

function choose(row, focus = false, target = 0) {
  const s = session;
  s.row = row;
  s.targetLine = target;
  s.issueStart = 0;
  const n = row ? row.record - 1 : 0;
  s.rowStart = Math.floor(n / recordPage) * recordPage;
  const line = target || (s.fixed && row?.record === s.original.proposal.record ? s.original.proposal.line :
    row?.issues.find(i => i.severity === "error")?.line ?? row?.issues[0]?.line ?? row?.start_line ?? 1);
  s.lineStart = Math.max(0, Math.min(line - 10, s.view.lines.length - linePage));
  render(line);
  if (focus) byId("records").querySelector("[aria-current=true]")?.focus({preventScroll: true});
}

function show(parsed, name) {
  const original = makeView(parsed);
  session = { original, view: original, name, preview: null, fixed: null };
  byId("workspace").hidden = false;
  choose(original.rows.find(r => r.status === "rejected") ?? original.flagged[0] ?? original.rows[0]);
}

function reset() {
  cancelTask?.();
  if (byId("target").open) byId("target").close();
  clearTarget();
  session = null;
  byId("loading").hidden = true;
  byId("error").hidden = true;
  byId("workspace").hidden = true;
  byId("status").textContent = "";
  for (const id of ["records", "source", "detail", "counts", "fileName", "rowsPager", "linesPager"]) {
    byId(id).replaceChildren();
  }
  byId("nextIssue").onclick = null;
  return ++generation;
}

function problem(error) {
  byId("error").textContent = error.message;
  byId("error").hidden = false;
}

function example(name) {
  reset();
  try {
    show(reader.read(Uint8Array.from(atob(samples[name]), c => c.charCodeAt(0)), true), name);
  } catch (error) {
    problem(error);
  }
}

async function openFile(file) {
  const token = reset();
  try {
    if (file.size > maxBytes) throw new Error("文件超过 2 MiB，请改用命令行处理。");
    const bytes = new Uint8Array(await file.arrayBuffer());
    if (token !== generation) return;
    let rows = 0;
    for (let i = 0; i < bytes.length; i++) {
      if (bytes[i] === 13 || bytes[i] === 10) {
        if (bytes[i] === 13 && bytes[i + 1] === 10) i++;
        rows++;
      }
    }
    if (bytes.length && bytes.at(-1) !== 10 && bytes.at(-1) !== 13) rows++;
    if (rows > 50000) throw new Error("文件超过 50,000 行，请改用命令行处理。");
    const background = typeof Worker === "function" && (bytes.length >= 131072 || rows >= 2000);
    byId("loading").hidden = !background;
    const parsed = background ? await inBackground({ bytes }) : reader.read(bytes);
    if (token !== generation || !parsed) return;
    parsed.background = background;
    show(parsed, file.name);
  } catch (error) {
    if (token === generation) problem(error);
  } finally {
    if (token === generation) byId("loading").hidden = true;
  }
}

function sourceLine(number, text, style) {
  const line = element("div", "line " + style);
  line.dataset.line = number;
  const index = element("span", "lineno");
  index.dataset.line = number;
  index.setAttribute("aria-label", number === "+" ? "新增行" : "第 " + number + " 行");
  const content = element("span", "content");
  // Align canonical prefixes only for display. File contents never enter markup.
  const prefix = text.match(/^[A-Z][A-Z0-9]  - ?/)?.[0];
  if (prefix) {
    content.classList.add("tagged");
    content.append(element("span", "key", prefix));
  }
  const value = prefix ? text.slice(prefix.length) : text;
  const body = element("span");
  if (value.length > 640) {
    let end = 480;
    if (/[\uD800-\uDBFF]/.test(value[end - 1])) end--;
    const short = value.slice(0, end) + "…";
    function toggle(open) {
      body.textContent = open ? value : short;
      body.classList.toggle("expanded", open);
      const more = button(open ? "收起" : "展开长行", "more", () => toggle(!open));
      more.setAttribute("aria-expanded", open);
      body.append(more);
    }
    toggle(false);
  } else {
    body.textContent = value;
  }
  content.append(body);
  line.append(index, content);
  return line;
}

function renderSource(target) {
  const { view, row, lineStart, preview, fixed, original } = session;
  const source = byId("source");
  const digits = String(view.lines.length).length;
  source.style.setProperty("--gutter", (40 + digits * 8) + "px");
  source.style.setProperty("--mobile-gutter", (16 + digits * 8) + "px");
  source.replaceChildren();
  if (!view.lines.length) source.append(element("p", "empty", "文件为空"));
  const detected = new Set(row?.issues.map(i => i.line));
  for (let i = lineStart; i < Math.min(view.lines.length, lineStart + linePage); i++) {
    const n = i + 1;
    if (preview && n === preview.proposal.line) {
      source.append(sourceLine("+", preview.proposal.insert.trimEnd(), "insertion"));
    }
    let style = "";
    if (row && row.start_line <= n && n <= row.end_line) {
      style = row.issues.length ? "selected problem" : "selected";
    }
    if (detected.has(n)) style += " detected";
    if (fixed && n === original.proposal.line) style = "insertion";
    if (n === session.targetLine) style += " detected target-line";
    source.append(sourceLine(n, view.lines[i], style));
  }
  pager(byId("linesPager"), lineStart, view.lines.length, linePage, start => {
    session.lineStart = start;
    renderSource();
  });
  source.scrollTop = 0;
  const focus = target && source.querySelector('[data-line="' + target + '"]');
  if (focus) {
    const top = focus.getBoundingClientRect().top - source.getBoundingClientRect().top;
    if (top > source.clientHeight - 64) {
      const step = parseFloat(getComputedStyle(source).lineHeight);
      source.scrollTop = Math.max(0, Math.round((top - source.clientHeight * .58) / step) * step);
    }
  }
}

function renderRecords() {
  const { row, rowStart, view } = session;
  const list = byId("records");
  const digits = String(view.rows.length).length;
  list.style.setProperty("--record-gutter", Math.max(28, digits * 8 + 4) + "px");
  list.replaceChildren();
  for (const item of view.rows.slice(rowStart, rowStart + recordPage)) {
    const select = button("", "record", () => {
      if (!session.fixed) session.preview = null;
      choose(item, true);
    });
    if (item.issues.length) select.classList.add("problem");
    select.setAttribute("aria-current", item === row);
    const title = element("span", "name", item.title);
    title.title = item.title;
    const range = item.start_line === item.end_line ? item.start_line :
      item.start_line + "–" + item.end_line;
    select.append(element("span", "index", String(item.record).padStart(2, "0")),
                  title, element("span", "range", range + " 行"));
    const li = element("li");
    li.append(select);
    list.append(li);
  }
  pager(byId("rowsPager"), rowStart, view.rows.length, recordPage, start => {
    session.rowStart = start;
    renderRecords();
  });
  byId("nextIssue").hidden = !view.flagged.length ||
    (view.flagged.length === 1 && row === view.flagged[0]);
  byId("nextIssue").onclick = () => {
    session.preview = null;
    choose(view.flagged[(view.flagged.indexOf(row) + 1) % view.flagged.length], true);
  };
}

const reasons = {
  MissingER: "缺少 ER 结束标记", MissingTY: "文献外的内容", EmptyType: "文献类型为空",
  UnexpectedER: "多余的 ER 结束标记", InvalidEnd: "结束标记含有内容", MalformedField: "缺少字段标签",
  MissingSpace: "分隔符后缺少空格", NonstandardHeader: "标签格式非常规",
  AmbiguousLine: "疑似标签的续行", EmptyRecord: "空文献", UnknownType: "未知文献类型",
  RepeatedField: "字段重复"
};

function download(name, bytes) {
  if (!bytes?.length) return;
  const url = URL.createObjectURL(new Blob([bytes], { type: "application/octet-stream" }));
  const link = document.createElement("a");
  link.href = url;
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  byId("status").textContent = "已生成 " + name;
}

function renderDetail() {
  const s = session;
  const { row, original, preview, fixed } = s;
  const detail = byId("detail");
  detail.replaceChildren();
  const actions = element("div", "actions");
  const heading = (label, symbol) => {
    const h = element("h3", "", label);
    if (symbol) h.prepend(icon(symbol));
    detail.append(h);
  };
  if (fixed) {
    heading("复核通过，仅新增 1 行", "Check");
    actions.append(
      button("下载修复副本", "button primary", () => download("repaired.ris", fixed), "Download"),
      button("撤销", "button secondary", () => {
        s.fixed = null;
        s.view = original;
        choose(original.rows[original.proposal.record - 1]);
        announce("已撤销修复");
      }, "Undo")
    );
  } else if (row?.issues.length) {
    const canPreview = row.record === original.proposal?.record;
    if (canPreview) {
      const line = original.proposal.line;
      heading(preview ? "第 " + line + " 行前插入 ER  -" : "第 " + line + " 行前缺少 ER",
              preview ? null : "AlertCircle");
      if (preview) {
        actions.append(
          button("确认修复", "button primary", () => {
            if (session !== s || s.preview !== preview) return;
            try {
              const bytes = reader.confirm(preview, s.original);
              const checked = makeView(reader.read(bytes));
              if (checked.count !== original.count + 1 || checked.rejections ||
                  checked.diagnostics.length || checked.advisories.length) {
                throw new Error("修复复核失败。");
              }
              s.fixed = bytes;
              s.view = checked;
              s.preview = null;
              choose(checked.rows[row.record - 1]);
              announce("复核通过，" + checked.count + " 条有效文献");
            } catch (error) {
              s.preview = null;
              render(line);
              problem(error);
            }
          }, "Check"),
          button("取消", "button secondary", () => {
            s.preview = null;
            render(line);
            announce("已取消预览");
          })
        );
      } else {
        actions.append(button("预览修复", "button primary", () => {
          if (session !== s) return;
          s.preview = original;
          render(line);
          announce("原文第 " + line + " 行前新增一行 ER");
        }, "ArrowRight"));
      }
    } else {
      const issues = [...row.issues].sort((a, b) => a.line - b.line);
      const hasError = issues.some(i => i.severity === "error");
      heading(hasError ? "请人工复核原文" : "导出前复核", "AlertCircle");
      for (const issue of issues.slice(s.issueStart, s.issueStart + 6)) {
        const line = "第 " + issue.line + " 行";
        const reason = reasons[issue.code] ?? issue.message;
        const link = button(line + " · " + reason, "issue", () => {
          s.lineStart = Math.max(0, Math.min(issue.line - 10, s.view.lines.length - linePage));
          renderSource(issue.line);
          byId("source").scrollIntoView({block: "nearest"});
        });
        detail.append(link);
      }
      if (issues.length > 6) {
        const controls = element("div", "pager");
        pager(controls, s.issueStart, issues.length, 6, start => {
          s.issueStart = start;
          renderDetail();
        });
        detail.append(controls);
      }
    }
  }
  if (actions.childElementCount) detail.append(actions);
}

function announce(message) {
  byId("status").textContent = message;
  byId("detail").querySelector("button")?.focus({preventScroll: true});
}

function render(target) {
  const { view, name, original, fixed } = session;
  byId("fileName").textContent = fixed ? "repaired.ris" : name;
  byId("fileName").title = byId("fileName").textContent;
  byId("counts").replaceChildren(
    element("span", "", "有效文献 " + view.count + " 条"),
    element("span", "", "隔离 " + view.rejections + " 段")
  );
  renderSource(target);
  renderRecords();
  renderDetail();
  byId("valid").hidden = !original.valid?.length;
  byId("rejected").hidden = !original.rejected.length;
  byId("asreview").disabled = !!session.preview;
  byId("exports").hidden = !original.valid?.length && !original.rejected.length;
  byId("valid").lastElementChild.textContent = fixed ? "原有效记录" : "有效记录";
  byId("rejected").lastElementChild.textContent = "隔离原文";
  if (original.valid === null) problem(new Error("无法安全写出有效记录。"));
}

byId("examples").addEventListener("change", event => {
  const name = event.target.value;
  event.target.value = "";
  if (name) example(name);
});
byId("about").addEventListener("click", () => byId("licenses").showModal());
byId("close").addEventListener("click", () => byId("licenses").close());
byId("open").addEventListener("click", () => byId("file").click());
byId("cancelRead").addEventListener("click", reset);
byId("asreview").addEventListener("click", openTarget);
byId("targetClose").addEventListener("click", () => byId("target").close());
byId("target").addEventListener("close", () => {
  if (!byId("target").open) {
    cancelTarget?.();
    clearTarget();
  }
});
byId("file").addEventListener("change", event => {
  const file = event.target.files[0];
  event.target.value = "";
  if (file) openFile(file);
});
byId("valid").addEventListener("click", () => download("valid.ris", session?.original.valid));
byId("rejected").addEventListener("click", () => download("rejected.raw", session?.original.rejected));
example("missing-er.ris");
