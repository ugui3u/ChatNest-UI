import { Notice } from "../context.mjs";
import { connect } from "./stream.mjs";

// Only an explicit command forces an image. For conversational requests the
// model can clarify, decline, or answer in text, without a second paid request.
export function imageIntent(input, model) {
  if (input.mode !== "chat" || !input.imageGeneration) return;
  const text = input.messages.at(-1).text.trim();
  const cmd = /^\/(?:画图|生图|image)(?:\s|[：:]|$)/i.exec(text);
  if (cmd && !text.slice(cmd[0].length).trim()) throw new Notice("请在画图指令后描述要生成的图片。");
  if (cmd && !model.imageGeneration) throw new Notice("当前模型未开启图像生成。");
  if (!model.imageGeneration) return;
  if (cmd) return "required";
  if (/不要(?:画|生成|生图)|别(?:画|生成|生图)|不用(?:画|生成|生图)|仅讨论|不要调用/.test(text)) return;
  if (/(?:画一[张幅只个条朵匹]|画个|画张|画幅|帮我画|给我画|绘制|生张图|(?:生成|创作|做|设计|制作|绘制|画).{0,30}(?:图像|插图|图片|插画|头像|壁纸|海报|封面|照片|幅画|张图|配图|漫画|风景画|表情包|logo)|^(?:请)?生图|\bdraw\b|\b(?:create|generate|make)\b.{0,45}\b(?:picture|image|illustration|photo|poster|logo)\b)/iu.test(text)) return "auto";
}

export async function generateImage(context, model, emit, signal, conversation, intent) {
  const payload = {
    input:context.history, store:false,
    instructions: context.system + "\n本轮可以使用 image_generation。用户明确要求实际作画时生成一张图，不要用文字描述冒充成图。仅咨询时直接回答。不要将无关的私人信息加入画面。",
    tools:[{type:"image_generation",quality:"medium",output_format:"jpeg"}],
    ...(intent === "required" && {tool_choice:{type:"image_generation"}}),
    ...(model.efforts && {reasoning:{effort:model.efforts[context.effort]}}),
  };
  const events = await connect(model,payload,signal,conversation);
  let started=false, image, caption="", preface="";
  const update = () => emit({type:"activity",text:preface.slice(0,12000),sites:[],generatingImage:started});
  const start = () => { if (!started) { started=true; update(); } };
  function collect(item) {
    if (item?.type !== "image_generation_call" || !item.result) return;
    if (image && item.result !== image) throw new Notice("本次返回多张图片，请一次只生成一张。");
    image = item.result;
  }
  for await (const e of events) {
    if (e.error || ["error","response.failed","response.incomplete"].includes(e.type))
      throw new Notice("本次图像请求未完成，请检查提示或稍后重试。");
    if (e.type === "response.image_generation_call.in_progress" || e.type === "response.image_generation_call.generating" ||
        (e.type === "response.output_item.added" && e.item?.type === "image_generation_call")) start();
    if (e.type === "response.output_item.done") {
      collect(e.item);
      if (e.item?.type === "message" && e.item.phase === "commentary") {
        preface += (e.item.content ?? []).map(p=>p.text ?? "").join("");
        update();
      }
    }
    if (e.type !== "response.completed") continue;
    for (const item of e.response.output) {
      collect(item);
      if (item.type === "message" && item.phase !== "commentary")
        caption += (item.content ?? []).map(p=>p.text ?? p.refusal ?? "").join("");
    }
    caption = caption.trim().slice(0,128000);
    if (!image) {
      if (started || !caption) throw new Notice("模型未返回图片，请换个描述或稍后再试。");
      emit({type:"delta", text:caption});
      return;
    }
    if (typeof image !== "string" || image.length > 1799900 || !/^\/9j\/[A-Za-z0-9+/]+={0,2}$/.test(image) ||
        !Buffer.from(image,"base64").subarray(-2).equals(Buffer.from([255,217])))
      throw new Notice("图片无效或超出本机接收上限，请尝试更小的尺寸。");
    start();
    emit({type:"image", photo:"data:image/jpeg;base64,"+image, text:caption || "已生成图像。"});
    return;
  }
  throw new Notice("图像生成连接中断。");
}
