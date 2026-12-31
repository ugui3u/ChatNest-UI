"use strict";
function modelTitle(id) {
  if (id === "gpt-4o") return "GPT-4o";
  if (id === "gpt-5.1") return "GPT-5.1";
  if (id === "gpt-5.6-sol") return "5.6 Sol";
  if (id === "gpt-6.3-astra") return "6.3 Astra";
  return id;
}
const textReply = examples.reply;
const longReply = Array.from(
  { length: 6 },
  (_, i) => "## 观测笔记 · 第" + (i + 1) + "晚\n\n" + textReply,
).join("\n\n");
let serial = 0;
const message = (user, text, quote = "") => ({ user, text, quote });
function thread(title = "新聊天", rows = []) {
  return {
    id: String(++serial),
    title,
    rows,
    draft: "",
    quote: "",
    updated: new Date(),
    archived: false,
    pinned: false,
  };
}
let current = thread(),
  threads = [
    current,
    ...examples.titles.map((title, i) => {
      const t = thread(title);
      if (i === 0) {
        t.rows = [message(true, "第一次看星星，该做哪些准备？"), message(false, textReply)];
        t.pinned = true;
        t.summary = "一起认识星座，根据天气和地点，安排适合周末的观星计划。";
      } else if (i === 1) t.rows = [message(true, "能给我一份完整的观测记录吗？"), message(false, longReply)];
      else if (i === 2)
        t.rows = [
          message(true, "今晚从哪里开始？"),
          message(false, textReply),
          message(true, "接下来呢？", "先在地图上标出观测的位置和方向。"),
          message(false, "等到天色暗下来。\n\n找一颗明亮的星，记下它的位置和颜色，再标好方向。"),
        ];
      else
        t.rows = [
          message(true, "给「" + title + "」想一句简短的开场白。"),
          message(false, "今天，留一点时间，看看身边那些容易被错过的小事。"),
        ];
      return t;
    }),
  ];
const kernel = thread(
  "Kernel",
  examples.kernel.map(([who, text]) => message(who, text)),
);
function effortLevels() {
  if (live ? !selectedModel()?.adjustable : model === "gpt-4o") return [];
  return model === "gpt-5.1" ? ["即时", "低", "中", "高"] : ["即时", "标准", "高", "更高", "深度", "最高"];
}
function effortTitle() {
  const levels = effortLevels();
  return levels[Math.min(level, levels.length - 1)] ?? "自动";
}
let level = 2,
  model = live ? "连接模型" : "6.3 Astra",
  tab = "home",
  projectRoute = null,
  expanded = false,
  follow = true,
  job = null;
