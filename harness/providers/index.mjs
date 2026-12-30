import { imageIntent, generateImage } from "./image.mjs";
import { SearchActivity, placeCitations, pageURL } from "./search.mjs";
import { connect } from "./stream.mjs";
import { definitions, runTool } from "../tools/local.mjs";
import { buildContext, Notice } from "../context.mjs";

function request(model, context, messages, tools) {
  const { system, effort, web } = context;
  const reasoning = model.efforts?.[effort];
  if (model.protocol === "responses") {
    return {
      instructions: system,
      input: messages,
      store: false,
      include: ["reasoning.encrypted_content", ...(web && context.activity ? ["web_search_call.action.sources"] : [])],
      ...(reasoning && { reasoning: { effort: reasoning } }),
      tools: [
        ...tools.map((t) => ({ type: "function", ...t, strict: true })),
        ...(web ? [{ type: "web_search" }] : []),
      ],
    };
  }
  return {
    messages: [{ role: "system", content: system }, ...messages],
    ...(tools.length && { tools: tools.map((t) => ({ type: "function", function: t })) }),
    ...(model.protocol === "ollama"
      ? {
          ...(reasoning !== undefined
            ? { think: reasoning }
            : /^qwen3:/.test(model.id)
              ? { think: true }
              : {}),
          options: { num_ctx: model.window },
        }
      : reasoning
        ? { reasoning_effort: reasoning }
        : {}),
  };
}

export async function run(input, model, emit, signal) {
  const context = buildContext(input, model);
  const conversation = model.gatewayMemory ? "chatnest:" + input.mode + ":" + input.conversation.toLowerCase() : undefined;
  const intent = imageIntent(input, model);
  if (intent) return generateImage(context, model, emit, signal, conversation, intent);
  context.activity = input.activity === true && context.web;
  const activity = context.activity ? new SearchActivity(emit) : null;
  const messages = [...context.history];
  const tools = model.tools ? definitions(context.memory) : [];
  const sources = new Set();
  let written = 0;
  function send(text) {
    if (!text || typeof text !== "string") return;
    written += text.length;
    if (written > 128000) throw new Notice("本次输出已达长度上限。");
    emit({ type: "delta", text });
  }
  for (let turn = 0; turn < 5; turn++) {
    let calls = [],
      answer = "",
      completed = false;
    const parts = [];
    activity?.commentary.clear();
    const stream = await connect(model, request(model, context, messages, tools), signal, conversation);
    for await (const event of stream) {
      if (event.error || ["error", "response.failed", "response.incomplete"].includes(event.type))
        throw new Notice("生成未完成，请检查模型配置或缩短对话。");
      let text;
      if (model.protocol === "responses") {
        if (event.type === "response.output_text.delta" || event.type === "response.refusal.delta")
          text = event.delta;
        if (activity && event.type === "response.output_item.added" && event.item?.type === "message" &&
            event.item.phase === "commentary") {
          activity.commentary.add(event.item.id ?? event.output_index);
          if (activity.preface) activity.note("\n\n");
        }
        if (activity && text && activity.commentary.has(event.item_id ?? event.output_index)) {
          activity.note(text);
          continue;
        }
        if (event.type === "response.web_search_call.in_progress" ||
            (activity && event.type === "response.output_item.added" && event.item?.type === "web_search_call")) {
          if (activity) {
            activity.start(answer);
            answer = "";
          } else emit({ type: "status", text: "正在搜索" });
        }
        if (activity && event.type === "response.output_item.done" && event.item) {
          if (event.item.type === "web_search_call" && !activity.searching) {
            activity.start(answer);
            answer = "";
          }
          activity.collect(event.item);
        }
        if (event.type === "response.completed") {
          for (const item of event.response.output) {
            messages.push(item);
            activity?.collect(item);
            if (item.type === "function_call") calls.push(item);
            if (item.type === "message")
              for (const part of item.content) {
                if (item.phase !== "commentary") parts.push(part);
                for (const a of part.annotations ?? []) {
                  if (a.type === "url_citation" && pageURL(a.url)) sources.add(a.url);
                }
              }
          }
          completed = true;
        }
      } else if (model.protocol === "ollama") {
        text = event.message?.content;
        for (const call of event.message?.tool_calls ?? []) calls.push(call.function);
        completed = event.done && event.done_reason !== "length";
        if (event.done && !completed) throw new Notice("生成达到模型长度限制。");
      } else {
        const choice = event.choices?.[0];
        const delta = choice?.delta;
        text = delta?.content;
        for (const part of delta?.tool_calls ?? []) {
          if (!Number.isInteger(part.index) || part.index < 0 || part.index > 7)
            throw new Notice("工具请求超限。");
          const call = (calls[part.index] ??= { id: "", name: "", arguments: "" });
          call.id += part.id ?? "";
          call.name += part.function?.name ?? "";
          call.arguments += part.function?.arguments ?? "";
        }
        if (choice?.finish_reason) completed = ["stop", "tool_calls"].includes(choice.finish_reason);
      }
      if (text) {
        send(text);
        answer += text;
      }
    }
    if (!completed) throw new Notice("模型流意外中断，可以点按重试。");
    if (!calls.length) {
      if (!answer && activity?.preface && !activity.searching) {
        emit({ type: "clearActivity" });
        send(activity.preface);
        return;
      }
      if (activity && answer) {
        const annotated = placeCitations(answer, parts);
        if (annotated !== answer) {
          answer = annotated;
          emit({ type: "annotated", text: answer });
        }
      }
      if (!answer) throw new Notice("模型没有返回可显示的文字。");
      const links = [...sources].filter((url) => !answer.includes(url)).slice(0, 12);
      if (links.length) send(activity
        ? "\n\n" + links.map(url => "([" + pageURL(url).hostname + "](" + url + "))").join(" ")
        : "\n\n来源\n" + links.join("\n"));
      return;
    }
    if (!tools.length || calls.length > 8 || turn === 4) throw new Notice("工具调用已达限制。");
    if (answer && activity?.searching) activity.start(answer);
    else if (answer) send("\n\n");
    if (model.protocol !== "responses")
      messages.push({
        role: "assistant",
        content: answer,
        tool_calls: calls.map(({ id, name, arguments: args }) => ({
          id,
          type: "function",
          function: { name, arguments: args },
        })),
      });
    for (const call of calls) {
      signal.throwIfAborted();
      if (!call || !tools.some((t) => t.name === call.name)) throw new Notice("模型请求了未启用的工具。");
      emit({ type: "status", text: call.name === "current_time" ? "正在核对时间" : "正在查找记忆" });
      const output = JSON.stringify(runTool(call, context.memory));
      messages.push(
        model.protocol === "responses"
          ? { type: "function_call_output", call_id: call.call_id, output }
          : {
              role: "tool",
              content: output,
              ...(call.id ? { tool_call_id: call.id } : { tool_name: call.name }),
            },
      );
    }
  }
}
