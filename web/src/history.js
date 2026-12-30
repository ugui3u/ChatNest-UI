"use strict";
let archived = false,
  recent = [],
  category = 0,
  pinnedOnly = false;
const findThread = (id) => threads.find((t) => t.id === id);
let drawerProgress = 0, drawerFrame = 0;
function paintDrawer(value) {
  const p = drawerProgress = Math.min(1, Math.max(0, value));
  const t = Math.min(1, Math.max(0, (p - 0.26) / 0.22));
  drawer.style.setProperty("--frost", 16 * p + "px");
  drawer.style.setProperty("--left-frost", 27 * p + "px");
  drawer.style.setProperty("--shade", p);
  drawer.style.setProperty("--reveal", t * t * (3 - 2 * t));
  drawer.style.setProperty("--shift", reduced.matches ? "0px" : (p - 1) * 32 + "%");
}
function finishDrawer(open) {
  cancelAnimationFrame(drawerFrame);
  const from = drawerProgress, to = open ? 1 : 0, start = performance.now();
  const duration = reduced.matches ? 0 : 340 * Math.sqrt(Math.abs(to - from));
  function step(now) {
    const t = duration ? Math.max(0, Math.min(1, (now - start) / duration)) : 1;
    paintDrawer(from + (to - from) * (1 - (1 - t) ** 3));
    if (t < 1) drawerFrame = requestAnimationFrame(step);
    else if (!open) hideDrawer();
  }
  step(start);
}
function openDrawer(dragging = false) {
  cancelMic?.();
  cancelAnimationFrame(drawerFrame);
  setCompact();
  archived = false;
  drawDrawer();
  if (drawer.hidden) paintDrawer(0);
  drawer.hidden = false;
  drawer.inert = false;
  stage.inert = true;
  if (dragging !== true) finishDrawer(true);
}
function hideDrawer() {
  cancelAnimationFrame(drawerFrame);
  drawer.hidden = true;
  stage.inert = false;
}
function closeDrawer() {
  finishDrawer(false);
}
function drawDrawer() {
  const shown = threads.filter((t) => t.archived === archived && (t.draft.trim() || t.rows.length));
  const group = (pin) => {
    const items = shown.filter((t) => t.pinned === pin);
    return items.length
      ? `<h3>${pin ? "置顶" : "聊天"}</h3>${items.map((t) => `<button class="thread" data-act="choose" data-arg="${t.id}" data-hold="preview">${t.summary ? '<i class="planet"></i>' : pin ? icon("Pin", 20) : ""}<span>${esc(t.title)}</span></button>`).join("")}`
      : "";
  };
  const pos = $(".scroll", drawer)?.scrollTop || 0;
  drawer.innerHTML = `<div class="scroll">
 ${btn("tab", "首页", "Home", "primary label", "home", 28)}
 ${btn("tab", prefs.name, "Cloud", "primary label", "kernel", 28)}
 ${btn("tab", "更多", "Grid", "primary label", "tools", 28)}
 ${archived || threads.some((t) => t.archived) ? btn("archiveList", archived ? "返回聊天" : "已归档", "Archive", "archList label") : ""}
 ${group(true)}${group(false)}</div>
 <footer>${btn("new", "新建", "PencilSquare", "label create")}<div class="glass">${btn("search", "搜索聊天", "Search", "", "", 26)}${btn("settings", "设置", "SettingsCog", "", "", 26)}</div></footer>`;
  $(".scroll", drawer).scrollTop = pos;
}
function historyMenu(t) {
  const pin = [t.pinned ? "取消置顶" : "置顶", t.pinned ? "Unpin" : "Pin", "pin", t.id];
  if (t.summary)
    return menu([["分享", "Share", "shareProfile", t.id], ["查看详细信息", "Info", "details", t.id], pin]);
  return menu(
    [
      pin,
      ["重命名", "Pencil", "rename", t.id],
      ...(selectedModel()?.cloudPreferences && (t.projectKey || Object.keys(prefs.projects ?? {}).length)
        ? [["移动到项目","cardFolder","moveProject",t.id]] : []),
      ["锁定聊天", "LockKeyHole", "placeholder"],
      [t.archived ? "取消归档" : "归档", t.archived ? "Unarchive" : "Archive", "archive", t.id],
      ["删除", "TrashRemove", "deleteChat", t.id, "red"],
    ],
    t.updated.toLocaleDateString("zh-CN", { month: "long", day: "numeric" }),
  );
}
function preview(id) {
  const t = findThread(id);
  const inner = t.summary
    ? `<div class="summary"><i></i><strong>${esc(t.title)}</strong><span>${esc(t.summary)}</span><small>由 <b>ChatNest</b></small></div>`
    : `<div class="previewText">${
        t.rows
          .slice(-3)
          .map((m, i) => renderMessage(m, i))
          .join("") || esc(t.draft)
      }</div>`;
  pop(
    `<div class="preview ${t.summary ? "assistant" : ""}"><div class="paper" inert>${inner}</div>${historyMenu(t)}</div>`,
    "dim center",
  );
  const paper = $(".paper");
  paper.scrollTop = paper.scrollHeight;
}
function historyChange(t) {
  persistChats();
  hideOverlay();
  if (t === current && (t.archived || !threads.includes(t))) {
    stopReply();
    current = thread();
    threads.unshift(current);
    drawMessages();
    header();
    drawComposer();
    feed.scrollTop = 0;
  }
  if (!drawer.hidden) drawDrawer();
}
const categories = ["全部", "聊天", "页面", "图像", "文档"];
const library = [
  ["观星页面使用指南", "从猎户座 Orion 开始吧。找到腰带上的三颗星，再试着辨认周围的星座。"],
  ["冬夜星图", "猎户座 Orion · 腰带与四颗亮星"],
  ["观星清单.txt", "星图、手电筒、笔记本和外套。\n记录日期、地点和天气。"],
].map(([title, text], i) => ({ id: "lib" + i, title, text, kind: i + 2 }));
let searchList = [],
  loadingTimer;
