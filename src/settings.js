"use strict";
let stack = [],
  draft,
  styleTab = 0,
  healthOnly = false,
  noteIndex = -1,
  section = "",
  pluginQuery = "",
  memoryQuery = "";
const titles = {
  settings: "设置",
  general: "常规",
  custom: "自定义",
  account: "",
  editAccount: "编辑资料",
  profile: "自定义 ChatGPT",
  memory: "记忆",
  saved: "保存的记忆",
  note: "添加记忆",
  behavior: "",
  plugins: "插件",
  projects: "项目",
  sort: "重新排序",
};
const group = (html) => `<div class="group">${html}</div>`;
const line = (title, img, action = "placeholder", arg = title, detail = "", chevron = true, sub = "") =>
  `<button class="setting" data-act="${action}" data-arg="${esc(arg)}">${icon(img, 23)}<span>${esc(title)}${sub ? "<small>" + esc(sub) + "</small>" : ""}</span><em>${esc(detail)}</em>${chevron ? icon("ChevronRight", 17) : ""}</button>`;
function toggle(text, key, img = "") {
  return `<label class="setting">${icon(img, 23)}<span>${text}</span><input type="checkbox" role="switch" data-pref="${key}" ${prefs[key] ? "checked" : ""}></label>`;
}
function note(text) {
  return `<div class="note">${text}</div>`;
}
function openPage(key) {
  hideOverlay();
  if (key === "behavior") {
    draft = structuredClone(prefs);
    styleTab = 0;
  }
  if (key === "saved") {
    healthOnly = false;
    memoryQuery = "";
  }
  if (key === "plugins") {
    section = "";
    pluginQuery = "";
  }
  if (stack.length) stack.at(-1).scroll = $(".sheetContent").scrollTop;
  stack.push({ key, scroll: 0 });
  pages.hidden = false;
  stage.inert = true;
  drawer.inert = true;
  renderPage();
}
function back() {
  if (section && stack.at(-1)?.key === "plugins") {
    section = "";
    pluginQuery = "";
    return renderPage(true);
  }
  stack.pop();
  if (stack.length) return renderPage(false, true);
  pages.hidden = true;
  pages.replaceChildren();
  stage.inert = !drawer.hidden;
  drawer.inert = false;
  header();
  drawTabs();
  if (!drawer.hidden) drawDrawer();
  if (tab === "kernel") syncComposer();
}
const infoLink = ' <button class="blue" data-act="memoryInfo">了解更多</button>';
const serviceRows = (arr) =>
  group(
    arr.map(([label, img, detail]) => line(label, img, "placeholder", label, detail || "未连接")).join(""),
  );
