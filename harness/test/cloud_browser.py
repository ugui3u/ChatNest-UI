"""Private browser sync across two isolated tabs and deterministic microphone events."""
import json
import os
import subprocess
import tempfile
from pathlib import Path
from playwright.sync_api import sync_playwright

TOKEN = "unit-test-only-" + "0"*32
ROOT = Path(__file__).resolve().parents[1]


def exercise(engine, url):
    browser = engine.launch()
    errors = []
    def tab():
        page = browser.new_page(viewport={"width":402,"height":874}, has_touch=True)
        page.set_default_timeout(5000)
        page.on("pageerror", lambda e: errors.append(str(e)))
        def proxy(route):
            req = route.request
            src = url + req.url.split("nest.test")[1]
            response = page.request.fetch(src, method=req.method, data=req.post_data,
                headers={"content-type":"application/json","x-chatnest":"1","Authorization":"Bearer "+TOKEN})
            route.fulfill(response=response)
        page.route("https://nest.test/**",proxy)
        page.goto("https://nest.test/")
        page.evaluate("async token=>{accessToken=token;await loadModels();while(stack.length)back()}", TOKEN)
        return page
    one, two = tab(), tab()
    one.evaluate('openPage("custom")')
    one.click('[data-arg="behavior"]')
    assert not one.locator("#memoryGuidance, #globalText, #projectText").count()
    one.fill("#instructions","通用文字")
    one.click('[data-act="savePage"]')
    one.wait_for_function('prefs.cloudRevision === 1')
    one.click('[data-arg="behavior"]')
    one.fill("#instructions","第二版文字")
    one.click('[data-act="savePage"]')
    one.wait_for_function('prefs.cloudRevision === 2')
    two.evaluate("syncCloud()")
    assert two.evaluate('prefs.instructions[0]') == "第二版文字"
    two.evaluate("syncCloud(false,1)")
    assert two.evaluate("prefs.cloudRevision") == 3
    assert two.evaluate('prefs.instructions[0]') == "通用文字"
    one.evaluate('prefs.instructions[0]="版本冲突";changedCloud()')
    one.wait_for_function("cloudConflict?.revision === 3")
    two.route("**/api/chat",lambda r:r.fulfill(json={"memories":["咖啡偏好","喜欢散步"]}))
    two.evaluate('selectedModel().savedMemories=true;openPage("memory")')
    two.click('[data-arg="saved"]')
    two.wait_for_function('document.querySelectorAll("#notes .noteRow").length===2')
    two.fill("#catalog","咖啡")
    two.wait_for_function('document.querySelectorAll("#notes .noteRow").length===1')
    assert two.locator("#notes .noteRow").inner_text() == "咖啡偏好"
    two.evaluate("back();back()")
    two.unroute("**/api/chat")
    two.evaluate('openTool("项目")')
    def swipe(start, end):
        two.mouse.move(start, 413)
        two.mouse.down()
        two.mouse.move(end, 413, steps=9)
        two.mouse.up()
    two.wait_for_timeout(350)
    for index in [0, 1, 2, 0]:
        two.click(f'[data-act="spaceFilter"][data-arg="{index}"]')
        empty = two.locator(".hub .sharedEmpty")
        assert ("暂无共享聊天" if index == 2 else "暂无项目") in empty.inner_text()
        assert empty.locator("svg").count() == 1
        hint = empty.bounding_box()
        assert abs(hint["y"] + hint["height"] / 2 - 437) < 2
    swipe(152, 181)
    assert two.locator(".sheet.projects").is_visible()
    swipe(152, 378)
    assert not two.locator(".sheet.projects").count()
    two.evaluate('openTool("项目")')
    two.click('[data-act="createSpace"]')
    two.fill('#spaceName','项目 <示例>')
    two.click('#projectBadge')
    two.click('[data-act="badgeIcon"][data-arg="5"]')
    two.click('[data-act="badgeColor"][data-arg="6"]')
    two.click('[data-act="applyBadge"]')
    two.fill('#spacePrompt','使用中文')
    two.click('[data-act="saveSpaceForm"]')
    two.wait_for_function('prefs.cloudRevision===4')
    assert two.evaluate('spaceInfo(spaceId).icon===5 && spaceInfo(spaceId).color===6')
    two.evaluate("back()")
    row = two.locator('[data-hold="spaceRowMenu"]').filter(has_text="项目 <示例>")
    row.click(button="right")
    two.click('[data-act="dropSpace"]')
    assert "项目 <示例>" in two.locator('[role="dialog"]').inner_text()
    two.click('.alert [data-act="close"]')
    row.click()
    two.click('[data-act="spaceMenu"]')
    two.click('[data-act="shareProject"]')
    assert two.locator('[data-act="shareProjectName"]').is_visible()
    two.click('.projectSharing [data-act="close"]')
    two.click('[data-act="spaceMenu"]')
    two.click('[data-arg="spacePrompt"]')
    assert two.locator('[data-act="saveSpaceForm"]').is_disabled()
    two.fill('#spacePrompt','示例段落，核对日期。\n'*100)
    assert two.locator('.spacePrompt .sheetContent').evaluate('(el)=>el.scrollHeight > el.clientHeight')
    two.click('.promptGrip')
    assert two.locator('.spacePrompt.expanded').count() == 1
    two.click('.promptGrip')
    two.fill('#spacePrompt','保留日期')
    two.click('[data-act="saveSpaceForm"]')
    two.wait_for_function('prefs.cloudRevision===5')
    two.click('[data-act="spaceSection"][data-arg="1"]')
    with two.expect_file_chooser() as choose:
        two.click('[data-act="addSource"]')
    choose.value.set_files({"name":"demo.txt","mimeType":"text/plain","buffer":b"example"})
    two.wait_for_function('prefs.cloudRevision===6')
    assert two.evaluate("spaceInfo(spaceId).sources[0].text")=="example"
    assert two.evaluate("prefs.projects[spaceId]")== "保留日期"
    assert two.evaluate("prefs.instructions[0]")== "通用文字"
    two.click('#spaceQuestion')
    assert two.evaluate("requestData(current).projectKey===spaceId && !requestData(kernel).projectKey")
    assert two.evaluate("document.activeElement.id==='editor' && welcome.hidden && drawer.hidden")
    assert two.locator('#top .headRight button').count() == 1
    swipe(150, 175)
    assert two.evaluate("pages.hidden && drawer.hidden && !!projectRoute")
    swipe(150, 378)
    assert two.evaluate("stack.at(-1).key==='space' && spaceSection===1 && drawer.hidden")
    two.click('[data-act="spaceSection"][data-arg="0"]')
    assert "暂无聊天" in two.locator(".sheet.space .sharedEmpty").inner_text()
    two.click("#spaceQuestion")
    two.fill("#editor","项目草稿")
    two.click('#top .circle[data-act="returnProject"]')
    two.click('.hubChat')
    assert two.input_value("#editor") == "项目草稿"
    assert two.evaluate("requestData(current).projectKey===spaceId")
    pending = []
    two.route("**/api/chat", lambda route: pending.append(route))
    with two.expect_request("**/api/chat"):
        two.click("#submit")
    swipe(148, 378)
    assert two.evaluate("stack.at(-1).key==='space' && drawer.hidden && !!liveJob")
    pending[0].fulfill(content_type="application/x-ndjson",body='{"type":"delta","text":"OK"}\n{"type":"done"}\n')
    two.wait_for_function("!liveJob && current.rows.at(-1).text==='OK'")
    assert two.locator('.hubChat small').inner_text() == "项目草稿"
    two.click('.hubChat')
    assert two.locator('#messages').inner_text().endswith("OK")
    two.unroute("**/api/chat")
    two.evaluate("newThread()")
    assert two.evaluate("!requestData(current).projectKey && !projectRoute")
    two.evaluate("""() => {
        selectedModel().cloudVoice=true;
        window.AudioContext=class {
          async resume(){}
          async close(){}
          get audioWorklet(){return {addModule:async()=>{}}}
          createMediaStreamSource(){return {connect:node=>node}}
        };
        Object.defineProperty(navigator,"mediaDevices",{value:{getUserMedia:async()=>({getTracks:()=>[]})}});
        window.AudioWorkletNode=class {
          connect(){this.port.onmessage({data:{samples:new Int16Array(1920),peak:.1}})}
          disconnect(){}
          get port(){return this.p??={postMessage:()=>this.p.onmessage({data:"commit"})}}
        };
        window.WebSocket=class {
          constructor(){this.readyState=1;setTimeout(()=>this.onopen(),10)}
          close(){this.readyState=3}
          send(data){
            if(data==="commit")this.onmessage({data:JSON.stringify({final:"听写成功。"})});
            if(typeof data!=="string")this.onmessage({data:JSON.stringify({partial:"听写"})});
          }
        };
    }""")
    two.fill("#editor","草稿")
    two.click('[data-act="dictate"]')
    two.wait_for_function('document.querySelector(".micPreview")?.textContent==="草稿 听写"')
    two.click('#cancelMic')
    assert two.input_value("#editor") == "草稿"
    two.click('[data-act="dictate"]')
    two.click('#stopMic')
    assert two.input_value("#editor") == "草稿 听写成功。"
    two.fill("#editor","")
    two.route("**/api/chat",lambda r:r.fulfill(content_type="application/x-ndjson",body='{"type":"delta","text":"OK"}\n{"type":"done"}\n'))
    two.click('[data-act="dictate"]')
    two.wait_for_function('!document.querySelector("#sendMic").disabled')
    assert two.locator(".micPreview").text_content() == ""
    two.click("#sendMic")
    two.wait_for_function("current.rows[0]?.text==='听写成功。' && !job")
    two.fill("#editor","草稿")
    two.click('[data-act="dictate"]')
    two.click("#sendMic")
    two.wait_for_function("current.rows[2]?.text==='草稿 听写成功。' && !job")
    two.unroute("**/api/chat")
    two.evaluate('showTab("tools"); openTool("资料空间")')
    two.evaluate("selectedModel().attachments=true")
    two.click('[data-act="addAsset"]')
    with two.expect_file_chooser() as pick:
        two.click('[data-act="hubFile"]')
    pick.value.set_files({"name":"memo.txt","mimeType":"text/plain","buffer":b"hello"})
    two.locator('.assetWrap[data-match="memo.txt"]').first.wait_for()
    two.click('[data-act="assetMenu"]')
    two.click('[data-act="starAsset"]')
    two.click('[data-act="assetFilter"][data-arg="1"]')
    two.locator('.assetWrap[data-match="memo.txt"]').first.wait_for()
    two.click('[data-act="assetFilter"][data-arg="2"]')
    assert two.locator(".addRef").is_visible()
    two.click('[data-act="assetFilter"][data-arg="3"]')
    assert two.locator(".hubGroup").count() == 3
    two.click('[data-act="hubTab"][data-arg="home"]')
    assert two.evaluate('pages.hidden && tab==="home"')
    two.evaluate('current.projectKey=spaceId; showTab("tools"); openTool("项目")')
    row.click(delay=620)
    two.click('[data-act="dropSpace"]')
    two.click('.alert button[type="submit"]')
    two.wait_for_function('!Object.hasOwn(prefs.projects,spaceId) && !prefs.pendingCloud')
    assert row.count() == 0
    assert two.evaluate('stack.at(-1).key==="projects" && !current.projectKey && current.rows[0].text==="听写成功。"')
    assert not errors, errors
    browser.close()
    print(engine.name, "cloud passed")


if __name__ == "__main__":
    with sync_playwright() as pw:
        for engine in [pw.chromium,pw.webkit]:
            with tempfile.TemporaryDirectory() as tmp:
                env=dict(os.environ, CHATNEST_TOKEN=TOKEN,CHATNEST_ORIGIN='',CHATNEST_PORT='0',
                    CHATNEST_MODELS='[{"id":"fake","protocol":"ollama"}]',
                    CHATNEST_PREFERENCES_PATH=tmp+"/prefs.json")
                with subprocess.Popen(["node","server.mjs"],cwd=ROOT,env=env,stdout=subprocess.PIPE,text=True) as proc:
                    try:
                        exercise(engine,proc.stdout.readline().split()[-1])
                    finally:
                        proc.terminate()
