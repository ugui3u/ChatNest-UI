export function definitions(memory) {
  const list = [
    {
      name: "current_time",
      description: "读取当前 UTC 时间。",
      parameters: {
        type: "object",
        properties: {},
        required: [],
        additionalProperties: false,
      },
    },
  ];
  if (memory.length)
    list.push({
      name: "memory_search",
      description: "用具体的名词查询用户授权的记忆。",
      parameters: {
        type: "object",
        properties: { query: { type: "string" } },
        required: ["query"],
        additionalProperties: false,
      },
    });
  return list;
}

import { recall } from "../context.mjs";
export function runTool(call, memory) {
  if (call.name === "current_time") return { utc: new Date().toISOString() };
  if (call.name === "memory_search" && memory.length) {
    try {
      const args = typeof call.arguments === "string" ? JSON.parse(call.arguments) : call.arguments;
      if (typeof args.query === "string" && args.query.length <= 120)
        return { notes: recall(memory, args.query) };
    } catch {}
  }
  return { error: "工具不可用或参数无效。" };
}
