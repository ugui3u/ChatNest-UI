import { readFileSync, renameSync, writeFileSync } from "node:fs";
import { createConnection } from "node:net";
import { Notice } from "./context.mjs";
import { validID } from "./replay.mjs";

const tones = JSON.parse(readFileSync(new URL("./personalities/styles.json", import.meta.url)));
const text = s => typeof s === "string" && s.length <= 6000;
const persona = p => p && text(p.chat) && text(p.kernel) && Object.hasOwn(tones, p.tone) &&
  [p.warmth, p.enthusiasm, p.lists, p.emoji].every(n => [0,1,2].includes(n)) &&
  Object.keys(p).length === 7;
function dictionary(obj, max, check) {
  return obj && typeof obj === "object" && !Array.isArray(obj) && Object.keys(obj).length <= max &&
    Object.entries(obj).every(([k,v]) => check(k,v));
}
function named(k) {
  return k.trim() === k && k.length > 0 && [...k].length <= 48 && !/[\x00-\x1f]/.test(k);
}
function metadata(m) {
  return m && Object.keys(m).length === 5 && typeof m.name === "string" && named(m.name) &&
    Number.isInteger(m.icon) && m.icon >= 0 && m.icon < 30 &&
    Number.isInteger(m.color) && m.color >= 0 && m.color < 7 && typeof m.pinned === "boolean" &&
    Array.isArray(m.sources) && m.sources.length <= 16 &&
    m.sources.every(s => s && Object.keys(s).length === 2 && typeof s.name === "string" &&
      s.name.length <= 255 && typeof s.text === "string" && s.text.trim()) &&
    m.sources.reduce((total,s)=>total+s.text.length,0) <= 24000;
}
function valid(p) {
  return p && Object.keys(p).length === 7 + Number(Object.hasOwn(p,"memoryGuidance")) + Number(Object.hasOwn(p,"projectInfo")) &&
    (!Object.hasOwn(p,"projectInfo") || dictionary(p.projectInfo,100,(k,v)=>p.projects && Object.hasOwn(p.projects,k) && metadata(v))) &&
    text(p.memoryGuidance ?? "") && text(p.global) && persona(p.behavior) &&
    typeof p.enabled === "boolean" && typeof p.automatic === "boolean" &&
    dictionary(p.presets, 50, (name,value) => named(name) && persona(value)) &&
    dictionary(p.projects, 100, (name,value) => named(name) && text(value)) &&
    dictionary(p.bindings, 2000, (id,name) => validID(id) && id === id.toLowerCase() &&
      typeof name === "string" && Object.hasOwn(p.projects,name)) &&
    Buffer.byteLength(JSON.stringify(p)) <= 384000;
}

// Single user per private gateway. Keep compare-and-swap and atomic replacement
// synchronous so concurrent device saves can't both claim one base revision.
export function preferenceStore(path) {
  let versions = [];
  try {
    versions = JSON.parse(readFileSync(path, "utf8"));
    if (!Array.isArray(versions) || !versions.length || !versions.every(v => valid(v.value)))
      throw Error("偏好版本文件损坏");
  } catch (e) { if (e.code !== "ENOENT") throw e; }
  return {
    handle(input, json) {
      const head = versions[0]?.revision ?? 0;
      const view = (version = versions[0]) => ({
        revision: versions[0]?.revision ?? 0, value: version?.value,
        versions: versions.map(({revision, date}) => ({ revision, date })),
      });
      if (input.operation === "get") return json(200,view());
      const found = versions.find(v => v.revision === input.version);
      if (input.operation === "preview") return found ? json(200,view(found)) : json(404,{});
      if (input.revision !== head) return json(409,{});
      const value = input.operation === "restore" ? found?.value :
        input.operation === "save" ? input.value : null;
      if (!valid(value)) return json(400,{});
      const next = [{ revision: head + 1, date: new Date().toISOString(), value }, ...versions.slice(0,19)];
      try {
        writeFileSync(path + ".new", JSON.stringify(next), {mode:0o600});
        renameSync(path + ".new", path);
      } catch { return json(503,{}); }
      versions = next;
      return json(200,view());
    },
    apply(input) {
      const p = versions[0]?.value;
      if (!p || !validID(input.preferenceThread)) {
        if (input.projectKey) throw new Notice("请先同步项目。");
        return;
      }
      const kernel = input.mode === "kernel";
      const b = p.behavior;
      const id = kernel ? null : (input.projectKey ?? p.bindings[input.preferenceThread.toLowerCase()]);
      if (id != null && (typeof id !== "string" || !Object.hasOwn(p.projects,id)))
        throw new Notice("找不到该项目，请同步后重新选择或移出项目。");
      input.projectSources = id ? p.projectInfo?.[id]?.sources : undefined;
      input.profile = {
        ...input.profile, global: p.global, project: id ? p.projects[id] : "",
        instructions: b.chat, assistantInstructions: kernel ? b.kernel : "", tone: kernel ? "默认" : b.tone,
        sliders: kernel ? undefined : [b.warmth,b.enthusiasm,b.lists,b.emoji],
      };
      if (!p.enabled) input.notes = [];
      return p.enabled;
    },
  };
}

// The read-only helper owns access to the private memory store. No search text,
// tokens or conversation data are passed to it.
export async function savedMemories(path) {
  const socket = createConnection({path});
  socket.setTimeout(1500, () => socket.destroy(Error("Memory timeout")));
  try {
    const data = [];
    let size = 0;
    for await (const chunk of socket) {
      if ((size += chunk.length) > 512000) throw Error("Memory response too large");
      data.push(chunk);
    }
    const rows = JSON.parse(Buffer.concat(data).toString());
    if (!Array.isArray(rows) || !rows.every(row => row && typeof row.text === "string" &&
      row.text.trim() && row.text.length <= 4000 && ["profile","import"].includes(row.source) &&
      ["global","assistant"].includes(row.scope))) throw Error("Invalid memory view");
    return rows;
  } finally {
    socket.destroy();
  }
}
