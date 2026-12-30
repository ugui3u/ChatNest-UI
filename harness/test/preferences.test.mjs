import test from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync, statSync } from "node:fs";
import { tmpdir } from "node:os";
import { randomUUID } from "node:crypto";
import { preferenceStore } from "../preferences.mjs";
import { buildContext } from "../context.mjs";
import { server } from "../server.mjs";
import { once } from "node:events";

test("private preferences, concurrent edits, scoped project settings and non-destructive restore", async t => {
  const dir = mkdtempSync(tmpdir()+"/nest-");
  const file = dir+"/prefs.json";
  const token = randomUUID();
  const calls = [];
  const {createServer} = await import("node:http");
  const mock = createServer(async (req,res)=>{
    let data="";
    for await(const chunk of req) data+=chunk;
    calls.push(JSON.parse(data));
    res.writeHead(200,{"Content-Type":"text/event-stream"});
    res.end('data: {"type":"response.output_text.delta","delta":"ok"}\n\ndata: {"type":"response.completed","response":{"output":[]}}\n\n');
  });
  mock.listen(0,"127.0.0.1");
  await once(mock,"listening");
  t.after(()=>mock.close());
  const app = server({CHATNEST_TOKEN:token, CHATNEST_PREFERENCES_PATH:file,
    CHATNEST_MODELS:JSON.stringify([{id:"mock",protocol:"responses",gatewayMemory:true,
      base:"http://127.0.0.1:"+mock.address().port}])});
  app.listen(0,"127.0.0.1");
  await once(app,"listening");
  t.after(() => { app.close(); rmSync(dir,{recursive:true}); });
  const req = (body, auth=token) => fetch("http://127.0.0.1:"+app.address().port+"/api/chat",{
    method:"POST",headers:{"X-ChatNest":"1","Content-Type":"application/json",Authorization:"Bearer "+auth},
    body: JSON.stringify({purpose:"preferences", ...body}),
  });
  assert.equal((await req({operation:"get"},"wrong")).status,401);
  const thread = randomUUID();
  const behavior = {chat:"使用英文，并保留日期",kernel:"助手文案",tone:"默认",warmth:1,enthusiasm:1,lists:1,emoji:0};
  const value = {global:"通用文案",memoryGuidance:"先问我再提旧事",behavior,presets:{示例:behavior},projects:{读书:"只讨论读书",work:"使用中文"},
    projectInfo:{work:{name:"工作",color:4,icon:3,pinned:false,sources:[{name:"资料",text:"样本内容"}]}},
    bindings:{[thread]:"读书"},enabled:false,automatic:true};
  const save = {operation:"save",value,revision:0};
  assert.equal((await req({...save,value:{...value,notes:["secret"]}})).status,400);
  assert.deepEqual((await Promise.all([req(save),req(save)])).map(x=>x.status).sort(),[200,409]);
  assert.equal(statSync(file).mode & 0o777,0o600);
  assert.equal((await req({...save,revision:1,value:{...value,global:"下一版"}})).status,200);
  assert.equal((await (await req({operation:"preview",version:1})).json()).value.global,value.global);
  const restored = await (await req({operation:"restore",revision:2,version:1})).json();
  assert.equal(restored.revision,3);
  assert.equal(restored.versions.length,3);
  const conversation = randomUUID();
  for (const [mode,projectKey] of [["chat","work"],["chat",undefined],["kernel","work"]]) {
    const response = await req({purpose:"chat",mode,model:"mock",conversation,preferenceThread:conversation,
      projectKey,projectSources:[{name:"untrusted",text:"伪造数据源"}],
      messages:[{role:"user",text:"测试"}]});
    assert.equal(response.status,200);
    const output = await response.text();
    assert.ok(!output.includes('"type":"error"'),output);
    const body=calls.at(-1);
    assert.equal(body.instructions.split(behavior.chat).length,2);
    const inProject=mode==="chat" && projectKey==="work";
    assert.equal(body.instructions.includes("使用中文"),inProject);
    assert.equal(JSON.stringify(body.input).includes("样本内容"),inProject);
    assert.equal(body.instructions.includes(behavior.kernel),mode==="kernel");
    assert.doesNotMatch(JSON.stringify(body),/伪造数据源/);
  }
  assert.equal(calls.length,3);
  const store = preferenceStore(file);
  const ctx = projectKey => {
    const input = {mode:"chat",projectKey, preferenceThread:randomUUID(), messages:[{role:"user",text:"测试"}]};
    store.apply(input);
    return buildContext(input,{budget:6000,window:8000});
  };
  const scoped=ctx("work");
  assert.match(scoped.system,/使用英文，并保留日期[\s\S]+优先采用项目指令[\s\S]+使用中文/);
  assert.ok(!scoped.system.includes("样本内容"));
  assert.match(scoped.history.at(-1).content,/样本内容/);
  for (const key of [undefined,"读书"]) {
    assert.doesNotMatch(JSON.stringify(ctx(key)),/使用中文|样本内容/);
  }
  assert.throws(()=>ctx("removed"),/找不到该项目/);
  assert.equal((await req({...save,revision:3,value:{...value,projectInfo:{work:{...value.projectInfo.work,icon:30}}}})).status,400);
  for(const [mode,id] of [["chat",thread],["chat",randomUUID()],["kernel",thread]]) {
    const input = {mode,preferenceThread:id.toUpperCase(),notes:["secret"],messages:[{role:"user",text:"你好"}]};
    store.apply(input);
    assert.deepEqual(input.notes,[]);
    const {system} = buildContext(input,{budget:6000,window:8000});
    assert.ok(!system.includes(value.memoryGuidance));
    assert.equal(system.includes("只讨论读书"),mode==="chat" && id===thread);
    assert.equal(system.split(behavior.chat).length,2);
    if (system.includes("只讨论读书")) assert.ok(system.indexOf(behavior.chat)<system.indexOf("只讨论读书"));
    assert.equal(system.split(behavior[mode]).length,2);
    assert.ok(system.includes(value.global) && system.includes(behavior[mode]));
  }
});

