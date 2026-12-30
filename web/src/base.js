"use strict";
const $ = (s, root = document) => root.querySelector(s),
  all = (s, root = document) => [...root.querySelectorAll(s)];
const app = $("#app"),
  stage = $("#stage"),
  feed = $("#feed"),
  messages = $("#messages"),
  welcome = $("#welcome"),
  composer = $("#composer"),
  tabs = $("#tabs"),
  drawer = $("#drawer"),
  searchPanel = $("#search"),
  pages = $("#pages"),
  overlay = $("#overlay"),
  toolsView = $("#tools");
const esc = (s) =>
  String(s ?? "").replace(
    /[&<>"']/g,
    (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c],
  );
const actions = {},
  wait = (ms) => new Promise((r) => setTimeout(r, ms));
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const autoTheme = matchMedia("(prefers-color-scheme: dark)");
const custom = {
  SelectText: '<path d="M4 4v15a1 1 0 0 0 1 1h8M11 4h8a1 1 0 0 1 1 1v15M8 9h8m-8 4h5"/><circle cx="4" cy="4" r="1.5" fill="currentColor"/><circle cx="20" cy="20" r="1.5" fill="currentColor"/>',
  Branch: '<path d="M3 12h5c5 0 5-7 10-7h3m-5 0h5v5m-9 4c2 3 3 5 6 5h3m-5 0h5v-5"/>',
  Globe: '<circle cx="12" cy="12" r="9.5"/><ellipse cx="12" cy="12" rx="4" ry="9.5"/><path d="M3 12h18"/>',
  Start:
    '<path fill="currentColor" d="M3.65 17.75V11Q3.65 9.45 4.9 8.45L10 4.55Q12 3.05 14 4.55L19.1 8.45Q20.35 9.45 20.35 11V17.75Q20.35 20 18.1 20H15.25V17A3.25 3.25 0 0 0 8.75 17V20H5.9Q3.65 20 3.65 17.75Z"/>',
  Mic: '<rect x="8" y="2.4" width="8" height="12.3" rx="4"/><path d="M4.6 13.8C7.2 20.35 16.8 20.35 19.4 13.8M12 18.8V22"/>',
  Voice: '<path stroke-width="2.6" d="M1.5 9v6M8 2v20M15 5v14M21.5 10v4"/>',
  Bolt: '<path stroke-width="2.8" fill="currentColor" d="M14 3.25 4.4 14.5h7.4L9.9 20.75 19.6 9.5h-7.4Z"/>',
  Quote:
    '<path stroke-width="2.6" d="M6 18.5h3l3 2.8 3-2.8h3Q22 18.5 22 15V6Q22 2 18 2H6Q2 2 2 6v9Q2 18.5 6 18.5ZM8 8h8M8 13h4"/>',
  Read: '<path stroke-width="1.8" d="M2 8h4l6-4v16l-6-4H2ZM16 8q4 4 0 8m4-11q6 7 0 14"/>',
  SendOut: '<path stroke-width="1.8" d="M5 12v7h14v-7M12 14V4L8 8m4-4 4 4"/>',
  Drag: '<path d="M3 7h18M3 12h18M3 17h18"/>',
};
for (const active of [true, false]) {
  const fill = active ? "currentColor" : "none";
  custom[active ? "CloudOn" : "Cloud"] =
    `<path fill="${fill}" d="M6 6.1C6.8 2.6 10.8 1.4 13.65 4.05C17.3 3.05 20.65 5.7 19.85 9.65C22.7 12.25 21.5 16.55 17.7 17.55C16.8 21.2 12.8 22.4 9.8 19.75C6 20.6 3 17.8 3.85 14C1.1 11.3 2.2 7.1 6 6.1Z"/><path stroke="${active ? "var(--selected)" : "currentColor"}" d="M6.85 11.3Q8.05 9.45 10.05 10.7M13.2 9.8Q14.5 7.95 16.4 9.1"/>`;
  custom[active ? "GridOn" : "Grid"] = [7, 17]
    .flatMap((x) => [7, 17].map((y) => `<circle cx="${x}" cy="${y}" r="3.13" fill="${fill}"/>`))
    .join("");
}
function icon(name, size = 24) {
  if (!name) return "";
  const svg = custom[name]
    ? `<svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="2" fill="none">${custom[name]}</svg>`
    : glyphs[name];
  if (!svg) throw Error("Missing icon: " + name);
  return `<i aria-hidden="true" class="icon" style="--size:${size}px">${svg}</i>`;
}
function btn(act, label, img = "", cls = "", arg = "", size = 24) {
  return `<button class="${cls}" data-act="${act}" data-arg="${esc(arg)}" aria-label="${esc(label)}">${icon(img, size)}${!img || cls.includes("label") ? esc(label) : ""}</button>`;
}
const round = (a, l, i, n = 24) => btn(a, l, i, "circle glass", "", n);
function kernelAvatar() {
  return `<span class="cloud ${prefs.animate ? "animate" : ""}"><svg width="57" height="57" viewBox="0 0 57 57"><defs><radialGradient id="frost" cx=".25" cy=".17" r=".84"><stop stop-color="white"/><stop offset=".5" stop-color="#ebeef7"/><stop offset="1" stop-color="#d8dfef"/></radialGradient></defs><path fill="url(#frost)" stroke="#c6cfde" d="M12 11C15 -1 25 -4 35 5C46 2 55 10 52 22C61 31 58 42 46 45C42 58 32 60 23 52C10 55 2 48 5 35C-4 26 -1 14 12 11Z"/></svg><span>✦</span><span>✦</span></span>`;
}
const cards = ["Codex", "项目", "资料空间", "图像", "定时任务", "插件", "自定义", "财务", "站点"];
const art = [
  "cardCodex",
  "cardFolder",
  "cardLibrary",
  "cardImages",
  "cardTasks",
  "cardPlugins",
  "cardCustomize",
  "cardFinance",
  "cardSites",
];
// Keep the iOS palette for connected clients and the original Web blue for the demo.
const chatAccents = [
  live
    ? {id:"blue", name:"蓝色", fill:"#2a7ffd", light:"#e7f1ff", dark:"#173b68", ink:"#fff"}
    : {id:"blue", name:"蓝色", fill:"var(--accent)", light:"#ecf7ff", dark:"#003956", ink:"#fff", bubbleInk:"var(--attachment-ink)"},
  {id:"cyan", name:"青色", fill:"#00a5fe", light:"#e3f5ff", dark:"#003956"},
  {id:"green", name:"绿色", fill:"#00b42d", light:"#e4f7e8", dark:"#103e26"},
  {id:"lime", name:"青柠绿", fill:"#b5d60a", light:"#f1f7d6", dark:"#364514"},
  {id:"yellow", name:"黄色", fill:"#ffc300", light:"#fff4ce", dark:"#503c09"},
  {id:"orange", name:"橙色", fill:"#fe6400", light:"#ffeddf", dark:"#592d15"},
  {id:"pink", name:"粉色", fill:"#fe17ae", light:"#ffe8f5", dark:"#581638"},
  {id:"magenta", name:"洋红色", fill:"#e534e6", light:"#fce8fc", dark:"#501c51"},
  {id:"purple", name:"紫色", fill:"#a155fd", light:"#f2e9ff", dark:"#38215e", ink:"#fff"},
  {id:"black", name:"黑色", fill:"var(--ink)", light:"#f2f2f2", dark:"#414141"},
];
const defaultAccent = chatAccents.find(a => a.id === (live ? "black" : "blue"));
const currentAccent = () => chatAccents.find(a => a.id === prefs.chatAccent) ?? defaultAccent;
const defaults = {
  name: "Kernel",
  nickname: "莺",
  avatar: "🌙",
  theme: 0,
  chatAccent: defaultAccent.id,
  modern: true,
  animate: true,
  order: cards,
  pinned: "",
  memory: true,
  automatic: true,
  notes: examples.notes,
  installed: examples.installed,
  instructions: examples.instructions,
  tone: "亲和友善",
  sliders: [2, 2, 0, 1],
};
if (live) Object.assign(defaults, { notes: [], instructions: ["", ""], memory: false });
const storageKey = live ? "chatnest.live.1" : "chatnest.web.1";
let prefs = structuredClone(defaults);
try {
  Object.assign(prefs, JSON.parse(localStorage.getItem(storageKey)));
} catch {}
function applyTheme() {
  const dark = prefs.theme === 2 || (!prefs.theme && autoTheme.matches);
  document.documentElement.dataset.theme = dark ? "dark" : "light";
  const accent = currentAccent(), neutral = accent.id === "black";
  const style = document.documentElement.style;
  style.setProperty("--bubble", dark ? accent.dark : accent.light);
  style.setProperty("--bubbleink", neutral ? (dark ? "#fff" : "#0d0d0d") : accent.bubbleInk ?? "var(--ink)");
  style.setProperty("--send-fill", neutral ? (dark ? "#fff" : "#000") : accent.fill);
  style.setProperty("--create-fill", neutral ? (dark ? "#f2f2f2" : "#191919") : accent.fill);
  style.setProperty("--button-ink", neutral && !dark ? "#fff" : accent.ink ?? "#0d0d0d");
  $("meta[name=theme-color]").content = dark ? "#000000" : "#fcfcfc";
}
function save() {
  try {
    localStorage.setItem(storageKey, JSON.stringify(prefs));
  } catch {
    toast("偏好仅在本次打开期间保留");
  }
  applyTheme();
}
let toastId;
function toast(msg) {
  const t = $("#toast");
  t.textContent = msg;
  t.classList.add("visible");
  clearTimeout(toastId);
  toastId = setTimeout(() => t.classList.remove("visible"), 1900);
}
async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text);
    toast("已复制");
  } catch {
    const field = document.createElement("textarea");
    field.value = text;
    app.append(field);
    field.select();
    const ok = document.execCommand("copy");
    field.remove();
    toast(ok ? "已复制" : "请长按文本复制");
  }
}
async function share(text) {
  if (!navigator.share) return copyText(text);
  try {
    await navigator.share({ text });
  } catch (e) {
    if (e.name !== "AbortError") toast("无法分享");
  }
}
let afterClose = null;
function hideOverlay() {
  overlay.hidden = true;
  syncLayers();
  overlay.replaceChildren();
  overlay.className = "";
  const done = afterClose;
  afterClose = null;
  done?.();
}
function pop(html, cls = "", done = null) {
  if (!overlay.hidden) hideOverlay();
  overlay.inert = false;
  overlay.className = cls;
  overlay.innerHTML = html;
  overlay.hidden = false;
  afterClose = done;
}
function menu(rows, heading = "") {
  return `<div class="menu glass">${heading ? "<small>" + esc(heading) + "</small>" : ""}${rows.map(([label, img, act, arg = "", extra = ""]) => btn(act, label, img, "label " + extra, arg, 22)).join("")}</div>`;
}
function placeMenu(rows, at, content = menu(rows)) {
  const r = at.getBoundingClientRect(),
    a = app.getBoundingClientRect();
  pop(content, "floating");
  const m = overlay.firstElementChild;
  m.style.left =
    Math.max(12, Math.min(a.width - m.offsetWidth - 12, r.right - a.left - m.offsetWidth)) + "px";
  m.style.top =
    Math.max(
      12,
      Math.min(
        a.height - m.offsetHeight - 12,
        r.bottom - a.top + m.offsetHeight < a.height - 20
          ? r.bottom - a.top + 6
          : r.top - a.top - m.offsetHeight - 6,
      ),
    ) + "px";
}
function dialog(title, { body = "", value, accept = "好", danger = false, run, cancel = !!run } = {}) {
  pop(
    `<form class="alert glass" role="dialog" aria-label="${esc(title)}"><strong>${esc(title)}</strong>${body ? "<p>" + esc(body) + "</p>" : ""}${value != null ? `<input aria-label="${esc(title)}" maxlength="100" value="${esc(value)}">` : ""}<div>${cancel ? '<button type="button" data-act="close">取消</button>' : ""}<button class="${danger ? "red" : "blue"}" type="submit">${esc(accept)}</button></div></form>`,
    "dim center",
  );
  const input = $("input", overlay);
  input?.focus();
  input?.select();
  $("form", overlay).onsubmit = (e) => {
    e.preventDefault();
    const val = input?.value.trim();
    if (input && !val) return input.focus();
    hideOverlay();
    run?.(val);
  };
}
actions.close = hideOverlay;
actions.placeholder = (arg, b) =>
  dialog(arg || b.getAttribute("aria-label") || b.innerText, { body: "本地预览版尚未接入这项服务。" });
actions.about = () =>
  dialog("关于 ChatNest", {
    body: live
      ? "独立非官方项目。当前由自托管模型服务提供回复。"
      : "独立非官方项目。使用本地示例回复，不连接在线账户。",
    accept: "许可声明",
    cancel: true,
    run: () => dialog("开源许可", { body: licenses }),
  });
function bindScrollSearch(field, filter) {
  const input = $(field);
  input.oninput = () => filter(input.value.trim());
  input.onkeydown = (e) => {
    if (e.key === "Enter" && !e.isComposing) input.blur();
  };
}
function matches(text, q) {
  return text.toLowerCase().includes(q.toLowerCase());
}
function searchBox(id, hint) {
  return `<label class="searchBox glass">${icon("Search", 24)}<input type="search" aria-label="${hint}" autocomplete="off" id="${id}" placeholder="${hint}" enterkeyhint="search">${btn("placeholder", "语音搜索", "Mic", "voice")}</label>`;
}
