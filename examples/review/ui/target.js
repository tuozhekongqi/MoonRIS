const groupLabels = {
  TitleColumn: "题名列混用", AbstractColumn: "摘要列混用", YearFormat: "年份格式",
  UnknownYear: "年份待核对", YearConflict: "年份冲突", DerivedYear: "补充年份",
  RedundantYear: "重复年份", URLColumn: "网址列", ExtraURL: "多个网址",
  AuthorAlias: "作者顺序", TitleAlias: "题名别名", AbstractAlias: "摘要别名",
  RedundantField: "空值或重复项", ConflictingValue: "字段冲突",
  UnknownContinuation: "未知字段续行", WrappedList: "跨行作者或关键词",
  NumberedSeparator: "独立编号", AllLabelled: "全标注数据", LabelInNote: "备注含标签",
  ConflictingID: "多个 ID", ConflictingLabel: "冲突标签", ConflictingTitle: "多个题名",
  ExtraField: "疑似新增字段", EarlyEnd: "疑似提前结束", NewRecord: "疑似记录起点",
  ListDelimiter: "列表分隔符", CSVLimit: "CSV 长度上限"
};
let cancelTarget;

function clearTarget() {
  cancelTarget = null;
  for (const id of ["targetRIS", "targetCSV", "targetReport"]) byId(id).onclick = null;
  for (const id of ["issueGroup", "targetIssues", "targetPager"]) byId(id).replaceChildren();
  byId("issueGroup").onchange = null;
  byId("targetBody").hidden = true;
}

async function openTarget() {
  const current = session;
  if (!current || current.preview) return;
  const view = current.view;
  const dialog = byId("target");
  const counts = byId("targetCounts");
  clearTarget();
  counts.textContent = "正在本地预检…";
  dialog.showModal();
  try {
    if (!view.plan) {
      const pending = view.background ? inBackground({source: view.source}) : reader.asreview(view);
      cancelTarget = cancelTask;
      const plan = await pending;
      if (!plan || !dialog.open || current !== session || current.view !== view) return;
      cancelTarget = null;
      view.plan = plan;
    }
    const {report, copies} = view.plan;
    const issues = [...report.advisories, ...report.issues].sort((a, b) => a.line - b.line);
    const groups = new Map();
    for (const issue of issues) {
      if (!groups.has(issue.code)) groups.set(issue.code, []);
      groups.get(issue.code).push(issue);
    }
    const total = report.records.length;
    const risk = report.column_risks.length;
    const summary = [total + " 条文献"];
    if (risk) summary.push(risk + " 条可能缺题名或摘要");
    if (!report.available && total) summary.push("请先核对歧义，已暂停生成副本");
    if (!issues.length) summary.push("未发现兼容性提示");
    counts.textContent = summary.join(" · ");
    const select = byId("issueGroup");
    select.closest(".filters").hidden = !issues.length;
    select.add(new Option("全部提示 (" + issues.length + ")", ""));
    for (const [code, group] of groups) {
      select.add(new Option((groupLabels[code] || code) + " (" + group.length + ")", code));
    }
    function page(start) {
      const rows = groups.get(select.value) ?? issues;
      const list = byId("targetIssues");
      list.replaceChildren();
      for (const issue of rows.slice(start, start + 4)) {
        const item = button("", "issue", () => {
          dialog.close();
          choose(view.rows[issue.record - 1], false, issue.line);
          byId("source").focus({preventScroll: true});
          byId("source").scrollIntoView({block: "nearest"});
        });
        item.append(element("span", "location", "#" + issue.record + " · 第 " + issue.line + " 行"),
                    element("span", "", issue.message));
        list.append(item);
      }
      pager(byId("targetPager"), start, rows.length, 4, page);
    }
    select.onchange = () => page(0);
    page(0);
    for (const key of ["ris", "csv"]) {
      const control = byId("target" + key.toUpperCase());
      control.hidden = !copies[key];
      control.onclick = () => download("asreview." + key, copies[key]);
    }
    byId("targetReport").onclick = () => download("asreview.json",
      new TextEncoder().encode(JSON.stringify(report, null, 2) + "\n"));
    byId("targetBody").hidden = false;
  } catch (error) {
    if (current === session) counts.textContent = error.message;
  }
}
