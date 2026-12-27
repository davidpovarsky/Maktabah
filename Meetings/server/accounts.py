"""Sign-in with an iTorah account. It decides who may open a room; guests still join by invitation.

The flow is the one the corrections service uses: authorization code with PKCE, a signed access token,
and an opaque browser cookie. No account token is kept: the refresh token is returned as soon as the
account is known, and the browser signs in again after SESSION_TTL.
"""
from __future__ import annotations
import base64
import hashlib
import hmac
import json
import re
import secrets
import threading
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import urlencode, urlsplit
try:
    from . import pnm, upstream_broker as authority
    from .store import APIError, exact_keys, reject
except ImportError:
    import pnm
    import upstream_broker as authority
    from store import APIError, exact_keys, reject

SCOPE = "meetings:use"
ACCESS_TTL = 900
LOGIN_TTL = 600
SESSION_TTL = 12 * 3600
LIVE_ROOMS = 4
OWN_IDLE_AFTER, IDLE_AFTER = 60, 600
SESSION = "__Host-meetings"
LOGIN = "__Host-meetings-login"
CALLBACK = "/api/meetings/account/callback"
SECRET = re.compile(r"[A-Za-z0-9_-]{43}")
SUBJECT = re.compile(r"(?:transit|itorah)-owner|(?:itorah-account|(?:transit|itorah)-customer):[A-Za-z0-9_-]{43}")
SCHEMA = """
CREATE TABLE IF NOT EXISTS m_account_logins (hash TEXT PRIMARY KEY, expires INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS m_account_sessions (hash TEXT PRIMARY KEY, owner TEXT NOT NULL, expires INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS m_account_hosts (owner TEXT PRIMARY KEY, created INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS m_account_rooms (
 room TEXT PRIMARY KEY, owner TEXT NOT NULL, FOREIGN KEY(room) REFERENCES m_rooms(id));
CREATE TABLE IF NOT EXISTS m_account_erased (owner TEXT PRIMARY KEY, expires INTEGER NOT NULL);
"""


def _decode(raw):
    data = base64.urlsafe_b64decode(raw + "=" * (-len(raw) % 4))
    if authority.b64(data) != raw:
        raise ValueError
    return data


def _cookie(name, value, ttl):
    return f"{name}={value}; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age={ttl}"


def read_cookie(headers, name):
    parts = (part.strip().partition("=") for part in ";".join(headers.get_all("Cookie", [])).split(";"))
    values = [value for key, _, value in parts if key == name]
    return values[0] if len(values) == 1 and SECRET.fullmatch(values[0]) else None


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    # The account server may not choose where the verifier is sent.
    def redirect_request(self, *args, **kwargs):
        return None


