"""Copies the dashboard page into the app, with its fonts built in so it works without a network."""
import base64, pathlib, re, shutil, urllib.request

ios = pathlib.Path(__file__).resolve().parent.parent
out = ios / "build" / "web"
shutil.rmtree(out, ignore_errors=True)
out.mkdir(parents=True)
UA = {"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130 Safari/537.36"}
get = lambda u: urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=60).read()

html = (ios.parent / "index.html").read_text(encoding="utf-8")
links = re.findall(r'<link rel="stylesheet" href="(https://fonts\.googleapis\.com/[^"]+)">', html)
for link in links:
    css = get(link.replace("&amp;", "&")).decode()
    faces = re.findall(r"/\* latin \*/\s*(@font-face\s*{.*?})", css, re.S)
    assert faces, "no latin fonts found"
    done = {}
    def inline(m):
        u = m.group(1)
        done.setdefault(u, base64.b64encode(get(u)).decode())
        return f"url(data:font/woff2;base64,{done[u]})"
    style = "\n".join(re.sub(r"url\((https://[^)]+)\)", inline, f) for f in faces)
    html = html.replace(f'<link rel="stylesheet" href="{link}">', f"<style>{style}</style>")
assert "fonts.googleapis.com" not in html
(out / "index.html").write_text(html, encoding="utf-8")
# The app version is the page version as a date, e.g. "12-30 d" -> 2026.12.30, so it reads the same as the menu.
ver = re.search(r"const VER='(\d\d)-(\d\d)", html)
import datetime
year = datetime.date.today().year
if ver and int(ver.group(1)) == 12 and datetime.date.today().month == 1: year -= 1
(ios / "build" / "version.txt").write_text(f"{year}.{int(ver.group(1))}.{int(ver.group(2))}" if ver else "1.0")
shutil.copy(ios / "web-bridge.js", out / "bridge.js")
print("fonts sheets:", len(links), "page bytes:", len(html))
