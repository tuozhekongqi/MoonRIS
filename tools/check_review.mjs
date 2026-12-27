import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createReader } from "../examples/review/ui/reader.mjs";
import { checkBoundaries, checkGenerated } from "./check_boundaries.mjs";

const engine = await import("data:text/javascript;base64," + readFileSync(process.argv[2]).toString("base64"));
const reader = createReader(engine);
const cases = JSON.parse(readFileSync(0, "utf8"));
const base64 = value => Buffer.from(value).toString("base64");
let unsafe = 0;
for (const {name, input, report, valid, bad, expect, asreview, copies} of cases) {
  const bytes = Buffer.from(input, "base64");
  const view = reader.read(bytes);
  assert.equal(view.proposal, null);
  assert.equal(base64(view.valid), valid, name);
  assert.equal(base64(view.rejected), bad, name);
  assert.deepEqual(view.spans, report.spans, name);
  assert.deepEqual(view.diagnostics, report.diagnostics, name);
  assert.equal(view.count, report.counts.valid);
  assert.equal(view.rejections, report.counts.rejected);
  assert.deepEqual(view.advisories, asreview.advisories, name);
  const projected = reader.asreview(view);
  assert.deepEqual(projected.report, asreview, name);
  assert.deepEqual(Object.fromEntries(Object.entries(projected.copies).map(([k,v]) => [k, base64(v)])),
                   copies, name);
  if (expect.codes) assert.deepEqual(view.advisories.map(i => i.code), expect.codes, name);
  if (expect.demo) {
    const sample = reader.read(bytes, true);
    const proposal = sample.proposal;
    const offset = report.spans.find(s => s.record === 3).input_offset;
    assert.equal(proposal.byte_offset, offset);
    const restored = reader.confirm(sample, sample);
    assert.deepEqual(Buffer.from(restored), Buffer.concat([
      bytes.subarray(0, offset), Buffer.from(proposal.insert), bytes.subarray(offset),
    ]));
    assert.equal(reader.read(restored, true).proposal, null);
    assert.throws(() => reader.confirm(sample, reader.read(Buffer.from("other"), true)));
    assert.throws(() => reader.confirm(view, view));
  }
  if (expect.unsafe) {
    const prior = unsafe;
    for (const d of report.diagnostics.filter(d => d.code === "MissingER")) {
      const span = report.spans.find(s => s.record === d.record);
      const piece = bytes.subarray(span.input_offset, span.input_offset + span.byte_length);
      const end = piece.toString().match(/\r\n$|\n$|\r$/)?.[0];
      assert.ok(end, "expected a complete line before the next TY");
      const test = Buffer.concat([piece, Buffer.from("TY  - JOUR" + end + "TI  - X" + end + "ER  -")]);
      const isolated = reader.read(test, true);
      assert.equal(isolated.count, 1);
      assert.equal(isolated.rejections, 1);
      assert.deepEqual(isolated.diagnostics.filter(x => x.severity === "error").map(x => x.code),
                       ["MissingER"]);
      assert.equal(isolated.proposal, null, "unsafe recommendation " + d.record);
      unsafe++;
    }
    assert.equal(unsafe - prior, expect.unsafe, name);
  }
  assert.equal(base64(bytes), input);
}
for (const bad of [[0xff], [0xed, 0xa0, 0x80], [0xc3]]) {
  assert.throws(() => reader.read(Uint8Array.from(bad)), /UTF-8/);
}
console.log("JS and wasm match on " + cases.length + " inputs. Withheld " + unsafe + " real fragments.");
const corpus = cases.filter(c => c.expect.corpus);
if (corpus.length) {
  checkBoundaries(reader, corpus.map(c => Buffer.from(c.valid, "base64").toString()));
  checkGenerated(reader);
}
