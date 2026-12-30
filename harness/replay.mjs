// One producer per random request ID. Only emitted events live here, never the input or credentials.
export const validID = (s) => typeof s === "string" && /^[a-f0-9-]{36}$/i.test(s);
const headers = { "Content-Type":"application/x-ndjson; charset=utf-8", "X-Accel-Buffering":"no" };

export class Replay {
  lines = [];
  size = 0;
  done = false;
  constructor(jobs, id, abort) {
    this.abort = abort;
    this.remove = () => { if (jobs.get(id) === this) jobs.delete(id); };
    jobs.set(id, this);
  }
  attach(res, cursor) {
    if (!Number.isSafeInteger(cursor) || cursor < 0 || cursor > this.lines.length) {
      res.writeHead(400).end();
      return;
    }
    this.output?.end();
    res.writeHead(200, headers);
    res.flushHeaders();
    for (let i = cursor; i < this.lines.length; ++i) res.write(this.lines[i]);
    if (this.done) return res.end();
    this.output = res;
    res.once("close", () => { if (this.output === res) this.output = null; });
  }
  emit(data) {
    const line = JSON.stringify(data) + "\n";
    this.size += Buffer.byteLength(line);
    if (this.size <= 2_000_000) this.lines.push(line);
    else this.remove(); // keep streaming; never replay a truncated answer
    this.output?.write(line);
  }
  finish() {
    this.done = true;
    this.output?.end();
    this.output = null;
    this.abort = null;
    setTimeout(this.remove, 300_000).unref();
  }
}
