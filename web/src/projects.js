"use strict";
// Only the project settings are synced. A chat keeps its own project ID in the local vault.
let spaceId = "", spaceFilter = 0, spaceSection = 0, assetCategory = 0, moveId = "";
const spaceIcons = ["FolderDocumentsFinder", "DollarCircle", "Book", "GraduationCap", "Pencil", "Writing", "HubBraces", "Terminal", "Music", "SoraBasicPopcorn", "Pens", "HubPalette", "HubScope", "Health", "Lotus", "SuitcaseWorkBusiness", "BarChart", "HubWeight", "Dumbbell", "Notebook", "HubBalance", "GlobeSpin", "Plane", "GlobeRealTimeSearch", "SettingsWrench", "Paw", "HubFlask", "Brain", "Love", "PlantDesk"];
const spaceColors = ["currentColor","#ff3b38","#ff6e14","#ffbf00","#00b345","#0080ff","#a676fa"];
const spaceInfo = id => prefs.projectInfo?.[id] ?? {name:id,icon:0,color:0,pinned:false,sources:[]};
const spaceKeys = () => Object.keys(prefs.projects ?? {}).sort((a,b) =>
  spaceInfo(b).pinned - spaceInfo(a).pinned || spaceInfo(a).name.localeCompare(spaceInfo(b).name));
const spaceChats = id => threads.filter(t=>!t.archived && t.projectKey===id && (t.rows.length || t.draft || t.pending));
const sectionButtons = (labels,action,selected) => '<div class="spaceTabs">'+
  labels.map((s,i)=>btn(action,s,"",i===selected?"picked":"",String(i))).join("")+'</div>';
Object.assign(custom,{
  HubStar:'<path d="M12 2l3 6.6 7 .9-5.2 5 .9 7L12 18l-6 3.5 1-7-5-5 7-.9Z"/>',
});
const spaceSymbol = (p,size=23) => '<span class="hubSymbol" style="color:'+spaceColors[p.color]+'">'+
  icon(spaceIcons[p.icon]||spaceIcons[0],size)+'</span>';
const ageLabel = value=>{
  if(!value) return "";
  const age=(Date.now()-new Date(value).getTime())/1000;
  for (const [s,label] of [[31536000,"年"],[2592000,"个月"],[604800,"周"],[86400,"天"],[3600,"小时"],[60,"分钟"]])
    if(age>=s)return Math.floor(age/s)+label+"前";
  return "刚刚";
};
function filterSpaces(q) {
  for (const b of all("[data-match]",pages)) b.hidden=!b.dataset.match.toLowerCase().includes(q.trim().toLowerCase());
}
function folderRows(library=false) {
  return spaceKeys().map(id=>{
    const p=spaceInfo(id);
    return '<button class="hubRow '+(library?"fileRow":"")+'" data-match="'+esc(p.name)+'" data-act="openSpace" '+(library?'':'data-hold="spaceRowMenu" ')+'data-arg="'+esc(id)+'">'+
      (library?icon("FolderDocumentsFinder",24):spaceSymbol(p))+'<span>'+esc(p.name)+'<small>'+ageLabel(spaceChats(id)[0]?.updated)+'</small></span>'+
      (p.pinned?icon("Pin",17):"")+'</button>';
  }).join("");
}
function emptyProjects(title, hint) {
  return '<div class="sharedEmpty">'+icon("FolderDocumentsFinder",16)+title+'<small>'+hint+'</small></div>';
}
function projectList() {
  return sectionButtons(["全部","你创建的","与你共享"],"spaceFilter",spaceFilter) +
    (spaceFilter===2 ? emptyProjects("暂无共享聊天","与你共享的项目将显示在这里。") :
    (spaceFilter===0 ? '<button class="hubRow" data-match="已锁定聊天" data-act="lockedInfo">'+icon("LockKeyHole",22)+'已锁定聊天</button>' : "") +
    (folderRows() || emptyProjects("暂无项目","点右上角的加号新建项目")));
}
function hubDock(key) {
  const project=key==="space";
  const hint=project?"有问题，随便问":key==="projects"?"搜索项目":"搜索";
  return '<div class="hubDock"><div class="hubBar glass">'+
    btn(project?"projectAttachments":"hubFocus",project?"项目附件":"搜索",project?"PlusLg":"Search")+
    (project ? '<button id="spaceQuestion" data-act="startSpace">'+hint+'</button>' :
      '<input autocomplete="off" id="spaceSearch" placeholder="'+hint+'" aria-label="'+hint+'">')+
    btn(project?"startSpace":"hubSpeak",project?"新建项目聊天":"语音搜索","Mic","hubEnd")+
    '</div><div class="hubTabs">'+btn("hubTab","首页","Home","","home",28)+btn("hubTab",prefs.name,"Cloud","","kernel")+
    btn("hubTab","更多","GridOn","chosen","tools")+'</div></div>';
}
function prepareHub(){
  const field=$("#spaceSearch");
  if (!field) return;
  const entry=stack.at(-1);
  field.value=entry.query||"";
  field.oninput=()=>{
    entry.query=field.value;
    filterSpaces(field.value);
  };
  field.oninput();
  field.onkeydown=e=>{
    if(e.key==="Enter"&&!e.isComposing) field.blur();
  };
}

