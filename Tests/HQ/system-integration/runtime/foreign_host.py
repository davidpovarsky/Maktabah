#!/usr/bin/env python3
"""A loopback Safari document for genuine OS Share/Action acceptance.

This is foreign authored content, not an app/provider/renderer replacement.
No mutation endpoint exists. The textarea receives a real system paste after
the user-visible Action extension completes. Native Safari supplies selection
through its installed extension preprocessing API.
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import argparse
import html
import json
from pathlib import Path
import re
from urllib.parse import parse_qs, urlsplit


def case_note(token, kind):
    note = f"System surface {token}\nשָׁלוֹם / عَرَبِيّ / e\u0301 / 👩🏽‍💻\nRepeated: שלום שלום"
    if kind == "oversized":
        note += "\n" + "אבج" * 12_000  # >64 KiB note, <256 KiB shared input.
    return note


class Host(BaseHTTPRequestHandler):
    server_version = "SystemSurfaceAcceptance/1"

    def do_GET(self):
        route = urlsplit(self.path)
        match = re.fullmatch(r"/case/([0-9a-f-]{36})(\.json)?", route.path)
        kind = parse_qs(route.query).get("kind", ["normal"])
        if not match or len(kind) != 1 or kind[0] not in {"normal", "oversized"}:
            self.send_error(404)
            return
        token = match[1]
        note = case_note(token, kind[0])
        origin = f"http://127.0.0.1:{self.server.server_address[1]}"
        url = f"{origin}/case/{token}?kind={kind[0]}"
        if match[2]:
            data = json.dumps(dict(version=1, token=token, note=note, url=url),
                              ensure_ascii=False).encode()
            content_type = "application/json; charset=utf-8"
        else:
            page = """<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>System surface acceptance</title>
<style>body{font:20px system-ui;margin:24px;max-width:65ch}button,textarea{font:inherit;padding:12px}
pre{white-space:pre-wrap;max-height:28vh;overflow:auto;border:1px solid #aaa;padding:12px}
textarea{display:block;width:95%;height:26vh}</style>
<h1>Foreign Safari host</h1><p>This page provides authored text to the native Share sheet.</p>
<button type="button" id="select">Select note for sharing</button>
<pre id="note" dir="auto">NOTE</pre>
<label for="returned">Returned source</label>
<textarea id="returned" aria-label="Returned source" placeholder="Paste the Action result here"></textarea>
<script>document.getElementById('select').addEventListener('click',()=>{
 const range=document.createRange();range.selectNodeContents(document.getElementById('note'));
 const selection=window.getSelection();selection.removeAllRanges();selection.addRange(range);
});</script></html>""".replace("NOTE", html.escape(note))
            data = page.encode()
            content_type = "text/html; charset=utf-8"
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *_):
        pass  # Unique note contents are retained in xcresult, not server logs.


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=0)
    parser.add_argument("--receipt", type=Path, required=True)
    args = parser.parse_args()
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Host)
    receipt = dict(version=1, hostURL=f"http://127.0.0.1:{server.server_address[1]}",
                   scope="Foreign Safari input only; no native acceptance has run")
    args.receipt.parent.mkdir(parents=True, exist_ok=True)
    with args.receipt.open("x") as output:
        json.dump(receipt, output, indent=2)
        output.write("\n")
    print(json.dumps(receipt), flush=True)
    try:
        server.serve_forever(poll_interval=0.5)
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
