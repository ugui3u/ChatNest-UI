"""Exercise both Web engines against a temporary Harness and deterministic model."""
import json
import os
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from playwright.sync_api import sync_playwright

requests = []
titles = []


class Provider(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        data = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        if self.path == "/title":
            titles.append(data)
            self.send_response(200)
            self.end_headers()
            self.wfile.write(json.dumps({"title":"咖啡杯的颜色"}).encode())
            return
        requests.append(data)
        last = requests[-1]["messages"][-1]["content"]
        self.send_response(200)
        self.end_headers()
        if last == "pause":
            time.sleep(2)
        try:
            self.wfile.write(b'{"message":{"thinking":"hidden","content":"Vega "},"done":false}\n')
            time.sleep(0.15)
            if last != "fail":
                self.wfile.write(b'{"message":{"content":"42"},"done":true}\n')
        except BrokenPipeError:
            pass


def exercise(engine, url):
    browser = engine.launch()
    page = browser.new_page(viewport={"width":402,"height":874}, has_touch=True, is_mobile=True)
    page.set_default_timeout(7000)
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))

    def tap(name, arg=None):
        sel = f'[data-act="{name}"]'
        if arg is not None:
            sel += f'[data-arg="{arg}"]'
        page.locator(sel).filter(visible=True).first.tap()

    def send(text):
        page.fill("#editor", text)
        page.locator("#submit").tap()

    page.goto(url)
    page.wait_for_function("models.length === 2")
    page.locator("#editor").tap()
    tap("effort")
    sol = page.locator('[data-act="selectModel"][data-arg="gpt-5.6-sol"]')
    assert "5.6 Sol" in sol.inner_text()
    sol.tap()
    assert "5.6 Sol" in page.locator(".choose").inner_text()
    assert page.evaluate("requestData(current).model") == "gpt-5.6-sol"
    page.locator("#editor").tap()
    tap("effort")
    tap("selectModel", "demo-model")
    page.reload()
    page.wait_for_function("models.length === 2")
    tap("tab", "tools")
    tap("settings")
    tap("page","connection")
    assert "demo-model" in page.locator(".sheetContent").inner_text()
    tap("back")
    tap("page","custom")
    tap("page","memory")
    page.locator('[data-pref="memory"]').check()
    tap("page","saved")
    tap("editNote","-1")
    page.fill("#noteText","咖啡用蓝色杯子")
    tap("savePage")
    tap("noteMenu")
    tap("editNote","-1")
    page.fill("#noteText","咖啡过敏")
    page.locator("#health").check()
    tap("savePage")
    tap("back")
    tap("back")
    tap("page","behavior")
    page.fill("#instructions","使用简练的中文")
    tap("styleTab","1")
    page.fill("#instructions","仅在助手中出现")
    page.fill("#presetName","海风")
    tap("savePersona")
    page.fill("#instructions","待替换")
    tap("loadPersona","0")
    assert page.locator("#instructions").input_value()=="使用简练的中文"
    data=page.evaluate("JSON.stringify(personaData())")
    assert "过敏" not in data and "仅在助手中出现" in data
    page.fill("#presetData",data)
    tap("importPersona")
    tap("savePage")
    tap("back")
    tap("back")
    tap("tab","home")
    before = len(titles)
    send("咖啡用什么杯子")
    page.locator(".reactions").wait_for()
    body=requests[-1]["messages"]
    assert len(body)==2 and "使用简练的中文" in body[0]["content"]
    assert "蓝色杯子" in body[0]["content"] and "过敏" not in body[0]["content"]
    assert "仅在助手中出现" not in body[0]["content"] and "观星" not in body[0]["content"]
    assert "Vega 42" in page.locator(".answer").inner_text()
    assert "hidden" not in page.locator(".answer").inner_text()
    page.wait_for_function("current.title === '咖啡杯的颜色'")
    assert titles[before:] == [dict(user="咖啡用什么杯子", assistant="Vega 42")]
    page.locator(".answer p").first.evaluate("""p => {
        const range = document.createRange();
        range.setStart(p.firstChild,0);
        range.setEnd(p.firstChild,4);
        getSelection().removeAllRanges();
        getSelection().addRange(range);
    }""")
    tap("quote")
    assert page.locator("#editor").evaluate("e => e === document.activeElement")
    assert page.locator(".inlineQuote").is_visible()
    assert page.evaluate("current.quote") == "Vega"
    send("again")
    page.locator(".reactions").nth(1).wait_for()
    assert len(titles) == before + 1
    quoted = requests[-1]['messages'][-1]['content']
    assert 'Vega' in quoted and '42' not in quoted and 'again' in quoted
    tap("replyMenu","3")
    tap("retry","3")
    page.wait_for_function("!job && current.rows.length === 4")
    assert quoted == requests[-1]['messages'][-1]['content']
    assert page.locator(".bubble .excerpt").inner_text().strip() == "“Vega”"
    tap("replyMenu","1")
    tap("branch","1")
    assert page.evaluate("current.rows.length") == 2
    assert page.locator(".branchMarker").is_visible()
    tap("branchSource")
    assert page.evaluate("current.rows.length") == 4
    assert page.evaluate("current.rows[2].quote") == "Vega"
    send("pause")
    page.locator(".thinking").wait_for()
    tap("stop")
    send("fail")
    page.locator(".retry").wait_for()
    tap("retry")
    page.locator(".retry").wait_for()
    assert requests[-1]['messages'][-1]['content']=='fail'
    tap("tab","kernel")
    send("kernel")
    page.wait_for_function("!job && kernel.rows.length === 2")
    body=requests[-1]["messages"]
    assert len(body)==2 and "仅在助手中出现" in body[0]["content"]
    assert body[0]["role"] == "system"
    assert body[0]["content"].count("使用简练的中文") == 1
    assert body[0]["content"].index("使用简练的中文") < body[0]["content"].index("仅在助手中出现")
    page.reload()
    tap("drawer")
    page.locator(".thread").first.tap()
    assert "咖啡" in page.locator("#messages").inner_text()
    # Replay an opt-in activity stream without hitting search or favicon providers.
    events = [
        dict(type="activity",text="先核对时间",searching=True,
             sites=[f"https://s{i}.example.org/path" for i in range(18)]),
        dict(type="delta",text="六点截止。 ([example.org](https://example.org/info))"),
        dict(type="done"),
    ]
    page.route("**/api/chat", lambda route: route.fulfill(
        content_type="application/x-ndjson", body="".join(json.dumps(e)+"\n" for e in events)))
    send("搜索时间")
    page.locator(".cite").wait_for()
    assert page.locator(".cite").get_attribute("href") == "https://example.org/info"
    assert "先核对时间" not in page.evaluate("requestData(current).messages.at(-1).text")
    page.reload()
    tap("drawer")
    page.locator(".thread").first.tap()
    page.locator(".traceTitle").tap()
    page.locator(".traceBody .traceTitle").tap()
    assert page.locator(".sites a").count() == 8
    page.locator(".site.more").tap()
    assert page.locator(".sites a").count() == 18
    page.locator(".site.more").tap()
    assert page.locator(".sites a").count() == 8
    page.wait_for_function("models.length === 2")
    page.evaluate("selectedModel().attachments = true")
    page.unroute("**/api/chat")
    captured = []
    def interrupted(route):
        data = route.request.post_data_json
        captured.append(data)
        events = ([dict(type="delta",text="后半"),dict(type="done")] if data.get("purpose")=="resume"
                  else [dict(type="status",text="正在思考"),dict(type="delta",text="前半")])
        route.fulfill(content_type="application/x-ndjson",body="".join(json.dumps(e)+"\n" for e in events))
    page.route("**/api/chat", interrupted)
    tap("attach")
    with page.expect_file_chooser() as upload:
        tap("file")
    upload.value.set_files(dict(name="test.txt",mimeType="text/plain",buffer=b"CN-6334"))
    page.wait_for_function("current.pending?.text === 'CN-6334'")
    send("查看文件")
    page.wait_for_function("!job && current.rows.at(-1).text === '前半后半'")
    assert len(captured)==2 and captured[0]["messages"][-1]["attachment"]["text"]=="CN-6334"
    assert captured[1]==dict(purpose="resume",cursor=2,streamId=captured[0]["streamId"])
    assert page.evaluate("mergeArchive(chatArchive())") == 0
    page.wait_for_function("async () => (await readVault('current'))?.value.chats[0].rows.at(-1).text === '前半后半'")
    page.reload()
    tap("drawer")
    page.locator(".thread").first.tap()
    restored = page.locator(".promptLine").filter(has_text="查看文件")
    assert restored.locator(".file").inner_text().strip()=="test.txt"
    assert page.evaluate("current.rows.at(-2).attachment.text") == "CN-6334"
    assert not errors, errors
    browser.close()
    print(engine.name,"passed")


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1",0),Provider) as provider:
        threading.Thread(target=provider.serve_forever,daemon=True).start()
        configs=[dict(id=name,protocol='ollama',base=f'http://127.0.0.1:{provider.server_port}')
                 for name in ('demo-model','gpt-5.6-sol')]
        configs[0]["titleURL"] = configs[0]["base"] + "/title"
        env = dict(os.environ,CHATNEST_MODELS=json.dumps(configs),CHATNEST_PORT='0',
                   CHATNEST_TOKEN='',CHATNEST_ORIGIN='')
        with subprocess.Popen(["node","server.mjs"],cwd=Path(__file__).resolve().parents[1],
                              env=env,stdout=subprocess.PIPE,text=True) as proc:
            try:
                url=proc.stdout.readline().split()[-1]
                with sync_playwright() as pw:
                    for engine in [pw.chromium,pw.webkit]:
                        exercise(engine,url)
            finally:
                proc.terminate()
                provider.shutdown()
