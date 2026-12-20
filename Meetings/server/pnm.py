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
    reject(member == admitted(), 403, "membership_changed")
    return value
