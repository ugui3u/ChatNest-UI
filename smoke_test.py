"""Optional browser smoke tests. Run build.py first."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread
from playwright.sync_api import sync_playwright

dist = Path(__file__).resolve().parent / "dist"


def exercise(engine, url, server=None):
    browser = engine.launch()
    page = browser.new_page(viewport={"width": 402, "height": 874}, has_touch=True)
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
    assert page.locator("#suggestion").is_visible()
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
    act("replyMenu")
    act("quote")
    assert page.locator("#stage.expanded").count() == 1
    assert "**" not in page.locator(".context").inner_text()
    page.fill("#editor", "Vega?")
    act("send")
    assert page.locator("#editor").input_value() == ""
    assert page.locator(".thinking").is_visible()
    page.wait_for_selector(".appear")
    assert page.locator("#messages article").last.locator("hr").is_hidden()
    act("stop")
    act("tab", "kernel")
    page.fill("#editor", "你好")
    act("send")
    page.get_by_text("你好呀，我是Kernel", exact=False).first.wait_for()
    act("tab", "tools")
    act("settings")
    act("page", "custom")
    act("page", "memory")
    act("page", "saved")
    act("noteMenu")
    act("editNote", "-1")
    page.fill("#noteText", "M42")
    act("savePage")
    page.fill("#catalog", "M42")
    assert page.locator(".noteRow").count() == 1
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
