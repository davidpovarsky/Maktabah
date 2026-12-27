"""Sign-in with an iTorah account against a synthetic account server."""
import hashlib
import http.client
import json
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlencode, urlsplit
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
import test_meetings_server as fixtures
from broker import Server
import upstream_broker as authority

ORIGIN = "https://meetings.example.invalid"
RESOURCE = ORIGIN + "/v1"
CLIENT = "c" * 43
KEY = Ed25519PrivateKey.generate()


def subject(name):
    return "itorah-account:" + name.ljust(43, "_")


class AccountServer(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        form = {k: v[0] for k, v in parse_qs(self.rfile.read(int(self.headers["Content-Length"])).decode()).items()}
        self.server.calls.append((self.path, form))
        body = b"{}"
        if self.path.endswith("/token"):
            body = json.dumps({"token_type": "Bearer", "access_token": self.server.token,
                               "refresh_token": "r" * 43}).encode()
        self.send_response(self.server.status)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


class AccountTests(unittest.TestCase):
    def serve(self, server):
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        return server.server_address[1]

    def setUp(self):
        self.temp = fixtures.tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base = fixtures.pathlib.Path(self.temp.name)
        self.identity = HTTPServer(("127.0.0.1", 0), AccountServer)
        self.identity.calls, self.identity.status = [], 200
        self.issuer = f"http://127.0.0.1:{self.serve(self.identity)}/oauth/meetings"
        pem = self.base / "public.pem"
        pem.write_bytes(KEY.public_key().public_bytes(serialization.Encoding.PEM,
                                                      serialization.PublicFormat.SubjectPublicKeyInfo))
        self.settings = {**fixtures.SETTINGS, "allowLocalhost": True, "accounts": {
            "issuer": self.issuer, "resource": RESOURCE, "callback": ORIGIN + "/api/meetings/account/callback",
            "clientID": CLIENT, "publicKeyFile": str(pem), "secret": "s" * 40}}
        self.identity.token = self.token("dana")
        self.moderated = []
        self.port = self.start(self.settings)

    def start(self, settings):
        self.server = Server(("127.0.0.1", 0), settings, self.base / "state.sqlite3", self.base / "files",
                             moderator=lambda *args: self.moderated.append(args))
        return self.serve(self.server)

    def token(self, name, **changes):
        now = int(time.time())
        claims = dict(iss=self.issuer, aud=RESOURCE, scope="meetings:use", sub=subject(name), iat=now, exp=now + 900,
                      client_id=CLIENT)
        claims.update(changes)
        unsigned = ".".join(authority.b64(json.dumps(part).encode())
                            for part in ({"typ": "at+jwt", "alg": "EdDSA"}, claims))
        return unsigned + "." + authority.b64(KEY.sign(unsigned.encode()))

    def call(self, method, path, body=None, cookie=None, origin=ORIGIN, **headers):
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        self.addCleanup(connection.close)
        if cookie:
            headers["Cookie"] = cookie
        if origin:
            headers["Origin"] = origin
        if body is not None:
            headers["Content-Type"] = "application/json"
        connection.request(method, path, json.dumps(body) if body is not None else None, headers)
        response = connection.getresponse()
        raw = response.read()
        return response, json.loads(raw) if raw else None

    def begin(self):
        response, _ = self.call("GET", "/v2/account/login", origin=None)
        self.assertEqual(response.status, 303)
        query = {k: v[0] for k, v in parse_qs(urlsplit(response.headers["Location"]).query).items()}
        return query, response.headers["Set-Cookie"].split(";")[0]

    def finish(self, query, cookie, **changes):
        fields = {"code": "k" * 43, "state": query["state"], "iss": self.issuer, **changes}
        response, _ = self.call("GET", "/v2/account/callback?" + urlencode(fields), cookie=cookie, origin=None)
        self.assertEqual(response.status, 303)
        cookies = [value for value in response.headers.get_all("Set-Cookie") if value.startswith("__Host-meetings=")]
        return response.headers["Location"], cookies[0].split(";")[0] if cookies else None

    def sign_in(self, name="dana"):
        self.identity.token = self.token(name)
        location, cookie = self.finish(*self.begin())
        self.assertEqual(location, ORIGIN + "/#signin=done")
        return cookie

    def ticket(self):
        with self.server.store.db() as db:
            return authority.issue_owner(db, self.server.store.clock)

    def room(self, cookie, **body):
        response, data = self.call("POST", "/v2/account/rooms", {"displayName": "דנה", **body}, cookie)
        return response.status, data

    def test_sign_in_proves_the_verifier_and_returns_the_refresh_token(self):
        query, cookie = self.begin()
        self.assertEqual((query["client_id"], query["resource"], query["scope"]), (CLIENT, RESOURCE, "meetings:use"))
        location, session = self.finish(query, cookie)
        self.assertEqual(location, ORIGIN + "/#signin=done")
        (_, exchange), (path, revoked) = self.identity.calls
        self.assertEqual(query["code_challenge"],
                         authority.b64(hashlib.sha256(exchange["code_verifier"].encode()).digest()))
        self.assertTrue(path.endswith("/revoke"))
        self.assertEqual(revoked["token"], "r" * 43)
        self.assertEqual(self.call("GET", "/v2/account", cookie=session)[1],
                         {"enabled": True, "signedIn": True, "canHost": False})
        raw = b"".join(path.read_bytes() for path in self.base.glob("state.sqlite3*"))
        for private in ("r" * 43, session.partition("=")[2], subject("dana"), exchange["code_verifier"]):
            self.assertNotIn(private.encode(), raw)

    def test_callback_needs_this_browser_this_request_and_only_once(self):
        query, cookie = self.begin()
        failed = (ORIGIN + "/#signin=failed", None)
        self.assertEqual(self.finish(query, None), failed)
        self.assertEqual(self.finish(query, self.begin()[1]), failed)
        self.assertEqual(self.finish(query, cookie, iss="https://other.example.invalid"), failed)
        self.assertEqual(self.finish(query, cookie, state="x" * 43), failed)
        self.assertEqual(self.finish(query, cookie, error="access_denied"), failed)
        self.assertEqual(self.identity.calls, [])
        self.assertIsNotNone(self.finish(query, cookie)[1])
        self.assertEqual(self.finish(query, cookie), failed)

    def test_tokens_for_other_services_people_or_times_are_refused(self):
        now = int(time.time())
        for changes in ({"aud": "https://other.example.invalid"}, {"scope": "corrections:use"}, {"iss": "https://x"},
                        {"client_id": "d" * 43}, {"sub": "someone"}, {"parent": "delegated"},
                        {"iat": now - 1000, "exp": now - 100}, {"exp": now + 5000}, {"iat": now + 300, "exp": now + 600}):
            self.identity.token = self.token("dana", **changes)
            self.assertIsNone(self.finish(*self.begin())[1], changes)
        header, payload, _ = self.token("dana").split(".")
        for bad in (f"{header}.{payload}.{'A' * 86}", "x", "a.b.c"):
            self.identity.token = bad
            self.assertIsNone(self.finish(*self.begin())[1], bad)
        self.identity.token, self.identity.status = self.token("dana"), 500
        self.assertIsNone(self.finish(*self.begin())[1])

    def test_a_host_code_is_needed_once_per_account(self):
        dana = self.sign_in()
        self.assertEqual(self.room(dana), (403, {"error": "host_code_required"}))
        self.assertEqual(self.room(dana, code="z" * 43)[0], 403)
        self.assertEqual(self.room(dana)[0], 403)
        status, grant = self.room(dana, code=self.ticket(), title="דף יומי")
        self.assertEqual((status, grant["role"]), (200, "host"))
        self.assertEqual(self.room(dana)[0], 200)
        self.assertEqual(self.room(self.sign_in())[0], 200, "the account is remembered, not the browser")
        self.assertEqual(self.room(self.sign_in("noam"))[0], 403)
        self.assertEqual(self.room(None), (401, {"error": "sign_in_required"}))

    def test_open_hosting_still_limits_live_rooms(self):
        self.settings["accounts"]["hosting"] = "any"
        self.port = self.start(self.settings)
        dana = self.sign_in()
        grants = [self.room(dana) for _ in range(5)]
        self.assertEqual([status for status, _ in grants], [200] * 4 + [429])
        self.assertEqual(grants[-1][1], {"error": "too_many_rooms"})
        first = grants[0][1]
        self.server.store.end_room(first["sessionToken"], first["roomID"])
        self.assertEqual(self.room(dana)[0], 200)

    def test_other_sites_cannot_use_the_cookie_and_logout_ends_it(self):
        dana = self.sign_in()
        self.room(dana, code=self.ticket())
        for origin in (None, "https://other.example.invalid"):
            for path in ("rooms", "logout"):
                self.assertEqual(self.call("POST", "/v2/account/" + path, {}, dana, origin)[0].status, 403)
        response, _ = self.call("POST", "/v2/account/logout", {}, dana)
        self.assertEqual(response.status, 204)
        self.assertIn("Max-Age=0", response.headers["Set-Cookie"])
        self.assertFalse(self.call("GET", "/v2/account", cookie=dana)[1]["signedIn"])

    def test_a_session_ends_by_itself(self):
        dana = self.sign_in()
        later = time.time() + 12 * 3600 + 1
        self.server.store.clock = lambda: int(later)
        self.assertFalse(self.call("GET", "/v2/account", cookie=dana)[1]["signedIn"])

    def test_deleting_the_account_removes_its_rooms_and_blocks_an_open_sign_in(self):
        dana, noam = self.sign_in(), self.sign_in("noam")
        grant = self.room(dana, code=self.ticket())[1]
        other = self.room(noam, code=self.ticket())[1]
        for path in ("data", "account"):
            for token, status in ((self.token("dana"), 403), (self.token("dana", client_id="account-deletion"), 200)):
                response, _ = self.call("DELETE", "/internal/account/" + path, origin=None,
                                        Authorization="Bearer " + token)
                self.assertEqual(response.status, status)
        self.assertEqual(self.moderated, [("end", grant["roomID"], None)])
        self.assertFalse(self.call("GET", "/v2/account", cookie=dana)[1]["signedIn"])
        self.identity.token = self.token("dana")
        self.assertIsNone(self.finish(*self.begin())[1])
        with self.server.store.db() as db:
            self.assertEqual([row["room"] for row in db.execute("SELECT room FROM m_members")], [other["roomID"]])
            self.assertEqual([row["room"] for row in db.execute("SELECT room FROM m_account_rooms")], [other["roomID"]])
        self.assertEqual(self.room(noam)[0], 200)

    def test_without_configuration_everything_stays_as_it_was(self):
        self.port = self.start(fixtures.SETTINGS)
        self.assertEqual(self.call("GET", "/v2/account")[1], {"enabled": False, "signedIn": False, "canHost": False})
        self.assertEqual(self.call("GET", "/v2/account/login")[0].status, 404)
        response, grant = self.call("POST", "/v2/redeem", {"code": self.ticket(), "role": "host", "displayName": "x"})
        self.assertEqual((response.status, grant["role"]), (200, "host"))


if __name__ == "__main__":
    unittest.main()
