"""Proof screenshots with headless Chromium (Python Playwright, runs inside the worker image).

  python scripts/capture.py text <log file> <out.png> <title>        render a log file as an image
  python scripts/capture.py url <url> <out.png> [wait ms]             screenshot a page
  python scripts/capture.py console <url> <out.png> <row text>        console, task row selected
  python scripts/capture.py temporal <ui url> <out.png> <workflow id> Temporal UI workflow history
"""
import html
import sys

from playwright.sync_api import sync_playwright

mode, src, out = sys.argv[1:4]
arg = sys.argv[4] if len(sys.argv) > 4 else ""

with sync_playwright() as p:
    browser = p.chromium.launch()
    page = browser.new_page(viewport={"width": 1400, "height": 900})
    if mode == "text":
        body = html.escape("\n".join(open(src, encoding="utf-8").read().splitlines()[-80:]))
        page.set_content(f"""<body style="margin:0;background:#0d1117;color:#c9d1d9;font:13px/1.45 Consolas,monospace">
          <div style="padding:10px 18px;background:#161b22;border-bottom:1px solid #30363d;font:600 16px system-ui">{html.escape(arg or src)}</div>
          <pre style="margin:0;padding:14px 18px;white-space:pre-wrap;word-break:break-all">{body}</pre></body>""")
        page.screenshot(path=out, full_page=True)
    elif mode == "url":
        page.goto(src, wait_until="networkidle")
        page.wait_for_timeout(int(arg or 1500))
        page.screenshot(path=out)
    elif mode == "console":
        page.goto(src, wait_until="networkidle")
        page.get_by_text(arg).first.click()
        page.wait_for_timeout(3000)
        page.screenshot(path=out, full_page=True)
    elif mode == "temporal":
        page.goto(f"{src.rstrip('/')}/namespaces/default/workflows/{arg}", wait_until="networkidle")
        page.wait_for_timeout(4000)
        page.screenshot(path=out, full_page=True)
    browser.close()
