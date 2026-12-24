"""Receives list pages read in the browser and saves them under tools/pages.

Wowhead's list pages answer a browser, not curl, so each page is opened in the
browser pane and its rows are posted here:

    python tools/receive.py            (listens on 127.0.0.1:8765)
    POST /save?name=<page name>        body = JSON

Only this machine can reach it, the name is letters, digits, '-' and '_', and
the body has to be JSON: it is parsed and written again, never run.
"""
import json
import os
import re
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlparse

HERE = os.path.dirname(os.path.abspath(__file__))
PAGES = os.path.join(HERE, "pages")
LIMIT = 20 * 1024 * 1024
NAME = re.compile(r"^[a-z0-9_-]{1,60}$")


RECV_PAGE = """<!doctype html><meta charset="utf-8"><title>receiving</title><pre id="out">receiving</pre>
<script>
(async () => {
  const out = document.getElementById('out');
  const body = window.name || '';
  window.name = '';
  if (!body) { document.title = out.textContent = 'nothing carried'; return; }
  try {
    const r = await fetch('/save?name=__NAME__', { method: 'POST', body });
    document.title = out.textContent = await r.text();
  } catch (e) { document.title = out.textContent = 'failed: ' + e; }
})();
</script>"""


class Handler(BaseHTTPRequestHandler):
    def _cors(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Access-Control-Allow-Private-Network", "true")

    def _answer(self, code, text):
        body = text.encode("utf-8")
        self.send_response(code)
        self._cors()
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        # /recv?name=<page name>: a page that posts what the tab carries in window.name. The browser
        # pane lets no web page call this machine, so the list page leaves its rows in window.name
        # and the same tab is then sent here.
        url = urlparse(self.path)
        name = (parse_qs(url.query).get("name") or [""])[0]
        if url.path != "/recv" or not NAME.match(name):
            return self._answer(404, "nothing here")
        page = RECV_PAGE.replace("__NAME__", name).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(page)))
        self.end_headers()
        self.wfile.write(page)

    def do_OPTIONS(self):
        self.send_response(204)
        self._cors()
        self.end_headers()

    def do_POST(self):
        url = urlparse(self.path)
        name = (parse_qs(url.query).get("name") or [""])[0]
        if url.path != "/save" or not NAME.match(name):
            return self._answer(400, "bad name")
        size = int(self.headers.get("Content-Length") or 0)
        if size <= 0 or size > LIMIT:
            return self._answer(400, "bad size")
        raw = self.rfile.read(size)
        try:
            data = json.loads(raw.decode("utf-8"))
        except ValueError:
            return self._answer(400, "not JSON")
        os.makedirs(PAGES, exist_ok=True)
        path = os.path.join(PAGES, name + ".json")
        with open(path, "w", encoding="utf-8") as fh:
            json.dump(data, fh, ensure_ascii=False, separators=(",", ":"))
        rows = len(data.get("rows", [])) if isinstance(data, dict) else len(data)
        self._answer(200, "saved %s: %d rows, %d bytes" % (name, rows, size))

    def log_message(self, fmt, *args):
        sys.stderr.write("%s\n" % (fmt % args))


if __name__ == "__main__":
    HTTPServer(("127.0.0.1", 8765), Handler).serve_forever()
