"""Synthetic account server for local checks only: whoever arrives is signed in as one test person.

Usage: python3 fake-account-server.py <port> <file for the public key>
"""
import json
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlencode, urlsplit
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "server"))
from upstream_broker import b64

PORT = int(sys.argv[1])
ISSUER = f"http://127.0.0.1:{PORT}/oauth/meetings"
KEY = Ed25519PrivateKey.generate()
Path(sys.argv[2]).write_bytes(KEY.public_key().public_bytes(
    serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo))


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        query = {key: values[0] for key, values in parse_qs(urlsplit(self.path).query).items()}
        self.send_response(303)
        self.send_header("Location", query["redirect_uri"] + "?" + urlencode(
            {"code": "k" * 43, "state": query["state"], "iss": ISSUER}))
        self.end_headers()

    def do_POST(self):
        form = {k: v[0] for k, v in parse_qs(self.rfile.read(int(self.headers["Content-Length"])).decode()).items()}
        now, answer = int(time.time()), {}
        if self.path.endswith("/token"):
            claims = dict(iss=ISSUER, aud=form["resource"], scope=form["scope"], client_id=form["client_id"],
                          sub="itorah-account:" + "t" * 43, iat=now, exp=now + 900)
            unsigned = ".".join(b64(json.dumps(part).encode()) for part in ({"typ": "at+jwt", "alg": "EdDSA"}, claims))
            answer = {"token_type": "Bearer", "refresh_token": "r" * 43,
                      "access_token": unsigned + "." + b64(KEY.sign(unsigned.encode()))}
        body = json.dumps(answer).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


HTTPServer((os.environ.get("BIND", "127.0.0.1"), PORT), Handler).serve_forever()
