"use strict";
let siteIcons = {};
if (location.protocol !== "file:") {
  fetch("./src/SiteIcons.json").then(r => r.json()).then(data => { siteIcons = data; }).catch(() => {});
}
// Shared by the self-hosted stream and the offline preview.
function webSite(raw) {
  try {
    const url = new URL(raw);
    if (!/^https?:$/.test(url.protocol) || url.username || url.password) return;
    return { url: url.href, name: url.hostname.replace(/^www\./, "") };
  } catch {}
}
function siteMark(name) {
  const hue = [...name].reduce((n, ch) => (n * 31 + ch.charCodeAt(0)) % 360, 0);
  const remote = live && prefs.siteIcons && /^[a-z0-9.-]+\.[a-z]{2,}$/.test(name);
  const local = Object.hasOwn(siteIcons,name) ? siteIcons[name] : null;
  const image = local
    ? '<img alt="" src="data:image/png;base64,' + esc(local) + '">'
    : remote
    ? '<img referrerpolicy="no-referrer" alt="" src="https://www.google.com/s2/favicons?sz=32&amp;domain=' + esc(name) + '">'
    : "";
  return '<span aria-hidden="true" class="mark" style="--h:' + hue + '">' + esc(name[0].toUpperCase()) + image + '</span>';
}
messages.addEventListener("error", e => {
  if (e.target.matches(".mark img")) e.target.remove();
}, true);
function siteLink(site, cls = "site") {
  return '<a class="' + cls + '" href="' + esc(site.url) + '" target="_blank" rel="noopener noreferrer">' +
    siteMark(site.name) + '<span>' + esc(site.name) + '</span></a>';
}
function searchPanelHTML(a, index, state = {}) {
  const active = a.seconds == null;
  const sites = a.sites.map(webSite).filter(Boolean);
  const n = sites.length;
  const open = active || state.expanded;
  const chips = active ? !state.hide : state.show;
  function toggle(action, title, expanded, cls = "traceTitle") {
    return '<button class="' + cls + '" data-act="trace" data-arg="' + index + ':' + action +
      '" aria-expanded="' + !!expanded + '">' + title + (cls === "traceTitle" ? '<i class="chev"></i>' : '') + '</button>';
  }
  const seconds = Number(a.seconds);
  const elapsed = seconds < 60 ? seconds + "s" : Math.floor(seconds / 60) + "m " + seconds % 60 + "s";
  if (!active && a.generatingImage && !a.text) return '<section class="trace">生成用时 ' + elapsed + '</section>';
  let html = active ? "" : toggle("expanded", (a.generatingImage ? "生成用时 " : "思考了 ") + elapsed, open);
  if (open) {
    let inner = a.text ? '<div class="preface">' + markdown(a.text) + '</div>' : "";
    if (a.searching) {
      const label = (active ? "正在搜索" : "已搜索") + (n ? " " + n + " 个网站" : "网页");
      const first = n ? sites[active && !reduced.matches ? Math.floor(performance.now()/950) % n : 0] : null;
      const mark = first ? siteMark(first.name) : '<span class="mark skeleton"></span>';
      const text = mark + '<span class="' + (active ? "thinking" : "") + '">' + label + '</span>';
      inner += n ? toggle(active ? "hide" : "show", text, chips)
        : '<div class="traceTitle">' + text + '</div>';
      if (chips && n) {
        inner += '<div class="sites">' + sites.slice(0, state.all ? n : 8).map(site => siteLink(site)).join("") +
          (n > 8 ? toggle("all", state.all ? "折叠显示" : "再显示 " + (n - 8) + " 个", state.all, "site more") : "") +
          '</div>';
      }
    } else if (active) inner += '<div class="thinking">' + (a.generatingImage ? "正在生成图像" : "正在思考") + '</div>';
    html += '<div class="traceBody">' + inner + '</div>';
  }
  return '<section class="trace' + (active ? ' liveTrace' : '') + '">' + html + '</section>';
}

actions.trace = (arg, button) => {
  const [index, op] = arg.split(":");
  const c = activeChat(), row = index === "-1" ? c : c.rows[+index];
  const a = index === "-1" ? c.activity : row.activity;
  const state = row.folds ??= {};
  state[op] = !state[op];
  const anchor = button.closest(".trace"), before = anchor.getBoundingClientRect().top;
  follow = false;
  const oldHeight = anchor.offsetHeight;
  anchor.outerHTML = searchPanelHTML(a, index, state);
  const updated = messages.querySelector('[data-act="trace"][data-arg="' + arg + '"]');
  if (updated) {
    feed.scrollTop += updated.closest(".trace").getBoundingClientRect().top - before;
    updated.focus({preventScroll:true});
    if (!reduced.matches) {
      const trace = updated.closest(".trace");
      trace.animate([{height: oldHeight + "px"}, {height:trace.offsetHeight + "px"}],
        { duration:210, easing:"ease-out" });
    }
  }
  checkJump();
};

function startRotation(c) {
  let i = 0;
  return setInterval(() => {
    const sites = c.activity?.sites;
    if (reduced.matches || !sites || sites.length < 2) return;
    const mark = messages.querySelector(".liveTrace .traceTitle .mark");
    const site = webSite(sites[++i % sites.length]);
    if (mark && site) mark.outerHTML = siteMark(site.name);
  }, 950);
}

async function* searchDemo() {
  const sites = ("nasa.gov esa.int skyandtelescope.org space.com earthsky.org timeanddate.com " +
    "jpl.nasa.gov rmg.co.uk science.nasa.gov noirlab.edu iau.org eso.org " +
    "hubblesite.org webb.nasa.gov starwalk.space heavens-above.com aavso.org spaceweather.com")
    .split(" ").map(name => "https://" + name + "/");
  const text = "好呀，先帮你找找今晚抬头就能认出的星星，再看看怎么用它们辨方向。";
  await wait(850);
  for (let n = 2; n <= text.length + 1; n += 2) {
    yield { type:"activity",text:text.slice(0,n),sites:[],demo:true };
    await wait(65);
  }
  for (const [n, delay] of [[0,600],[6,2700],[18,1400]]) {
    yield { type:"activity",text,sites:sites.slice(0,n),searching:true,demo:true };
    await wait(delay);
  }
  const answer = "晴天的话，可以先找北斗七星。它像一把大勺子，认出勺口那两颗星，就有方向了。\n\n### 怎么找到北极星？\n\n" +
    "沿着勺口两颗星的连线往外延伸大约五倍，就能找到北极星。 ([nasa.gov](https://science.nasa.gov/solar-system/skywatching/what-is-the-north-star-and-how-do-you-find-it/))\n\n" +
    "北极星不像其他星星那样明显移动，很适合用来辨认北方。";
  for (let n = 0; n < answer.length;) {
    const end = answer.startsWith("([", n) ? answer.indexOf("\n", n) : n + 2;
    yield {type:"delta",text:answer.slice(n,end)};
    n = end;
    await wait(62);
  }
  yield {type:"done"};
}
