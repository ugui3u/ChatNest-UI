import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname } from "node:path";
import { pathToFileURL } from "node:url";
import { randomUUID, timingSafeEqual } from "node:crypto";
import { readUsage } from "./usage.mjs";
import { Replay, validID } from "./replay.mjs";
import { run } from "./providers/index.mjs";
import { preferenceStore, savedMemories } from "./preferences.mjs";
import { Notice } from "./context.mjs";

export function modelsFrom(env) {
  const configs = JSON.parse(env.CHATNEST_MODELS || '[{"id":"qwen3:4b","protocol":"ollama"}]');
  const names = new Set();
  if (!Array.isArray(configs) || !configs.length) throw Error("配置中缺少模型");
  return configs.map((config) => {
    const { id, protocol, efforts, window = 8192, budget = 6000 } = config;
    const local = protocol === "ollama";
    // Only the server may select the private, loopback-only title worker.
    const titleURL = config.titleURL;
    if (titleURL != null && (typeof titleURL !== "string" ||
        !/^http:\/\/127\.0\.0\.1:\d{1,5}\/title$/.test(titleURL) ||
        !URL.canParse(titleURL))) throw Error("标题服务地址无效");
    if (
      !["ollama", "chat", "responses"].includes(protocol) ||
      typeof id !== "string" ||
      !/^[\w./:-]{1,128}$/.test(id) ||
      names.has(id)
    )
      throw Error("模型名称重复或协议不支持");
    names.add(id);
    const base = (config.base || (local ? "http://127.0.0.1:11434" : "https://api.openai.com/v1")).replace(
      /\/+$/,
      "",
    );
    const url = new URL(base);
    if (
      url.username ||
      url.password ||
      url.search ||
      url.hash ||
      !(
        url.protocol === "https:" ||
        (url.protocol === "http:" && ["127.0.0.1", "localhost", "[::1]"].includes(url.hostname))
      )
    )
      throw Error("请使用 HTTPS 或本机模型地址");
    const key = env[config.keyEnv || (url.hostname === "api.openai.com" ? "OPENAI_API_KEY" : "")];
    if (!key && (config.keyEnv || url.hostname === "api.openai.com")) throw Error("缺少服务器端模型密钥");
    if (
      efforts &&
      (!Array.isArray(efforts) ||
        efforts.length !== 6 ||
        efforts.some((x) => typeof x !== (local ? "boolean" : "string")))
    )
      throw Error("请配置六档推理映射");
    if (!Number.isInteger(window) || window < 1024 || !Number.isInteger(budget) || budget < 256)
      throw Error("上下文配置无效");
    return {
      id,
      protocol,
      base,
      key,
      efforts,
      window,
      budget,
      titleURL,
      gatewayMemory: config.gatewayMemory === true && !local,
      imageGeneration: protocol === "responses" && (config.imageGeneration === true || env.CHATNEST_IMAGE_MODEL === id),
      tools: config.tools !== false,
      search: protocol === "responses" && config.search === true,
    };
  });
}

const types = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css",
  ".js": "text/javascript",
  ".json": "application/json",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".webmanifest": "application/manifest+json",
};
const same = (a, b) =>
  Buffer.byteLength(a) === Buffer.byteLength(b) && timingSafeEqual(Buffer.from(a), Buffer.from(b));
