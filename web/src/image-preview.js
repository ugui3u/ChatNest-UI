"use strict";
// Local preview only. Provider streams never receive simulated image progress.
const imageCommand = "/image-demo";
const imageDuration = 10000;
async function* imageDemo(signal) {
  const text = "我来画一只趁你不在，偷偷给小窝改代码的小黑猫。";
  const caption = [..."《被抓包的小黑猫》🐈‍⬛\n\n“你听我解释，我真的只改了一行代码……”"];
  await wait(550);
  for (let n = 2; n <= text.length + 1; n += 2) {
    yield {type:"activity", text:text.slice(0,n), demo:true};
    await wait(55);
  }
  await wait(450);
  yield {type:"activity", text, demo:true, imagePreview:true};
  for (let elapsed = 0; elapsed < imageDuration && !signal.aborted; elapsed += 250) await wait(250);
  if (signal.aborted) return;
  for (let i = 0; i < caption.length; i += 2) {
    yield {type:"delta", text:caption.slice(i,i+2).join("")};
    await wait(50);
  }
  yield {type:"done"};
}

function previewImages() {
  if (job) return toast("请先等待当前回复结束");
  dialog("图像", {
    body: "在新聊天中预览生成动效和图片加载界面。仅在本机演示，不会请求生图。",
    accept: "预览动效",
    run() {
      if (job) return;
      newThread();
      current.draft = "生成一张图像，画一只在写代码的小黑猫。";
      send(true);
    },
  });
}

const imageSkeleton = '<button class="imageSkeleton" data-act="viewImage" aria-label="查看图像，正在加载"></button>';
const dotPreview = '<div class="imageField" role="progressbar" aria-label="图像生成预览"><canvas aria-hidden="true"></canvas><span></span></div>';
function animateImageField(field, demo) {
  const canvas = $("canvas",field), label = $("span",field);
  if (!demo) {
    field.setAttribute("aria-label","正在生成图像");
    label.remove();
  }
  const ctx = canvas.getContext("2d"), scale = Math.min(3,devicePixelRatio || 1);
  canvas.width = 300 * scale;
  canvas.height = 400 * scale;
  ctx.scale(scale,scale);
  const start = performance.now();
  let last = -1000;
  function frame(now) {
    if (!field.isConnected) return;
    const age = Math.max(0,now-start);
    if (now - last >= (reduced.matches ? 250 : 32)) {
      last = now;
      if (demo) {
        const percent = Math.min(90,Math.floor(5 + 85 * Math.pow(age / imageDuration, .78)));
        label.textContent = percent + "%";
        field.setAttribute("aria-valuenow",percent);
      }
      const t = reduced.matches ? 3 : age/1000;
      const ax = .5+.31*Math.sin(t*1.62), ay = .46+.32*Math.cos(t*1.17);
      const bx = .5+.32*Math.cos(t*1.38), by = .54+.33*Math.sin(t*1.44);
      const phase = .74+.22*Math.sin(t*1.8-1);
      const light = (dx,dy) => Math.exp(-7*dx*dx-10*dy*dy);
      ctx.clearRect(0,0,300,400);
      ctx.fillStyle = "#0daef5";
      for (let row=0; row<30; row++) for (let col=0; col<22; col++) {
        const x = (10+col*280/21)/300, y = (7+row*386/29)/400;
        const power = Math.min(1,(light(x-ax,y-ay)+light(x-bx,y-by))*phase);
        ctx.globalAlpha = .14+.82*power;
        ctx.beginPath();
        ctx.arc(x*300,y*400,.7+2.1*power,0,2*Math.PI);
        ctx.fill();
      }
    }
    requestAnimationFrame(frame);
  }
  frame(start);
}

