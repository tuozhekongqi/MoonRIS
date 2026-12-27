// Optional end-to-end test. Uses an installed Chrome/Edge and playwright-core.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { setTimeout: delay } = require("node:timers/promises");
const { pathToFileURL } = require("node:url");
const { chromium } = require("playwright-core");

const root = path.resolve(__dirname, "..");
const pageFile = process.env.REVIEW_HTML || path.join(root, "examples/review/_build/MoonRIS.html");
const fixture = name => fs.readFileSync(path.join(root, "fixtures", name + ".ris"));
const channel = process.env.BROWSER_CHANNEL || "chrome";

async function run(browser, width, height) {
  const page = await browser.newPage({viewport: {width, height}, acceptDownloads: true, offline: true});
  page.setDefaultTimeout(6000);
  const errors = [], requests = [];
  page.on("pageerror", error => errors.push(error.message.slice(0, 300)));
  page.on("request", req => {
    if (/^https?:/.test(req.url())) requests.push(req.url().slice(0, 100));
  });
  page.on("console", msg => {
    if (msg.type() === "error") errors.push(msg.text().slice(0, 300));
  });
  const get = selector => page.locator(selector);
  const action = label => page.getByRole("button", {name: label, exact: true});
  const pick = name => get("#examples").selectOption(name + ".ris");
  const upload = async (buffer, name = "文献 🚲.ris") => {
    await get("#file").setInputFiles({name, mimeType: "application/octet-stream", buffer});
    await get("#workspace:visible, #error:visible").waitFor();
  };
  const recentDownloads = [];
  const download = async (button, name, expected) => {
    // Chromium drops the 11th download in a one-second burst on fast runners.
    // Pace real clicks before dispatch, keeping every file and byte check.
    if (recentDownloads.length === 10) {
      const remaining = recentDownloads.shift() + 1050 - performance.now();
      if (remaining > 0) await delay(remaining);
    }
    const [file] = await Promise.all([page.waitForEvent("download"), button.click()]);
    recentDownloads.push(performance.now());
    assert.equal(file.suggestedFilename(), name);
    const bytes = fs.readFileSync(await file.path());
    if (expected) assert.deepEqual(bytes, expected);
    await file.delete();
    return bytes;
  };
  const visibleLine = async selector => {
    const bounds = await get("#source").boundingBox();
    const line = await get(selector).boundingBox();
    assert.ok(line && line.y >= bounds.y && line.y + line.height <= bounds.y + bounds.height,
              "line out of view at " + width + "px: " + selector);
    assert.ok(await page.evaluate(() => document.body.scrollWidth <= innerWidth));
  };
  await page.goto(pathToFileURL(pageFile).href);
  await page.evaluate(() => document.fonts.ready);
  assert.ok(await page.evaluate(() => document.fonts.check("14px Geist")));
  assert.equal(await get("#fileName").innerText(), "missing-er.ris");
  await get("#about").click();
  const credits = await get("#licenses").innerText();
  if (process.env.GITHUB_SHA) assert.ok(credits.includes("Source commit " + process.env.GITHUB_SHA + "\n"));
  for (const text of ["MoonRIS contributors", "Vercel", "2025 REICON", "International Digital Economy Academy"]) {
    assert.ok(credits.includes(text));
  }
  await action("关闭").click();
  const rows = get(".record");
  assert.equal(await rows.count(), 3);
  await rows.nth(0).click();
  await visibleLine('.line[data-line="1"]');
  await rows.nth(1).click();
  await visibleLine('.line[data-line="10"]');
  await visibleLine('.line[data-line="13"]');
  assert.equal(await action("下载修复副本").count(), 0);
  const original = fixture("missing-er").toString();
  const lines = original.split("\n");
  const good = Buffer.from([...lines.slice(0, 9), ...lines.slice(12)].join("\n"));
  const bad = Buffer.from(lines.slice(9, 12).join("\n") + "\n");
  const repaired = Buffer.from([...lines.slice(0, 12), "ER  -", ...lines.slice(12)].join("\n"));
  await download(get("#valid"), "valid.ris", good);
  await download(get("#rejected"), "rejected.raw", bad);
  await action("预览修复").click();
  await visibleLine(".insertion");
  assert.equal(await action("下载修复副本").count(), 0);
  await action("取消").click();
  assert.equal(await get(".insertion").count(), 0);
  await action("预览修复").click();
  await action("确认修复").click();
  await visibleLine('.line[data-line="13"].insertion');
  assert.match(await get("#counts").innerText(), /有效文献 3 条\s*隔离 0 段/);
  await download(action("下载修复副本"), "repaired.ris", repaired);
  await download(get("#valid"), "valid.ris", good);
  await download(get("#rejected"), "rejected.raw", bad);
  await action("撤销").click();
  assert.equal(await action("下载修复副本").count(), 0);
  await action("预览修复").click();
  await pick("screening");
  assert.equal(await action("确认修复").count(), 0);
  await get("#asreview").click();
  assert.deepEqual(JSON.parse(await download(get("#targetReport"), "asreview.json")).records, [1, 3]);
  await get("#targetClose").click();
  await action("预览修复").click();
  await action("确认修复").click();
  await download(action("下载修复副本"), "repaired.ris", Buffer.from(
    fixture("screening").toString().replace("not_seen\n", "not_seen\nER  -\n")
  ));
  await get("#asreview").click();
  assert.deepEqual(JSON.parse(await download(get("#targetReport"), "asreview.json")).records, [1, 2, 3]);
  await get("#targetClose").click();
  await pick("ambiguous");
  assert.match(await get("#detail").innerText(), /第 3 行.*AB.*layooo-lyers\/ris/);
  await download(get("#valid"), "valid.ris", fixture("ambiguous"));
  await get("#asreview").click();
  assert.equal(await get("#targetRIS").isVisible(), false);
  const conflict = JSON.parse(await download(get("#targetReport"), "asreview.json"));
  assert.equal(conflict.advisories[0].code, "EarlyEnd");
  assert.equal(conflict.available, false);
  await get("#targetClose").click();
  await pick("asreview");
  await get("#asreview").click();
  const report = JSON.parse(await download(get("#targetReport"), "asreview.json"));
  assert.deepEqual(report.column_risks, [2]);
  assert.equal(report.by_code.YearFormat, 1);
  const ris = await download(get("#targetRIS"), "asreview.ris");
  assert.match(ris.toString(), /TI  - Second\nAB  - Full abstract two\nAU  - Lin, Ming\nAU  - Chen, Yu\nPY  - 2014\n/);
  const csv = await download(get("#targetCSV"), "asreview.csv");
  assert.match(csv.toString(), /https:\/\/example\.org\/first/);
  assert.ok(await get("#target").evaluate(d => d.scrollWidth === d.clientWidth));
  await get("#issueGroup").selectOption("YearFormat");
  await get("#targetIssues button").first().click();
  assert.equal(await get("#target").isVisible(), false);
  await visibleLine('.line[data-line="13"].detected');
  assert.match(await get(".record[aria-current=true]").innerText(), /Second/);
  await download(get("#valid"), "valid.ris", fixture("asreview"));
  await pick("asreview-wrap");
  await get("#asreview").click();
  await get("#issueGroup").selectOption("UnknownContinuation");
  assert.equal(await get("#targetIssues button").count(), 3);
  const folded = await download(get("#targetRIS"), "asreview.ris");
  assert.match(folded.toString(), /PY  - 2023\nM2  - Collection extra code\nDO  - 10.1000\/example\nAU  - Open Data Research Group\n/);
  await get("#issueGroup").selectOption("WrappedList");
  assert.equal(await get("#targetIssues button").count(), 2);
  await get("#targetIssues button").first().click();
  await visibleLine('.line[data-line="14"]');
  await upload(Buffer.from("TY  - JOUR\nTI  - Article\nDO  - 10.1000/a\nDO  - 10.1000/b\nER  -\n"));
  await get("#asreview").click();
  await get("#targetIssues button").first().waitFor();
  assert.equal(await get("#targetRIS").isVisible(), false);
  assert.equal(await get("#targetCSV").isVisible(), false);
  await get("#targetClose").click();
  await pick("journal");
  assert.equal(await action("预览修复").count(), 0);
  await pick("import");
  assert.equal(await get("#rejected").isVisible(), false);
  await download(get("#valid"), "valid.ris", fixture("import"));
  await pick("missing-er");
  await action("预览修复").click();
  await upload(fixture("missing-er"));
  assert.equal(await action("确认修复").count(), 0);
  assert.equal(await action("预览修复").count(), 0);
  const raw = Buffer.from("\ufeffTY  - JOUR\r\nTI  - 🚲\rTY  - JOUR\nTI  - <b>文学</b>\nER  -");
  for (let n = 0; n < 2; n++) {
    await upload(raw);
    assert.equal(await get("#fileName").innerText(), "文献 🚲.ris");
    assert.equal(await get("#source b").count(), 0);
    await download(get("#valid"), "valid.ris", Buffer.from("TY  - JOUR\nTI  - <b>文学</b>\nER  -\n"));
    await download(get("#rejected"), "rejected.raw", Buffer.from("TY  - JOUR\r\nTI  - 🚲\r"));
  }
  await upload(Buffer.alloc(0));
  assert.equal(await get("#exports").isVisible(), false);
  for (const [data, pattern] of [
    [Buffer.from([0xff]), /UTF-8/],
    [Buffer.alloc(2 * 1024 * 1024 + 1), /2 MiB/],
    [Buffer.alloc(50001, 10), /50,000/],
  ]) {
    await upload(data);
    assert.match(await get("#error").innerText(), pattern);
    assert.equal(await get("#workspace").isVisible(), false);
  }
  const large = Buffer.from("TY  - JOUR\nTI  - 🚲" + "大".repeat(349526) + "\nER  -\n");
  await upload(large, "长题名".repeat(20) + ".ris");
  await action("展开长行").click();
  assert.equal(await get("#source .expanded").count(), 1);
  await action("收起").click();
  await download(get("#valid"), "valid.ris", large);
  const dense = Buffer.from("TY  - JOUR\nTI  - Test\nER  -\n".repeat(10999) +
                            "TY  - JOUR\nTI  - Last\nAB  - Start\nTY -JOUR\nER  -\n");
  const worker = page.waitForEvent("worker");
  await upload(dense);
  await worker;
  await visibleLine('.line[data-line="33001"]');
  assert.match(await get("#detail").innerText(), /TY -.*开始新记录/);
  const gap = await get(".record[aria-current=true]").evaluate(row => {
    const text = document.createRange();
    text.selectNodeContents(row.querySelector(".index"));
    return row.querySelector(".name").getBoundingClientRect().left - text.getBoundingClientRect().right;
  });
  assert.ok(gap >= 8, "five-digit record overlaps the title, gap=" + gap);
  await get("#asreview").click();
  await get("#targetIssues button").first().waitFor();
  assert.equal(await get("#targetRIS").isVisible(), false);
  await get("#targetClose").click();
  await page.evaluate(() => {
    const chooser = document.querySelector("#file");
    const dt = new DataTransfer();
    dt.items.add(new File(["TY  - JOUR\nTI  - Old\nER  -\n".repeat(16000)], "old.ris"));
    chooser.files = dt.files;
    chooser.dispatchEvent(new Event("change"));
  });
  await pick("import");
  await download(get("#valid"), "valid.ris", fixture("import"));
  assert.equal(await get("#fileName").innerText(), "import.ris");
  await page.evaluate(async () => {
    const chooser = document.querySelector("#file");
    const dt = new DataTransfer();
    dt.items.add(new File(["ER  -\n".repeat(49000)], "cancel.ris"));
    chooser.files = dt.files;
    await new Promise(resolve => {
      const node = document.querySelector("#loading");
      const observer = new MutationObserver(() => {
        if (!node.hidden) {
          observer.disconnect();
          document.querySelector("#cancelRead").click();
          resolve();
        }
      });
      observer.observe(node, {attributes: true});
      chooser.dispatchEvent(new Event("change"));
    });
  });
  assert.equal(await get("#loading").isVisible(), false);
  assert.equal(await get("#workspace").isVisible(), false);
  await upload(Buffer.from("TY  - JOUR\nTI  - A\nER  -\n".repeat(40) +
                           "TY  - JOUR\nTI  - B\nER  -\nER  -\n"));
  await visibleLine('.line[data-line="124"]');
  await action("上一页原文").click();
  await visibleLine('.line[data-line="1"]');
  await action("上一页记录").click();
  await action("下一页记录").click();
  await upload(Buffer.from("TY  - JOUR\nAB  - first\n" + "ER - prose\n".repeat(92) + "ER  -\n"));
  await action("下一页提示").click();
  await get("#detail").getByText("第 9 行", {exact: false}).first().click();
  await visibleLine('.line[data-line="9"]');
  await action("上一页提示").click();
  assert.match(await get("#detail").innerText(), /第 3 行/);
  await pick("missing-er");
  assert.equal(await page.evaluate(() => localStorage.length + sessionStorage.length), 0);
  assert.deepEqual(requests, []);
  assert.deepEqual(errors, []);
  await page.close();
  console.log(channel, width, height, "preview, undo, downloads, local files and offline checks OK");
}

(async () => {
  const browser = await chromium.launch({channel, headless: true});
  try {
    for (const [width, height] of [[1440, 900], [861, 768], [390, 844], [320, 680]]) {
      await run(browser, width, height);
    }
  } finally {
    await browser.close();
  }
})().catch(error => {
  console.error(error.stack.slice(0, 1500));
  process.exitCode = 1;
});
