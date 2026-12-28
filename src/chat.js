"use strict";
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
      } else if (i === 1)
        t.rows = [message(true, "能给我一份完整的观测记录吗？"), message(false, longReply)];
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
const levels = ["即时", "标准", "高", "更高", "深度", "最高"];
let level = 2,
  model = "6.3 Astra",
  tab = "home",
  expanded = false,
  follow = true,
  job = null;
const activeChat = () => (tab === "kernel" ? kernel : current);
function inline(text) {
  return esc(text).replace(/`([^`]+)`|\*\*(.+?)\*\*|\*([^*]+)\*/g, (_, code, bold, em) =>
    code ? "<code>" + code + "</code>" : bold ? "<strong>" + bold + "</strong>" : "<em>" + em + "</em>",
  );
}
function markdown(src) {
  return src
    .replace(/^(#+ [^\n]+)\n(?=- )/gm, "$1\n\n")
    .split(/\n\n+/)
    .map((block) => {
      if (block.startsWith("```")) {
        const [lang, ...lines] = block.split("\n");
        return `<pre><label>${esc(lang.slice(3))}${btn("copyCode", "复制代码", "Copy", "", "", 18)}</label><code>${esc(lines.filter((s) => s !== "```").join("\n"))}</code></pre>`;
      }
      if (block === "---") return "<hr>";
      if (block.startsWith("#")) return "<h3>" + inline(block.replace(/^#+\s*/, "")) + "</h3>";
      if (block.startsWith("> ")) return "<blockquote>" + inline(block.slice(2)) + "</blockquote>";
      if (/^(- |\d+\.)/.test(block))
        return (
          "<div>" +
          block
            .split("\n")
            .map(
              (s) =>
                '<div class="bullet"><b>' +
                esc(s.split(" ")[0].replace(/^-/, "•")) +
                "</b><div>" +
                inline(s.slice(s.indexOf(" ") + 1)) +
                "</div></div>",
            )
            .join("") +
          "</div>"
        );
      return "<p>" + inline(block) + "</p>";
    })
    .join("");
}
function plain(src) {
  const el = document.createElement("div");
  el.innerHTML = markdown(src);
  all("pre label", el).forEach((n) => n.remove());
  return [...el.children]
    .map((e) => e.textContent)
    .join(" ")
    .replace(/\s+/g, " ")
    .trim();
}
function excerpt(str) {
  return `<span class="excerpt">${icon("Quote", 16)}<span>${esc(str)}</span></span>`;
}
function reactions(m, i) {
  return `<div class="reactions">${btn("copy", "复制", "Copy", "", i, 18)}${btn("feedback", "反馈", m.rating || "Thumbs", "", i, 18)}${btn("speak", "朗读", "Read", "", i, 20)}${btn("share", "分享", "SendOut", "", i, 20)}${btn("replyMenu", "更多操作", "DotsHorizontal", "", i, 18)}</div>`;
}
function attached(a) {
  return a.photo
    ? `<img class="photo" alt="照片预览" src="${a.photo}">`
    : `<span class="file">${icon("FileDocument")}${esc(a.name)}</span>`;
}
function renderMessage(m, i, k = false) {
  const body =
    (m.attachment ? attached(m.attachment) : "") + (m.quote ? excerpt(m.quote) : "") + esc(m.text);
  if (m.user || k)
    return `<div class="line ${m.user ? "user" : "friend"}"><div class="bubble" ${k ? 'data-hold="copy" data-arg="' + i + '"' : ""}>${body}</div></div>`;
  return `<article class="answer">${m.fragment ?? markdown(m.text)}${m.writing ? "" : reactions(m, i)}</article>`;
}
function drawMessages() {
  if (!job) messages.style.minHeight = "";
  const c = activeChat(),
    k = c === kernel;
  welcome.hidden = !!c.rows.length || k || tab === "tools";
  messages.innerHTML =
    c.rows
      .map(
        (m, i) =>
          renderMessage(m, i, k) +
          (k && m.user && i === c.rows.findLastIndex((x) => x.user)
            ? '<small class="read">已读</small>'
            : ""),
      )
      .join("") +
    (c.waiting ? '<div class="thinking">正在思考</div>' : "") +
    (c.failed ? btn("retry", "暂时无法回复，点按重试", "", "blue retry") : "");
}
function header() {
  const k = tab === "kernel",
    tools = tab === "tools";
  const right = tools
    ? round("settings", "设置", "SettingsCog")
    : k
      ? round("placeholder", "通话", "Phone")
      : `<div class="headRight glass">${btn("placeholder", "语音", "Voice", "", "", 18)}${current.rows.length ? btn("threadActions", "聊天选项", "DotsHorizontal", "", current.id, 27) : expanded ? btn("placeholder", "临时聊天", "PrivacyIntern") : ""}</div>`;
  $("#top").innerHTML =
    round("drawer", "历史会话", "SidebarMenuMobile", 28) +
    (k
      ? `<button class="profile" data-act="profile">${kernelAvatar()}<b class="glass">${esc(prefs.name)}</b></button>`
      : "") +
    right;
}
function drawTabs() {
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
        tab === name ? on : i,
        tab === name ? "chosen" : "",
        name,
        name === "home" && tab !== name ? 28 : 24,
      ),
    )
    .join("");
  tabs.hidden = !prefs.modern || expanded;
}
function showTab(next = "home") {
  if (next === "pin") return openTool(prefs.pinned);
  hideOverlay();
  drawer.hidden = true;
  searchPanel.hidden = true;
  pages.hidden = true;
  stack = [];
  if (job && next === "home" && tab === "home") {
    drawer.hidden = true;
    return;
  }
  if (tab === "home" && job) stopReply();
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
  welcome.style.top = top * (expanded ? 0.6 : 0.48) + "px";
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
  if (tab === "tools") return toolComposer();
  const c = activeChat(),
    k = c === kernel;
  composer.className = "glass";
  composer.innerHTML = `<button class="circle glass" aria-label="回到底部" id="jump" data-act="bottom" hidden>${icon("ArrowDown")}</button>
 <div class="context" hidden></div>
 <textarea id="editor" rows="1" autocomplete="off" aria-label="消息" placeholder="${k ? "给 " + esc(prefs.name) + " 发消息" : "有问题，随便问"}"></textarea>
 <div class="bar">${btn("attach", "附件", "PlusLg")}<button class="choose" data-act="effort">${icon("Bolt", 15)} ${esc(model)} <span>${levels[level]}</span></button><span class="spacer"></span>${btn("placeholder", "麦克风", "Mic")}<button id="submit"></button></div>`;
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
    hasText = !!(c.draft.trim() || c.pending);
  if (field.value !== c.draft) field.value = c.draft;
  const busy = k ? c.waiting : !!job;
  const submit = $("#submit"),
    ctx = $(".context", composer);
  ctx.hidden = !c.quote && !c.pending;
  ctx.innerHTML = ctx.hidden
    ? ""
    : (c.pending ? attached(c.pending) : excerpt(c.quote)) +
      btn("removeQuote", "移除", "XCrossed", "", "", 17);
  stage.classList.toggle("expanded", expanded);
  composer.classList.toggle("hasSend", busy || hasText);
  composer.classList.toggle("waiting", !!busy);
  field.placeholder = busy ? "跟进" : k ? "给 " + prefs.name + " 发消息" : "有问题，随便问";
  submit.hidden = !busy && !hasText;
  submit.dataset.act = busy ? "stop" : "send";
  submit.disabled = !!(k && busy);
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
  expanded = false;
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
function send() {
  const c = activeChat(),
    text = c.draft.trim();
  if ((!text && !c.pending) || (c === current && job) || c.waiting) return;
  if (c === kernel) return sendKernel(text);
  if (!c.rows.length) c.title = [...text].slice(0, 22).join("");
  c.rows.push(message(true, text, c.quote));
  c.quote = c.draft = "";
  c.archived = false;
  c.updated = new Date();
  threads = [c, ...threads.filter((t) => t !== c)];
  generate();
}
function stopReply() {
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
async function generate() {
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
  const bar = () => {
    const s = $("#range");
    $("#level").textContent = levels[level];
    s.value = level;
    s.style.setProperty("--progress", level / 5);
    $(".choose span").textContent = levels[level];
  };
  pop(
    `<section class="effort"><div>${btn("fast", "快速", "Bolt", "blue")}<button data-act="models"><b id="level"></b><span>${esc(model)} ${icon("ChevronRight", 15)}</span></button>${btn("reset", "恢复默认", "ArrowRotateCw")}</div><label class="glass"><input id="range" type="range" min="0" max="5" aria-label="推理档位"></label></section>`,
    "effortBack",
  );
  $("#range").oninput = (e) => {
    level = +e.target.value;
    bar();
  };
  bar();
}
Object.assign(actions, {
  tab: showTab,
  example() {
    current.draft = "今晚能看到哪些星星？";
    send();
  },
  send,
  stop: stopReply,
  bottom: () => toEnd(),
  new: newThread,
  retry() {
    hideOverlay();
    if (job) return;
    if (!current.rows.at(-1)?.user) current.rows.pop();
    if (current.rows.length) generate();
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
  replyMenu(i, b) {
    const items = [
      ["引用", "Quote", "quote", i],
      ["复制", "Copy", "copyReply", i],
    ];
    if (+i === current.rows.length - 1) items.push(["重新生成", "ArrowRotateCw", "retry"]);
    placeMenu(items, b);
  },
  copyReply(i) {
    hideOverlay();
    actions.copy(i);
  },
  quote(i) {
    hideOverlay();
    current.quote = plain(current.rows[i].text);
    syncComposer();
    $("#editor").focus();
  },
  removeQuote() {
    const c = activeChat();
    c.quote = "";
    c.pending = null;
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
      ["6.3 Astra", "GPT-5.5", "GPT-5.4 mini"].map((n) => [
        n,
        n === model ? "Check" : "",
        "selectModel",
        n,
      ]),
      b,
    );
  },
  selectModel(n) {
    model = n;
    hideOverlay();
    $(".choose").innerHTML = icon("Bolt", 15) + " " + esc(n) + " <span>" + levels[level] + "</span>";
    effortPanel();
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
            ["照片", "ImageSquare"],
            ["文件", "Paperclip"],
            ["插件", "AtSign"],
          ];
    pop(
      `<div class="attachments glass">${opts.map(([title, i, a]) => btn(a || "placeholder", title, i, "label", title, 23)).join("")}</div>`,
      "attachmentBack",
    );
    $(".attachments").style.bottom = app.offsetHeight - composer.offsetTop - composer.offsetHeight + "px";
  },
});