const activeChat = () => (tab === "kernel" ? kernel : current);
function inline(text) {
  // Tokenize first, so markup-looking content inside code is always literal.
  const tokens = /(`+)([^\n]*?)\1|\(\[[^\]\n]+\]\(https?:\/\/[^\s]+?\)\)|\[([^\]\n]+)\]\((https?:\/\/[^)\s]+)\)|<MemoryCite\s*\/>|<Cite\s+refs?=[^>]*?\/>|<\/?WritingBlock\b[^>]*>|<br\s*\/?>|<AsyncImage\s+query="([^"]*)"[^>]*?\/>/g;
  let html = "", start = 0;
  for (const match of text.matchAll(tokens)) {
    html += inlineEmphasis(text.slice(start, match.index));
    const [token, ticks, code, label, url, description] = match;
    if (ticks) html += "<code>" + esc(code) + "</code>";
    else if (url) {
      const site = webSite(url);
      html += site ? '<a href="' + esc(site.url) + '" target="_blank" rel="noopener noreferrer">' + inlineEmphasis(label) + '</a>' : esc(token);
    } else if (token.startsWith("([")) {
      const site = webSite(token.slice(token.lastIndexOf("](") + 2, -2));
      html += site ? siteLink(site, "cite") : esc(token);
    } else if (token.startsWith("<br")) html += "<br>";
    else if (token.startsWith("<Cite")) html += "〔引用〕";
    else if (token.startsWith("<MemoryCite")) html += "〔记忆〕";
    else if (description) html += "〔图片：" + esc(description) + "〕";
    start = match.index + token.length;
  }
  return html + inlineEmphasis(text.slice(start));
}
function inlineEmphasis(text) {
  let html = "", start = 0;
  const markers = /\\([*_~\\])|\*\*(.+?)\*\*|__(.+?)__|\*([^*\n]+)\*|~~(.+?)~~/g;
  for (const m of text.matchAll(markers)) {
    const [raw, literal, bold, strong, em, strike] = m;
    html += esc(text.slice(start, m.index));
    start = m.index + raw.length;
    // Match the native delimiter boundary around Chinese punctuation.
    if (bold && ((/^[\p{P}\p{S}]/u.test(bold) && /[\p{L}\p{N}]/u.test(text[m.index - 1] || "")) ||
                 (/[\p{P}\p{S}]$/u.test(bold) && /[\p{L}\p{N}]/u.test(text[start] || "")))) {
      html += esc(raw);
    } else if (literal) html += esc(literal);
    else if (strike) html += "<del>" + esc(strike) + "</del>";
    else if (em) html += "<em>" + esc(em) + "</em>";
    else html += "<strong>" + esc(bold || strong) + "</strong>";
  }
  return html + esc(text.slice(start));
}
function tableCells(line) {
  if (!line.includes("|")) return null;
  let cell = "", pipe = false, trailing = false, ticks = 0;
  const cells = [];
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    trailing = false;
    if (c === "\\" && i + 1 < line.length) {
      if (line[i+1] !== "|") cell += c;
      cell += line[++i];
    } else if (c === "`") {
      const start = i;
      while (line[i+1] === "`") i++;
      const mark = line.slice(start,i+1);
      if (ticks === mark.length) ticks = 0;
      else if (!ticks && line.includes(mark,i+1)) ticks = mark.length;
      cell += mark;
    } else if (c === "|" && !ticks) {
      if (pipe || cell) cells.push(cell.trim());
      cell = "";
      pipe = trailing = true;
    } else cell += c;
  }
  if (!trailing) cells.push(cell.trim());
  return pipe && cells.length ? cells : null;
}
function renderTable(rows, markers) {
  const count = rows.reduce((n,row) => Math.max(n,row.length), 0);
  const aligns = Array.from({length:count}, (_, i) => {
    const mark = markers[i] || "";
    return mark.endsWith(":") ? (mark.startsWith(":") ? "center" : "right") : "left";
  });
  const row = (cells, tag) => "<tr>" + aligns.map((align,i) =>
    "<" + tag + (tag === "th" ? ' scope="col"' : '') + ' style="text-align:' + align + '">' +
    inline(cells[i] || "") + "</" + tag + ">").join("") + "</tr>";
  return '<div class="mdTable" tabindex="0"><table><thead>' + row(rows[0],"th") +
    "</thead><tbody>" + rows.slice(1).map(cells => row(cells,"td")).join("") + "</tbody></table></div>";
}
function markdown(src, streaming = false) {
  const lines = src.replace(/\r\n?/g, "\n").split("\n");
  let html = "", paragraph = [];
  function flush() {
    if (paragraph.length) html += "<p>" + inline(paragraph.join("\n")) + "</p>";
    paragraph = [];
  }
  for (let i = 0; i < lines.length;) {
    const raw = lines[i++], text = raw.trim();
    if (!text) { flush(); continue; }
    if (streaming && text === "|" && i === lines.length) break;
    const fence = text.match(/^(`{3,}|~{3,})(.*)$/);
    if (fence) {
      flush();
      const start = i;
      const end = new RegExp("^" + fence[1][0] + "{" + fence[1].length + ",}$");
      while (i < lines.length && !end.test(lines[i].trim())) i++;
      html += "<pre><label>" + esc(fence[2].trim() || "代码") + btn("copyCode","复制代码","Copy","","",18) +
        "</label><code>" + esc(lines.slice(start,i).join("\n")) + "</code></pre>";
      i++;
      continue;
    }
    const head = tableCells(text);
    if (head) {
      const next = lines[i]?.trim() || "", marks = tableCells(next);
      const ready = marks?.length === head.length && marks.every(c => /^:?-+:?$/.test(c));
      if (ready || (streaming && text.startsWith("|") && i >= lines.length-1 && /^[\s|:-]*$/.test(next))) {
        flush();
        i++;
        const rows = [head];
        while (i < lines.length) {
          const cells = tableCells(lines[i].trim());
          if (!cells) break;
          rows.push(cells);
          i++;
        }
        if (streaming && i === lines.length-1 && lines[i].trim() === "|") i++;
        html += renderTable(rows, ready ? marks : []);
        continue;
      }
    }
    const wrapper = text.includes(">") && text.match(/^<(AppBlock|card|box|row|grid|svg|text)(?=[ >])/);
    if (wrapper) {
      const tag = wrapper[1];
      let depth = 0, end = i-1;
      do {
        const line = lines[end++].trim();
        for (const [element, name] of line.matchAll(/<\/?(AppBlock|card|box|row|grid|svg|text)(?=[ >])[^>]*>/g)) {
          if (tag === name && !element.endsWith("/>")) depth += element.startsWith("</") ? -1 : 1;
        }
      } while (depth > 0 && end < lines.length);
      if (!depth) {
        flush();
        const source = lines.slice(i-1,end).join("\n");
        const appBlock = tag === "AppBlock";
        const labels = source.replace(/\{#each\s+(\[[^\n]+\])\s+as\s+\w+\}/g, (token, value) => {
          try {
            const rows = JSON.parse(value).map(item => Array.isArray(item) && item.every(s=>typeof s==="string")
              ? item.join(" · ") : typeof item === "string" ? item : "");
            return "\n" + rows.join("\n") + "\n";
          } catch { return token; }
        });
        const description = appBlock ? (text.match(/title="([^"]+)"/)?.[1] || "") :
          labels.replace(/<(?:br\s*\/?|\/(?:text|title|caption|row|box|grid-item))>/g,"\n")
            .replace(/<\/?[\w-]+\b[^>]*>/g,"").split("\n").map(v=>v.trim()).filter(v=>v && !/[{}]/.test(v)).join("\n");
        html += '<div class="mdImport">' + esc(description) + '<details><summary>查看' +
          (appBlock ? "应用" : tag === "svg" ? "图形" : "卡片") + '原文</summary><pre>' + esc(source) + '</pre></details></div>';
        i = end;
        continue;
      }
    }
    const title = text.match(/^(#{1,6})\s+(.+)/);
    const bullet = text.match(/^([-*+]|\d+[.)])\s+(.+)/);
    if (/^(-{3,}|_{3,}|\*{3,})$/.test(text)) { flush(); html += "<hr>"; }
    else if (title) { flush(); html += "<h3>" + inline(title[2]) + "</h3>"; }
    else if (text.startsWith(">")) {
      flush();
      const quote = [text.slice(1).trim()];
      while (i < lines.length && lines[i].trim().startsWith(">")) quote.push(lines[i++].trim().slice(1).trim());
      html += "<blockquote>" + inline(quote.join("\n")) + "</blockquote>";
    } else if (bullet) {
      flush();
      const task = bullet[2].match(/^\[([ xX])\]\s+(.*)/);
      const marker = task ? (task[1] === " " ? "☐" : "☑") : bullet[1].length === 1 ? "•" : bullet[1];
      const indent = raw.match(/^\s*/)[0].replace(/\t/g,"    ").length;
      html += '<div class="bullet" style="padding-left:' + indent * 8 + 'px"><b>' + esc(marker) +
        "</b><div>" + inline(task ? task[2] : bullet[2]) + "</div></div>";
    } else paragraph.push(raw);
  }
  flush();
  return html;
}
function plain(src) {
  const el = document.createElement("div");
  el.innerHTML = markdown(src);
  all("pre label, .mdImport details", el).forEach((n) => n.remove());
  all("th, td, .bullet b", el).forEach((cell) => cell.append(" "));
  all("br", el).forEach((br) => br.replaceWith(" "));
  return [...el.children]
    .map((e) => e.textContent)
    .join(" ")
    .replace(/\s+/g, " ")
    .trim();
}
function excerpt(str) {
  return `<span class="excerpt">${icon("Quote", 16)} “${esc(str)}”</span> `;
}
function reactions(m, i) {
  if (i < current.branch?.count) return '<div class="reactions">' +
    btn("copy","复制","Copy","",i,18) + btn("replyMenu","更多操作","DotsHorizontal","",i,18) + "</div>";
  return `<div class="reactions">${btn("copy", "复制", "Copy", "", i, 18)}${btn("feedback", "反馈", m.rating || "Thumbs", "", i, 18)}${btn("speak", "朗读", "Read", "", i, 20)}${btn("share", "分享", "SendOut", "", i, 20)}${btn("replyMenu", "更多操作", "DotsHorizontal", "", i, 18)}</div>`;
}
function attached(a) {
  return a.photo
    ? `<img class="photo" alt="照片预览" src="${a.photo}">`
    : `<span class="file">${icon("FileDocument")}${esc(a.name)}</span>`;
}
function messageTime(sentAt, now = new Date()) {
  if (!Number.isFinite(sentAt)) return "";
  const d = new Date(sentAt);
  if (Number.isNaN(d.getTime())) return "";
  const yesterday = new Date(now);
  yesterday.setDate(now.getDate() - 1);
  const day = d.toDateString() === now.toDateString() ? "今天"
    : d.toDateString() === yesterday.toDateString() ? "昨天"
    : (d.getMonth()+1)+"月"+d.getDate()+"日";
  return day + " " + d.toTimeString().slice(0, 5);
}
function renderMessage(m, i, k = false, previous) {
  const file = m.attachment ? attached(m.attachment) : "";
  const body = (m.quote ? excerpt(m.quote) : "") + esc(m.text);
  const trace = m.activity ? searchPanelHTML(m.activity, i, m.folds) : "";
  if (k && !m.user && (trace || m.writing))
    return '<div>' + trace + '<div class="line friend"><div class="bubble prose">' + markdown(m.text) + '</div></div></div>';
  if (k)
    return `<div class="line ${m.user ? "user" : "friend"}"><div class="bubble" data-hold="copy" data-arg="${i}">${file}${body}</div></div>`;
  if (m.user) {
    const gap = Number.isFinite(previous?.sentAt) && m.sentAt - previous.sentAt >= 3600000;
    const stamp = gap ? messageTime(m.sentAt) : "";
    const divider = stamp ? `<time class="timeDivider">${stamp}</time>` : "";
    return `<div class="line user promptLine">${divider}${file}<div class="bubble" tabindex="0" aria-haspopup="menu" data-hold="promptMenu" data-arg="${i}">${body}</div></div>`;
  }
  return `<article class="answer">${trace}${m.activity?.imagePreview ? imageSkeleton : generatedCard(m.attachment?.photo)}${m.fragment ?? markdown(m.text)}${m.writing ? "" : reactions(m, i)}</article>`;
}
function branchMarker(c, i) {
  if (i + 1 !== c.branch?.count) return "";
  const parent = threads.find(t => t.backupId === c.branch.parent);
  return '<div class="branchMarker">分支自 ' + (parent ? btn("branchSource",parent.title) : esc(c.branch.title)) + '</div>';
}
function forkChat(end) {
  const source = current;
  const t = thread("分支 · " + source.title, structuredClone(source.rows.slice(0, end)));
  t.projectKey = source.projectKey;
  t.branch = {parent: source.backupId ??= crypto.randomUUID(), title: source.title, count: end};
  threads.unshift(t);
  chooseThread(t);
  persistChats();
}
function drawMessages() {
  if (!job) messages.style.minHeight = "";
  const c = activeChat(),
    k = c === kernel;
  welcome.hidden = !!projectRoute || !!c.rows.length || k || tab === "tools";
  if (!welcome.hidden) greet();
  messages.innerHTML =
    c.rows
      .map(
        (m, i) =>
          renderMessage(m, i, k, c.rows[i - 1]) + branchMarker(c, i) +
          (k && m.user && i === c.rows.findLastIndex((x) => x.user)
            ? '<small class="read">已读</small>'
            : ""),
      )
      .join("") +
    (c.waiting && c.activity ? searchPanelHTML(c.activity, -1, c.folds) : c.waiting ? `<div class="thinking">${esc(c.progress || "正在思考")}</div>` : "") +
    (c.waiting && (c.activity?.imagePreview || c.activity?.generatingImage) ? dotPreview : "") +
    (c.failed
      ? btn("retry", c.failure ? c.failure + " 点按重试" : "暂时无法回复，点按重试", "", "blue retry")
      : "");
  const field = $(".imageField",messages);
  if (field) animateImageField(field, c.activity?.imagePreview);
}
function greet() {
  const hour = new Date().getHours();
  const period = hour < 5 ? "晚上好" : hour < 12 ? "早上好" : hour < 18 ? "下午好" : "晚上好";
  $("strong", welcome).textContent = period + (prefs.nickname ? "，" + prefs.nickname : "") + " ✌️";
}
function header() {
  const k = tab === "kernel",
    tools = tab === "tools";
  const right = tools
    ? round("settings", "设置", "SettingsCog")
    : k
      ? round("placeholder", "通话", "Phone")
      : `<div class="headRight glass">${btn("placeholder", "语音", "Voice", "", "", 18)}${current.rows.length ? btn("threadActions", "聊天选项", "DotsHorizontal", "", current.id, 27) : expanded && !projectRoute ? btn("placeholder", "临时聊天", "PrivacyIntern") : ""}</div>`;
  if (projectRoute) {
    const project = spaceInfo(projectRoute.id);
    $("#top").innerHTML = round("returnProject", "返回", "ChevronLeft") +
      '<button class="spaceHead" data-act="returnProject">' + spaceSymbol(project,18) + esc(project.name) + '</button>' + right;
    return;
  }
  $("#top").innerHTML =
    round("drawer", "历史会话", "SidebarMenuMobile", 28) +
    (k
      ? `<button class="profile" data-act="profile">${kernelAvatar()}<b class="glass">${esc(prefs.name)}</b></button>`
      : !tools && current.projectKey && selectedModel()?.cloudPreferences ?
        btn("openSpace",spaceInfo(current.projectKey).name,"","glass spaceHead",current.projectKey) : "") +
    right;
}
function drawTabs() {
  const selected = projectRoute ? "tools" : tab;
  const options = [
    ["home", "首页", "Home", "Start"],
    ["kernel", prefs.name, "Cloud", "CloudOn"],
    ["tools", "更多", "Grid", "GridOn"],
  ];
  if (prefs.pinned) options.splice(2, 0, ["pin", prefs.pinned, art[cards.indexOf(prefs.pinned)]]);
  tabs.innerHTML = options
    .map(([name, label, i, on]) =>
      btn(
        "tab",
        label,
        selected === name ? on : i,
        selected === name ? "chosen" : "",
        name,
        name === "home" && selected !== name ? 28 : 24,
      ),
    )
    .join("");
  updateTabVisibility();
}
function updateTabVisibility() {
  const covered = tab === "home" ? app.classList.contains("keyboard") : expanded;
  tabs.hidden = !prefs.modern || covered;
}
function showTab(next = "home", keepReply = false) {
  cancelMic?.();
  if (next === "pin") return openTool(prefs.pinned);
  hideOverlay();
  hideDrawer();
  searchPanel.hidden = true;
  pages.hidden = true;
  stack = [];
  if (job && next === "home" && tab === "home" && !projectRoute && keepReply !== true) {
    return;
  }
  projectRoute = null;
  if (keepReply !== true && (liveJob || (tab === "home" && job))) stopReply();
  tab = next;
  expanded = false;
  follow = true;
  stage.className = tab;
  stage.inert = false;
  drawer.inert = false;
  feed.hidden = toolsView.hidden = false;
  if (tab === "tools") {
    feed.hidden = true;
    welcome.hidden = true;
    renderTools();
  } else {
    toolsView.hidden = true;
    drawMessages();
  }
  header();
  drawTabs();
  drawComposer();
  layout();
  feed.scrollTop = feed.scrollHeight;
  checkJump();
}
function layout() {
  const top = composer.offsetTop;
  stage.style.setProperty("--dock", stage.offsetHeight - top + "px");
  welcome.style.top = (app.classList.contains("keyboard") ? (top + $("#top").offsetHeight - 46) / 2 : stage.clientHeight / 2) + "px";
  if (tab !== "tools") checkJump();
}
function checkJump() {
  const jump = $("#jump");
  if (!jump) return;
  jump.hidden = feed.scrollHeight - feed.clientHeight - feed.scrollTop < 75;
}
function toEnd(smooth = true) {
  follow = true;
  feed.scrollTo({ top: feed.scrollHeight, behavior: smooth && !reduced.matches ? "smooth" : "instant" });
}
function drawComposer() {
  cancelMic?.();
  if (tab === "tools") return toolComposer();
  const c = activeChat(),
    k = c === kernel;
  composer.className = "glass";
  composer.innerHTML = `<button class="circle glass" aria-label="回到底部" id="jump" data-act="bottom" hidden>${icon("ArrowDown")}</button>
 <div class="context" hidden></div>
 <button class="inlineQuote" hidden data-act="removeQuote" aria-label="移除引用"></button>
 <textarea id="editor" rows="1" autocomplete="off" aria-label="消息" placeholder="${k ? "给 " + esc(prefs.name) + " 发消息" : "有问题，随便问"}"></textarea>
 <div class="bar">${btn("attach", "附件", "PlusLg")}<button class="choose" data-act="effort">${icon("Bolt", 15)} ${esc(modelTitle(model))} <span>${effortTitle()}</span></button><span class="spacer"></span>${btn("dictate", "麦克风", "Mic")}<button id="submit"></button></div>`;
  const field = $("#editor");
  field.value = c.draft;
  field.onfocus = () => {
    if (!expanded) {
      expanded = true;
      syncComposer();
      header();
      drawTabs();
      if (follow) toEnd(false);
    }
  };
  field.oninput = () => {
    c.draft = field.value;
    syncComposer();
  };
  field.onkeydown = (e) => {
    if (cancelMic) return;
    if (e.key === "Backspace" && !e.isComposing && c.quote && !field.selectionEnd) {
      e.preventDefault();
      actions.removeQuote();
      return;
    }
    if (e.key === "Enter" && !e.isComposing && !e.shiftKey && !matchMedia("(pointer:coarse)").matches) {
      e.preventDefault();
      send();
    }
  };
  syncComposer();
}
function syncComposer() {
  const field = $("#editor");
  if (!field) return;
  const c = activeChat(),
    k = c === kernel,
    hasText = !!(c.draft.trim() || c.pending || c.quote);
  if (field.value !== c.draft) field.value = c.draft;
  const busy = liveJob ? true : k ? c.waiting : !!job;
  const submit = $("#submit"),
    ctx = $(".context", composer);
  ctx.hidden = !c.pending;
  ctx.innerHTML = !c.pending ? "" : attached(c.pending) + btn("removeFile", "移除附件", "XCrossed", "", "", 17);
  if (c.quote) expanded = true;
  stage.classList.toggle("expanded", expanded);
  const preview = $(".inlineQuote", composer);
  preview.hidden = !c.quote;
  preview.innerHTML = c.quote ? excerpt(c.quote) : "";
  preview.title = c.quote;
  field.style.textIndent = c.quote ? (preview.offsetWidth + 5) + "px" : "";
  preview.style.top = field.offsetTop + "px";
  field.onscroll = () => { preview.style.visibility = field.scrollTop > 12 ? "hidden" : ""; };
  composer.classList.toggle("hasSend", busy || hasText);
  composer.classList.toggle("waiting", !!busy);
  field.placeholder = c.quote ? "" : busy ? (c.waiting ? "跟进" : "发送消息") : k ? "给 " + prefs.name + " 发消息" : c.rows.length ? "发送消息" : "有问题，随便问";
  if (busy && (c.activity?.generatingImage || c.activity?.imagePreview || c.rows.at(-1)?.activity?.imagePreview)) field.placeholder = "";
  submit.hidden = !busy && !hasText;
  submit.dataset.act = busy ? "stop" : "send";
  submit.disabled = !!(!live && !liveJob && k && busy);
  submit.setAttribute("aria-label", busy ? "停止生成" : "发送");
  submit.innerHTML = icon(busy ? "StopSm" : "ArrowUp", busy ? 19 : 24);
  resizeInput(field);
  layout();
}
function resizeInput(field) {
  const scroll = field.scrollTop;
  field.style.height = "24px";
  if (!expanded) return;
  field.style.height = Math.max(24, Math.min(144, app.clientHeight * 0.35, field.scrollHeight)) + "px";
  // Do not displace a marked range or an edit made in the middle of a draft.
  const atEnd = field.selectionStart === field.value.length;
  field.scrollTop = atEnd ? field.scrollHeight : scroll;
}
function setCompact() {
  if (!expanded || tab === "tools") return;
  $("#editor")?.blur();
  expanded = tab === "home" && !!(activeChat().draft || activeChat().quote);
  drawTabs();
  header();
  syncComposer();
}
function chooseThread(t) {
  if (current !== t && job) stopReply();
  current = t;
  showTab();
}
function newThread() {
  threads = threads.filter((t) => t.rows.length || t.draft || t.quote);
  const t = thread();
  threads.unshift(t);
  chooseThread(t);
}
function send(previewImage = false) {
  const c = activeChat(), text = c.draft.trim() ||
    (live && c.pending ? (c.pending.photo ? "请看看这张图片。" : "请阅读这份文件。") : "");
  if ((!text && !c.pending && !c.quote) || (c === current && job) || c.waiting) return;
  if (live && job) return;
  if (live && c.pending && !selectedModel()?.attachments) return toast("此模型不支持附件");
  if (c === kernel) return sendKernel(text);
  const imageDemo = previewImage === true || text === imageCommand;
  if (!c.rows.length) {
    c.title = [...(text || c.quote)].slice(0, 22).join("");
    if (live && selectedModel()?.autoTitle && text !== "/search-demo" && !imageDemo) c.pendingTitle = model;
  }
  c.rows.push({ ...message(true, text, c.quote), attachment: c.pending, sentAt: Date.now(), imageDemo: imageDemo || undefined });
  c.pending = null;
  c.quote = c.draft = "";
  c.archived = false;
  c.updated = new Date();
  threads = [c, ...threads.filter((t) => t !== c)];
  generate();
}
function stopReply() {
  if (liveJob) return cancelLive();
  if (!job) return;
  job = null;
  current.waiting = false;
  const last = current.rows.at(-1);
  if (last?.writing) {
    last.writing = false;

    if (!last.text) current.rows.pop();
    else {
      // Preserve formatting of visible words when stopping mid-paragraph.
      const shown = messages.lastElementChild.cloneNode(true);
      all("[hidden]", shown).forEach((e) => e.remove());
      all(".appear", shown).forEach((e) => e.replaceWith(e.textContent));
      last.fragment = shown.innerHTML;
    }
  }
  drawMessages();
  syncComposer();
  checkJump();
}
// Keep formatting stable during reveal. Only the newly visible text participates in layout.
function revealPlan(el) {
  const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
  const nodes = [];
  while (walker.nextNode()) nodes.push(walker.currentNode);
  const plan = [];
  for (const n of nodes) {
    const frag = document.createDocumentFragment(),
      chars = [...n.data];
    for (let i = 0; i < chars.length; i += 2) {
      const part = document.createElement("span");
      part.hidden = true;
      part.textContent = chars.slice(i, i + 2).join("");
      frag.append(part);
      plan.push(part);
    }
    n.replaceWith(frag);
  }
  const rules = [];
  for (const block of el.children) {
    const first = $("span[hidden]", block);
    block.hidden = true;
    if (first) {
      first.block = block;
    } else if (block.tagName === "HR") rules.push(block);
  }
  for (const rule of rules) {
    const next = rule.nextElementSibling?.querySelector("span[hidden]");
    if (next) next.rule = rule;
  }
  return plan;
}
async function generate(searchOnce = false) {
  if (live || current.rows.at(-1).text === "/search-demo" || current.rows.at(-1).imageDemo) return streamChat(current, searchOnce);
  const c = current,
    key = (job = {}),
    input = c.rows.at(-1).text;
  messages.style.minHeight = "";
  c.failed = false;
  c.waiting = true;
  setCompact();
  drawMessages();
  header();
  syncComposer();
  follow = true;
  const anchor = all(".user", messages).at(-1);
  const offset = anchor.offsetTop - parseFloat(getComputedStyle(feed).paddingTop);

  // Leave room for the reply even while the keyboard is closing.
  const align = () => {
    if (job !== key || !c.waiting) return;
    layout();
    const css = getComputedStyle(feed);
    const available = feed.clientHeight - parseFloat(css.paddingBottom) - parseFloat(css.paddingTop);
    messages.style.minHeight = Math.max(0, available + offset) + "px";
    feed.scrollTop = offset;
  };
  align();
  setTimeout(() => {
    if (Math.abs(feed.scrollTop - offset) < 40) align();
  }, 360);
  await wait(1500);
  if (job !== key) return;
  c.waiting = false;
  if (input === "/error") {
    job = null;
    c.failed = true;
    drawMessages();
    syncComposer();
    return;
  }
  const template = input === "/long" ? longReply : textReply;
  const m = message(false, "");
  m.modelID = model;
  m.sentAt = Date.now();
  m.writing = true;

  c.rows.push(m);
  drawMessages();
  // Keep unrevealed text out of history search and long-press previews.
  const el = messages.lastElementChild;
  el.innerHTML = markdown(template);
  const parts = revealPlan(el);
  let prev;
  for (const part of parts) {
    if (job !== key) return;
    if (follow && feed.scrollHeight - feed.clientHeight - feed.scrollTop > 34) follow = false;
    if (part.rule) part.rule.hidden = false;
    if (part.closest(".bullet b") && part.parentElement.firstChild === part) m.text += "\n";
    if (part.block) {
      part.block.hidden = false;
      if (prev) m.text += "\n\n";
    }
    part.hidden = false;
    part.className = "appear";
    m.text += part.textContent;
    prev = part;
    if (follow) feed.scrollTop = feed.scrollHeight;
    await wait(65);
  }
  await wait(380);
  if (job !== key) return;
  m.writing = false;
  m.text = template;
  job = null;
  el.innerHTML = markdown(m.text) + reactions(m, c.rows.length - 1);
  syncComposer();
  if (follow) toEnd(false);
}
function effortPanel() {
  if (live && !models.length) return openPage("connection");
  const last = effortLevels().length - 1;
  if (last < 0) return actions.models(null, $(".choose"));
  const bar = () => {
    const s = $("#range");
    $("#level").textContent = effortTitle();
    s.value = Math.min(level, last);
    s.style.setProperty("--steps", last);
    s.style.setProperty("--progress", s.valueAsNumber / last);
    $(".choose span").textContent = effortTitle();
  };
  pop(
    `<section class="effort"><div>${btn("fast", "快速", "Bolt", "blue")}<button data-act="models"><b id="level"></b><span>${esc(modelTitle(model))} ${icon("ChevronRight", 15)}</span></button>${btn("reset", "恢复默认", "ArrowRotateCw")}</div><label class="glass"><input id="range" type="range" min="0" max="${last}" aria-label="推理档位"></label></section>`,
    "effortBack",
  );
  $("#range").oninput = (e) => {
    level = +e.target.value;
    bar();
  };
  bar();
}
Object.assign(actions, {
  tab: (name) => showTab(name),
  dictate: startDictation,
  send,
  stop: stopReply,
  bottom: () => toEnd(),
  new: newThread,
  branch(i) {
    hideOverlay();
    if (!job && current.rows[i]?.user === false) forkChat(+i + 1);
  },
  branchSource() {
    const source = threads.find(t => t.backupId === current.branch?.parent);
    if (!job && source) chooseThread(source);
  },
  searchAgain(i) { actions.retry(i, null, true); },
  retry(i, _, searchOnce = false) {
    hideOverlay();
    if (job) return;
    const c = activeChat();
    const end = i !== "" && i != null ? +i : c.rows.length - (c.rows.at(-1)?.user ? 0 : 1);
    if (!c.rows[end - 1]?.user || c.rows[end]?.user) return;
    if (end + 1 < c.rows.length || end < c.branch?.count) forkChat(end);
    else if (end < c.rows.length) c.rows.pop();
    if (c === kernel) return streamChat(c);
    return generate(searchOnce);
  },
  copyCode: (_, b) => copyText($("code", b.closest("pre")).textContent),
  copy: (i) => copyText(activeChat().rows[i].text),
  share: (i) => share(current.rows[i].text),
  speak(i) {
    if (!window.speechSynthesis) return toast("当前浏览器不支持朗读");
    if (speechSynthesis.speaking) return speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(plain(current.rows[i].text));
    u.lang = "zh-CN";
    speechSynthesis.speak(u);
  },
  feedback(i, b) {
    placeMenu(
      [
        ["有帮助", "ThumbUpFilled", "rate", i + "+"],
        ["没帮助", "ThumbDownFilled", "rate", i + "-"],
      ],
      b,
    );
  },
  rate(x) {
    const m = current.rows[parseInt(x)];
    m.rating = x.endsWith("+") ? "ThumbUpFilled" : "ThumbDownFilled";
    hideOverlay();
    all(".reactions")[current.rows.filter((r, j) => !r.user && j < parseInt(x)).length].querySelector(
      '[data-act="feedback"]',
    ).innerHTML = icon(m.rating, 18);
  },
  promptMenu(i, b) {
    if (!messages.contains(b) || !current.rows[i]?.user) return;
    const row = current.rows[i];
    const rect = b.getBoundingClientRect();
    const options = menu([
      ["复制", "Copy", "promptCopy", i],
      ["选择文本", "SelectText", "promptSelect", i],
      ["分享提示", "Share", "promptShare", i],
    ], messageTime(row.sentAt));
    const observer = new ResizeObserver(position);
    pop(options, "promptOverlay", () => {
      observer.disconnect();
      b.style.visibility = "";
      if (b.isConnected) b.focus({preventScroll:true});
    });
    const panel = overlay.firstElementChild;
    panel.setAttribute("role", "menu");
    all("button", panel).forEach(button => button.setAttribute("role", "menuitem"));
    const preview = b.cloneNode(true);
    preview.removeAttribute("data-hold");
    preview.removeAttribute("tabindex");
    preview.removeAttribute("aria-haspopup");
    preview.setAttribute("aria-hidden", "true");
    overlay.append(preview);
    b.style.visibility = "hidden";
    function position() {
      const bounds = overlay.getBoundingClientRect(), style = getComputedStyle(overlay);
      const min = parseFloat(style.paddingTop), max = bounds.height - parseFloat(style.paddingBottom);
      const space = panel.offsetHeight + 16;
      preview.style.width = Math.min(rect.width * 1.12, bounds.width - 32) + "px";
      preview.style.maxHeight = Math.max(0, max - min - space) + "px";
      const h = preview.offsetHeight;
      const y = rect.top - bounds.top + (rect.height - h) / 2;
      const above = y - min > max - y - h;
      const top = Math.max(min + (above ? space : 0), Math.min(y, max - h - (above ? 0 : space)));
      preview.style.top = top + "px";
      panel.style.top = (above ? top - space : top + h + 16) + "px";
      panel.style.transformOrigin = above ? "bottom right" : "top right";
    }
    position();
    observer.observe(overlay);
    $("button", panel).focus({preventScroll:true});
  },
  promptCopy(i) {
    hideOverlay();
    const row = current.rows[i];
    copyText(row.text || row.quote);
  },
  promptShare(i) {
    hideOverlay();
    const row = current.rows[i];
    share(row.text || row.quote);
  },
  promptSelect(i) {
    const row = current.rows[i];
    pop(`<section class="promptSelection" role="dialog" aria-label="选择文本">
      <header>${btn("close","取消")}<strong>选择文本</strong>${btn("copySelection","复制")}</header>
      <div class="scroll" tabindex="0">${esc(row.text || row.quote)}</div></section>`, "dim");
    const copy = $('[data-act="copySelection"]', overlay);
    copy.onmousedown = e => e.preventDefault();
    copy.ontouchstart = e => { e.preventDefault(); actions.copySelection(); };
    $(".promptSelection .scroll").focus({preventScroll:true});
  },
  copySelection() {
    const body = $(".promptSelection .scroll");
    const selection = getSelection();
    const text = body.contains(selection?.anchorNode) ? selection.toString() : "";
    hideOverlay();
    copyText(text || body.textContent);
  },
  replyMenu(i, b) {
    const m = current.rows[i];
    const stamp = messageTime(m.sentAt);
    const options = '<div class="menu glass replyOptions">' +
      (stamp ? "<small>"+esc(stamp)+"</small>" : "") +
      btn("branch","在新聊天中创建分支对话","Branch","label",i,21) + "<hr>" +
      (m.modelID ? "<small>已使用 "+esc(modelTitle(m.modelID))+"</small>" : "") +
      btn("retry","重试","ArrowRotateCw","label",i,21) +
      btn("searchAgain","搜索网页","Globe","label",i,21) + "</div>";
    const rect = b.getBoundingClientRect(), bounds = app.getBoundingClientRect();
    pop(options, "floating");
    const panel = overlay.firstElementChild;
    const top = parseFloat(getComputedStyle(overlay).paddingTop);
    const y = rect.top - bounds.top + rect.height / 2;
    const h = panel.offsetHeight;
    panel.style.left = Math.max(12, Math.min(bounds.width - panel.offsetWidth - 18, rect.left - bounds.left)) + "px";
    panel.style.top = Math.max(top, Math.min(bounds.height - h - 16,
      y >= top + h - 16 ? y - h + 16 : y - 16)) + "px";
  },
  quote(_, b) {
    const snippet = b.dataset.snippet;
    if (!snippet) return;
    window.getSelection()?.removeAllRanges();
    current.quote = live ? snippet.slice(0, 16000).replace(/[\uD800-\uDBFF]$/, "") : snippet;
    messages.style.minHeight = "";
    follow = true;
    syncComposer();
    $("#editor").focus();
    requestAnimationFrame(() => { if (follow) toEnd(false); });
  },
  removeFile() {
    activeChat().pending = null;
    syncComposer();
    $("#editor").focus();
  },
  removeQuote() {
    activeChat().quote = "";
    syncComposer();
    $("#editor").focus();
  },
  effort: effortPanel,
  fast() {
    level = 0;
    effortPanel();
  },
  reset() {
    level = 2;
    effortPanel();
  },
  models(_, b) {
    placeMenu(
      (live ? models.map((m) => m.id) : ["6.3 Astra", "GPT-5.5", "GPT-5.4 mini", "gpt-5.1", "gpt-4o"]).map((n) => [
        modelTitle(n),
        n === model ? "Check" : "",
        "selectModel",
        n,
      ]),
      b,
    );
  },
  selectModel(n) {
    model = n;
    if (live) {
      prefs.model = n;
      save();
    }
    hideOverlay();
    $(".choose").innerHTML =
      icon("Bolt", 15) +
      " " +
      esc(modelTitle(n)) +
      " <span>" +
      effortTitle() +
      "</span>";
    if (!effortLevels().length) return;
    effortPanel();
  },
  prepareImagePrompt() {
    hideOverlay();
    if (!/^\/(画图|生图|image)(\s|[：:]|$)/i.test(current.draft)) current.draft = "/画图 " + current.draft;
    expanded = true;
    syncComposer();
    $("#editor").focus();
  },
  attach() {
    const opts =
      tab === "kernel"
        ? [
            ["照片", "ImageSquare", "photo"],
            ["文件", "FileDocument", "file"],
            ["相机", "Camera", "placeholder"],
          ]
        : [
            ["相机", "Camera"],
            ["照片", "ImageSquare", live ? "photo" : "placeholder"],
            ...(live && selectedModel()?.imageGeneration ? [["生成图像","ImageEdit","prepareImagePrompt"]] : []),
            ["文件", "Paperclip", live ? "file" : "placeholder"],
            ["插件", "AtSign"],
          ];
    pop(
      `<div class="attachments glass">${opts.map(([title, i, a]) => btn(a || "placeholder", title, i, "label", title, 23)).join("")}</div>`,
      "attachmentBack",
    );
    $(".attachments").style.bottom = app.offsetHeight - composer.offsetTop - composer.offsetHeight + "px";
  },
});

// Only start a browser recognizer that implements the on-device requirement.
let cancelMic;
composer.addEventListener("mousedown", e => {
  if (e.target.closest('[data-act="dictate"], .micBar')) e.preventDefault();
});
function startDictation() {
  if (cancelMic) return;
  const chat = activeChat(), field = $("#editor");
  if (!live || !selectedModel()?.cloudVoice || !accessToken || location.protocol !== "https:")
    return toast("请先连接已开启云端听写的小窝服务。");
  if (!navigator.mediaDevices?.getUserMedia || !window.AudioWorkletNode)
    return toast("浏览器无法录音，请检查麦克风权限。");
  let context, stream, node, socket;
  function releaseMic() {
    stream?.getTracks().forEach(track => track.stop());
    node?.disconnect();
    context?.close().catch(()=>{});
    context = null;
  }
  function failed() {
    if (closed) return;
    close();
    toast("云端听写中断，已保留原草稿。");
  }
  let text = "", closed = false, timer, submit = false, final = false;
  const row = document.createElement("div");
  row.className = "micBar";
  row.innerHTML = `<button id="cancelMic" aria-label="取消听写">${icon("XCrossed")}</button>
    <div class="wave" aria-hidden="true"></div>
    <button id="stopMic" aria-label="停止听写">${icon("StopSm")}</button>
    <button id="sendMic" aria-label="转写并发送">${icon("ArrowUp")}</button>`;
  const preview = document.createElement("div");
  preview.className = "micPreview";
  const words = document.createElement("span");
  preview.append(document.createTextNode(chat.draft), words);
  const empty = !chat.draft && !chat.quote && !chat.pending;
  const suffix = value => value && chat.draft && !/\s$/.test(chat.draft) ? " " + value : value;
  function animateBar(fromHeight, entering) {
    if (reduced.matches) return;
    const duration = 245;
    const toHeight = composer.offsetHeight;
    composer.animate([{scale:"1 1"}, {scale:"1.036 1", offset:.18}, {scale:"1 1"}], {duration});
    if (toHeight !== fromHeight) {
      composer.animate([{height:fromHeight + "px", minHeight:"46px"},
                        {height:toHeight + "px", minHeight:"46px"}], {duration, easing:"ease-in-out"});
    }
    const button = entering ? $("#cancelMic") : $('[data-act="attach"]', composer);
    button.animate([{rotate: entering ? "45deg" : "-45deg"}, {rotate:"0deg"}], {duration, easing:"ease-out"});
    for (const el of entering ? row.querySelectorAll(":scope > :not(#cancelMic)") :
      composer.querySelectorAll(".bar > :not([data-act=attach]), #editor")) {
      el.animate([{opacity:0}, {opacity:1}], {duration:155, delay:75, fill:"backwards"});
    }
  }
  const before = composer.offsetHeight;
  composer.append(row, preview);
  const stop = $("#stopMic"), arrow = $("#sendMic"), wave = $(".wave", row);
  const blockEdit = e => e.preventDefault();
  composer.classList.add("recording");
  composer.classList.toggle("silentMic", empty);
  preview.style.textIndent = field.style.textIndent;
  animateBar(before, true);
  field.addEventListener("beforeinput", blockEdit);
  const leave = () => { if (document.hidden) close(); };
  function close() {
    if (closed) return;
    closed = true;
    cancelMic = null;
    clearTimeout(timer);
    document.removeEventListener("visibilitychange", leave);
    field.removeEventListener("beforeinput", blockEdit);
    const height = composer.offsetHeight;
    composer.classList.remove("recording", "silentMic");
    preview.remove();
    row.remove();
    animateBar(height, false);
    releaseMic();
    socket?.close();
  }
  cancelMic = close;
  document.addEventListener("visibilitychange", leave);
  $("#cancelMic").onclick = close;
  function finish() {
    if (closed) return;
    close();
    if (chat !== activeChat() || !field.isConnected) return;
    if (!text) return toast("没有识别到文字，请重试。");
    chat.draft += suffix(text);
    expanded = true;
    syncComposer();
    if (submit && final && !chat.waiting && !job && !liveJob) return send();
    field.setSelectionRange(chat.draft.length, chat.draft.length);
  }
  function stopInput(sendNow) {
    if (closed) return;
    if (stop.disabled) {
      if (sendNow) submit = true;
      return;
    }
    submit = sendNow;
    stop.disabled = true;
    stop.setAttribute("aria-label", "正在转写");
    wave.classList.remove("speaking");
    clearTimeout(timer);
    timer = setTimeout(failed, 18000);
    node.port.postMessage("stop");
  }
  stop.onclick = () => stopInput(false);
  arrow.onclick = () => stopInput(true);
  stop.disabled = arrow.disabled = true;
  (async () => {
    context = new AudioContext();
    await context.resume();
    if (closed) return;
    await context.audioWorklet.addModule("/src/pcm.js");
    if (closed) return;
    stream = await navigator.mediaDevices.getUserMedia({audio: {channelCount:1}});
    if (closed) return releaseMic();
    socket = new WebSocket("wss://" + location.host + "/api/voice");
    socket.onclose = socket.onerror = failed;
    timer = setTimeout(failed, 10000);
    socket.onmessage = e => {
      if (closed) return;
      let event;
      try { event = JSON.parse(e.data); } catch { return failed(); }
      if (typeof event.final === "string" && stop.disabled) {
        text = event.final.trim();
        final = true;
        return finish();
      }
      if (!chat.draft || !event.partial) return;
      text += event.partial;
      words.textContent = suffix(text);
      preview.scrollTop = preview.scrollHeight;
      if (!reduced.matches) words.animate([{color:"#009cff"}, {color:"inherit"}], {duration:450});
    };
    socket.onopen = () => {
      if (closed) return;
      try {
        socket.send(accessToken);
        node = new AudioWorkletNode(context,"chatnest-pcm");
        node.port.onmessage = ({data}) => {
          if (closed || socket.readyState !== 1) return;
          if (data === "commit") {
            releaseMic();
            socket.send("commit");
            return;
          }
          wave.classList.toggle("speaking", !stop.disabled && data.peak > .02);
          socket.send(data.samples);
        };
        context.createMediaStreamSource(stream).connect(node).connect(context.destination);
        stop.disabled = arrow.disabled = false;
        clearTimeout(timer);
        timer = setTimeout(() => stopInput(false), 55000);
      } catch { failed(); }
    };
  })().catch(failed);
}
