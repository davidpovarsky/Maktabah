"""Backup of what an installation cannot make again: its private configuration and which accounts may host.

Rooms, messages and files are left out on purpose. They live for a day, and a copy would keep them longer.
"""
import json
import os
import sqlite3
import sys
import tarfile
import tempfile
import time
from contextlib import closing
from pathlib import Path

INTERNAL_IP = "10.213.77.2"
ROOT, KEEP = Path("/site"), 14
DATABASE = ROOT / "data/broker/meetings.sqlite3"
TABLES = {"rooms": "id TEXT PRIMARY KEY, issued INTEGER NOT NULL",
          "m_account_hosts": "owner TEXT PRIMARY KEY, created INTEGER NOT NULL",
          "m_account_erased": "owner TEXT PRIMARY KEY, expires INTEGER NOT NULL"}


def rows(path):
    with closing(sqlite3.connect(f"file:{path}?mode=ro", uri=True)) as db:
        known = {name for name, in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        return {table: [list(row) for row in db.execute(f"SELECT * FROM {table}")] for table in TABLES if table in known}


def backup():
    os.umask(0o077)
    folder = ROOT / "backups"
    folder.mkdir(exist_ok=True)
    target = folder / time.strftime("meetings-%Y%m%d-%H%M%S.tar.gz", time.gmtime())
    with tempfile.TemporaryDirectory() as temporary:
        state = Path(temporary) / "state.json"
        state.write_text(json.dumps(rows(DATABASE)))
        with tarfile.open(target.with_suffix(".part"), "x:gz") as archive:
            archive.add(state, "state.json")
            for name in (".env", "config"):
                archive.add(ROOT / name, name)
    target.with_suffix(".part").rename(target)
    for old in sorted(folder.glob("meetings-*.tar.gz"))[:-KEEP]:
        old.unlink()
    print(target.name)


def check_network(compose):
    address = compose["services"]["net"]["networks"]["site"]["ipv4_address"]
    media = json.loads((ROOT / "config/media.yaml").read_text())
    if address != INTERNAL_IP or media["turn"]["allow_restricted_peer_cidrs"] != [f"{address}/32"]:
        sys.exit("Compose and TURN must use the same site address.")


def restore(source):
    if any(os.path.lexists(ROOT / name) for name in (".env", "config", "data")):
        sys.exit("Restore needs a folder without config and data. Nothing was changed.")
    os.umask(0o077)
    with tarfile.open(source) as archive:
        state = json.load(archive.extractfile("state.json"))
        members = [m for m in archive if m.name == ".env" or m.name == "config" or m.name.startswith("config/")]
        archive.extractall(ROOT, members, numeric_owner=True, filter="tar")
    # Older releases generated JSON in media.yaml and used this one fixed address.
    path = ROOT / "config/media.yaml"
    media = json.loads(path.read_text())
    if media["turn"]["allow_restricted_peer_cidrs"] == ["172.31.250.2/32"]:
        media["turn"]["allow_restricted_peer_cidrs"] = [f"{INTERNAL_IP}/32"]
        path.write_text(json.dumps(media, indent=1) + "\n")
    DATABASE.parent.mkdir(parents=True, exist_ok=True)
    with closing(sqlite3.connect(DATABASE)) as db, db:
        for table, values in state.items():
            db.execute(f"CREATE TABLE {table} ({TABLES[table]})")
            for row in values:
                db.execute(f"INSERT INTO {table} VALUES ({','.join('?' * len(row))})", row)
    for path in (DATABASE.parent, DATABASE):
        os.chown(path, 1000, 1000)
    # Certificates are supplied separately. Leave any staged pair and webroot intact.
    (ROOT / "certs").mkdir(exist_ok=True)
    webroot = ROOT / "acme"
    if not webroot.exists():
        webroot.mkdir()
        webroot.chmod(0o755)
    print("Restored " + ", ".join(f"{table}: {len(values)}" for table, values in state.items()))


if __name__ == "__main__":
    if sys.argv[1:] == ["check-network"]:
        check_network(json.load(sys.stdin))
    elif sys.argv[1:] == ["backup"]:
        backup()
    else:
        restore(sys.argv[2])
