"use strict";
// Event delegation keeps message actions available as the transcript changes.
function dismiss() {
  if (cancelMic) return cancelMic();
  if (!overlay.hidden) return hideOverlay();
  if (!pages.hidden) return back();
  if (!searchPanel.hidden) return leaveSearch();
  if (!drawer.hidden) return closeDrawer();
  if (projectRoute) return actions.returnProject();
  if (expanded) {
    document.activeElement.blur();
    setCompact();
  }
}
let gesture = null,
  holdTimer,
  suppress = 0;
function hold(b) {
  const kind = b?.dataset.hold;
  if (!kind) return;
  clearTimeout(holdTimer);
  gesture = null;
  suppress = performance.now() + 380;
  actions[kind](b.dataset.arg, b);
}
function holdTarget(e) {
  return e.target.closest("[data-hold]");
}
const quoteAction = document.createElement("button");
quoteAction.className = "glass quoteAction";
quoteAction.dataset.act = "quote";
quoteAction.textContent = "询问 ChatNest";
quoteAction.hidden = true;
quoteAction.addEventListener("mousedown", e => e.preventDefault());
// WebKit clears the selection on touch before it dispatches the synthetic click.
quoteAction.addEventListener("touchstart", e => {
  e.preventDefault();
  actions.quote("", quoteAction);
}, {passive:false});
app.append(quoteAction);
function positionQuoteAction() {
  const selection = getSelection();
  quoteAction.hidden = true;
  delete quoteAction.dataset.snippet;
  if (tab !== "home" || !overlay.hidden || !drawer.hidden || !pages.hidden || !selection?.rangeCount || selection.isCollapsed) return;
  const range = selection.getRangeAt(0);
  const container = range.commonAncestorContainer;
  const answer = (container.nodeType === 1 ? container : container.parentElement)?.closest(".answer");
  const snippet = selection.toString().trim();
  if (!snippet || !answer || !messages.contains(answer) || !$(".reactions",answer)) return;
  const box = range.getBoundingClientRect(), bounds = app.getBoundingClientRect();
  if (box.bottom < bounds.top || box.top > composer.getBoundingClientRect().top) return;
  quoteAction.dataset.snippet = snippet;
  quoteAction.hidden = false;
  quoteAction.style.left = Math.max(8, Math.min(bounds.width - quoteAction.offsetWidth - 8,
    box.left - bounds.left + (box.width - quoteAction.offsetWidth)/2)) + "px";
  const y = box.top - bounds.top;
  quoteAction.style.top = (y > 106 ? y - 52 : box.bottom - bounds.top + 8) + "px";
}
document.addEventListener("selectionchange", positionQuoteAction);
feed.addEventListener("scroll", () => { if (!quoteAction.hidden) positionQuoteAction(); }, {passive:true});
app.addEventListener("contextmenu", (e) => {
  const b = holdTarget(e);
  if (!b) return;
  e.preventDefault();
  if (overlay.hidden) hold(b);
});
app.addEventListener("pointerdown", (e) => {
  if (e.button !== 0 || !e.isPrimary) return;
  suppress = 0;
  const b = holdTarget(e);
  if (b && overlay.hidden) holdTimer = setTimeout(() => hold(b), 480);
  if (!overlay.hidden || e.target.closest("input,textarea,select,[data-drag]")) return;
  const x = e.clientX - app.getBoundingClientRect().left;
  const mode = !pages.hidden ? "sheet" : !searchPanel.hidden ? "search" : !drawer.hidden ? "drawer" : "stage";
  if (mode === "stage" && (e.target.closest("pre,.mdTable,[contenteditable=true]") ||
      (e.pointerType === "mouse" && e.target.closest(".answer")) || !getSelection()?.isCollapsed)) return;
  gesture = { x: e.clientX, y: e.clientY, left: x, mode, at: performance.now(), dir: "", origin: e.target };
});
app.addEventListener("pointermove", (e) => {
  if (!gesture) return;
  const g = gesture,
    dx = e.clientX - g.x,
    dy = e.clientY - g.y;
  if (Math.abs(dx) + Math.abs(dy) > 9) clearTimeout(holdTimer);
  if (!g.dir && Math.abs(dy) > 9 && Math.abs(dy) * 1.2 >= Math.abs(dx)) {
    gesture = null;
    return;
  }
  if (!g.dir && Math.abs(dx) > 10) {
    if (g.mode === "stage" && dx > 0) {
      if (!getSelection()?.isCollapsed) { gesture = null; return; }
      if (projectRoute) {
        g.dir = "projectBack";
        g.preview = document.createElement("section");
        g.preview.className = "sheet hub space projectPreview";
        g.preview.inert = true;
        g.preview.innerHTML = '<div class="sheetContent scroll">' + settingsPages.space() + '</div>';
        stage.before(g.preview);
        g.preview.firstChild.scrollTop = projectRoute.stack.at(-1).scroll;
        stage.classList.add("projectSlide");
      } else {
        g.dir = "open";
        openDrawer(true);
      }
    } else if (g.mode === "drawer" && dx < 0) g.dir = "close";
    else if (g.mode === "search") g.dir = "category";
    else if (g.mode === "sheet" && dx > 0 && !g.origin.closest(".referenceStrip") &&
             (g.left < 42 || g.origin.closest(".sheet.hub"))) {
      g.dir = "back";
      g.sheet = pages.querySelector(".sheet");
      g.sheet.classList.add("returning");
    }
    else {
      gesture = null;
      return;
    }
    if (g.dir === "open" || g.dir === "close") {
      cancelAnimationFrame(drawerFrame);
      const room = g.dir === "open" ? app.clientWidth - g.left : g.left;
      g.travel = Math.max(44, Math.min(app.clientWidth * 0.68, room - 12));
      g.from = drawerProgress;
    }
    app.setPointerCapture(e.pointerId);
  }
  if (g.dir === "open" || g.dir === "close") {
    paintDrawer(g.from + dx / g.travel);
  } else if (g.dir === "projectBack") {
    const x = Math.max(0, Math.min(dx,app.clientWidth));
    g.preview.style.translate = (x - app.clientWidth) * 0.30 + "px 0";
    stage.style.setProperty("--return-x", x + "px");
  } else if (g.dir === "back") {
    if (g.sheet.classList.contains("hub")) g.sheet.style.setProperty("--return-x", Math.max(dx, 0) + "px");
    else g.sheet.style.transform = `translateX(${Math.max(dx, 0)}px)`;
  }
});
function endGesture(e) {
  clearTimeout(holdTimer);
  if (!gesture) return;
  const g = gesture;
  gesture = null;
  if (!g.dir) return;
  suppress = performance.now() + 360;
  const dx = e.clientX - g.x,
    pass =
      e.type === "pointerup" &&
      (Math.abs(dx) > app.clientWidth * 0.31 ||
        (Math.abs(dx) > 36 && Math.abs(dx) / (performance.now() - g.at) > 0.32));
  if (g.dir === "projectBack") {
    g.preview.remove();
    stage.classList.remove("projectSlide");
    stage.style.removeProperty("--return-x");
    if (pass && dx > 0 && overlay.hidden) actions.returnProject();
  } else if (g.dir === "open" || g.dir === "close") {
    const speed = dx / Math.max(1, performance.now() - g.at);
    const open = e.type !== "pointerup" ? g.dir === "close" :
      Math.abs(speed) > 0.45 && Math.abs(dx) > 24 ? speed > 0 : drawerProgress >= 0.5;
    finishDrawer(open);
  } else if (g.dir === "category" && Math.abs(dx) > 45 && $("#query")?.value)
    actions.category(Math.max(0, Math.min(4, category + (dx < 0 ? 1 : -1))));
  else if (g.dir === "back") {
    if (!g.sheet.isConnected) return;
    if (pass && dx > 0 && overlay.hidden) back();
    else {
      g.sheet.classList.remove("returning");
      g.sheet.style.removeProperty("--return-x");
      g.sheet.style.transform = "";
    }
  }
}
for (const ev of ["pointerup", "pointercancel"]) window.addEventListener(ev, endGesture);
app.addEventListener("click", (e) => {
  if (performance.now() < suppress) {
    e.preventDefault();
    return;
  }
  const target = e.target,
    b = target.closest("[data-act]");
  if (target === overlay || target === pages) return dismiss();
  if (b) {
    const { act, arg } = b.dataset;
    if (actions[act]) actions[act](arg ?? "", b);
    return;
  }
  if (
    drawer.contains(target) &&
    !target.closest("button") &&
    e.clientX - drawer.getBoundingClientRect().left > app.clientWidth * 0.65
  )
    return closeDrawer();
  if (stage.contains(target) && !target.closest("#lower,button")) setCompact();
});
document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") {
    e.preventDefault();
    dismiss();
  }
  if (e.key === "F10" && e.shiftKey) hold(e.target.closest("[data-hold]"));
});
feed.addEventListener(
  "scroll",
  () => {
    follow = feed.scrollHeight - feed.clientHeight - feed.scrollTop < 30;
    checkJump();
  },
  { passive: true },
);
feed.addEventListener(
  "wheel",
  (e) => {
    if (e.deltaY < 0) follow = false;
  },
  { passive: true },
);
function syncLayers() {
  const top = [overlay, pages, searchPanel, drawer, stage].find((el) => !el.hidden);
  for (const el of [stage, drawer, searchPanel, pages, overlay]) el.inert = el !== top;
}
for (const region of [drawer, searchPanel, pages, overlay])
  new MutationObserver(syncLayers).observe(region, { attributes: true, attributeFilter: ["hidden"] });
