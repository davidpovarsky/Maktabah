"""Server-to-server plugNmeet v2.5.7 adapter. Only for private staging."""
import hashlib
import hmac
import http.client
import json
import re
from urllib.parse import urlsplit

if __package__:
    from .store import APIError, compact, reject
else:
    from store import APIError, compact, reject


def request(config, operation, payload):
    origin = urlsplit(config["origin"])
    reject(origin.scheme == "http" and origin.hostname == "127.0.0.1"
           and origin.port and not (origin.path or origin.username or origin.query or origin.fragment),
           503, "pnm_configuration")
    body = compact(payload).encode()
    signature = hmac.new(config["secret"].encode(), body, hashlib.sha256).hexdigest()
    conn = http.client.HTTPConnection(origin.hostname, origin.port, timeout=6)
    try:
        conn.request("POST", "/auth/room/" + operation, body, {
            "Content-Type": "application/json", "API-KEY": config["key"],
            "HASH-SIGNATURE": signature})
        response = conn.getresponse()
        data = json.loads(response.read(262144))
        reject(response.status == 200 and isinstance(data, dict) and data.get("status") is True,
               502, "pnm_" + operation + "_failed")
        return data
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
    request(config, "create", {"room_id": room, "metadata": {
        "room_title": "iTorah", "room_features": features}})
    user = {"user_id": member["identity"], "name": member["displayName"],
            "is_admin": member["role"] == "host"}
    value = request(config, "getJoinToken", {"room_id": room, "user_info": user}).get("token")
    reject(isinstance(value, str) and re.fullmatch(r"[a-zA-Z0-9._-]{32,3800}", value),
           502, "pnm_invalid_token")
    with store.transaction() as db:
        current, _, session = store._auth(db, token, room)
        reject(member == store._member(current), 403, "membership_changed")
        db.execute("DELETE FROM m_pnm_grants WHERE expires<=?", (store.clock(),))
        db.execute("INSERT OR REPLACE INTO m_pnm_grants VALUES(?,?,?,?)",
                   (hashlib.sha256(value.encode()).hexdigest(), session["hash"], member["role"],
                    min(session["expires"], store.clock()+120)))
    return value


def authorize(store, value):
    """Require the original canonical session on the initial PNM handshake."""
    reject(isinstance(value, str) and re.fullmatch(r"[a-zA-Z0-9._-]{32,3800}", value),
           401, "session_required")
    now = store.clock()
    with store.db() as db:
        active = db.execute("""
            SELECT g.session_hash,g.role FROM m_pnm_grants g JOIN m_sessions s ON g.session_hash=s.hash
            JOIN m_members m ON m.identity=s.identity AND m.room=s.room
            JOIN m_rooms r ON r.id=s.room
            WHERE g.hash=? AND g.expires>? AND s.expires>? AND r.expires>?
              AND r.ended=0 AND m.status='admitted' AND m.role=g.role
        """, (hashlib.sha256(value.encode()).hexdigest(), now, now, now)).fetchone()
        reject(active is not None, 403, "membership_revoked")
        return dict(active)


def connected(store, grant):
    """Revalidate a bound channel without relying on the short join cookie lifetime."""
    with store.db() as db:
        return db.execute("""
            SELECT 1 FROM m_sessions s
            JOIN m_members m ON m.room=s.room AND m.identity=s.identity
            JOIN m_rooms r ON r.id=s.room
            WHERE s.hash=? AND s.expires>? AND r.expires>? AND r.ended=0
              AND m.role=? AND m.status='admitted'
        """, (grant["session_hash"], store.clock(), store.clock(), grant["role"])).fetchone() is not None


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
    headers = [f"GET {path} HTTP/1.1", f"Host: 127.0.0.1:{port}",
               "Connection: Upgrade", "Upgrade: websocket", "Origin: "+origin]
    for key in ("Sec-WebSocket-Key","Sec-WebSocket-Version","Sec-WebSocket-Extensions","Sec-WebSocket-Protocol"):
        value = handler.headers.get(key)
        if value:
            reject("\r" not in value and "\n" not in value)
            headers.append(key+": "+value)
    handler.close_connection = True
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