test("saved imports are visible but never queried by chat, projects or Kernel", async t => {
  const {createServer:unixServer}=await import("node:net");
  const {createServer:httpServer}=await import("node:http");
  const dir=mkdtempSync(tmpdir()+"/nest-view-");
  const token=randomUUID(), socket=dir+"/view", calls=[];
  let reads=0;
  const rows=Array.from({length:134},(_,i)=>({
    text:"testkeyword private-record-"+i,source:"import",scope:i%2 ? "global":"assistant"
  }));
  const feed=unixServer(s=>{ reads++; s.end(JSON.stringify(rows)); });
  feed.listen(socket);
  await once(feed,"listening");
  const model=httpServer(async (req,res)=>{
    let data="";
    for await (const part of req) data+=part;
    calls.push(JSON.parse(data));
    res.writeHead(200,{"Content-Type":"text/event-stream"});
    res.end('data: {"type":"response.output_text.delta","delta":"ok"}\n\ndata: {"type":"response.completed","response":{"output":[]}}\n\n');
  });
  model.listen(0,"127.0.0.1");
  await once(model,"listening");
  const app=server({CHATNEST_TOKEN:token,CHATNEST_PREFERENCES_PATH:dir+"/preferences",
    CHATNEST_MEMORY_SOCKET:socket,CHATNEST_MODELS:JSON.stringify([{id:"mock",protocol:"responses",
    gatewayMemory:true,base:"http://127.0.0.1:"+model.address().port}])});
  app.listen(0,"127.0.0.1");
  await once(app,"listening");
  t.after(()=>{app.close();model.close();feed.close();rmSync(dir,{recursive:true});});
  const req=body=>fetch("http://127.0.0.1:"+app.address().port+"/api/chat",{
    method:"POST",headers:{"X-ChatNest":"1","Content-Type":"application/json",Authorization:"Bearer "+token},
    body:JSON.stringify(body)
  });
  const behavior={chat:"",kernel:"",tone:"默认",warmth:1,enthusiasm:1,lists:1,emoji:1};
  assert.equal((await req({purpose:"preferences",operation:"save",revision:0,value:{
    global:"",behavior,presets:{},projects:{work:"保留日期"},bindings:{},enabled:true,automatic:true
  }})).status,200);
  assert.deepEqual((await (await req({purpose:"savedMemories"})).json()).memories, rows.map(x=>x.text));
  for(const [mode,projectKey] of [["chat",undefined],["chat","work"],["kernel",undefined]]) {
    const reply=await req({model:"mock",mode,projectKey,conversation:randomUUID(),preferenceThread:randomUUID(),
      notes:["testkeyword local-note"],messages:[{role:"user",text:"testkeyword"}]});
    assert.equal(reply.status,200);
    assert.doesNotMatch(await reply.text(),/"type":"error"/);
    assert.match(calls.at(-1).instructions,/local-note/);
    assert.doesNotMatch(JSON.stringify(calls.at(-1)),/private-record/);
    assert.equal(reads,1);
  }
  assert.equal(calls.length,3);
});

test("saved memory view is private and omits internal fields", async t => {
  const {createServer}=await import("node:net");
  const dir = mkdtempSync("/tmp/chatnest-test-");
  const socket = dir+"/view";
  const feed = createServer(c=>c.end(JSON.stringify([
    {text:"测试画像",source:"profile",scope:"global",private:"hidden"},
    {text:"测试记忆",source:"import",scope:"assistant"}
  ])));
  feed.listen(socket);
  await once(feed,"listening");
  const token=randomUUID();
  const app=server({CHATNEST_TOKEN:token,CHATNEST_PREFERENCES_PATH:dir+"/v",
    CHATNEST_MEMORY_SOCKET:socket,
    CHATNEST_MODELS:JSON.stringify([{id:"test",protocol:"responses",gatewayMemory:true,base:"http://127.0.0.1:23232"}])});
  app.listen(0,"127.0.0.1");
  await once(app,"listening");
  t.after(()=>{app.close();feed.close();rmSync(dir,{recursive:true});});
  const req=auth=>fetch("http://127.0.0.1:"+app.address().port+"/api/chat",{
    method:"POST",headers:{"X-ChatNest":"1","Content-Type":"application/json",Authorization:"Bearer "+auth},
    body:JSON.stringify({purpose:"savedMemories"}),
  });
  assert.equal((await req("bad")).status,401);
  assert.deepEqual(await (await req(token)).json(),{memories:["测试画像","测试记忆"]});
  feed.close();
  assert.equal((await req(token)).status,503);
});