Object.assign(custom, {
  ImageDownload: '<path d="M4 12v6q0 2 2 2h12q2 0 2-2v-6M12 3v12m-5-5 5 5 5-5"/>',
  ImageEdit: '<path d="M19 16a9 9 0 1 0-4 4l5 1-1-5ZM9 12h6m-3-3v6"/>',
  ImageResize: '<rect x="6" y="6" width="12" height="12" rx="3"/><path d="M16 2h4q2 0 2 2v4M8 22H4q-2 0-2-2v-4"/>',
  ImageMark: '<path d="M2 13C7 6 12 1 15 4S3 18 7 20s9-11 12-8-6 10-1 9l4-3"/>',
  ImageErase: '<path d="M3 12 12 3q2-2 4 0l5 5q2 2 0 4l-9 9q-2 2-4 0l-5-5q-2-2 0-4ZM7 8l9 9"/>',
});
actions.imageUnavailable = () => toast("本地预览中还没有可操作的图片");
actions.viewImage = (_, button) => {
  const rect = button.getBoundingClientRect(), bounds = app.getBoundingClientRect();
  const photo = button.querySelector("img")?.src;
  const controls = [["编辑","ImageEdit"],["调整大小","ImageResize"],["标注","ImageMark"],["移除","ImageErase"]];
  pop(isGeneratedJPEG(photo) ? `<section class="imageViewer generatedViewer" role="dialog" aria-label="查看图像">
    <header>${btn("close","关闭","XCrossed","","",22)}
      ${btn("downloadGenerated","下载","ImageDownload","","",22)}
      ${btn("shareGenerated","分享")}</header>
    <img alt="生成的图像" src="${photo}">
  </section>` : `<section class="imageViewer" role="dialog" aria-label="查看图像">
    <header>${btn("close","关闭","XCrossed","","",22)}
      ${btn("imageUnavailable","更多","DotsHorizontal","","",24)}
      ${btn("imageUnavailable","下载","ImageDownload","","",22)}
      ${btn("imageUnavailable","分享")}</header>
    <div class="imageSpinner" role="status" aria-label="图像加载中"></div>
    <footer>${controls.map(([title,name])=>btn("imageUnavailable",title,name,"label","",23)).join("")}</footer>
  </section>`, "imageOverlay", () => button.focus({preventScroll:true}));
  const viewer = overlay.firstElementChild;
  const dx = rect.left + rect.width/2 - bounds.left - bounds.width/2;
  const dy = rect.top + rect.height/2 - bounds.top - bounds.height/2;
  if (!reduced.matches) viewer.animate([
    {transform:`translate(${dx}px,${dy}px) scale(${rect.width/bounds.width},${rect.height/bounds.height})`,borderRadius:"30px",opacity:.4},
    {transform:"none",borderRadius:0,opacity:1},
  ],{duration:360,easing:"cubic-bezier(.2,.84,.28,1)"});
  $("button",viewer).focus({preventScroll:true});
  let start;
  viewer.onpointerdown = e => { if (!e.target.closest("button")) start = e.clientY; };
  viewer.onpointerup = e => { if (e.clientY-start > 80) hideOverlay(); start = undefined; };
};

function isGeneratedJPEG(photo) {
  return typeof photo === "string" && photo.length <= 1800000 &&
    /^data:image\/jpeg;base64,\/9j\/[A-Za-z0-9+/]+={0,2}$/.test(photo);
}
function generatedCard(photo) {
  return isGeneratedJPEG(photo) ?
    `<button class="generatedCard" data-act="viewImage" aria-label="查看生成的图像"><img alt="生成的图像" src="${photo}"></button>` : "";
}
actions.downloadGenerated = () => {
  const link = document.createElement("a");
  link.href = $(".generatedViewer img",overlay).src;
  link.download = "小窝生成图像.jpg";
  link.click();
};
actions.shareGenerated = async () => {
  const data = atob($(".generatedViewer img",overlay).src.split(",")[1]);
  const file = new File([Uint8Array.from(data, ch => ch.charCodeAt(0))], "小窝生成图像.jpg", {type:"image/jpeg"});
  if (!navigator.canShare?.({files:[file]})) return toast("此浏览器不支持分享图片，请点击下载");
  try { await navigator.share({files:[file]}); }
  catch (e) { if (e.name !== "AbortError") toast("分享失败，可下载后分享"); }
};
