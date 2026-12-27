// Chromium blocks module workers from opaque file:// origins. A classic
// Blob worker can import the same embedded data URL without network access.
function startWorker(url) {
  self.onmessage = async ({ data }) => {
    try {
      const reader = createReader(await import(url));
      if (data.bytes) {
        const view = reader.read(data.bytes);
        const transfer = [view.bytes.buffer, view.rejected.buffer];
        if (view.valid) transfer.push(view.valid.buffer);
        self.postMessage({ value: view }, transfer);
      } else {
        const plan = reader.asreview(data);
        self.postMessage({ value: plan }, Object.values(plan.copies).map(bytes => bytes.buffer));
      }
    } catch (error) {
      self.postMessage({ error: error.message });
    }
  };
}

let cancelTask;
function inBackground(payload) {
  cancelTask?.();
  return new Promise((resolve, reject) => {
    const code = new Blob([
      createReader.toString(), "\n(", startWorker.toString(), ")(", JSON.stringify(engine.sourceURL), ");"
    ], { type: "text/javascript" });
    const url = URL.createObjectURL(code);
    let worker;
    let done = false;
    function finish(value, error) {
      if (done) return;
      done = true;
      worker?.terminate();
      URL.revokeObjectURL(url);
      cancelTask = null;
      if (error) reject(new Error(error));
      else resolve(value);
    }
    try {
      worker = new Worker(url);
      worker.onmessage = ({ data }) => finish(data.value, data.error);
      worker.onmessageerror = worker.onerror = () => finish(null, "后台解析失败，请改用命令行。");
      cancelTask = () => finish(null);
      worker.postMessage(payload);
    } catch (error) {
      finish(null, error.message);
    }
  });
}
