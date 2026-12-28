"use strict";
// Event delegation keeps message actions available as the transcript changes.
function dismiss() {
  if (!overlay.hidden) return hideOverlay();
  if (!pages.hidden) return back();
  if (!searchPanel.hidden) return leaveSearch();
  if (!drawer.hidden) return closeDrawer();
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
app.addEventListener("contextmenu", (e) => {
  const b = e.target.closest("[data-hold]");
  if (!b) return;
  e.preventDefault();
  if (overlay.hidden) hold(b);
});
app.addEventListener("pointerdown", (e) => {
  if (e.button !== 0 || !e.isPrimary) return;
  suppress = 0;
  const b = e.target.closest("[data-hold]");
  if (b && overlay.hidden) holdTimer = setTimeout(() => hold(b), 480);
  if (!overlay.hidden || e.target.closest("input,textarea,select,[data-drag]")) return;
  const x = e.clientX - app.getBoundingClientRect().left;
  const mode = !pages.hidden
    ? "sheet"
    : !searchPanel.hidden
      ? "search"
      : !drawer.hidden
        ? "drawer"
        : "stage";
  gesture = { x: e.clientX, y: e.clientY, left: x, mode, at: performance.now(), dir: "", origin: e.target };
});
app.addEventListener("pointermove", (e) => {
  if (!gesture) return;
  const g = gesture,
    dx = e.clientX - g.x,
    dy = e.clientY - g.y;
  if (Math.abs(dx) + Math.abs(dy) > 9) clearTimeout(holdTimer);
  if (!g.dir && Math.abs(dy) > 10 && Math.abs(dy) > Math.abs(dx)) {
    gesture = null;
    return;
  }
  if (!g.dir && Math.abs(dx) > 10) {
    if (g.mode === "stage" && g.left < 36 && dx > 0) {
      g.dir = "open";
      openDrawer();
    } else if (g.mode === "drawer" && dx < 0) g.dir = "close";
    else if (g.mode === "search") g.dir = "category";
    else if (g.mode === "sheet" && dx > 0 && g.left < 42) g.dir = "back";
    else {
      gesture = null;
      return;
    }
    app.setPointerCapture(e.pointerId);
  }
  if (g.dir === "open" || g.dir === "close") {
    const p = Math.min(1, Math.max(0, (g.dir === "open" ? 0 : 1) + dx / app.clientWidth));
    drawer.style.cssText = `animation:none;opacity:${p};transform:translateX(${(p - 1) * 60}px)`;
  } else if (g.dir === "back") $(".sheet").style.transform = `translateX(${Math.max(dx, 0)}px)`;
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
  if (g.dir === "open" || g.dir === "close") {
    drawer.removeAttribute("style");
    if ((g.dir === "close") === pass) closeDrawer();
  } else if (g.dir === "category" && Math.abs(dx) > 45 && $("#query")?.value)
    actions.category(Math.max(0, Math.min(4, category + (dx < 0 ? 1 : -1))));
  else if (g.dir === "back") {
    if (pass) back();
    else $(".sheet").style.transform = "";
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
  }
  if (expanded && $("#editor")) resizeInput($("#editor"));
  layout();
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
applyTheme();
showTab();
viewport();
if (location.protocol !== "file:" && "serviceWorker" in navigator)
  navigator.serviceWorker.register("./sw.js").catch(() => {});