class Accounts:
    def __init__(self, store, settings):
        # Only this module needs a third-party package, and only when sign-in is configured.
        from cryptography.hazmat.primitives.serialization import load_pem_public_key
        from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
        exact_keys(settings, {"issuer", "resource", "callback", "clientID", "secret"}, {"hosting", "publicKey", "publicKeyFile"})
        reject(("publicKey" in settings) != ("publicKeyFile" in settings), 503, "invalid_account_configuration")
        for name in ("issuer", "resource", "callback"):
            url = urlsplit(settings[name])
            local = url.scheme == "http" and url.hostname in {"127.0.0.1", "localhost"} \
                and store.settings.get("allowLocalhost") is True
            reject((url.scheme == "https" or local) and bool(url.hostname) and not url.username and not url.password
                   and not url.query and not url.fragment, 503, "invalid_account_configuration")
        reject(settings["callback"].endswith(CALLBACK) and SECRET.fullmatch(settings["clientID"]) is not None
               and len(settings["secret"]) >= 32, 503, "invalid_account_configuration")
        self.hosting = settings.get("hosting", "invited")
        reject(self.hosting in {"invited", "any"}, 503, "invalid_account_configuration")
        self.public_key = load_pem_public_key(
            settings["publicKey"].encode() if "publicKey" in settings else Path(settings["publicKeyFile"]).read_bytes())
        reject(isinstance(self.public_key, Ed25519PublicKey), 503, "invalid_account_configuration")
        self.store = store
        self.issuer, self.resource = settings["issuer"], settings["resource"]
        self.callback, self.client_id = settings["callback"], settings["clientID"]
        self.home = settings["callback"][:-len(CALLBACK)] + "/"
        self._secret = settings["secret"].encode()
        self._opening = threading.Lock()
        with store.db() as db:
            db.executescript(SCHEMA)

    def _keyed(self, purpose, value):
        return authority.b64(hmac.digest(self._secret, f"{purpose}:{value}".encode(), "sha256"))

    def _claims(self, token):
        from cryptography.exceptions import InvalidSignature
        now = self.store.clock()
        try:
            if len(token) > 1800:
                raise ValueError
            header, payload, signature = token.split(".")
            if json.loads(_decode(header)) != {"typ": "at+jwt", "alg": "EdDSA"}:
                raise ValueError
            self.public_key.verify(_decode(signature), f"{header}.{payload}".encode("ascii"))
            claim = json.loads(_decode(payload))
            # Other iTorah services share the signing key, so a genuine token may be meant for one of them.
            if (claim["iss"], claim["aud"], claim["scope"]) != (self.issuer, self.resource, SCOPE) \
                    or claim.get("parent") is not None:
                raise ValueError
            issued, expires = claim["iat"], claim["exp"]
            if type(issued) is not int or type(expires) is not int or not issued < expires <= issued + ACCESS_TTL:
                raise ValueError
            if issued > now + 30 or expires <= now or not SUBJECT.fullmatch(claim["sub"]):
                raise ValueError
            return claim
        except (InvalidSignature, AttributeError, KeyError, TypeError, ValueError, RecursionError):
            raise APIError(401, "invalid_login") from None

    def _post(self, endpoint, **fields):
        request = urllib.request.Request(self.issuer + "/" + endpoint, urlencode(fields).encode(),
                                         {"Content-Type": "application/x-www-form-urlencoded"}, method="POST")
        try:
            with urllib.request.build_opener(_NoRedirect).open(request, timeout=5) as response:
                raw = response.read(8193)
            if endpoint == "revoke":
                return None
            data = json.loads(raw) if len(raw) <= 8192 else None
            if data["token_type"] != "Bearer" or not isinstance(data["access_token"], str) \
                    or not SECRET.fullmatch(data["refresh_token"]):
                raise ValueError
            return data
        except urllib.error.HTTPError as error:
            error.close()
            raise APIError(401 if error.code in {400, 401, 403} else 503, "invalid_login") from None
        except (OSError, ValueError, TypeError, KeyError, RecursionError):
            raise APIError(503, "login_unavailable") from None

    def start(self):
        login, now = authority.fresh(), self.store.clock()
        with self.store.transaction() as db:
            for table in ("m_account_logins", "m_account_sessions", "m_account_erased"):
                db.execute(f"DELETE FROM {table} WHERE expires<=?", (now,))
            db.execute("INSERT INTO m_account_logins VALUES(?,?)", (authority.digest(login), now + LOGIN_TTL))
        # The state and the verifier follow from the browser's own cookie, so neither is stored.
        challenge = authority.b64(hashlib.sha256(self._keyed("pkce", login).encode()).digest())
        query = urlencode({"client_id": self.client_id, "redirect_uri": self.callback, "response_type": "code",
                           "state": self._keyed("state", login), "resource": self.resource, "scope": SCOPE,
                           "code_challenge_method": "S256", "code_challenge": challenge})
        return self.issuer + "/authorize?" + query, [_cookie(LOGIN, login, LOGIN_TTL)]

    def finish(self, query, headers):
        """Always returns to the entry page, which says whether the sign-in worked."""
        cookies = [_cookie(LOGIN, "", 0)]
        try:
            session = self._finish({key: values[0] for key, values in query.items()}, headers)
        except APIError:
            return self.home + "#signin=failed", cookies
        return self.home + "#signin=done", cookies + [_cookie(SESSION, session, SESSION_TTL)]

    def _finish(self, query, headers):
        login, code = read_cookie(headers, LOGIN), query.get("code", "")
        reject(login is not None and query.get("iss") == self.issuer and "error" not in query
               and SECRET.fullmatch(code) is not None, 401, "invalid_login")
        reject(hmac.compare_digest(query.get("state", "").encode(), self._keyed("state", login).encode()),
               401, "invalid_login")
        with self.store.transaction() as db:
            used = db.execute("DELETE FROM m_account_logins WHERE hash=? AND expires>?",
                              (authority.digest(login), self.store.clock())).rowcount
        reject(used == 1, 401, "invalid_login")
        data = self._post("token", grant_type="authorization_code", client_id=self.client_id, code=code,
                          redirect_uri=self.callback, code_verifier=self._keyed("pkce", login),
                          resource=self.resource, scope=SCOPE)
        try:
            self._post("revoke", client_id=self.client_id, token=data["refresh_token"])
        except APIError:
            pass  # It was never stored. The account server expires it.
        claim = self._claims(data["access_token"])
        reject(claim.get("client_id") == self.client_id, 401, "invalid_login")
        owner, session, now = self._keyed("owner", claim["sub"]), secrets.token_urlsafe(32), self.store.clock()
        old = read_cookie(headers, SESSION)
        with self.store.transaction() as db:
            erased = db.execute("SELECT 1 FROM m_account_erased WHERE owner=? AND expires>?", (owner, now)).fetchone()
            reject(erased is None, 401, "invalid_login")
            if old:
                db.execute("DELETE FROM m_account_sessions WHERE hash=?", (authority.digest(old),))
            db.execute("INSERT INTO m_account_sessions VALUES(?,?,?)",
                       (authority.digest(session), owner, now + SESSION_TTL))
        return session

    def _owner(self, headers):
        session = read_cookie(headers, SESSION)
        if session is None:
            return None
        with self.store.db() as db:
            row = db.execute("SELECT owner FROM m_account_sessions WHERE hash=? AND expires>?",
                             (authority.digest(session), self.store.clock())).fetchone()
        return row["owner"] if row else None

    def _may_host(self, owner):
        if self.hosting == "any":
            return True
        with self.store.db() as db:
            return db.execute("SELECT 1 FROM m_account_hosts WHERE owner=?", (owner,)).fetchone() is not None

    def view(self, headers):
        owner = self._owner(headers)
        return {"enabled": True, "signedIn": owner is not None, "canHost": owner is not None and self._may_host(owner)}

    def logout(self, headers):
        session = read_cookie(headers, SESSION)
        if session:
            with self.store.transaction() as db:
                db.execute("DELETE FROM m_account_sessions WHERE hash=?", (authority.digest(session),))
        return [_cookie(SESSION, "", 0)]

    def join(self, headers, code, name):
        """A signed-in owner who opens their own meeting's link comes back as its host."""
        room, owner = self.store.find_meeting(code), self._owner(headers)
        with self.store.db() as db:
            own = owner and db.execute("SELECT 1 FROM m_account_rooms WHERE room=? AND owner=?", (room, owner)).fetchone()
        return self.store.resume_host(room, name) if own else self.store.join_meeting(code, name)

    def _in_use(self, room):
        config = self.store.settings.get("pnm")
        if not config:
            return True
        try:
            return pnm.request(config, "isRoomActive", {"room_id": room}).get("is_active") is True
        except APIError:
            return True  # When unsure, never close a meeting.

    def _make_place(self, owner):
        """People leave a meeting without ending it. When there is no place for a new one, close the oldest
        room that nobody is in: first this account's own rooms, then any room."""
        for own, limit, idle in ((True, LIVE_ROOMS, OWN_IDLE_AFTER), (False, 16, IDLE_AFTER)):
            now = self.store.clock()
            with self.store.db() as db:
                live = db.execute("SELECT r.id,r.created FROM m_rooms r LEFT JOIN m_account_rooms a ON a.room=r.id "
                                  "WHERE r.ended=0 AND r.expires>? AND (?=0 OR a.owner=?) ORDER BY r.created",
                                  (now, own, owner)).fetchall()
            if len(live) < limit:
                continue
            room = next((r["id"] for r in live if r["created"] <= now - idle and not self._in_use(r["id"])), None)
            reject(room is not None, 429, "too_many_rooms")
            with self.store.transaction() as db:
                db.execute("UPDATE m_rooms SET ended=1 WHERE id=?", (room,))
                db.execute("DELETE FROM codes WHERE room=?", (room,))

    def open_room(self, headers, body):
        """A host code from the operator is needed once. After that the account itself may open rooms."""
        exact_keys(body, {"displayName"}, {"title", "admission", "code"})
        owner = self._owner(headers)
        reject(owner is not None, 401, "sign_in_required")
        code = body.get("code")
        with self._opening:
            now = self.store.clock()
            reject(code is not None or self._may_host(owner), 403, "host_code_required")
            self._make_place(owner)
            if code is None:
                with self.store.db() as db:
                    code = authority.issue_owner(db, self.store.clock)
            try:
                grant = self.store.redeem(code, "host", body["displayName"], body.get("title", "בית המדרש"),
                                          body.get("admission", "hostApproval"))
            except APIError as error:
                raise (APIError(429, "too_many_rooms") if error.status == 429 else error) from None
            with self.store.transaction() as db:
                db.execute("INSERT INTO m_account_rooms VALUES(?,?)", (grant["roomID"], owner))
                if "code" in body:
                    db.execute("INSERT OR IGNORE INTO m_account_hosts VALUES(?,?)", (owner, now))
        return grant

    def erase(self, headers):
        """The account server calls this, possibly more than once, when a person deletes their account."""
        values = headers.get_all("Authorization", [])
        reject(len(values) == 1 and values[0].startswith("Bearer "), 401, "session_required")
        claim = self._claims(values[0][7:])
        reject(claim.get("client_id") == "account-deletion", 403, "forbidden")
        owner = self._keyed("owner", claim["sub"])
        with self._opening:
            now = self.store.clock()
            with self.store.db() as db:
                rooms = db.execute("SELECT r.id,r.ended FROM m_account_rooms a JOIN m_rooms r ON r.id=a.room "
                                   "WHERE a.owner=? AND r.expires>?", (owner, now)).fetchall()
            for room in rooms:
                if not room["ended"]:
                    reject(self.store.moderator is not None, 503, "media_moderation_unavailable")
                    self.store.moderator("end", room["id"], None)
            with self.store.transaction() as db:
                for room in rooms:
                    # The regular cleanup removes the content and files of whatever has expired.
                    db.execute("UPDATE m_rooms SET ended=1,expires=? WHERE id=?", (now, room["id"]))
                    db.execute("UPDATE m_uploads SET expires=? WHERE room=?", (now, room["id"]))
                    db.execute("DELETE FROM codes WHERE room=?", (room["id"],))
                for table in ("m_account_sessions", "m_account_hosts", "m_account_rooms"):
                    db.execute(f"DELETE FROM {table} WHERE owner=?", (owner,))
                db.execute("INSERT OR REPLACE INTO m_account_erased VALUES(?,?)", (owner, now + ACCESS_TTL + 60))
            self.store.cleanup()
        return {"ok": True}