const settingsPages = {
  settings() {
    const opts = [
      ["常规", "SettingsCog", "page", "general"],
      ["钱包", "CreditCard"],
      ["用量与限额", "Analytics"],
      ["通知", "Bell"],
      ["语音", "Voice4Bars"],
      ["安全防护", "ShieldCheck"],
      ["账户安全与登录", "LockKeyHole"],
      ["Codex", "localDesktop"],
      ["存储", "localStorage"],
      ["数据管理", "Archive"],
    ];
    return (
      group(toggle("新版 ChatGPT 界面", "modern", "Flask")) +
      note("通过全新设计的主屏幕和新增标签页，探索 ChatGPT 的更多用法。") +
      group(
        `<div class="setting upsell"><span>借助 ChatGPT 解锁更多可能<small>获得更高限额及高级功能使用权。</small></span>${btn("placeholder", "升级", "", "solid")}</div>`,
      ) +
      group(
        line("账户", "AvatarProfile", "page", "account", prefs.nickname) +
          line("添加账户", "PlusLg", "placeholder", "添加账户", "", false),
      ) +
      group(line("自定义 ChatGPT", "SettingsSlider", "page", "custom", "", true, "个性、记忆、插件等")) +
      group(opts.map((a) => line(...a)).join("")) +
      group(line("退出登录", "ExitLogout", "placeholder", "退出登录", "", false))
    );
  },
  general() {
    return (
      group(
        `<label class="setting"><span>外观</span><select id="theme">${["跟随系统", "浅色", "深色"].map((v, i) => `<option value="${i}" ${prefs.theme === i ? "selected" : ""}>${v}</option>`).join("")}</select></label>` +
          toggle("头像动画", "animate"),
      ) +
      group(
        btn("defaultOrder", "恢复默认卡片顺序", "", "setting blue") +
          (prefs.pinned ? btn("unpinTool", "取消置顶", "", "setting blue") : ""),
      )
    );
  },
  profile() {
    return (
      note("助手名称") +
      group(
        `<input class="wide" id="assistantName" maxlength="24" aria-label="助手名称" value="${esc(prefs.name)}">` +
          toggle("头像动画", "animate"),
      ) +
      note("名称和头像动画仅在本机生效，聊天使用本地模拟回复。")
    );
  },
  account() {
    return (
      `<button class="avatar" aria-label="编辑资料" data-act="page" data-arg="editAccount"><span>${esc(prefs.avatar)}${icon("Pencil", 16)}</span>${esc(prefs.nickname)}</button>` +
      group(
        line("电子邮件", "Email", "placeholder", "电子邮件", "未绑定", false) +
          line("电话号码", "Phone", "placeholder", "电话号码", "未绑定", false) +
          line("订阅", "PlusSquareAdd", "placeholder", "订阅", "本地预览", false) +
          line("恢复购买", "ArrowRotateCw", "placeholder", "恢复购买", "", false) +
          line("年龄", "User", "placeholder", "年龄", "未设置", false),
      ) +
      group(line("添加账户", "PlusLg", "placeholder", "添加账户", "", false))
    );
  },
  editAccount() {
    return group(
      `<label class="setting">昵称<input id="nickname" maxlength="24" value="${esc(prefs.nickname)}"></label><div class="emoji">${["🌙", "🌻", "🪐", "🌿", "🌊", "☁️", "🌈"].map((a) => `<label><input type="radio" name="avatar" value="${a}" ${a === prefs.avatar ? "checked" : ""}><span>${a}</span></label>`).join("")}</div>`,
    );
  },
  custom() {
    return (
      group(
        line("插件", "cardPlugins", "page", "plugins", `已添加 ${prefs.installed.length} 个`) +
          line("记忆", "prefMemory", "page", "memory") +
          line("行为", "prefBehavior", "page", "behavior", prefs.tone),
      ) +
      serviceRows([
        ["电子邮箱", "prefMail"],
        ["日历", "prefCalendar"],
        ["联系人", "prefContact"],
        ["提醒事项", "prefReminder", "连接"],
        ["钱包", "prefWallet", "不可用"],
        ["密码", "prefPassword"],
        ["财务", "cardFinance"],
      ]) +
      serviceRows([
        ["设备", "prefDevice", "本机"],
        ["浏览器", "prefBrowser"],
        ["位置", "prefLocation", "关"],
      ])
    );
  },
  memory() {
    return (
      group(toggle("启用记忆", "memory")) +
      note("开启后可在本机查看和管理保存的记忆，关闭不会删除已有条目。" + infoLink) +
      (prefs.memory
        ? group(line("保存的记忆", "", "page", "saved")) +
          note("记忆只保存在本机，不会发送给模型或第三方服务。" + infoLink)
        : "")
    );
  },
  saved() {
    return `<div class="memoryIntro">这是旧版记忆的本地预览。你可以搜索、筛选或修改这里的示例和自己添加的条目。${infoLink}${btn("memoryInfo", "试用增强记忆功能", "", "solid")}</div><div id="notes"></div>`;
  },
  note() {
    const n = prefs.notes[noteIndex];
    return (
      group(
        `<textarea id="noteText" rows="6" placeholder="添加记忆" aria-label="记忆内容">${esc(n?.text)}</textarea><label class="setting">健康<input role="switch" type="checkbox" id="health" ${(n ? n.health : healthOnly) ? "checked" : ""}></label>`,
      ) + (n ? group(btn("deleteNote", "删除这条记忆", "", "setting red")) : "")
    );
  },
  behavior() {
    return (
      group(
        `<div class="intro">${icon("prefBehavior", 31)}<h3>行为</h3>选择 ChatGPT 回复你和为你处理任务的方式。</div>`,
      ) +
      `<div class="segments">${["ChatGPT", prefs.name].map((v, i) => btn("styleTab", v, "", styleTab === i ? "on" : "", i)).join("")}</div><b class="caption">${styleTab ? "“" + esc(prefs.name) + "”的任务处理方式" : "ChatGPT 的回复方式"}</b>` +
      group(
        `<textarea id="instructions" aria-label="自定义指令" rows="6">${esc(draft.instructions[styleTab])}</textarea>`,
      ) +
      (styleTab
        ? note("这里只保存在本机。" + esc(prefs.name) + " 当前使用示例回复，不会执行指令。")
        : group(
            line("风格和语气", "", "toneMenu", "", draft.tone, false) +
              ["亲切程度", "热情程度", "标题和列表", "表情符号"]
                .map(
                  (l, i) =>
                    `<label class="setting">${l}<input aria-label="${l}" style="--percent:${draft.sliders[i] * 50}%" type="range" min="0" max="2" step="1" value="${draft.sliders[i]}" data-slider="${i}"></label>`,
                )
                .join(""),
          ))
    );
  },
  plugins() {
    return '<div id="pluginList"></div>';
  },
  projects() {
    return (
      note("在本机创建临时项目") +
      group(
        `<div class="setting"><input maxlength="48" id="project" placeholder="项目名称" aria-label="项目名称">${btn("addProject", "创建", "", "blue")}</div>`,
      ) +
      (projects.length
        ? group(
            projects
              .map(
                (v, i) =>
                  `<div class="setting project"><span>${esc(v)}</span>${btn("deleteProject", "移除", "TrashRemove", "red", i, 21)}</div>`,
              )
              .join(""),
          )
        : "")
    );
  },
  sort() {
    return group(
      prefs.order
        .map(
          (n, i) =>
            `<div class="setting sortLine">${icon(art[cards.indexOf(n)])}<span>${n}</span>${btn("up", "上移", "ChevronLeft", "up", i, 18)}${btn("down", "下移", "ChevronRight", "down", i, 18)}<button data-drag="${i}" aria-label="拖动排序">${icon("Drag")}</button></div>`,
        )
        .join(""),
    );
  },
};
function renderPage(retain = false, backwards = false) {
  const { key, scroll } = stack.at(-1),
    pos = retain ? $(".sheetContent")?.scrollTop : scroll;
  const close = stack.length === 1 && ["settings", "profile"].includes(key);
  const right =
    {
      settings: round("about", "关于", "Info"),
      saved: round("noteMenu", "记忆选项", "DotsHorizontal"),
      behavior: round("savePage", "保存", "CheckLg"),
    }[key] ||
    (["profile", "note", "editAccount"].includes(key)
      ? btn("savePage", "保存", "", "blue")
      : ["general", "sort", "projects"].includes(key)
        ? btn("back", "完成", "", "blue")
        : "");
  const title =
    key === "note" && noteIndex >= 0 ? "编辑记忆" : key === "plugins" && section ? section : titles[key];
  const search = key === "plugins" || key === "saved";
  pages.innerHTML = `<section class="sheet ${key} ${retain ? "" : backwards ? "fromLeft" : "fromRight"}">
 <header>${round("back", close ? "关闭" : "返回", close ? "XCrossed" : "ChevronLeft")}<b>${title}${key === "saved" ? "<small>旧版</small>" : ""}</b>${right || "<i></i>"}</header>
 <div class="sheetContent scroll ${search ? "withSearch" : ""}">${settingsPages[key]()}</div>
 ${search ? searchBox("catalog", key === "saved" ? "搜索记忆" : "搜索插件") : ""}</section>`;
  if (search) {
    $("#catalog").value = key === "saved" ? memoryQuery : pluginQuery;
    const update = key === "saved" ? listNotes : listPlugins;
    bindScrollSearch("#catalog", (q) => {
      update(q);
      $(".sheetContent").scrollTop = 0;
    });
    update($("#catalog").value);
  }
  $(".sheetContent").scrollTop = pos || 0;
  if (key === "behavior")
    $("#instructions").oninput = (e) => (draft.instructions[styleTab] = e.target.value);
  if (key === "projects")
    $("#project").onkeydown = (e) => {
      if (e.key === "Enter" && !e.isComposing) actions.addProject();
    };
}
function listNotes(q) {
  memoryQuery = q;
  const notes = prefs.notes
    .map((n, i) =>
      (healthOnly && !n.health) || !matches(n.text, q) ? "" : btn("editNote", n.text, "", "noteRow", i),
    )
    .join("");
  $("#notes").innerHTML = notes
    ? group(notes)
    : '<div class="nothing">没有匹配的记忆</div>' + btn("editNote", "添加记忆", "", "blue", -1);
}
const plugins = {
  热门: ["Gmail", "Google Drive", "Google Calendar", "GitHub"],
  新品推荐: ["Marketing", "Shop", "Best Buy", "DoorDash"],
  小型企业: ["Dropbox", "Intuit QuickBooks", "HubSpot"],
};
const details = {
  Gmail: "Read and manage Gmail",
  "Google Drive": "Drive, Docs, Sheets or Slides",
  "Google Calendar": "Manage Google Calendar events",
  GitHub: "Triage PRs, issues, CI, and publish flows",
  Marketing: "Research markets, plan campaigns and more",
  Shop: "Discovery & suggestions",
  "Best Buy": "Discover products",
  DoorDash: "Food ordering at your fingertips",
  Dropbox: "Find, create, and take action",
  "Intuit QuickBooks": "See insights on your business",
  HubSpot: "Review customer activity",
};
function pluginIcon(n) {
  const pic = {
    日出: "prefSun",
    画板: "prefPaint",
    财务: "cardFinance",
    GitHub: "prefGithub",
    Gmail: "prefGmail",
    "Google Drive": "prefDrive",
    "Google Calendar": "prefCalendar",
    Marketing: "prefBrowser",
    地图: "prefLocation",
    Dropbox: "prefDropbox",
    笔记: "prefMemory",
    天气: "prefSun",
    相册: "cardImages",
  }[n];
  return `<i class="tile">${pic ? icon(pic, 36) : esc(n.slice(0, 1))}</i>`;
}
function listPlugins(q) {
  pluginQuery = q;
  const installed = prefs.installed;
  const rows = (arr) =>
    arr
      .map(
        (n) =>
          `<button class="plugin" data-act="plugin" data-arg="${esc(n)}">${pluginIcon(n)}<span>${esc(n)}<small>${esc(details[n] || "本地预览")}</small></span>${icon(installed.includes(n) ? "DotsHorizontal" : "PlusLg", 24)}</button>`,
      )
      .join("");
  const title = (n) => btn("pluginGroup", n, "ChevronRight", "label pluginHeader", n, 17);
  const allPlugins = [...new Set([...Object.values(plugins).flat(), ...examples.installed])];
  const items = section === "已安装" ? installed : plugins[section] || allPlugins;
  $("#pluginList").innerHTML =
    q || section
      ? rows(items.filter((n) => matches(n + " " + (details[n] || ""), q))) ||
        '<p class="nothing">没有找到插件</p>'
      : title("已安装") +
        `<div class="installed">${installed
          .slice(0, 5)
          .map(
            (n) =>
              `<button data-act="plugin" aria-label="${esc(n)}" data-arg="${esc(n)}">${pluginIcon(n)}</button>`,
          )
          .join(
            "",
          )}${installed.length > 5 ? btn("pluginGroup", "+" + (installed.length - 5), "", "tile", "已安装") : ""}</div>` +
        Object.entries(plugins)
          .map(([name, arr]) => title(name) + rows(arr))
          .join("");
}
pages.addEventListener("change", (e) => {
  const f = e.target,
    k = f.dataset.pref;
  if (k) {
    prefs[k] = f.checked;
    save();
    drawTabs();
    header();
    if (k === "memory") renderPage(true);
  }
  if (f.id === "theme") {
    prefs.theme = +f.value;
    save();
  }
});
pages.addEventListener("input", (e) => {
  if (e.target.dataset.slider) {
    draft.sliders[+e.target.dataset.slider] = +e.target.value;
    e.target.style.setProperty("--percent", e.target.value * 50 + "%");
  }
});
Object.assign(actions, {
  page: openPage,
  back,
  settings: () => openPage("settings"),
  profile: () => openPage("profile"),
  unpinTool() {
    setPin("");
    renderPage(true);
  },
  defaultOrder() {
    prefs.order = [...cards];
    save();
    renderTools();
    toast("已恢复默认顺序");
  },
  savePage() {
    switch (stack.at(-1).key) {
      case "behavior":
        Object.assign(prefs, {
          tone: draft.tone,
          instructions: draft.instructions,
          sliders: draft.sliders,
        });
        break;
      case "editAccount":
        if (!$("#nickname").value.trim()) return toast("请输入昵称");
        prefs.nickname = $("#nickname").value.trim();
        prefs.avatar = $("[name=avatar]:checked").value;
        break;
      case "profile":
        if (!$("#assistantName").value.trim()) return toast("请输入助手名称");
        prefs.name = $("#assistantName").value.trim();
        break;
      case "note": {
        const n = { text: $("#noteText").value.trim(), health: $("#health").checked };
        if (!n.text) return toast("请输入记忆内容");
        if (noteIndex >= 0) prefs.notes[noteIndex] = n;
        else if (!prefs.automatic || !prefs.notes.some((v) => v.text === n.text && v.health === n.health))
          prefs.notes.unshift(n);
        break;
      }
    }
    save();
    back();
  },
  styleTab(i) {
    styleTab = +i;
    renderPage(true);
  },
  toneMenu(_, b) {
    placeMenu(
      examples.tones.map((n) => [n, draft.tone === n ? "Check" : "", "tone", n]),
      b,
    );
  },
  tone(v) {
    hideOverlay();
    draft.tone = v;
    renderPage(true);
  },
  memoryInfo() {
    dialog("记忆", {
      body: "这里的示例与手动添加的条目独立于线上账号。自动管理开启时，重复的新条目只保留一份。",
    });
  },
  noteMenu(_, b) {
    placeMenu(
      [
        ["筛选 · " + (healthOnly ? "健康" : "全部"), "SettingsSlider", "noteFilter"],
        ["自动管理", prefs.automatic ? "Check" : "", "automatic"],
        ["全部删除", "TrashRemove", "clearNotes", "", "red"],
        ["添加记忆", "PlusLg", "editNote", "-1"],
      ],
      b,
    );
  },
  noteFilter() {
    placeMenu(
      [
        ["全部", healthOnly ? "" : "Check", "healthFilter", "0"],
        ["健康", healthOnly ? "Check" : "", "healthFilter", "1"],
      ],
      $("[data-act=noteMenu]"),
    );
  },
  healthFilter(i) {
    hideOverlay();
    healthOnly = i === "1";
    listNotes(memoryQuery);
  },
  automatic() {
    hideOverlay();
    prefs.automatic = !prefs.automatic;
    save();
  },
  clearNotes() {
    dialog("全部删除？", {
      body: "将移除全部 " + prefs.notes.length + " 条，包括筛选结果之外的记忆。此操作无法撤销。",
      accept: "全部删除",
      danger: true,
      run() {
        prefs.notes = [];
        save();
        listNotes(memoryQuery);
      },
    });
  },
  editNote(i) {
    noteIndex = +i;
    openPage("note");
  },
  deleteNote() {
    dialog("删除这条记忆？", {
      accept: "删除",
      danger: true,
      run() {
        prefs.notes.splice(noteIndex, 1);
        save();
        back();
      },
    });
  },
  pluginGroup(n) {
    section = n;
    pluginQuery = "";
    renderPage();
  },
  plugin(n) {
    const on = prefs.installed.includes(n);
    dialog(n, {
      body: "仅更改本地示例列表，不会访问第三方账户。",
      accept: on ? "从本地移除" : "添加到本地",
      danger: on,
      run() {
        prefs.installed = on ? prefs.installed.filter((v) => v !== n) : [...prefs.installed, n];
        save();
        listPlugins(pluginQuery);
      },
    });
  },
});
