"""Optional browser smoke tests. Run build.py first."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread
from playwright.sync_api import sync_playwright

dist = Path(__file__).resolve().parent / "dist"


def exercise(engine, url, server=None):
    browser = engine.launch()
    page = browser.new_page(viewport={"width": 402, "height": 874}, has_touch=True, color_scheme="light")
    page.set_default_timeout(5000)
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))

    def act(action, arg=None):
        sel = f'[data-act="{action}"]'
        if arg is not None:
            sel += f'[data-arg="{arg}"]'
        page.locator(sel).filter(visible=True).first.click()

    def button(name):
        return page.get_by_role("button", name=name, exact=True).first

    page.goto(url)
    if server:
        page.wait_for_function("!!navigator.serviceWorker.controller", timeout=15000)
        # Stop the real origin rather than intercepting requests to the worker.
        server.shutdown()
        server.server_close()
        page.goto(url + "index.html")
        page.reload()
    # Render stored and streaming replies through the same path. No user data leaves this fixture.
    page.evaluate(r"""() => {
      const box = document.createElement('div');
      function check(ok) { if (!ok) throw Error("Markdown regression: " + box.innerHTML); }
      const table = "|地点|用时|代码|\r\n|:---|---:|:-:|\r\n|**兰花园**|90 分钟|`a|b`|\r\n|甲\\|乙|<br>文字|";
      box.innerHTML = markdown(table);
      check(box.querySelectorAll("tr").length === 3 && box.querySelectorAll("td").length === 6);
      check(box.querySelector("td strong").textContent === "兰花园");
      check(box.querySelector("td:nth-child(2)").style.textAlign === "right");
      check(box.querySelector("td code").textContent === "a|b" && box.querySelector("td br"));
      check(plain(table).includes("甲|乙 文字") && !plain(table).includes("---"));
      box.innerHTML = markdown("这是**“重点”**的例子");
      check(box.textContent === "这是**“重点”**的例子");
      box.innerHTML = markdown("|甲|乙|\n|---|:", true);
      check(box.querySelectorAll("th").length === 2 && !box.textContent.includes("---"));
      box.innerHTML = markdown("```html\n|甲|乙|\n|---|---|\n\n<script>bad()</script>\n```");
      check(!box.querySelector("table,script") && box.querySelector("code").textContent.includes("\n\n<script>"));
      box.innerHTML = markdown("<WritingBlock>原文</WritingBlock><Cite ref=\"a\"/>\n\n<card>\n<text>标题</text>\n</card>");
      check(box.textContent.includes("原文〔引用〕") && box.querySelector(".mdImport details"));
      box.innerHTML = markdown("|甲|乙|\n|---|---|\n|<script>bad()</script>|[x](javascript:alert(1))|");
      check(!box.querySelector("a,script"));
    }""")
    assert not page.locator("#suggestion").count()
    assert "莺" in page.locator("#welcome strong").inner_text()
    assert page.locator("#welcome span").inner_text() == "你想先做哪件事？"
    # Open from the middle. The background should soften before the list appears.
    page.mouse.move(166, 214)
    page.mouse.down()
    page.mouse.move(202, 214, steps=4)
    assert page.evaluate("!drawer.hidden && drawerProgress > 0 && drawerProgress < .26")
    assert page.locator("#drawer .scroll").evaluate("el => getComputedStyle(el).opacity") == "0"
    page.mouse.move(290, 214, steps=5)
    footer_x = page.locator("#drawer footer").bounding_box()["x"]
    page.mouse.move(370, 214, steps=5)
    page.mouse.up()
    page.wait_for_function("drawerProgress === 1")
    create = page.locator("#drawer .create")
    assert create.evaluate("el => getComputedStyle(el).backgroundColor") == "rgb(0, 159, 255)"
    page.emulate_media(color_scheme="dark")
    page.wait_for_function("document.documentElement.dataset.theme === 'dark'")
    assert create.evaluate("el => getComputedStyle(el).backgroundColor") == "rgb(3, 156, 255)"
    page.emulate_media(color_scheme="light")
    page.wait_for_function("document.documentElement.dataset.theme === 'light'")
    assert page.locator("#drawer footer").bounding_box()["x"] == footer_x
    page.mouse.move(318, 332)
    page.mouse.down()
    page.mouse.move(42, 332, steps=9)
    page.mouse.up()
    page.wait_for_function("drawer.hidden")
    page.mouse.move(315, 204)
    page.mouse.down()
    page.mouse.move(387, 204, steps=6)
    page.mouse.up()
    page.wait_for_function("!drawer.hidden && drawerProgress === 1")
    page.keyboard.press("Escape")
    page.wait_for_function("drawer.hidden")
    page.fill("#editor", "草稿")
    assert page.locator("#submit").evaluate("el => getComputedStyle(el).backgroundColor") == "rgb(0, 159, 255)"
    act("dictate")
    assert not page.locator(".micBar").count()
    assert "云端听写" in page.locator("#toast").inner_text()
    assert page.locator("#editor").input_value() == "草稿"
    assert not page.locator(".user").count()
    page.locator("#editor").fill("1\n2\n3\n4\n5\n6\n7")
    assert page.locator("#editor").evaluate("el => el.scrollTop + el.clientHeight >= el.scrollHeight - 1")
    page.fill("#editor", "")
    act("drawer")
    button("引用示例").click(delay=650)
    act("pin")
    act("search")
    page.fill("#query", "Swift")
    assert page.locator("#matches strong").count() >= 1
    act("category", "2")
    page.fill("#query", "Orion")
    act("result", "lib0")
    act("close")
    act("leaveSearch")
    button("引用示例").click()
    assert page.locator(".promptLine .bubble").first.evaluate(
        "el => [getComputedStyle(el).backgroundColor, getComputedStyle(el).color]"
    ) == ["rgb(236, 247, 255)", "rgb(38, 91, 131)"]
    assert page.evaluate("""() => {
      const now = new Date(2026, 0, 1, 0, 3);
      return [now, new Date(2025, 11, 31, 23, 59), new Date(2025, 11, 30, 9, 5)]
        .map(date => messageTime(date.getTime(), now));
    }""") == ["今天 00:03", "昨天 23:59", "12月30日 09:05"]
    # One hour since the preceding answer, including the boundary second.
    page.evaluate("""() => {
      const now = Date.now();
      current.rows[1].sentAt = now - 3600000;
      current.rows[2].sentAt = now;
      current.rows[3].sentAt = now + 60000;
      drawMessages();
    }""")
    prompt = page.locator('#messages [data-hold="promptMenu"]').last
    stamp = page.locator(".timeDivider").inner_text()
    prompt.click(delay=650)
    assert page.locator(".promptOverlay small").inner_text() == stamp
    act("promptSelect")
    assert page.locator(".promptSelection .scroll").inner_text() == page.evaluate("current.rows[2].text")
    act("close")
    page.evaluate("current.rows[1].sentAt++; drawMessages()")
    assert not page.locator(".timeDivider").count()
    act("replyMenu", "3")
    assert page.locator(".replyOptions small").first.inner_text() == page.evaluate("messageTime(current.rows[3].sentAt)")
    act("branch")
    assert page.locator(".branchMarker").is_visible()
    act("branchSource")
    paragraph = page.locator(".answer strong").first
    paragraph.scroll_into_view_if_needed()
    paragraph.evaluate("""el => {
      const r = document.createRange();
      r.selectNodeContents(el);
      getSelection().removeAllRanges();
      getSelection().addRange(r);
    }""")
    act("quote")
    assert page.locator("#stage.expanded").count() == 1
    assert page.locator(".inlineQuote").is_visible()
    assert "**" not in page.locator(".inlineQuote").inner_text()
    assert page.evaluate("current.quote") == paragraph.inner_text()
    page.fill("#editor", "Vega?")
    page.locator("#editor").blur()
    assert page.locator("#tabs").is_visible()
    assert page.evaluate("document.querySelector('#tabs').getBoundingClientRect().top > document.querySelector('#composer').getBoundingClientRect().bottom")
    act("tab", "kernel")
    act("tab", "home")
    assert page.locator("#editor").input_value() == "Vega?"
    assert page.locator(".inlineQuote").is_visible()
    assert page.locator("#tabs").is_visible()
    act("send")
    assert page.locator("#editor").input_value() == ""
    assert page.locator(".thinking").is_visible()
    assert page.evaluate("Number.isFinite(current.rows.at(-1).sentAt)")
    page.wait_for_selector(".appear")
    assert page.locator("#messages article").last.locator("hr").is_hidden()
    act("stop")
    act("tab", "kernel")
    page.fill("#editor", "你好")
    act("send")
    page.get_by_text("你好呀，我是Kernel", exact=False).first.wait_for()
    act("tab", "tools")
    act("settings")
    act("page", "general")
    assert "蓝色" in page.locator('[data-act="accentMenu"]').inner_text()
    act("accentMenu")
    assert page.locator(".accentList button").count() == 10
    assert page.locator('.accentList [aria-checked="true"]').inner_text() == "蓝色"
    act("chatAccent", "purple")
    assert page.evaluate("JSON.parse(localStorage.getItem(storageKey)).chatAccent") == "purple"
    assert page.evaluate("getComputedStyle(document.documentElement).getPropertyValue('--send-fill').trim()") == "#a155fd"
    page.select_option("#theme", "2")
    assert page.evaluate("getComputedStyle(document.documentElement).getPropertyValue('--bubble').trim()") == "#38215e"
    act("accentMenu")
    act("chatAccent", "black")
    assert page.evaluate("getComputedStyle(document.documentElement).getPropertyValue('--send-fill').trim()") == "#fff"
    act("back")
    act("page", "custom")
    act("page", "memory")
    act("page", "saved")
    act("noteMenu")
    act("editNote", "-1")
    page.fill("#noteText", "M42")
    act("savePage")
    page.fill("#catalog", "M42")
    assert page.locator(".noteRow").count() == 1
    page.reload()
    assert page.evaluate("currentAccent().id") == "black"
    page.fill("#editor", "草稿")
    act("effort")
    assert page.locator("#level").evaluate("el => getComputedStyle(el).color") == "rgb(255, 255, 255)"
    assert "rgb(255, 255, 255)" in page.locator("#range").evaluate("el => getComputedStyle(el).backgroundImage")
    act("models")
    act("selectModel", "gpt-5.1")
    assert page.locator("#range").get_attribute("max") == "3"
    act("models")
    act("selectModel", "gpt-4o")
    assert not page.locator("#range").count()
    assert "GPT-4o" in page.locator(".choose").inner_text()
    act("effort")
    act("selectModel", "gpt-5.1")
    assert page.locator("#level").inner_text() == "中"
    assert page.locator("#editor").input_value() == "草稿"
    assert not errors, errors
    browser.close()
    print(engine.name, "offline reload" if server else "standalone", "passed")


class StaticHandler(SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass


if __name__ == "__main__":
    handler = partial(StaticHandler, directory=str(dist / "site"))
    with sync_playwright() as pw:
        for engine in (pw.chromium, pw.webkit):
            exercise(engine, (dist / "ChatNest-Web.html").as_uri())
            with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
                Thread(target=server.serve_forever, daemon=True).start()
                exercise(engine, f"http://127.0.0.1:{server.server_port}/", server)
