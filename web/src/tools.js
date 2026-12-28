"use strict";
let toolQuery = "",
  projects = [];
function renderTools() {
  const order = prefs.order.filter((n) => matches(n, toolQuery));
  toolsView.innerHTML = `<div class="grid">${order.map((n) => `<button class="tool" data-act="tool" data-arg="${n}" data-hold="toolMenu"><span>${n}</span>${icon(art[cards.indexOf(n)], 28)}</button>`).join("")}</div>${order.length ? "<p>长按并将任意项目置顶到标签栏</p>" : '<div class="nothing">没有找到工具</div>'}`;
}
function toolComposer() {
  composer.className = "toolBar";
  composer.innerHTML = searchBox("toolSearch", "搜索");
  const field = $("#toolSearch");
  field.value = toolQuery;
  field.onfocus = () => {
    expanded = true;
    stage.classList.add("expanded");
    drawTabs();
    layout();
  };
  field.onblur = () => {
    expanded = false;
    stage.classList.remove("expanded");
    drawTabs();
    layout();
  };
  bindScrollSearch("#toolSearch", (v) => {
    toolQuery = v;
    renderTools();
    toolsView.scrollTop = 0;
  });
}
function openTool(name) {
  if (name === "项目") return openPage("projects");
  if (name === "自定义") return openPage("custom");
  if (name === "插件") return openPage("plugins");
  actions.placeholder(name);
}
function toolMenu(n, b) {
  const on = prefs.pinned === n;
  pop(
    `<div class="toolPreview">${b.outerHTML}${menu([
      [on ? "取消置顶" : "置顶到标签栏", on ? "Unpin" : "Pin", "pinTool", n],
      ["重新排序", "Drag", "sort"],
    ])}</div>`,
    "dim center",
  );
}
function setPin(name) {
  hideOverlay();
  prefs.pinned = prefs.pinned === name ? "" : name;
  save();
  drawTabs();
}
function moveTool(from, to) {
  if (from === to || to < 0 || to >= prefs.order.length) return;
  prefs.order.splice(to, 0, ...prefs.order.splice(from, 1));
  save();
  renderTools();
  renderPage(true);
}
function picker(photo) {
  hideOverlay();
  const input = document.createElement("input");
  input.type = "file";
  if (photo) input.accept = "image/*";
  input.onchange = async () => {
    const file = input.files[0];
    if (!file) return;
    try {
      if (photo) {
        const bitmap = await createImageBitmap(file);
        const canvas = document.createElement("canvas"),
          scale = Math.min(640 / Math.max(bitmap.width, bitmap.height), 1);
        canvas.width = Math.max(1, Math.round(bitmap.width * scale));
        canvas.height = Math.max(1, Math.round(bitmap.height * scale));
        canvas.getContext("2d").drawImage(bitmap, 0, 0, canvas.width, canvas.height);
        bitmap.close();
        kernel.pending = { photo: canvas.toDataURL("image/jpeg", 0.86) };
      } else kernel.pending = { name: file.name };
      if (tab === "kernel") {
        syncComposer();
        $("#editor").focus();
      }
    } catch {
      toast("无法读取所选附件");
    }
  };
  input.click();
}
async function sendKernel(text) {
  const c = kernel,
    file = c.pending;
  c.rows.push({ ...message(true, text), attachment: file });
  c.draft = "";
  c.pending = null;
  c.waiting = true;
  setCompact();
  drawMessages();
  drawComposer();
  toEnd(false);
  await wait(850);
  const answer = file
    ? "附件仅在本地预览，本次没有上传或分析内容。"
    : text.includes("你好")
      ? "你好呀，我是" + prefs.name + "！今天有什么想聊的？"
      : "收到啦。\n\n我们可以先把想法拆成两三件小事，挑最想做的一件开始。";
  c.rows.push(message(false, answer));
  c.waiting = false;
  if (tab === "kernel") {
    drawMessages();
    syncComposer();
    if (follow) toEnd();
  }
}
Object.assign(actions, {
  tool: openTool,
  toolMenu,
  pinTool: setPin,
  photo: () => picker(true),
  file: () => picker(false),
  sort() {
    hideOverlay();
    openPage("sort");
  },
  up: (i) => moveTool(+i, +i - 1),
  down: (i) => moveTool(+i, +i + 1),
  addProject() {
    const f = $("#project"),
      s = f.value.trim();
    if (!s) return f.focus();
    projects.unshift(s);
    renderPage(true);
  },
  deleteProject(i) {
    projects.splice(+i, 1);
    renderPage(true);
  },
});
let dragging;
pages.addEventListener("pointerdown", (e) => {
  const handle = e.target.closest("[data-drag]");
  if (!handle) return;
  e.preventDefault();
  handle.setPointerCapture(e.pointerId);
  const row = handle.closest(".sortLine");
  dragging = { row, index: +handle.dataset.drag, y: e.clientY };
  row.classList.add("moving");
});
pages.addEventListener("pointermove", (e) => {
  if (dragging) dragging.row.style.transform = `translateY(${e.clientY - dragging.y}px)`;
});
for (const eventName of ["pointerup", "pointercancel"])
  pages.addEventListener(eventName, (e) => {
    if (!dragging) return;
    const { row, index, y } = dragging;
    dragging = null;
    row.classList.remove("moving");
    row.style.transform = "";
    if (eventName === "pointerup")
      moveTool(
        index,
        Math.max(0, Math.min(cards.length - 1, index + Math.round((e.clientY - y) / row.offsetHeight))),
      );
  });