function viewport() {
  const vv = window.visualViewport;
  if (vv && vv.scale < 1.05) {
    document.body.style.height = vv.height + "px";
    document.body.style.top = vv.offsetTop + "px";
    app.classList.toggle("keyboard", window.innerHeight - vv.height > 95);
    updateTabVisibility();
  }
  if (expanded && $("#editor")) resizeInput($("#editor"));
  layout();
  if (tab === "home" && expanded && current.quote && follow) toEnd(false);
}
window.visualViewport?.addEventListener("resize", viewport);
window.visualViewport?.addEventListener("scroll", viewport);
window.addEventListener("resize", viewport);
composer.addEventListener("transitionend", layout);
new ResizeObserver(layout).observe(composer);
autoTheme.addEventListener("change", applyTheme);
function clock() {
  $("#status time").textContent = new Date().toTimeString().slice(0, 5);
}
clock();
setInterval(clock, 10000);
setInterval(greet, 60000);
applyTheme();
async function startChat() {
if (live) {
  app.inert = true;
  await restoreChats();
  app.inert = false;
}
showTab();
if (live === "local") loadModels();
if (live === "private") openPage("connection");
viewport();
}
startChat();
if (!live && location.protocol !== "file:" && "serviceWorker" in navigator)
  navigator.serviceWorker.register("./sw.js").catch(() => {});