// Preserve the project navigation stack separately while the chat uses the main composer.
function enterProjectChat(thread, file) {
  const entry=stack.at(-1);
  entry.scroll=$(".sheetContent",pages).scrollTop;
  if(entry.key!=="space") {
    stack.push({key:"space",scroll:0});
    spaceSection=0;
  }
  const route={stack,tab,id:spaceId,section:spaceSection};
  if(thread) {
    if(thread===current) showTab("home",true);
    else chooseThread(thread);
  } else {
    newThread();
    current.projectKey=route.id;
    if(file) current.pending=file;
  }
  projectRoute=route;
  welcome.hidden=true;
  header();
  drawTabs();
  syncComposer();
  if(!current.rows.length) $("#editor").focus();
}

function saveSpace(id,info,prompt=prefs.projects?.[id]??"") {
  if (cloudConflict) { toast("请先在版本历史中解决同步冲突"); return false; }
  const next = {projects:{...prefs.projects,[id]:prompt}, projectInfo:{...prefs.projectInfo,[id]:info}};
  if (new Blob([JSON.stringify({...cloudValue(),...next})]).size>384000) {
    toast("设置空间不足，请先减少项目资料"); return false;
  }
  Object.assign(prefs,next);
  changedCloud();
  return true;
}
function spaceForm(create=false) {
  const p=create ? spaceInfo("") : spaceInfo(spaceId);
  return '<div class="spaceName"><button id="projectBadge" data-act="editBadge" aria-label="选择图标">'+spaceSymbol(p)+'</button>'+
    '<input type="hidden" id="spaceIcon" value="'+p.icon+'"><input type="hidden" id="spaceColor" value="'+p.color+'">'+
    '<input id="spaceName" maxlength="48" placeholder="项目名称" value="'+esc(p.name)+'"></div>'+
    '<div class="memoryTitle">记忆</div><div class="memoryCard">默认记忆<small>此项目可访问外部聊天的记忆，反之亦然。</small></div>'+
    '<div class="memoryCard unavailable">仅限项目记忆<small>此项目只能访问其自身记忆。小窝暂不支持此模式。</small></div>'+
    (create ? spacePrompt("") : btn("saveSpaceForm","保存","","blue"));
}
let badge;
function showBadge(){
  pop('<div class="sheet badgePicker"><header>'+btn("close","取消","","glass")+'<b>选择图标</b>'+btn("applyBadge","完成","","glass")+'</header>'+
    '<div class="sheetContent scroll"><div class="badgePreview">'+spaceSymbol(badge,60)+'</div><div class="badgeColors">'+
    spaceColors.map((color,i)=>'<button aria-label="'+["默认","红色","橙色","黄色","绿色","蓝色","紫色"][i]+'" data-act="badgeColor" data-arg="'+i+'" style="background:'+color+'" aria-pressed="'+(badge.color===i)+'"></button>').join("")+'</div>'+
    '<div class="badgeIcons">'+spaceIcons.map((name,i)=>'<button aria-label="'+name+'" data-act="badgeIcon" data-arg="'+i+'" aria-pressed="'+(badge.icon===i)+'">'+spaceSymbol({icon:i,color:0},36)+'</button>').join("")+'</div></div></div>',"dim");
}
Object.assign(actions,{
  editBadge(){badge={icon:+$("#spaceIcon").value,color:+$("#spaceColor").value};showBadge()},
  badgeIcon(i){badge.icon=+i;showBadge()},
  badgeColor(i){badge.color=+i;showBadge()},
  applyBadge(){
    $("#spaceIcon").value=badge.icon;
    $("#spaceColor").value=badge.color;
    $("#projectBadge").innerHTML=spaceSymbol(badge);
    hideOverlay();
  }
});
function prepareProjectPrompt(behind) {
  const sheet = $(".sheet.spacePrompt"), field = $("#spacePrompt");
  const save = sheet.querySelector("[data-act=saveSpaceForm]");
  if (behind) {
    behind.inert = true;
    behind.classList.add("behindPrompt");
    behind.querySelectorAll("[id]").forEach(node => node.removeAttribute("id"));
    pages.append(behind);
    behind.querySelector(".sheetContent").scrollTop = stack.at(-2)?.scroll || 0;
  }
  sheet.append(save);
  const resize = () => {
    const content = field.parentElement, scrollTop = content.scrollTop;
    field.style.height = "0";
    field.style.height = (field.scrollHeight + 1) + "px";
    content.scrollTop = scrollTop;
    save.disabled = field.value === field.defaultValue;
  };
  new ResizeObserver(resize).observe(sheet);
  field.oninput = resize;
  resize();
  const bar = sheet.querySelector("header");
  const grip = document.createElement("button");
  grip.className = "promptGrip";
  grip.setAttribute("aria-label", "切换指令高度");
  const expand = on => {
    if (!on) field.blur();
    sheet.classList.toggle("expanded",on);
    grip.setAttribute("aria-expanded",String(on));
  };
  let dragged = false;
  grip.onclick = () => {
    if (!dragged) expand(!sheet.classList.contains("expanded"));
    dragged = false;
  };
  bar.prepend(grip);
  bar.onpointerdown = e => {
    if (e.target.closest("button:not(.promptGrip)")) return;
    dragged = false;
    const y = e.clientY;
    e.target.setPointerCapture(e.pointerId);
    bar.onpointerup = event => {
      const dy = event.clientY - y;
      if (Math.abs(dy)>24) { dragged = true; expand(dy<0) }
    };
  };
}
function spacePrompt(value) {
  return note("要求 ChatGPT 专注于某个话题，或在此项目中使用特定的风格进行回复。")+
    '<textarea id="spacePrompt" aria-label="项目指令" maxlength="6000" rows="9" placeholder="希望 ChatGPT 在此项目中如何回复？">'+esc(value)+'</textarea>'+
    btn("saveSpaceForm","保存","","blue");
}
Object.assign(titles,{space:"项目",spaceCreate:"新建项目",spaceEdit:"编辑项目",spacePrompt:"指令",
  spaceMove:"移动到项目",spacePick:"移入已有聊天",assets:"资料空间"});