export function server(env = process.env) {
  const models = modelsFrom(env);
  const token = env.CHATNEST_TOKEN || "";
  const remote = env.CHATNEST_ORIGIN;
  if (remote && (new URL(remote).origin !== remote || !remote.startsWith("https://") || token.length < 24))
    throw Error("反向代理需要 HTTPS 来源和至少 24 个字符的独立访问令牌");
  const preferences = token.length >= 24 && env.CHATNEST_PREFERENCES_PATH
    ? preferenceStore(env.CHATNEST_PREFERENCES_PATH) : null;
  const memories = preferences && env.CHATNEST_MEMORY_SOCKET;
  const jobs = new Map();
  let active = 0, titling = 0, receiving = 0;
  return createServer(async (req, res) => {
    const path = req.url.split("?")[0];
    const { host, origin } = req.headers;
    const local = ["127.0.0.1", "localhost"].map((h) => h + ":" + req.socket.localPort);
    const json = (code, data) =>
      res.writeHead(code, { "Content-Type": "application/json" }).end(JSON.stringify(data));
    res.setHeader("Cache-Control", "no-store");
    res.setHeader("X-Content-Type-Options", "nosniff");
    res.setHeader("Referrer-Policy", "no-referrer");
    res.setHeader("X-Frame-Options", "DENY");
    if (
      !(local.includes(host) || (remote && host === new URL(remote).host)) ||
      (origin && origin !== "http://" + host && !(remote && origin === remote)) ||
      (req.headers["sec-fetch-site"] === "cross-site" && req.method === "POST")
    )
      return json(403, {});
    if (req.method === "GET") {
      const file = path === "/" ? "/index.html" : path;
      if (
        !/^\/(?:index\.html|manifest\.webmanifest|icon\.svg|icon-(192|512)\.png|src\/SiteIcons\.json|src\/[\w-]+\.(css|js))$/.test(
          file,
        )
      )
        return json(404, {});
      try {
        let content = await readFile(new URL("../web" + file, import.meta.url));
        if (file === "/index.html")
          content = content
            .toString()
            .replace(
              "<head>",
              '<head><meta name="chatnest-harness" content="' + (token ? "private" : "local") + '">',
            );
        return res.writeHead(200, { "Content-Type": types[extname(file)] }).end(content);
      } catch {
        return json(404, {});
      }
    }
    if (req.method !== "POST" || !["/api/config", "/api/chat"].includes(path)) return json(404, {});
    if (req.headers["x-chatnest"] !== "1" || !req.headers["content-type"]?.startsWith("application/json"))
      return json(403, {});
    if (token && !same(req.headers.authorization || "", "Bearer " + token)) return json(401, {});
    if (path === "/api/config")
      return json(200, {
        models: models.map(({ id, search, efforts, gatewayMemory, titleURL, protocol, imageGeneration }) => ({
          ...(imageGeneration && { imageGeneration:true }),
          ...(preferences && {cloudPreferences:true}),
          ...(memories && gatewayMemory && {savedMemories:true}),
          ...(remote && env.CHATNEST_VOICE === "1" && {cloudVoice:true}),
          resumable: true, attachments: protocol === "responses" && gatewayMemory,
          ...(titleURL && { autoTitle: true }),
          id, search, adjustable: !!efforts, ...(gatewayMemory && { gatewayMemory: true }),
        })),
      });
    if (receiving >= 6) return json(429, {});
    receiving++;
    let job, handedOff = false, generating = false, reading = true;
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), 180000);
    res.on("close", () => { if (!job) abort.abort(); });
    const emit = (data) => {
      if (job) return job.emit(data);
      if (!res.destroyed) res.write(JSON.stringify(data) + "\n");
    };
    try {
      let size = 0;
      const chunks = [];
      for await (const chunk of req) {
        if ((size += chunk.length) > (models.some((m) => m.gatewayMemory) ? 8000000 : 1000000)) return json(413, {});
        chunks.push(chunk);
      }
      let input;
      try {
        input = JSON.parse(Buffer.concat(chunks).toString());
      } catch {
        return json(400, {});
      }
      receiving--;
      reading = false;
      if (input?.purpose === "usage" || input?.purpose === "usageCalls" || input?.purpose === "replyUsage") {
        if (!token || !env.CHATNEST_USAGE_SOCKET) return json(404, {});
        try {
          const receipt = input.purpose === "replyUsage" ? input.receipt : undefined;
          if (input.purpose === "replyUsage" && !validID(receipt)) return json(400, {});
          return json(200, { rows: await readUsage(env.CHATNEST_USAGE_SOCKET, input.purpose !== "usage", receipt) });
        } catch { return json(503, {}); }
      }
      if (input?.purpose === "savedMemories") {
        if (!memories || !models.some(m => m.gatewayMemory)) return json(404,{});
        try {
          const rows = await savedMemories(memories);
          return json(200, { memories: rows.map(({text}) => text) });
        } catch { return json(503, {}); }
      }
      if (input?.purpose === "preferences")
        return preferences ? preferences.handle(input, json) : json(404, {});
      if (input?.purpose === "resume" || input?.purpose === "cancel") {
        const existing = jobs.get(input.streamId);
        if (!existing) return json(404, {});
        if (input.purpose === "cancel") {
          existing.abort?.abort();
          existing.remove();
          return json(200, {});
        }
        handedOff = true;
        return existing.attach(res, input.cursor);
      }
      const model = models.find((m) => m.id === input?.model);
      if (!model) return json(400, {});
      if (input.purpose === "title") {
        if (!model.titleURL) return json(404, {});
        if (titling >= 2) return json(429, {});
        const { user, assistant } = input;
        if (![user, assistant].every(s => typeof s === "string" && s.trim() && s.length <= 8192))
          return json(400, {});
        // Title work runs after the reply, outside the model stream and memory pipeline.
        titling++;
        try {
          const response = await fetch(model.titleURL, {
            method: "POST", redirect: "error",
            signal: AbortSignal.any([abort.signal, AbortSignal.timeout(15000)]),
            headers: { "Content-Type": "application/json", ...(model.key && { Authorization: "Bearer " + model.key }) },
            body: JSON.stringify({ user, assistant }),
          });
          if (!response.ok) {
            await response.body?.cancel();
            return json(502, {});
          }
          const { title } = await response.json();
          if (typeof title !== "string" || !title.trim() || title.length > 96 || /[\r\n]/.test(title))
            return json(502, {});
          return json(200, { title: title.trim() });
        } catch {
          return json(502, {});
        } finally {
          titling--;
        }
      }
      if (active >= 4) return json(429, {});
      if (input.streamId != null) {
        if (!validID(input.streamId)) return json(400, {});
        if (jobs.has(input.streamId)) return json(409, {});
        if (jobs.size >= 12) {
          const oldest = Array.from(jobs.values()).find(x => x.done);
          if (!oldest) return json(429, {});
          oldest.remove();
        }
        job = new Replay(jobs, input.streamId, abort);
        job.attach(res, 0);
      } else {
        res.writeHead(200, {
          "Content-Type": "application/x-ndjson; charset=utf-8",
          "X-Accel-Buffering": "no",
        });
      }
      generating = true;
      active++;
      emit({ type: "status", text: "正在思考" });
      delete input.projectSources;
      // The saved-memory feed is for display only. The gateway handles cross-chat recall.
      preferences?.apply(input);
      // One receipt per generation, shared by its tool rounds and preserved by Replay.
      const receipt = model.gatewayMemory && env.CHATNEST_USAGE_SOCKET && token ? randomUUID() : undefined;
      if (receipt) emit({ type: "usageReceipt", receipt });
      await run(input, receipt ? { ...model, receipt } : model, emit, abort.signal);
      emit({ type: "done" });
    } catch (error) {
      emit({
        type: "error",
        text:
          error instanceof Notice
            ? error.message
            : abort.signal.aborted
              ? "生成超时，请重试。"
              : "连接模型失败，请检查服务和模型名称。",
      });
    } finally {
      clearTimeout(timer);
      abort.abort();
      if (reading) receiving--;
      if (generating) active--;
      if (job) job.finish();
      else if (!handedOff) res.end();
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const port = Number(process.env.CHATNEST_PORT || 8787);
  const app = server();
  app.listen(port, "127.0.0.1", () => console.log("ChatNest UI  http://127.0.0.1:" + app.address().port));
}
