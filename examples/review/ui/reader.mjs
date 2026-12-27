// Only MoonBit interprets RIS. This adapter keeps the original bytes for downloads.
export function createReader(engine) {
  const decoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });
  const encoder = new TextEncoder();

  function read(bytes, demo = false) {
    let source;
    try {
      source = decoder.decode(bytes);
    } catch {
      throw new Error("文件含无效 UTF-8 字节，请转换编码后重试。");
    }
    const result = JSON.parse(engine.inspect_ris(source, demo));
    const encoded = encoder.encode(source);
    if (encoded.length !== bytes.length || !encoded.every((b, i) => bytes[i] === b)) {
      throw new Error("原文编码复核失败。");
    }
    let cursor = 0;
    let length = 0;
    for (const span of result.spans) {
      if (span.input_offset !== cursor || span.byte_length <= 0) {
        throw new Error("原文区间不连续。");
      }
      cursor += span.byte_length;
      if (span.status === "rejected") {
        if (span.rejected_offset !== length) throw new Error("隔离区间不连续。");
        length += span.byte_length;
      }
    }
    if (cursor !== bytes.length) throw new Error("原文区间不完整。");
    const rejected = new Uint8Array(length);
    for (const span of result.spans) {
      if (span.status !== "rejected") continue;
      const start = span.input_offset;
      rejected.set(bytes.subarray(start, start + span.byte_length), span.rejected_offset);
    }
    const valid = result.valid === null ? null : encoder.encode(result.valid);
    return { ...result, bytes, source, valid, rejected };
  }

  function confirm(preview, current) {
    if (!preview?.proposal || preview !== current) throw new Error("请重新预览当前文件。");
    const copy = engine.confirm_ris(preview.source, current.source);
    const { byte_offset: at, insert } = preview.proposal;
    const extra = encoder.encode(insert);
    const output = encoder.encode(copy);
    const bytes = current.bytes;
    if (!copy || output.length !== bytes.length + extra.length ||
        !extra.every((b, i) => output[at + i] === b) ||
        !bytes.every((b, i) => output[i < at ? i : i + extra.length] === b)) {
      throw new Error("修复副本复核失败。");
    }
    return output;
  }

  function asreview(view) {
    const { report, copies } = JSON.parse(engine.asreview_ris(view.source));
    for (const key of Object.keys(copies)) copies[key] = encoder.encode(copies[key]);
    return { report, copies };
  }

  return { read, confirm, asreview };
}
