import test from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:net";
import { once } from "node:events";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { randomUUID } from "node:crypto";
import { server } from "../server.mjs";

test("usage uses the paired token and separates aggregate and per-call metadata", async t => {
  const path = join(tmpdir(), randomUUID()+".sock");
  const row = {model:"example",start:900,input:500,output:123,cached:200,measured:400,calls:3,incomplete:1};
  const mock = createServer(c => c.end(JSON.stringify([{...row, text:"private"}])));
  mock.listen(path);
  await once(mock, "listening");
  const token = randomUUID();
  const api = server({ CHATNEST_TOKEN: token, CHATNEST_USAGE_SOCKET: path });
  api.listen(0, "127.0.0.1");
  await once(api, "listening");
  t.after(() => { api.close(); mock.close(); });
  const call = (key, purpose = "usage", receipt) => fetch("http://127.0.0.1:"+api.address().port+"/api/chat", {
    method:"POST", headers:{"X-ChatNest":"1","Content-Type":"application/json",Authorization:"Bearer "+key},
    body:JSON.stringify({purpose,receipt})
  });
  assert.equal((await call("no")).status,401);
  assert.deepEqual(await (await call(token)).json(),{rows:[row]});
  row.cost = {usd:0.00123,ordinary:0.001,read:0.00003,write:0.0001,output:0.0001,subscription:1,unknown:1,unsplit:0,assumed:0};
  assert.deepEqual(await (await call(token)).json(),{rows:[row]});
  const detail = {...row, calls:1, incomplete:0,
    call:{id:1, turn:7, stage:"main", input:500, output:123, cached:200, write:null}};
  const calls = createServer(c => c.end(JSON.stringify([{...detail, call:{...detail.call, text:"private"}}])));
  calls.listen(path+".calls");
  await once(calls, "listening");
  t.after(() => calls.close());
  assert.equal((await call("no", "usageCalls")).status,401);
  assert.deepEqual(await (await call(token, "usageCalls")).json(),{rows:[detail]});
  const id = randomUUID();
  const reply = createServer(c => c.once("data", buffer => {
    c.end(JSON.stringify(buffer.toString() === id + "\n" ? [detail] : []));
  }));
  reply.listen(path+".reply");
  await once(reply, "listening");
  t.after(() => reply.close());
  assert.equal((await call("no","replyUsage",id)).status,401);
  assert.equal((await call(token,"replyUsage")).status,400);
  assert.deepEqual(await (await call(token,"replyUsage",id.toUpperCase())).json(), {rows:[detail]});
  assert.deepEqual(await (await call(token,"replyUsage",randomUUID())).json(), {rows:[]});
  row.cached = 501;
  assert.equal((await call(token)).status,503);
});
