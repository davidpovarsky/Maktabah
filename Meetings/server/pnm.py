"""Server-to-server plugNmeet v2.5.7 adapter. Only for private staging."""
import hashlib
import hmac
import http.client
import json
import time
import uuid
import re
from urllib.parse import urlsplit

if __package__:
    from . import storage
    from .store import APIError, compact, reject
else:
    import storage
    from store import APIError, compact, reject


def request(config, operation, payload, *, timeout=6):
    origin = urlsplit(config["origin"])
    reject(origin.scheme == "http" and origin.hostname == "127.0.0.1"
           and origin.port and not (origin.path or origin.username or origin.query or origin.fragment),
           503, "pnm_configuration")
    body = compact(payload).encode()
    signature = hmac.new(config["secret"].encode(), body, hashlib.sha256).hexdigest()
    conn = http.client.HTTPConnection(origin.hostname, origin.port, timeout=timeout)
    try:
        conn.request("POST", "/auth/room/" + operation, body, {
            "Content-Type": "application/json", "API-KEY": config["key"],
            "HASH-SIGNATURE": signature})
        response = conn.getresponse()
        if response.status in (502, 503, 504):
            raise APIError(502, "pnm_transient")
        data = json.loads(response.read(262144))
        reject(response.status == 200 and isinstance(data, dict) and data.get("status") is True,
               502, "pnm_" + operation + "_failed")
        return data
    except TimeoutError:
        raise APIError(502, "pnm_timeout") from None
    except (ConnectionError, http.client.IncompleteRead):
        raise APIError(502, "pnm_transient") from None
    except (OSError, ValueError, http.client.HTTPException):
        raise APIError(502, "pnm_unavailable") from None
    finally:
        conn.close()