Object.assign(settingsPages,{
  spaceCreate:()=>spaceForm(true), spaceEdit:()=>spaceForm(), spacePrompt:()=>spacePrompt(prefs.projects[spaceId]),
  spaceMove:()=>group(spaceKeys().map(id=>line(spaceInfo(id).name,findThread(moveId)?.projectKey===id?"Check":"cardFolder","placeThread",id)).join("")+
    line("移出项目","","placeThread","")),
  spacePick:()=>group(threads.filter(t=>!t.archived && t.rows.length && t.projectKey!==spaceId)
    .map(t=>line(t.title,"","bringThread",t.id)).join("") || note("没有其他聊天")),
  space(){
    const p=spaceInfo(spaceId);
    const sources=()=>'<section class="sourcePane '+(p.sources.length?"":"empty")+'">'+
      (p.sources.length?p.sources.map((s,i)=>line(s.name,"FileDocument","viewSource",String(i))).join(""):
      '<div class="hubMarks">'+icon("HubSlack",24)+icon("prefDrive",24)+icon("Paperclip",20)+'</div>为 ChatGPT 提供更多背景信息')+
      '<small>上传文件，为 ChatGPT 提供项目的更多背景信息。文件正文将随项目聊天发送并存入版本历史。</small>'+
      btn("addSource","添加","","addSource")+'</section>';
    const chats=()=>spaceChats(spaceId).map(t=>'<button class="hubChat" data-act="projectThread" data-arg="'+esc(t.id)+'">'+
      esc(t.title)+'<small>'+esc(t.rows[0]?.text || t.draft || t.pending?.name || "")+'</small></button>').join("");
    return sectionButtons(["聊天","数据源"],"spaceSection",spaceSection)+(spaceSection?sources():chats() ||
      '<div class="sharedEmpty">'+icon("Chat",16)+'暂无聊天<small>在下方开始聊天</small></div>');
  },
});
Object.assign(actions,{
  hubTab(tab){showTab(tab)},
  hubSpeak(){
    $("#spaceSearch").focus();
    toast("可使用键盘听写进行搜索");
  },
  hubFocus(){$("#spaceSearch")?.focus()},
  lockedInfo(){toast("小窝暂不支持锁定聊天")},
  driveInfo(){toast("尚未连接 Google Drive，可通过加号选取文件")},
  showFolderGroup(){spaceFilter=1;openPage("projects")},
  allFiles(){assetCategory=0;renderPage(true)},
  shareProject(){
    pop('<section class="sheet projectSharing"><header><i></i><b>共享项目</b>'+round("close","关闭","XCrossed")+'</header>'+
      '<input disabled placeholder="通过电子邮件邀请"><small>访问权限适用对象</small>'+
      '<div>'+icon("LockKeyHole",22)+'仅限自己</div><div><b>'+esc(prefs.nickname || "我")+'（你）</b>所有者</div>'+
      '<aside>'+icon("Info",20)+'小窝暂不支持邀请协作者。分享时只发送项目名称，不包含聊天、指令或文件。</aside>'+
      btn("shareProjectName","分享项目名称","Share","label")+'</section>',"dim");
  },
  async shareProjectName(){
    hideOverlay();
    const text=spaceInfo(spaceId).name;
    try {
      if(navigator.share) await navigator.share({text});
      else {await navigator.clipboard.writeText(text);toast("已复制项目名称")}
    } catch(e){if(e.name!=="AbortError")toast("无法分享")}
  },
  projectAttachments(_,b){
    placeMenu([["照片","ImageSquare","projectPhoto"],["文件","FileDocument","projectFile"],["移入已有聊天","FolderDocumentsFinder","page","spacePick"]],b)
  },
  assetOptions(_,b){placeMenu([["查看收藏","HubStar","assetFilter","1"],["查看全部","FolderDocumentsFinder","assetFilter","3"]],b)},
  addAsset(_,b){placeMenu([["照片","ImageSquare","hubPhoto"],["文件","FileDocument","hubFile"]],b)},
  hubPhoto(){picker(true,saveLocalAsset)},
  hubFile(){picker(false,saveLocalAsset)},
  projectPhoto(){picker(true,attachToSpace)},
  projectFile(){picker(false,attachToSpace)},
  spaceFilter(i){spaceFilter=+i;renderPage(true)},
  spaceSection(i){spaceSection=+i;renderPage(true)},
  openSpace(id){
    if(!Object.hasOwn(prefs.projects??{},id)) return toast("项目不存在，请同步或移出项目");
    spaceId=id;spaceSection=0;openPage("space");
  },
  createSpace(){openPage("spaceCreate")},
  saveSpaceForm(){
    const create=stack.at(-1).key==="spaceCreate", id=create?crypto.randomUUID():spaceId;
    if(create && spaceKeys().length>=100) return toast("最多 100 个项目");
    const p={...spaceInfo(create?"":id)};
    if ($("#spaceName")) {
      p.name=$("#spaceName").value.trim();
      if (!p.name || /[\x00-\x1f]/.test(p.name) || spaceKeys().some(k=>k!==id && spaceInfo(k).name===p.name)) return toast("请填写有效且不重复的名称");
      p.icon=+$("#spaceIcon").value;p.color=+$("#spaceColor").value;
    }
    if(!saveSpace(id,p,$("#spacePrompt")?.value)) return;
    back();
    if(create) actions.openSpace(id);
  },
  spaceRowMenu(id,b){
    if(!Object.hasOwn(prefs.projects??{},id)) return;
    spaceId=id;
    const pinned=spaceInfo(id).pinned;
    const rows=[["新建项目聊天","PencilSquare","startSpace"],[pinned?"取消置顶":"置顶",pinned?"Unpin":"Pin","pinSpace"],
      ["分享","Share","shareProject"],["项目设置","SettingsCog","page","spaceEdit"],["删除","TrashRemove","dropSpace",id,"danger"]];
    const row=b.getBoundingClientRect(), bounds=app.getBoundingClientRect();
    pop('<div class="hubRow pressPreview" aria-hidden="true">'+b.innerHTML+'</div>'+menu(rows),"dim floating projectPress");
    const preview=$(".pressPreview",overlay), list=$(".menu",overlay);
    const top=row.top-bounds.top, below=top+row.height+16;
    preview.style.top=top+"px";
    list.style.top=Math.max(8,below+list.offsetHeight<=bounds.height-8?below:top-list.offsetHeight-16)+"px";
  },
  spaceMenu(_,b){
    placeMenu([["分享","Share","shareProject"],[spaceInfo(spaceId).pinned?"取消置顶":"置顶",spaceInfo(spaceId).pinned?"Unpin":"Pin","pinSpace"],
      ["编辑项目","Pencil","page","spaceEdit"],["编辑指令","SettingsSlider","page","spacePrompt"],["删除项目","TrashRemove","dropSpace","", "danger"]],b);
  },
  pinSpace(){hideOverlay();const p=spaceInfo(spaceId);saveSpace(spaceId,{...p,pinned:!p.pinned});renderPage(true)},
  dropSpace(target){
    const id=target || spaceId;
    dialog("删除项目？",{body:"这将删除「"+spaceInfo(id).name+"」及其指令和项目资料。聊天记录将保留并移回普通聊天。",accept:"删除项目",danger:true,run(){
      if(cloudConflict) return toast("请先处理设置冲突");
      if(!Object.hasOwn(prefs.projects??{},id)) return toast("项目已移除");
      delete prefs.projects[id];delete prefs.projectInfo?.[id];
      for(const [key,project] of Object.entries(prefs.bindings??{})) if(project===id) delete prefs.bindings[key];
      for(const t of threads) if(t.projectKey===id) delete t.projectKey;
      persistChats();changedCloud();
      if(stack.at(-1)?.key==="space") back();
      else renderPage(true);
    }});
  },
  startSpace(){
    if(!Object.hasOwn(prefs.projects??{},spaceId)) return toast("项目不存在");
    if(prefs.pendingCloud || cloudConflict) {syncCloud();return toast("请等待设置同步后再发送")}
    enterProjectChat();
  },
  projectThread(id){
    const thread=findThread(id);
    if(thread?.projectKey===spaceId) enterProjectChat(thread);
  },
  returnProject(){
    if(!projectRoute) return;
    const route=projectRoute;
    showTab(route.tab,true);
    stack=route.stack;
    spaceId=route.id;
    spaceSection=route.section;
    pages.hidden=false;
    stage.inert=drawer.inert=true;
    renderPage(false,true);
    $(".sheet",pages).classList.remove("fromLeft");
  },
  moveProject(id){moveId=id;openPage("spaceMove")},
  placeThread(id){const t=findThread(moveId);if(t)t.projectKey=id||undefined;persistChats();back();header()},
  bringThread(id){moveId=id;actions.placeThread(spaceId)},
  viewSource(i){
    const id=spaceId,p=spaceInfo(id),s=p.sources[i];
    dialog(s.name,{body:s.text,accept:"移除",danger:true,run(){
      if(saveSpace(id,{...p,sources:p.sources.filter(a=>a!==s)})) renderPage(true);
    }});
  },
  addSource(){
    const id=spaceId, file=document.createElement("input");
    file.type="file";file.accept=".txt,.md,.json,.csv";
    file.onchange=async()=>{
      const f=file.files[0]; if(!f)return;
      if(f.size>96000 || f.name.length>255)return toast("文件过大或名称过长");
      let text;
      try { text=new TextDecoder("utf-8",{fatal:true}).decode(await f.arrayBuffer()); }
      catch {return toast("请选择 UTF-8 文本文件")}
      if(!text.trim() || text.includes("\0"))return toast("请选择有效的文本文件");
      if(spaceId!==id || !Object.hasOwn(prefs.projects,id) || stack.at(-1)?.key!=="space")return;
      const p=spaceInfo(id),sources=[...p.sources,{name:f.name,text}];
      if(sources.length>16 || sources.reduce((n,v)=>n+v.text.length,0)>24000)return toast("最多 16 份，共 24000 字符");
      if(saveSpace(id,{...p,sources}))renderPage(true);
    };
    file.click();
  },
});