function highlighted(s, q) {
  const idx = s.toLowerCase().indexOf(q.toLowerCase());
  return idx < 0 || !q
    ? esc(s)
    : esc(s.slice(0, idx)) +
        "<strong>" +
        esc(s.slice(idx, idx + q.length)) +
        "</strong>" +
        esc(s.slice(idx + q.length));
}
function results() {
  const q = $("#query").value.trim();
  $(".filter").hidden = !q;
  $(".dismissQuery").hidden = !q;
  $(".filter").innerHTML =
    btn("filter", "筛选", "SettingsSlider", pinnedOnly ? "blue" : "", "", 20) +
    categories.map((t, i) => btn("category", t, "", category === i ? "chosen" : "", i)).join("");
  let rows = searchList.filter((v) => (!pinnedOnly || v.pinned) && (!archived || v.kind === 1));
  if (q) rows = rows.filter((v) => (!category || v.kind === category) && matches(v.title + " " + v.text, q));
  else
    rows = [...new Set([...recent, ...rows.map((r) => r.id)])]
      .map((id) => rows.find((r) => r.id === id))
      .filter((r) => r?.kind === 1 || (r && recent.includes(r.id)))
      .slice(0, 3);
  const el = $("#matches");
  el.innerHTML =
    (!q ? "<h3>最近</h3>" : "") +
    rows
      .map((r) => {
        const idx = r.text.toLowerCase().indexOf(q.toLowerCase()),
          start = Math.max(0, idx - 9);
        return `<button data-act="result" data-arg="${r.id}"><i class="tile">${icon(["", "Chat", "FileDocument", "ImageSquare", "FileDocument"][r.kind], 23)}</i><span>${highlighted(r.title, q)}<small>${start ? "…" : ""}${highlighted(r.text.slice(start, start + 90), q)}</small></span></button>`;
      })
      .join("") +
    (!rows.length ? '<div class="nothing">没有找到相关结果</div>' : "");
  clearTimeout(loadingTimer);
  if (q) {
    el.insertAdjacentHTML(
      "beforeend",
      '<div class="skeleton">' + "<div><i></i><span></span></div>".repeat(4) + "</div>",
    );
    loadingTimer = setTimeout(() => $(".skeleton", el)?.remove(), 420);
  }
  el.scrollTop = 0;
}
function openSearch() {
  searchList = threads
    .filter((t) => t.archived === archived && (t.rows.length || t.draft))
    .map((t) => ({
      ...t,
      kind: 1,
      text: t.rows
        .map((m) => (m.user ? [m.quote, m.text].join(" ") : plain(m.text)))
        .concat(t.draft)
        .join(" ")
        .trim()
        .replace(/\s+/g, " "),
    }))
    .concat(library);
  category = 0;
  pinnedOnly = false;
  drawer.inert = true;
  searchPanel.inert = false;
  searchPanel.hidden = false;
  searchPanel.innerHTML = `<div class="filter"></div><div id="matches" class="scroll"></div><div class="searchFoot">${searchBox("query", "搜索")}${btn("clearQuery", "清空", "XCircleFilledCrossedClose", "dismissQuery", "", "20")}${round("leaveSearch", "关闭搜索", "XCrossed")}</div>`;
  bindScrollSearch("#query", () => {
    if (!$("#query").value) category = 0;
    results();
  });
  results();
  $("#query").focus();
}
function leaveSearch() {
  searchPanel.hidden = true;
  searchPanel.replaceChildren();
  drawer.inert = false;
}
Object.assign(actions, {
  drawer: openDrawer,
  preview,
  search: openSearch,
  leaveSearch,
  choose: (id) => chooseThread(findThread(id)),
  archiveList() {
    archived = !archived;
    drawDrawer();
    $(".scroll", drawer).scrollTop = 0;
  },
  pin(id) {
    const t = findThread(id);
    t.pinned = !t.pinned;
    historyChange(t);
  },
  archive(id) {
    const t = findThread(id);
    t.archived = !t.archived;
    historyChange(t);
  },
  rename(id) {
    const t = findThread(id);
    dialog("重命名", {
      value: t.title,
      accept: "保存",
      run: (v) => {
        delete t.pendingTitle;
        t.title = v;
        historyChange(t);
      },
    });
  },
  deleteChat(id) {
    const t = findThread(id);
    dialog("删除聊天？", {
      body: t.title,
      accept: "删除",
      danger: true,
      run() {
        threads = threads.filter((item) => item !== t);
        historyChange(t);
      },
    });
  },
  shareProfile(id) {
    hideOverlay();
    const t = findThread(id);
    share(t.title + "\n" + t.summary);
  },
  details(id) {
    const t = findThread(id);
    dialog(t.title, { body: t.summary });
  },
  threadActions(id, b) {
    pop(historyMenu(findThread(id)), "threadOptions");
  },
  category(i) {
    category = +i;
    results();
  },
  clearQuery() {
    $("#query").value = "";
    category = 0;
    results();
    $("#query").focus();
  },
  filter(_, b) {
    placeMenu([["仅看置顶聊天", pinnedOnly ? "Check" : "Pin", "onlyPin"]], b);
  },
  onlyPin() {
    hideOverlay();
    pinnedOnly = !pinnedOnly;
    results();
  },
  result(id) {
    recent = [id, ...recent.filter((r) => r !== id)].slice(0, 10);
    if (findThread(id)) {
      leaveSearch();
      chooseThread(findThread(id));
      return;
    }
    const item = library.find((r) => r.id === id);
    pop(
      `<section class="resultSheet"><header>${esc(item.title)}${btn("close", "完成", "", "blue")}</header>${item.kind === 3 ? '<div class="stars">⁺ ⋆ ⊹ ✧ ˚ ．<br> ✦　⭒  ⁺　　✩<br> ⋆　　✧ ✧ ✧　·<br>　✦ 　.　 ⁺　✴</div>' : ""}<p>${esc(item.text)}</p></section>`,
      "dim",
    );
  },
});
