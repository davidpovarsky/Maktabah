"""Writes the private configuration of one installation. Runs once; an existing configuration is never replaced."""
import base64
import ipaddress
import json
import os
import re
import secrets
import sys
from pathlib import Path
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey

INTERNAL_IP = "172.31.250.2"  # the address of "net" in compose.yaml
ACCOUNT, USER, CURVE, SEED = 0, 20 << 3, 23 << 3, 18 << 3


def nkey(raw):
    crc = 0
    for byte in raw:
        crc ^= byte << 8
        for _ in range(8):
            crc = (crc << 1 ^ 0x1021 if crc & 0x8000 else crc << 1) & 0xFFFF
    return base64.b32encode(raw + crc.to_bytes(2, "little")).decode().rstrip("=")


def nkey_pair(kind):
    """A NATS key: the private seed and its public key."""
    seed = secrets.token_bytes(32)
    owner = X25519PrivateKey if kind == CURVE else Ed25519PrivateKey
    public = owner.from_private_bytes(seed).public_key().public_bytes_raw()
    return nkey(bytes([SEED | kind >> 5, (kind & 31) << 3]) + seed), nkey(bytes([kind]) + public)


def room_config(domain, keys, password, user, issuer, curve):
    """Plug-N-Meet server. Recording, AI services, analytics and phone calls stay off."""
    return {
        "client": {"port": 18080, "debug": False, "path": "./client/dist", "api_key": keys["room"],
                   "secret": keys["roomSecret"], "token_validity": "10m", "bbb_join_host": f"https://{domain}",
                   "webhook_conf": {"enable": False}, "prometheus": {"enable": False},
                   "proxy_conf": {"enabled": False},
                   "copyright_conf": {"display": True, "allow_override": False, "text":
                       'Powered by <a href="https://www.plugnmeet.org" target="_blank">plugNmeet</a>'}},
        "log_settings": {"log_file": "./log/plugNmeet.log", "log_level": "warn", "maxsize": 20, "maxbackups": 2,
                         "maxage": 2},
        "room_default_settings": {"max_duration": 0, "max_participants": 0, "max_num_breakout_rooms": 6,
                                  "max_preloaded_wb_file_size": "5mb"},
        "livekit_info": {"host": f"https://{domain}/pnm/livekit", "api_key": keys["media"],
                         "secret": keys["mediaSecret"]},
        "livekit_sip_info": {"enabled": False},
        "redis_info": {"host": "127.0.0.1:6379", "username": "", "password": "", "db": 0, "default_ttl": "24h"},
        "database_info": {"driver_name": "mysql", "host": "127.0.0.1", "port": 3306, "username": "pnm",
                          "password": password, "db": "plugnmeet", "prefix": "pnm_", "charset": "utf8mb4",
                          "loc": "UTC", "conn_max_lifetime": "4m", "max_open_conns": 10},
        "nats_info": {"nats_urls": ["nats://127.0.0.1:4222"], "nats_ws_urls": [f"wss://{domain}/pnm/nats/"],
                      "account": "PNM", "nkey": user, "auth_callout_issuer_private": issuer,
                      "auth_callout_xkey_private": curve, "default_ttl": "24h", "num_replicas": 1,
                      "room_stream_name": "pnm-room-stream",
                      "subjects": {"system_api_worker": "sysApiWorker", "system_js_worker": "sysJsWorker",
                                   "system_core_worker": "sysCoreWorker", "system_public": "sysPublic",
                                   "system_private": "sysPrivate", "chat": "chat", "whiteboard": "whiteboard",
                                   "data_channel": "dataChannel"},
                      "recorder": {"recorder_channel": "recorderChannel", "recorder_info_kv": "pnm-recorderInfo",
                                   "transcoding_jobs_subject": "pnm-RecorderTranscoderJobs"}},
        "upload_file_settings": {"path": "./upload", "max_size": 50, "max_size_whiteboard_file": 30,
                                 "keep_forever": False,
                                 "allowed_types": ["jpg", "png", "jpeg", "svg", "pdf", "docx", "txt", "xlsx", "pptx",
                                                   "zip", "mp4", "webm", "mp3"]},
        "recorder_info": {"recording_files_path": "./recording_files", "token_validity": "30m", "ping_timeout": "8s",
                          "enable_del_recording_backup": False},
        "artifacts_settings": {"storage_path": "./artifacts", "token_validity": "10m",
                               "enable_del_artifacts_backup": False},
        "analytics_settings": {"enabled": False}, "insights": {"enabled": False},
    }