function attachToSpace(file){
  if(stack.at(-1)?.key!=="space")return;
  enterProjectChat(null,file);
}
let importedFiles=[];
async function loadLocalAssets(){
  try {importedFiles=(await readVault("assets"))||[]}
  catch {toast("无法读取本机资料");return}
  if(stack.at(-1)?.key==="assets") renderPage(true);
}
async function changeLocalAssets(items){
  try {
    const db=await openVault();
    await new Promise((resolve,reject)=>{
      const tx=db.transaction("sessions","readwrite");
      tx.objectStore("sessions").put(items,"assets");
      tx.oncomplete=resolve;tx.onabort=()=>reject(tx.error);
    });
    importedFiles=items;
    if(stack.at(-1)?.key==="assets") renderPage(true);
  }catch{toast("保存失败，请检查本机空间")}
}
function saveLocalAsset(file){
  if(assetCategory!==2||!file.photo)assetCategory=0;
  return changeLocalAssets([{file,key:crypto.randomUUID(),user:true,date:Date.now()},...importedFiles]);
}
function libraryRows(){
  return [...importedFiles,...threads.filter(t=>!t.archived).flatMap(t=>t.rows.flatMap((m,i)=>
    m.attachment?[{file:m.attachment,user:m.user,date:m.sentAt,key:(t.backupId??=crypto.randomUUID())+"-"+i}]:[]))]
    .sort((a,b)=>(b.date||0)-(a.date||0));
}
function assetRows(list){
  return list.map(({file,date,key})=>'<div class="assetWrap" data-match="'+esc(file.name)+'"><button data-act="reuseAsset" data-arg="'+esc(key)+'" class="hubRow fileRow">'+
    icon(file.photo?"ImageSquare":"File",24)+'<span>'+esc(file.name)+'<small>'+ageLabel(date)+'</small></span></button>'+
    btn("assetMenu","资料操作","DotsHorizontal","fav",key,19)+'</div>').join("") || note("暂无匹配的资料");
}
settingsPages.assets=()=>{
  const fav=prefs.favoriteAssets??[], list=libraryRows();
  const tabs=sectionButtons(["推荐","收藏","图像","全部"],"assetFilter",assetCategory);
  if(assetCategory===2) {
    const images=user=>list.filter(a=>a.file.photo && a.user===user).map(a=>
      '<button data-match="'+esc(a.file.name)+'" data-act="reuseAsset" data-arg="'+esc(a.key)+'"><img alt="'+esc(a.file.name)+'" src="'+esc(a.file.photo)+'"></button>').join("");
    const refs=images(true);
    return tabs+'<div class="hubGroup">参考图像</div>'+btn("hubPhoto","添加参考图像","PlusLg","label addRef glass","",21)+
      (refs?'<div class="referenceStrip">'+refs+'</div>':"")+'<div class="hubGroup works">你的作品</div><div class="assetGrid">'+images(false)+'</div>';
  }
  if(assetCategory===3) return tabs+
    btn("showFolderGroup","文件夹","ChevronRight","label hubGroup","",16)+folderRows(true)+
    btn("allFiles","你的资料","ChevronRight","label hubGroup works","",16)+assetRows(list.slice(0,3))+
    btn("driveInfo","Google Drive","ChevronRight","label hubGroup works","",16);
  return tabs+assetRows(assetCategory===1?list.filter(a=>fav.includes(a.key)):list);
};

Object.assign(actions,{
  assetFilter(i){hideOverlay();assetCategory=+i;renderPage(true)},
  assetMenu(key,b){
    const rows=[[(prefs.favoriteAssets??[]).includes(key)?"取消收藏":"收藏","HubStar","starAsset",key]];
    if(importedFiles.some(f=>f.key===key))rows.push(["从资料空间移除","TrashRemove","removeLocal",key,"danger"]);
    placeMenu(rows,b);
  },
  removeLocal(key){
    dialog("从本机资料空间移除？",{accept:"移除",danger:true,run(){changeLocalAssets(importedFiles.filter(f=>f.key!==key))}});
  },
  starAsset(key){
    hideOverlay();
    const list=new Set(prefs.favoriteAssets??[]);
    if(!list.delete(key)) list.add(key);
    prefs.favoriteAssets=Array.from(list);save();persistChats();renderPage(true);
  },
  reuseAsset(key){
    const item=libraryRows().find(a=>a.key===key);
    if(!item || !selectedModel()?.attachments) return toast("附件不可用");
    newThread();current.pending=item.file;syncComposer();
  }
});