def bootstrap(store, token, room):
    def admitted():
        with store.db() as db:
            member, _, _ = store._auth(db, token, room)
            return store._member(member)

    member = admitted()
    config = store.settings.get("pnm")
    reject(config and store.settings["mode"] == "private-staging", 503, "pnm_disabled")
    origin = config["studyOrigin"]
    reject(origin in store.settings["origins"] and origin.startswith("https://"), 503, "pnm_configuration")
    features = {
        "allow_webcams": True, "mute_on_start": True, "allow_screen_share": True,
        "allow_view_other_webcams": True, "allow_view_other_users_list": True,
        "auto_gen_user_id": False, "enable_analytics": False,
        "display_external_link_features": {"is_allow": True, "link": origin + "/study?room=" + room},
        "recording_features": {"is_allow": False}, "insights_features": {"is_allow": False},
        "sip_dial_in_features": {"is_allow": False}, "external_broadcasting_features": {"is_allow": False},
        "ingress_features": {"is_allow": False},
    }
    # v2.5.7 models/room.go can wait 15s on its creation lock. The
    # original create operation returns an existing session for the same ID.
    # Reserve the remaining Next timeout (30s) for a single token request.
    creation = {"room_id": room, "metadata": {
        "room_title": "iTorah", "room_features": features}}
    deadline = time.monotonic() + 20
    try:
        created = request(config, "create", creation, timeout=17)
    except APIError as error:
        if error.code not in ("pnm_timeout", "pnm_transient"):
            raise
        time.sleep(0.25)
        reject(admitted() == member, 403, "membership_changed")
        remaining = deadline - time.monotonic()
        reject(remaining >= 1, 502, "pnm_timeout")
        created = request(config, "create", creation, timeout=remaining)
    reject(admitted() == member, 403, "membership_changed")
    user = {"user_id": member["identity"], "name": member["displayName"],
            "is_admin": member["role"] == "host"}
    value = request(config, "getJoinToken", {"room_id": room, "user_info": user}).get("token")
    reject(isinstance(value, str) and re.fullmatch(r"[a-zA-Z0-9._-]{32,3800}", value),
           502, "pnm_invalid_token")
    with store.transaction() as db:
        current, _, session = store._auth(db, token, room)
        reject(member == store._member(current), 403, "membership_changed")
        if store.room_files:
            info = created.get("room_info") or created.get("roomInfo") or {}
            sid = info.get("sid")
            reject(isinstance(sid, str) and re.fullmatch(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", sid), 502, "pnm_invalid_room")
            db.execute("INSERT OR IGNORE INTO m_pnm_folders VALUES(?,?,0)", (sid, room))
            reject(db.execute("SELECT room FROM m_pnm_folders WHERE sid=?", (sid,)).fetchone()[0] == room,
                   502, "pnm_invalid_room")
        db.execute("DELETE FROM m_pnm_grants WHERE expires<=? OR session_hash NOT IN (SELECT hash FROM m_sessions)",
                   (store.clock(),))
        # A call that loses its network shows this grant again to come back, so it lasts as long as the
        # session. Leaving, removal and the end of the room are checked on every use, not by its age.
        db.execute("INSERT OR REPLACE INTO m_pnm_grants VALUES(?,?,?,?)",
                   (hashlib.sha256(value.encode()).hexdigest(), session["hash"], member["role"], session["expires"]))
    return value, session["expires"]-store.clock()


def same_transport_role(issued, current):
    # Study presenter changes only the canonical editing floor. Both roles
    # receive the same non-admin RTC/NATS permissions at bootstrap.
    floor_roles = ("participant", "presenter")
    return issued == current or (issued in floor_roles and current in floor_roles)


def authorize(store, value):
    """Require the original canonical session on the initial PNM handshake."""
    reject(isinstance(value, str) and re.fullmatch(r"[a-zA-Z0-9._-]{32,3800}", value),
           401, "session_required")
    now = store.clock()
    with store.db() as db:
        active = db.execute("""
            SELECT g.session_hash,g.role,s.room,s.identity,m.role AS current_role FROM m_pnm_grants g JOIN m_sessions s ON g.session_hash=s.hash
            JOIN m_members m ON m.identity=s.identity AND m.room=s.room
            JOIN m_rooms r ON r.id=s.room
            WHERE g.hash=? AND g.expires>? AND s.expires>? AND r.expires>?
              AND r.ended=0 AND m.status='admitted'
        """, (hashlib.sha256(value.encode()).hexdigest(), now, now, now)).fetchone()
        reject(active is not None and same_transport_role(active["role"],active["current_role"]),
               403, "membership_revoked")
        return dict(active)


def connected(store, grant):
    """Revalidate a bound channel; membership may have changed since it was opened."""
    with store.db() as db:
        member = db.execute("""
            SELECT m.role FROM m_sessions s
            JOIN m_members m ON m.room=s.room AND m.identity=s.identity
            JOIN m_rooms r ON r.id=s.room
            WHERE s.hash=? AND s.expires>? AND r.expires>? AND r.ended=0
              AND m.status='admitted'
        """, (grant["session_hash"], store.clock(), store.clock())).fetchone()
        return member is not None and same_transport_role(grant["role"], member["role"])


def channel(handler, store):
    """Relay only upgraded WebSockets from the private same-origin TLS gateway."""
    import select
    import socket
    import time
    origin = handler._origin()
    reject(origin and origin == store.settings["pnm"]["studyOrigin"], 403, "origin_required")
    reject(handler.headers.get("Upgrade","").lower()=="websocket"
           and not handler.headers.get("Transfer-Encoding")
           and handler.headers.get("Content-Length","0")=="0", 400, "upgrade_required")
    grant = authorize(store, handler.headers.get("X-Meeting-Grant"))
    if handler.path.startswith("/internal/nats/"):
        port, path = 8222, handler.path.removeprefix("/internal/nats")
        reject(path in ("/","/ws"), 404, "not_found")
    else:
        port, path = 7880, handler.path.removeprefix("/internal/media")
        reject(urlsplit(path).path in ("/rtc","/rtc/v1"), 404, "not_found")
        check_runtime(store, media_credential(path, None), media=True, binding=grant)
    headers = [f"GET {path} HTTP/1.1", f"Host: 127.0.0.1:{port}",
               "Connection: Upgrade", "Upgrade: websocket", "Origin: "+origin]
    for key in ("Sec-WebSocket-Key","Sec-WebSocket-Version","Sec-WebSocket-Extensions","Sec-WebSocket-Protocol"):
        value = handler.headers.get(key)
        if value:
            reject("\r" not in value and "\n" not in value)
            headers.append(key+": "+value)
    handler.close_connection = True
    handler.server.claim_worker(handler.connection, handler.client_address[0], grant["session_hash"], channel=True)
    with socket.create_connection(("127.0.0.1",port),timeout=5) as upstream:
        upstream.sendall(("\r\n".join(headers)+"\r\n\r\n").encode("ascii"))
        client = handler.connection
        client.settimeout(5)
        peers = {upstream:client, client:upstream}
        deadline = time.monotonic()
        try:
            while True:
                if time.monotonic() >= deadline:
                    if not connected(store, grant):
                        return
                    deadline = time.monotonic()+1
                for source in select.select(list(peers),[],[],max(0,deadline-time.monotonic()))[0]:
                    data = source.recv(65536)
                    if not data:
                        return
                    peers[source].sendall(data)
        except OSError:
            return


def check_runtime(store, value, *, media=False, binding=None):
    """Admit a provider-signed credential only while the canonical room permits it."""
    import jwt
    settings = store.settings if media else store.settings.get("pnm")
    reject(settings and store.settings["mode"] == "private-staging", 503, "runtime_disabled")
    reject(isinstance(value, str) and len(value) <= 8192, 401, "session_required")
    now = store.clock()
    try:
        claims = jwt.decode(value, settings["secret"], algorithms=["HS256"],
                            issuer=settings["key"], options={
                                "require": ["iss", "sub", "exp"], "verify_exp": False,
                                "verify_nbf": False, "verify_iat": False})
    except (jwt.InvalidTokenError, ValueError, TypeError, RecursionError):
        raise APIError(403, "invalid_runtime_token") from None
    reject(claims.get("iss") == settings["key"] and type(claims["exp"]) is int
           and claims["exp"] > now and all(type(claims.get(field, 0)) is int
           and claims.get(field, 0) <= now for field in ("iat","nbf")), 403, "invalid_runtime_token")
    identity = claims["sub"]
    if media:
        video = claims.get("video")
        reject(isinstance(video, dict) and video.get("roomJoin") is True, 403, "invalid_runtime_token")
        room = video.get("room")
        admin = video.get("roomAdmin", False)
    else:
        reject(claims.get("user_id") == identity, 403, "invalid_runtime_token")
        room = claims.get("room_id")
        admin = claims.get("is_admin", False)
    reject(isinstance(room, str) and isinstance(identity, str) and isinstance(admin, bool),
           403, "invalid_runtime_token")
    if binding is not None:
        reject((room, identity) == (binding["room"], binding["identity"]), 403, "room_forbidden")
    with store.db() as db:
        member = db.execute("""
            SELECT m.role,s.hash FROM m_members m JOIN m_rooms r ON r.id=m.room
            JOIN m_sessions s ON s.room=m.room AND s.identity=m.identity
            WHERE m.room=? AND m.identity=? AND s.expires>? AND r.expires>?
              AND m.status='admitted' AND r.ended=0
        """, (room, identity, now, now)).fetchone()
        reject(member and (not admin or member["role"]=="host"), 403, "membership_revoked")
        return room, identity, admin, member["hash"]


def moderate(store, value, command):
    """Preflight and reconcile original PNM host actions with canonical membership."""
    room, identity, admin, session = check_runtime(store, value)
    reject(admin, 403, "host_required")
    reject(command["room"] == room, 403, "room_forbidden")
    action, target = command["action"], command["target"]
    reject((action == "end" and target is None) or
           (action == "remove" and isinstance(target, str) and target != identity))
    reject(command["phase"] in ("check", "commit"))
    reject(store.moderator is not None, 503, "media_moderation_unavailable")
    if command["phase"] == "check":
        with store.db() as db:
            member, r, _ = store._session_auth(db, session, room)
            reject(member["role"] == "host" and identity == r["host"], 403, "host_required")
            if action == "remove":
                reject(db.execute("SELECT 1 FROM m_members WHERE room=? AND identity=? AND status='admitted'",
                                  (room,target)).fetchone(), 404, "member_not_found")
        return {"ok": True}
    # The upstream controller acknowledged removal/end. Persist denial before
    # confirming the RTC effect so a RoomService timeout cannot restore access.
    if action == "end":
        store.end_room(None, room, pnm_session=session)
    else:
        store.member_action(None, room, target, "remove", {}, pnm_session=session)
    store.moderator("end" if action == "end" else "leave", room, target)
    return {"ok": True}


def media_credential(uri, authorization):
    from urllib.parse import parse_qs
    reject(isinstance(uri, str) and len(uri) <= 16384, 403, "invalid_runtime_token")
    parsed = urlsplit(uri)
    query = parse_qs(parsed.query, keep_blank_values=True)
    candidates = query.get("access_token", [])
    if authorization:
        reject(authorization.startswith("Bearer "), 403, "invalid_runtime_token")
        candidates.append(authorization[7:])
    reject(len(candidates)==1 and candidates[0], 403, "invalid_runtime_token")
    return candidates[0]


def reserve(store, room, kind, size):
    """Commit a reservation before forwarding any write, even if the proxy later disappears."""
    reject(store.room_files, 503, "service_unavailable")
    reject(kind in {"chunk", "slice", "merge", "base64", "convert", "pdf"})
    reject(type(size) is int and 0 < size <= 50 * storage.MIB, 413, "room_storage_limit")
    receipt = uuid.uuid4().hex
    with store.transaction() as db:
        folders = db.execute("""SELECT sid FROM m_pnm_folders f JOIN m_rooms r ON f.room=r.id
                               WHERE room=? AND r.ended=0 AND r.expires>?""", (room, store.clock())).fetchall()
        reject(folders, 403, "room_ended")
        # A merge copies parts before checking the final size. Others may keep uploading meanwhile, so it
        # reserves a copy of every part on disk or on its way, and each part that starts later adds its own.
        if kind == "merge":
            size = sum(storage.folder_bytes(store.room_files / sid / "tmp") for sid, in folders)
            size += db.execute("""SELECT coalesce(sum(bytes),0) FROM m_pnm_pending
                                  WHERE room=? AND kind IN ('chunk','slice')""", (room,)).fetchone()[0]
        elif kind in ("chunk", "slice"):
            db.execute("UPDATE m_pnm_pending SET bytes=bytes+? WHERE room=? AND kind='merge'", (size + 32768, room))
        if kind in ("pdf", "convert"):
            # The converter wrappers publish at most this much per request, including sidecars.
            size = 96 * storage.MIB
        db.execute("INSERT INTO m_pnm_pending VALUES(?,?,?,?)", (receipt, room, kind, size + 32768))
    return receipt


def settle(store, room, receipt):
    # A lost reply or a still-running conversion keeps its reservation until expiry.
    # Another request's bytes can already be on disk while its receipt is
    # pending. Reconcile even if that conservative double count exceeds quota.
    with store.db() as db, db:
        db.execute("BEGIN IMMEDIATE")
        reject(db.execute("DELETE FROM m_pnm_pending WHERE room=? AND id=?", (room, receipt)).rowcount == 1)
        for sid, in db.execute("SELECT sid FROM m_pnm_folders WHERE room=?", (room,)).fetchall():
            used = storage.folder_bytes(store.room_files / sid)
            db.execute("UPDATE m_pnm_folders SET bytes=? WHERE sid=?", (used, sid))
