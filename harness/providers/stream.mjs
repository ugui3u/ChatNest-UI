import { Notice } from "../context.mjs";

export async function* frames(body, ndjson = false) {
  let buffer = "",
    parts = [];
  for await (const chunk of body.pipeThrough(new TextDecoderStream())) {
    buffer += chunk;
    const lines = buffer.split("\n");
    buffer = lines.pop();
    for (const raw of lines) {
      const line = raw.replace(/\r$/, "");
      if (ndjson) {
        if (line.trim()) yield JSON.parse(line);
      } else if (line.startsWith("data:")) parts.push(line.slice(5).trimStart());
      else if (!line && parts.length) {
        const payload = parts.join("\n");
        parts = [];
        if (payload === "[DONE]") return;
        yield JSON.parse(payload);
      }
    }
    if (buffer.length > 4_000_000 || parts.length > 10000) throw new Notice("模型返回的单个事件过大。");
  }
  if (ndjson && buffer.trim()) yield JSON.parse(buffer);
}

export async function connect(model, payload, signal, conversation) {
  const path = { ollama: "/api/chat", responses: "/responses", chat: "/chat/completions" }[model.protocol];
  const headers = { "Content-Type": "application/json" };
  if (conversation) headers["X-Conversation-ID"] = conversation;
  if (conversation && model.receipt) headers["X-ChatNest-Usage-ID"] = model.receipt;
  if (model.key) headers.Authorization = "Bearer " + model.key;
  const response = await fetch(model.base + path, {
    method: "POST",
    redirect: "error",
    headers,
    signal,
    body: JSON.stringify({ ...payload, model: model.id, stream: true }),
  });
  if (!response.ok || !response.body) {
    await response.body?.cancel();
    const msg = {
      401: "请检查服务器上的模型密钥。",
      403: "当前模型没有访问权限。",
      404: "请检查模型名称和接口地址。",
      429: "模型请求过于频繁或额度不足。",
      400: "模型不支持当前请求，请检查工具和推理设置。",
    }[response.status];
    throw new Notice(msg || "模型服务返回错误 (" + response.status + ")。");
  }
  return frames(response.body, model.protocol === "ollama");
}
