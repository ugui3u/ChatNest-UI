"use strict";
// Only the self-hosted server inserts the meta tag. Public Pages stays offline.
const live = document.querySelector('meta[name="chatnest-harness"]')?.content;
const conversationKey = "chatnest.conversations.v1";
let accessToken = "",
  models = [],
  liveJob = null;
let vault, storageBlocked = false;
function openVault() {
  return vault ??= new Promise((resolve, reject) => {
    const req = indexedDB.open("ChatNest-local", 1);
    req.onupgradeneeded = () => req.result.createObjectStore("sessions");
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}
async function readVault(key) {
  const db = await openVault();
  return new Promise((resolve, reject) => {
    const req = db.transaction("sessions").objectStore("sessions").get(key);
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}
async function writeVault(value) {
  const db = await openVault();
  return new Promise((resolve, reject) => {
    const tx = db.transaction("sessions","readwrite");
    const store = tx.objectStore("sessions");
    const today = new Date().toISOString().slice(0,10);
    const previous = store.get("current");
    previous.onsuccess = () => {
      const old = previous.result;
      if (old && old.day !== today) store.put(old,"backup");
      if (!old && value.chats.length) store.put({day:today,value},"backup");
      store.put({day:today,value},"current");
    };
    tx.oncomplete = resolve;
    tx.onabort = () => reject(tx.error);
  });
}
function chatArchive() {
  const clean = t => ({
    projectKey:t.projectKey, conversation: t.conversation, backupId: t.backupId ??= crypto.randomUUID(),
    title:t.title, branch:t.branch, pinned:t.pinned, archived:t.archived, updated:t.updated,
    rows:t.rows.filter(m => m.text || m.quote).map(({ user,text,quote,activity,attachment,sentAt,modelID,imageDemo }) => ({ user,text,quote,activity,attachment,sentAt,modelID,imageDemo }))
  });
  return {chats:threads.filter(t => t.rows.length).map(clean),kernel:clean(kernel)};
}
function persistChats() {
  if (!live || storageBlocked) return;
  const value = chatArchive();
  writeVault(value).then(() => {
    localStorage.removeItem(conversationKey);
  }).catch(() => {
    try { localStorage.setItem(conversationKey,JSON.stringify(value)); }
    catch { toast("本机空间不足，请立即导出备份"); }
  });
}
function mergeArchive(saved) {
  const rows = t => t.rows.map(m => {
    const row = message(m.user === true, String(m.text), String(m.quote || ""));
    if (typeof m.modelID === "string") row.modelID = m.modelID;
    if (Number.isFinite(m.sentAt)) row.sentAt = m.sentAt;
    if (row.user && m.imageDemo === true) row.imageDemo = true;
    const a = m.attachment;
    if (a && typeof a.name === "string") {
      if (typeof a.photo === "string" && /^data:image\/jpeg;base64,[A-Za-z0-9+/]+=*$/.test(a.photo))
        row.attachment = {name:a.name,photo:a.photo};
      else if (row.user && typeof a.text === "string") row.attachment = {name:a.name,text:a.text};
    }
    if (!row.user && Array.isArray(m.activity?.sites) && m.activity.sites.every(s=>typeof s==="string") &&
        typeof m.activity.text === "string") row.activity = m.activity;
    return row;
  });
  const ids = new Set(threads.flatMap(t=>[t.backupId,t.conversation]).filter(Boolean));
  const added = [];
  for (const old of saved.chats) {
    if ((old.backupId && ids.has(old.backupId)) || (old.conversation && ids.has(old.conversation))) continue;
    const t = thread(String(old.title), rows(old));
    t.conversation = old.conversation;
    if (typeof old.projectKey === "string") t.projectKey=old.projectKey;
    if (typeof old.branch?.parent === "string" && Number.isInteger(old.branch.count)
        && old.branch.count > 0 && old.branch.count <= t.rows.length) {
      t.branch = {parent:old.branch.parent, count:old.branch.count, title:String(old.branch.title)};
    }
    t.backupId = old.backupId || crypto.randomUUID();
    ids.add(t.backupId);
    if (t.conversation) ids.add(t.conversation);
    t.updated = new Date(old.updated);
    t.pinned = !!old.pinned;
    t.archived = !!old.archived;
    added.push(t);
  }
  if (!kernel.rows.length) {
    kernel.rows = rows(saved.kernel);
    kernel.conversation = saved.kernel.conversation;
    kernel.backupId = saved.kernel.backupId;
  }
  threads.push(...added);
  return added.length;
}
async function restoreChats() {
  if (!live) return;
  threads = [current];
  kernel.rows = [];
  try {
    const legacy = localStorage.getItem(conversationKey);
    const saved = legacy ? JSON.parse(legacy) : (await readVault("current"))?.value;
    if (saved) mergeArchive(saved);
  } catch {
    storageBlocked = true;
    toast("读取失败，已暂停写入保护原记录。请先导出备份。");
  }
}
function exportChats() {
  const blob = new Blob([JSON.stringify(chatArchive())], {type:"application/json"});
  const a = document.createElement("a");
  a.download = "ChatNest-Web-" + new Date().toISOString().slice(0,10) + ".json";
  a.href = URL.createObjectURL(blob);
  a.click();
  setTimeout(()=>URL.revokeObjectURL(a.href),30000);
}
async function recoverChats(file) {
  try {
    const saved = file ? JSON.parse(await file.text()) : (await readVault("backup"))?.value;
    if (!saved) return toast("暂无快照");
    if (liveJob || storageBlocked) return toast("请确认存储可用并等待回复结束");
    const count = mergeArchive(saved);
    persistChats();
    toast("补回 " + count + " 个窗口");
  } catch { toast("无法读取网页备份"); }
}
async function api(path, data, signal) {
  const res = await fetch("/api/" + path, {
    method: "POST",
    signal,
    redirect: "error",
    credentials: "omit",
    headers: {
      "Content-Type": "application/json",
      "X-ChatNest": "1",
      ...(accessToken ? { Authorization: "Bearer " + accessToken } : {}),
    },
    body: JSON.stringify(data),
  });
  if (!res.ok)
    throw Object.assign(Error(
      { 401: "请在设置的模型服务中输入访问令牌", 429: "服务繁忙，请稍后重试", 413: "会话过长，请新建聊天" }[
        res.status
      ] || "连接失败，请检查模型服务",
    ),{status:res.status});
  return res;
}
async function loadModels() {
  try {
    const { models: options } = await (await api("config", {}, AbortSignal.timeout(10000))).json();
    models = options;
    model = (models.find((m) => m.id === prefs.model) || models[0]).id;
    if (selectedModel()?.cloudPreferences) await syncCloud();
    if (pages.hidden) drawComposer();
    if (stack.at(-1)?.key === "connection") renderPage(true);
  } catch (e) {
    toast(e.message);
  }
}
function selectedModel() {
  return models.find((m) => m.id === model);
}
function requestData(c) {
  const isKernel = c === kernel;
  const gateway = selectedModel()?.gatewayMemory;
  if (gateway && !c.conversation) {
    c.conversation = crypto.randomUUID();
    persistChats();
  }
  let remaining = 3400000;
  return {
    model,
    ...(gateway && { conversation: c.conversation }),
    ...(!isKernel && c.projectKey && {projectKey:c.projectKey}),
    ...(selectedModel()?.cloudPreferences && { preferenceThread: preferenceThread(c) }),
    mode: isKernel ? "kernel" : "chat",
    effort: level,
    search: !!prefs.webSearch,
    activity: true,
    imageGeneration: !isKernel,
    messages: c.rows
      .filter(m => !m.activity?.demo && !m.imageDemo && !(m.user && m.text === "/search-demo"))
      .slice(gateway ? 0 : -60)
      .reverse().map((m, index) => {
        const row = {role: m.user ? "user" : "assistant", text:m.text || (m.quote ? "请解释这段引用。" : ""), quote:m.quote};
        const a = m.user ? m.attachment : null;
        if (a) {
          const size = a.photo?.length ?? new TextEncoder().encode(a.text).length;
          if (selectedModel()?.attachments && size <= remaining) {
            row.attachment = a;
            remaining -= size;
          } else if (index === 0) throw Error("此模型不支持该附件");
          else row.text += "（历史附件未重发）";
        }
        return row;
      }).reverse(),
    profile: {
      name: isKernel ? prefs.name : "ChatNest",
      nickname: prefs.nickname,
      tone: isKernel ? "默认" : prefs.tone,
      sliders: isKernel ? undefined : prefs.sliders,
      instructions: prefs.instructions[0],
      assistantInstructions: isKernel ? prefs.instructions[1] : undefined,
    },
    notes: prefs.memory
      ? prefs.notes
          .filter((n) => !n.health)
          .slice(0, 100)
          .map((n) => n.text)
      : [],
  };
}
function cancelLive() {
  if (!liveJob) return;
  liveJob.controller.abort();
  if (liveJob.streamId) void api("chat",{purpose:"cancel",streamId:liveJob.streamId},
    AbortSignal.timeout(5000)).catch(()=>{});
  const c = liveJob.thread;
  liveJob = job = null;
  c.waiting = false;
  c.activity = null;
  if (c.rows.length) c.rows.at(-1).writing = false;
  persistChats();
  drawMessages();
  syncComposer();
  checkJump();
}
async function* chatEvents(data, task) {
  const signal = task.controller.signal;
  const streamId = selectedModel()?.resumable ? crypto.randomUUID() : null;
  if (streamId) task.streamId = data.streamId = streamId;
  let cursor = 0;
  for (let attempt = 0; ; attempt++) {
    try {
      const response = await api("chat", attempt ? {purpose:"resume",streamId,cursor} : data, signal);
      let buffer = "";
      for await (const chunk of response.body.pipeThrough(new TextDecoderStream())) {
        const lines = (buffer + chunk).split("\n");
        buffer = lines.pop();
        for (const line of lines) {
          if (!line) continue;
          const event = JSON.parse(line);
          cursor++;
          yield event;
          if (event.type === "done") return;
        }
      }
    } catch (error) {
      if (signal.aborted || error.status) throw error;
    }
    if (!streamId || attempt >= 12) throw Error("连接中断，请检查网络");
    if (!attempt) yield {type:"status",text:"正在恢复连接"};
    await wait(Math.min((attempt + 1) * 600, 5000));
    signal.throwIfAborted();
  }
}
// Reparse visible Markdown, retaining the age of each reveal batch across DOM updates.
function paintStream(target, text, trail) {
  const now = performance.now();
  const html = markdown(text.replace(/\(\[[^\]\n]*(?:\]\([^\n]*?)?$/, match => match.includes("))") ? match : ""), true);
  target.innerHTML = html;
  if (reduced.matches) return;
  const walker = document.createTreeWalker(target, NodeFilter.SHOW_TEXT);
  const nodes = [];
  let length = 0;
  while (walker.nextNode()) {
    const node = walker.currentNode;
    if (node.parentElement.closest("a, label")) continue;
    nodes.push([node,length]);
    length += node.length;
  }
  trail.batches = trail.batches.filter(b => now - b.at < 440 && b.from < length);
  if (length > trail.length) trail.batches.push({from:trail.length,at:now});
  trail.length = length;
  for (const [node, start] of nodes) {
    const batches = trail.batches.filter(b => b.from < start + node.length);
    if (!batches.length) continue;
    const fragment = document.createDocumentFragment();
    let i = 0;
    for (const [j,b] of batches.entries()) {
      const from = Math.max(0,b.from - start), to = (batches[j+1]?.from ?? length) - start;
      if (to <= 0) continue;
      if (from > i) fragment.append(node.data.slice(i,from));
      const span = document.createElement("span");
      span.className = "appear";
      span.style.animationDelay = (b.at-now) + "ms";
      span.textContent = node.data.slice(from,to);
      fragment.append(span);
      i = to;
    }
    node.replaceWith(fragment);
  }
}

async function titleFirstExchange(c) {
  if (!c.pendingTitle || c.rows.length !== 2 || c === kernel) return;
  const model = c.pendingTitle;
  try {
    const data = { purpose: "title", model,
      user: Array.from(c.rows[0].text).slice(0, 1600).join(""),
      assistant: Array.from(c.rows[1].text).slice(0, 1600).join("") };
    const { title } = await (await api("chat", data, AbortSignal.timeout(20000))).json();
    if (c.pendingTitle !== model || !threads.includes(c) || typeof title !== "string" || !title.trim()) return;
    c.title = title.trim();
    persistChats();
    if (!drawer.hidden) drawDrawer();
  } catch {
    // Keep the local preview when title generation is unavailable.
  } finally {
    delete c.pendingTitle;
  }
}

async function streamChat(c, searchOnce = false) {
  const task = (liveJob = job = { thread: c, controller: new AbortController() });
  const start = performance.now();
  c.failed = false;
  c.waiting = true;
  c.progress = "正在思考";
  c.activity = null;
  c.folds = {};
  follow = true;
  messages.style.minHeight = "";
  setCompact();
  drawMessages();
  header();
  syncComposer();
  function alignUser() {
    if (liveJob !== task || c === kernel || !c.waiting) return;
    layout();
    const anchor = all(".user",messages).at(-1);
    const css = getComputedStyle(feed);
    const top = parseFloat(css.paddingTop);
    if (!anchor) return;
    const offset = anchor.offsetTop - top;
    const visible = feed.clientHeight - top - parseFloat(css.paddingBottom);
    messages.style.minHeight = Math.max(0,visible + offset) + "px";
    if (follow) feed.scrollTop = offset;
  }
  alignUser();
  setTimeout(alignUser, 330);
  toEnd(false);
  persistChats();
  const preview = c !== kernel && c.rows.at(-1).imageDemo === true;
  const demo = preview || c.rows.at(-1).text === "/search-demo";
  const timer = startRotation(c);
  let reply, target, trail = {length:0,batches:[]}, intro = {length:0,batches:[]};
  try {
    if (!demo && !models.length) throw Error("请先在设置中连接模型服务");
    if (!demo && selectedModel()?.cloudPreferences && (prefs.pendingCloud || cloudConflict)) throw Error("设置尚未同步，请同步后重试。");
    const source = preview ? imageDemo(task.controller.signal) : demo ? searchDemo() : chatEvents({ ...requestData(c), ...(searchOnce && { search:true }) }, task);
    for await (const e of source) {
      if (liveJob !== task) return;
      if (e.type === "error") throw Error(e.text);
      if (e.type === "status" && !reply) {
        c.progress = e.text;
        drawMessages();
      }
      if (e.type === "clearActivity") c.activity = null;
      if (e.type === "activity") {
        if (reply && e.reset) {
          c.rows.pop();
          reply = target = undefined;
          c.waiting = true;
          trail = {length:0,batches:[]};
          syncComposer();
        }
        const next = { text:e.text || "",sites:e.sites || [],searching:!!e.searching,demo:e.demo,
          generatingImage:e.generatingImage === true, imagePreview:preview && e.imagePreview };
        if (reply) {
          next.seconds = reply.activity?.seconds ?? Math.max(1,Math.round((performance.now()-start)/1000));
          reply.activity = next;
          const node = target.parentElement.closest(".answer") || messages.lastElementChild;
          const trace = node.querySelector(".trace");
          const html = searchPanelHTML(next,c.rows.length-1,reply.folds);
          if (trace) trace.outerHTML = html;
          else node.insertAdjacentHTML("afterbegin",html);
        } else {
          c.activity = next;
          drawMessages();
          if (next.imagePreview || next.generatingImage) syncComposer();
          const preface = messages.querySelector(".liveTrace .preface");
          if (preface) paintStream(preface,next.text,intro);
        }
        if (follow) feed.scrollTop = feed.scrollHeight;
      }
      if (e.type === "done" && reply) {
        if (!demo) void titleFirstExchange(c);
        return;
      }
      if (!["delta","annotated","image"].includes(e.type) || !e.text) continue;
      if (!reply) {
        c.waiting = false;
        reply = { ...message(false, ""), writing: true, modelID:model, sentAt:Date.now() };
        if (c.activity) {
          reply.activity = {...c.activity,seconds:Math.max(1,Math.round((performance.now()-start)/1000))};
          c.activity = null;
        }
        if (e.type === "image") {
          if (!isGeneratedJPEG(e.photo)) throw Error("无法读取生成的图片");
          reply.attachment = {name:"生成图像.jpg",photo:e.photo};
        }
        c.rows.push(reply);
        drawMessages();
        syncComposer();
        if (c === kernel) target = messages.lastElementChild.querySelector(".bubble");
        else {
          target = document.createElement("div");
          target.className = "prose";
          messages.lastElementChild.append(target);
        }
      }
      reply.text = e.type === "annotated" ? e.text : reply.text + e.text;
      paintStream(target,reply.text,trail);
      if (follow) feed.scrollTop = feed.scrollHeight;
    }
    throw Error("生成中断");
  } catch (e) {
    if (liveJob === task) {
      c.failed = true;
      c.failure = e.message || "服务连接失败";
    }
  } finally {
    clearInterval(timer);
    if (liveJob === task) {
      if (reply) reply.writing = false;
      liveJob = job = null;
      c.waiting = false;
      c.activity = null;
      persistChats();
      drawMessages();
      syncComposer();
      if (follow) feed.scrollTop = feed.scrollHeight;
    }
  }
}

let cloudHistory = [], cloudConflict, cloudBusy = false, cloudStatus = "";
function cloudValue() {
  const [warmth, enthusiasm, lists, emoji] = prefs.sliders;
  return {
    global:prefs.global ?? "", memoryGuidance:prefs.memoryGuidance ?? "",
    behavior:{chat:prefs.instructions[0],kernel:prefs.instructions[1],tone:prefs.tone,warmth,enthusiasm,lists,emoji},
    presets:Object.fromEntries((prefs.presets ?? []).map(p => [p.name,p.value])),
    projectInfo:prefs.projectInfo ?? {}, projects:prefs.projects ?? {}, bindings:prefs.bindings ?? {},
    enabled:prefs.memory, automatic:prefs.automatic,
  };
}
function acceptCloud(result) {
  const p = result.value;
  if (p) {
    const b = p.behavior;
    Object.assign(prefs, {
      global:p.global, memoryGuidance:p.memoryGuidance ?? "", tone:b.tone, instructions:[b.chat,b.kernel],
      sliders:[b.warmth,b.enthusiasm,b.lists,b.emoji],
      presets:Object.entries(p.presets).map(([name,value])=>({name,value})),
      projectInfo:p.projectInfo ?? {}, projects:p.projects, bindings:p.bindings, memory:p.enabled, automatic:p.automatic,
    });
  }
  prefs.cloudRevision = result.revision;
  prefs.pendingCloud = false;
  cloudHistory = result.versions;
  cloudConflict = null;
  cloudStatus = result.revision ? "已同步 · v"+result.revision : "尚未保存";
  save();
}
async function cloudCall(operation, args={}) {
  return (await api("chat",{purpose:"preferences",operation,...args},AbortSignal.timeout(15000))).json();
}
function changedCloud() {
  if (!selectedModel()?.cloudPreferences) return;
  prefs.pendingCloud = true;
  save();
  syncCloud();
}
async function syncCloud(force=false, version) {
  if (!selectedModel()?.cloudPreferences || cloudBusy || (cloudConflict && !force)) return;
  const token = accessToken;
  const value = cloudValue(), signature = JSON.stringify(value);
  const saving = force || prefs.pendingCloud;
  const revision = cloudConflict?.revision ?? prefs.cloudRevision ?? 0;
  const operation = version ? "restore" : saving ? "save" : "get";
  cloudBusy = true;
  try {
    const result = await cloudCall(operation,{revision,version,value:operation==="save"?value:undefined});
    if (accessToken !== token) return;
    if (JSON.stringify(cloudValue()) !== signature) {
      if (operation !== "get") prefs.cloudRevision = result.revision;
      queueMicrotask(()=>syncCloud());
      return;
    }
    if (operation==="get" && prefs.cloudRevision == null && result.revision &&
        (prefs.instructions.some(Boolean) || prefs.presets?.length || prefs.memory)) {
      cloudConflict = result;
      cloudStatus = "本机已有设置，请选择要保留的版本";
    } else {
      acceptCloud(result);
      if (version) draft = structuredClone(prefs);
    }
  } catch(e) {
    cloudStatus = "未同步 · " + e.message;
    if (e.status === 409 && token === accessToken) {
      cloudConflict = await cloudCall("get").catch(()=>null);
      cloudStatus = "其他设备已修改，请选择要保留的版本";
    }
    toast(cloudStatus);
  } finally {
    cloudBusy = false;
    if (stack.at(-1)?.key === "cloudPrefs" && !pages.querySelector("textarea:focus")) renderPage(true);
  }
}
document.addEventListener("visibilitychange", () => {
  if (!document.hidden && pages.hidden) syncCloud();
});
function preferenceThread(chat) {
  if (!chat.conversation) { chat.conversation = crypto.randomUUID(); persistChats(); }
  return chat.conversation.toLowerCase();
}
