"""Build the standalone HTML, static PWA and source bundle without third-party packages."""
from pathlib import Path
import base64
import hashlib
import re
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "dist"
SITE = OUT / "site"
files = ["index.html", "icon.svg", "icon-192.png", "icon-512.png", "manifest.webmanifest",
         "LICENSE", "OpenAI-Icons-LICENSE.txt", "src/SiteIcons.json"]
files.extend(sorted("src/" + p.name for p in (ROOT / "src").iterdir() if p.suffix in (".js", ".css")))


def read(name):
    return (ROOT / name).read_text(encoding="utf-8")


def standalone():
    html = read("index.html")
    html = re.sub(r'<link rel="stylesheet" href="\./(src/[^"]+)"\s*/?>',
                  lambda m: "<style>\n" + read(m[1]) + "</style>", html)
    html = re.sub(r'<script src="\./(src/[^"]+)"></script>',
                  lambda m: "<script>\n" + read(m[1]).replace("</script", r"<\/script") + "\n</script>", html)
    html = html.replace("let siteIcons = {};", "let siteIcons = " + read("src/SiteIcons.json") + ";")
    icon = base64.b64encode((ROOT / "icon.svg").read_bytes()).decode()
    html = html.replace("./icon.svg", "data:image/svg+xml;base64," + icon)
    html = re.sub(r'<link rel="apple-touch-icon"[^>]*>', "", html)
    html = html.replace("location.protocol", "'file:'")
    assert 'src="./' not in html and 'rel="stylesheet"' not in html
    (OUT / "ChatNest-Web.html").write_text(html, encoding="utf-8")


def build():
    SITE.mkdir(parents=True, exist_ok=True)
    digest = hashlib.sha256()
    for name in files:
        out = SITE / name
        out.parent.mkdir(parents=True, exist_ok=True)
        data = (ROOT / name).read_bytes()
        out.write_bytes(data)
        digest.update(data)
    sw = re.sub(r"const version = prefix \+ [^;]+;", "const version = prefix + '" +
                digest.hexdigest()[:16] + "';", read("sw.js"))
    (SITE / "sw.js").write_text(sw, encoding="utf-8")
    standalone()
    with ZipFile(OUT / "ChatNest-Web-source.zip", "w", ZIP_DEFLATED) as bundle:
        for name in files + ["sw.js", "README.md", "build.py", "smoke_test.py", ".gitignore"]:
            bundle.write(ROOT / name, "ChatNest-Web/" + name)
    print("Built dist/ChatNest-Web.html, dist/site and dist/ChatNest-Web-source.zip")


if __name__ == "__main__":
    build()