def nats_config(user, issuer, curve):
    return f"""host: 127.0.0.1
port: 4222
websocket {{ host: 127.0.0.1, port: 8222, no_tls: true }}
jetstream {{ store_dir: /data/jetstream }}
accounts {{
    SYS: {{ exports: [ {{ stream: "$SYS.ACCOUNT.PNM.>", accounts: [PNM] }} ] }}
    PNM: {{
        jetstream: enabled
        imports: [ {{ stream: {{ account: SYS, subject: "$SYS.ACCOUNT.PNM.>" }} }} ]
        users: [ {{ nkey: {user} }} ]
    }}
}}
system_account: SYS
authorization {{
    timeout: 5
    auth_callout {{ issuer: {issuer}, auth_users: [ {user} ], account: PNM, xkey: {curve} }}
}}
"""


def write(path, content, mode=0o600, owner=None):
    data = content if isinstance(content, str) else json.dumps(content, indent=1) + "\n"
    with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, mode), "w") as file:
        file.write(data)
    if owner is not None:
        os.chown(path, owner, owner)


def main(root, domain, turn_domain, public_ip):
    name = re.compile(r"(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9-]{2,63}")
    if not name.fullmatch(domain) or not name.fullmatch(turn_domain) or domain == turn_domain:
        sys.exit("Two different lower-case host names are required")
    public_ip = str(ipaddress.IPv4Address(public_ip))
    root = Path(root)
    config = root / "config"
    if any(os.path.lexists(root / entry) for entry in (".env", "config", "data")):
        sys.exit("This installation is already configured. Nothing was changed.")
    keys = {"room": "pnm" + secrets.token_hex(6), "roomSecret": secrets.token_hex(24),
            "media": "LK" + secrets.token_hex(6), "mediaSecret": secrets.token_hex(24)}
    password = secrets.token_hex(24)
    (user, user_public), (issuer, issuer_public), (curve, curve_public) = map(nkey_pair, (USER, ACCOUNT, CURVE))
    os.umask(0o077)
    config.mkdir(mode=0o700)
    # The broker does not run as root; it can read its own part only.
    (config / "broker").mkdir()
    os.chown(config / "broker", 1000, 1000)
    (root / "data").mkdir(exist_ok=True)
    (root / "data/broker").mkdir(exist_ok=True)
    os.chown(root / "data/broker", 1000, 1000)
    origin = f"https://{domain}"
    write(config / "broker/broker.json", {
        "mode": "private-staging", "key": keys["media"], "secret": keys["mediaSecret"],
        "url": f"wss://{domain}/pnm/livekit", "origins": [origin], "allowLocalhost": True,
        "adminURL": "http://127.0.0.1:7880",
        "pnm": {"origin": "http://127.0.0.1:18080", "key": keys["room"], "secret": keys["roomSecret"],
                "studyOrigin": origin}}, owner=1000)
    write(config / "room.yaml", room_config(domain, keys, password, user, issuer, curve))
    write(config / "nats.conf", nats_config(user_public, issuer_public, curve_public))
    write(config / "db.env", f"MYSQL_ROOT_PASSWORD={secrets.token_hex(24)}\nMYSQL_DATABASE=plugnmeet\n"
                             f"MYSQL_USER=pnm\nMYSQL_PASSWORD={password}\n")
    write(config / "media.yaml", {
        "port": 7880, "bind_addresses": ["127.0.0.1"],
        # Clients ask our own server for their address, not a public one.
        "rtc": {"tcp_port": 7881, "udp_port": 7882, "node_ip": public_ip, "use_external_ip": False,
                # Media relayed by our own TURN server arrives here directly, without leaving the server.
                "advertise_internal_ip": True,
                "stun_servers": [f"{turn_domain}:3478"]},
        "turn": {"enabled": True, "domain": turn_domain, "udp_port": 3478, "tls_port": 5349,
                 # Through the gateway. Firefox refuses a relay that sees it as 127.0.0.1.
                 "proxy_protocol": True,
                 "allow_restricted_peer_cidrs": [f"{INTERNAL_IP}/32"],
                 "cert_file": "/certs/fullchain.pem", "key_file": "/certs/privkey.pem"},
        "redis": {"address": "127.0.0.1:6379"}, "room": {"enable_remote_unmute": True},
        "keys": {keys["media"]: keys["mediaSecret"]}, "logging": {"level": "info"},
        "webhook": {"api_key": keys["media"], "urls": ["http://127.0.0.1:18080/webhook"]}})
    # DOMAIN is also the end of TURN_DOMAIN, so the longer name goes first.
    gateway = (root / "nginx.conf").read_text().replace("TURN_DOMAIN", turn_domain).replace("DOMAIN", domain)
    write(config / "nginx.conf", gateway)
    write(root / ".env", f"DOMAIN={domain}\nTURN_DOMAIN={turn_domain}\nPUBLIC_IP={public_ip}\n")


if __name__ == "__main__":
    if len(sys.argv) != 5:
        sys.exit("Usage: configure.py <folder> <site name> <TURN name> <public IPv4>")
    main(*sys.argv[1:])
