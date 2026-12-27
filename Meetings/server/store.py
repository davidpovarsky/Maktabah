"""Durable room data layered over the original invitation authority.

All identities originate from upstream_broker.redeem. This implementation is an
explicit private-staging extension until the canonical issuer handoff is accepted.
"""
from __future__ import annotations
import base64
import contextlib
import hashlib
import hmac
import json
import math
import os
import re
import secrets
import sqlite3
import time
import uuid
from pathlib import Path
from urllib.parse import urlsplit
try:
    from . import storage, upstream_broker as authority
except ImportError:
    import storage, upstream_broker as authority

ROLES = {"host", "cohost", "presenter", "participant"}
MAX_FILE = 25 * 1024 * 1024
MAX_CHUNK = 256 * 1024
MAX_WAITING = 50
MAX_ADMITTED = 200
MEETING_CODE = re.compile(r"\d{3}(?:-\d{3}){3}", re.ASCII)
SHA256 = re.compile(r"^[a-f0-9]{64}$")
DECIMAL = re.compile(r"^(0|[1-9][0-9]{0,19})$")
MIME_TYPES = {"application/pdf", "image/png", "image/jpeg", "image/webp",
              "image/gif", "text/plain", "application/json",
              "application/vnd.openxmlformats-officedocument.wordprocessingml.document"}
SCHEMA = """
CREATE TABLE IF NOT EXISTS m_rooms (
 id TEXT PRIMARY KEY, host TEXT NOT NULL, title TEXT NOT NULL, admission TEXT NOT NULL,
 presenter TEXT NOT NULL, epoch INTEGER NOT NULL DEFAULT 1, study_seq TEXT NOT NULL DEFAULT '0',
 snapshot TEXT, created INTEGER NOT NULL, expires INTEGER NOT NULL, ended INTEGER NOT NULL DEFAULT 0);
CREATE TABLE IF NOT EXISTS m_meeting_codes (
 room TEXT PRIMARY KEY, code TEXT NOT NULL UNIQUE, FOREIGN KEY(room) REFERENCES m_rooms(id));
CREATE TABLE IF NOT EXISTS m_members (
 room TEXT NOT NULL, identity TEXT NOT NULL, name TEXT NOT NULL, role TEXT NOT NULL,
 status TEXT NOT NULL, created INTEGER NOT NULL, read_seq INTEGER NOT NULL DEFAULT 0,
 typing_until INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(room, identity),
 FOREIGN KEY(room) REFERENCES m_rooms(id));
CREATE TABLE IF NOT EXISTS m_pnm_grants (
 hash TEXT PRIMARY KEY, session_hash TEXT NOT NULL, role TEXT NOT NULL, expires INTEGER NOT NULL,
 FOREIGN KEY(session_hash) REFERENCES m_sessions(hash) ON DELETE CASCADE);
CREATE TABLE IF NOT EXISTS m_sessions (
 hash TEXT PRIMARY KEY, room TEXT NOT NULL, identity TEXT NOT NULL, expires INTEGER NOT NULL,
 FOREIGN KEY(room,identity) REFERENCES m_members(room,identity));
CREATE TABLE IF NOT EXISTS m_messages (
 id TEXT PRIMARY KEY, room TEXT NOT NULL, sender TEXT NOT NULL, recipient TEXT,
 client_id TEXT NOT NULL, payload_hash TEXT NOT NULL, text TEXT NOT NULL, reply_to TEXT,
 attachments TEXT NOT NULL, source TEXT, seq INTEGER NOT NULL, revision INTEGER NOT NULL,
 created INTEGER NOT NULL, updated INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0,
 pinned INTEGER NOT NULL DEFAULT 0, UNIQUE(room,sender,client_id));
CREATE INDEX IF NOT EXISTS m_messages_room_seq ON m_messages(room,seq);
CREATE INDEX IF NOT EXISTS m_messages_room_revision ON m_messages(room,revision);
CREATE TABLE IF NOT EXISTS m_reactions (
 message TEXT NOT NULL, actor TEXT NOT NULL, emoji TEXT NOT NULL,
 PRIMARY KEY(message,actor,emoji), FOREIGN KEY(message) REFERENCES m_messages(id));
CREATE TABLE IF NOT EXISTS m_events (
 revision INTEGER PRIMARY KEY AUTOINCREMENT, room TEXT NOT NULL, kind TEXT NOT NULL,
 entity TEXT NOT NULL, actor TEXT NOT NULL, recipient TEXT, created INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS m_events_room_revision ON m_events(room,revision);
CREATE TABLE IF NOT EXISTS m_study_events (
 room TEXT NOT NULL, event_id TEXT NOT NULL, payload_hash TEXT NOT NULL,
 payload TEXT NOT NULL, created INTEGER NOT NULL, PRIMARY KEY(room,event_id));
CREATE TABLE IF NOT EXISTS m_uploads (
 id TEXT PRIMARY KEY, room TEXT NOT NULL, owner TEXT NOT NULL, client_id TEXT NOT NULL,
 filename TEXT NOT NULL, mime TEXT NOT NULL, size INTEGER NOT NULL, sha256 TEXT NOT NULL,
 received INTEGER NOT NULL DEFAULT 0, state TEXT NOT NULL, rights TEXT NOT NULL,
 created INTEGER NOT NULL, expires INTEGER NOT NULL, UNIQUE(room,owner,client_id));
CREATE TABLE IF NOT EXISTS m_shares (
 id TEXT PRIMARY KEY, room TEXT NOT NULL, owner TEXT NOT NULL, client_id TEXT NOT NULL,
 payload_hash TEXT NOT NULL, manifest TEXT NOT NULL, file_id TEXT, created INTEGER NOT NULL,
 expires INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0, UNIQUE(room,owner,client_id));
CREATE TABLE IF NOT EXISTS m_cards (
 room TEXT NOT NULL, identity TEXT NOT NULL, items TEXT NOT NULL, PRIMARY KEY(room,identity));
CREATE TABLE IF NOT EXISTS m_boards (
 room TEXT NOT NULL, board TEXT NOT NULL, snapshot TEXT NOT NULL,
 PRIMARY KEY(room,board));
CREATE TABLE IF NOT EXISTS m_board_ops (
 room TEXT NOT NULL, board TEXT NOT NULL, op TEXT NOT NULL, actor TEXT NOT NULL,
 revision INTEGER NOT NULL, created INTEGER NOT NULL, payload TEXT NOT NULL,
 PRIMARY KEY(room,board,op), UNIQUE(room,board,revision));
CREATE TABLE IF NOT EXISTS m_board_assets (
 room TEXT NOT NULL, board TEXT NOT NULL, digest TEXT NOT NULL, upload TEXT NOT NULL,
 PRIMARY KEY(room,board,digest));
CREATE TABLE IF NOT EXISTS m_note_receipts (
 room TEXT NOT NULL, author TEXT NOT NULL, mutation TEXT NOT NULL, digest TEXT NOT NULL,
 note TEXT NOT NULL, version INTEGER NOT NULL, PRIMARY KEY(room,author,mutation));
CREATE TABLE IF NOT EXISTS m_notes (
 id TEXT PRIMARY KEY, room TEXT NOT NULL, share_id TEXT NOT NULL, author TEXT NOT NULL,
 body TEXT NOT NULL, version INTEGER NOT NULL, created INTEGER NOT NULL, updated INTEGER NOT NULL,
 deleted INTEGER NOT NULL DEFAULT 0);
"""
class APIError(Exception):
    def __init__(self, status, code):
        self.status, self.code = status, code
        super().__init__(code)

def reject(condition, status=400, code="invalid_request"):
    if not condition:
        raise APIError(status, code)

def compact(value):
    return json.dumps(value, separators=(",", ":"), ensure_ascii=False, allow_nan=False)

def payload_hash(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"),
                                    ensure_ascii=False, allow_nan=False).encode()).hexdigest()

def text(value, limit, empty=False):
    reject(isinstance(value, str) and (empty or bool(value.strip())))
    reject(len(value.encode("utf-8")) <= limit)
    reject(not any(ord(c) < 32 and c not in "\n\t" for c in value))
    return value

def ident(value, limit=128):
    text(value, limit)
    reject(not any(ord(c) < 32 or ord(c) == 127 for c in value))
    return value

def is_scene(doc):
    items = doc["elements"]
    return bool(items and items[0]["kind"] == "scene3D")


def validate_scene(doc):
    def check_payload(value, depth=0):
        reject(depth <= 32)
        if isinstance(value, dict):
            for k,child in value.items():
                reject(not re.fullmatch(
                    r"__proto__|constructor|prototype|authorization|secret|password|(?:api|private)[_-]?key|.*token|inviteCode|cookie",
                    k, re.I))
                check_payload(child, depth+1)
        elif isinstance(value, list):
            for child in value:
                check_payload(child, depth+1)
        elif type(value) in (int,float):
            reject(-9007199254740991 <= value <= 9007199254740991)

    check_payload(doc)

    def scalar(v, low=-1000, high=1000):
        reject(type(v) in (float, int) and low <= v <= high)
        return v

    def vector(v, count=3):
        reject(isinstance(v, list) and len(v) == count)
        return [scalar(x) for x in v]

    def sequence(v, limit):
        reject(isinstance(v, list) and len(v) <= limit)
        return v

    fields = {"x": ("position",0), "y": ("position",1), "z": ("position",2),
              "width": ("size",0), "height": ("size",1), "depth": ("size",2)}

    def value(field, v):
        scalar(v)
        if field == "opacity": scalar(v,0,1)
        elif field == "visible": reject(v in (0,1))
        else:
            reject(field in fields)
            if fields[field][0] == "size": reject(v > 0)

    items = sequence(doc["elements"],513)
    reject(len(items) >= 2 and len(compact(doc).encode()) <= 8388608)
    nodes = {}
    count = 0
    index_count = 0
    for i,e in enumerate(items):
        exact_keys(e, {"id","kind","x","y","width","height","rotation","properties","extensions"})
        key = ident(e["id"])
        reject(isinstance(e["extensions"],dict) and isinstance(e["properties"],dict))
        for k in ("x","y","width","height","rotation"): scalar(e[k],0,0)
        if i == 0:
            reject(key=="scene" and e["kind"]=="scene3D")
            root = e["properties"]
            number(root.get("version"),1,1)
            reject(root.get("unit")=="conceptual" and root.get("axes")=="RH_Y_UP")
            reject(isinstance(root.get("metadata"),dict))
            continue
        reject(key!="scene" and key not in nodes and e["kind"]=="node3D")
        n = e["properties"].get("node")
        reject(isinstance(n,dict) and n.get("id")==key)
        kind = ident(n.get("kind"))
        reject(kind in {"box","wall","opening","cylinder","plane","path","arrow","measurement",
                        "mesh","label","group","extrusion"})
        nodes[key] = n
        vector(n.get("position"))
        reject(min(vector(n.get("size"))) > 0)
        reject(all(0 < x <= 10 for x in vector(n.get("scale"))))
        reject(abs(sum(x*x for x in vector(n.get("rotation"),4))-1) < .0001)
        scalar(n.get("opacity"),0,1)
        reject(type(n.get("visible")) is bool and re.fullmatch("#[0-9a-fA-F]{6}",ident(n.get("color"))))
        if "label" in n: text(n["label"],2048,True)
        if "parentID" in n: ident(n["parentID"])
        if "assetHash" in n: reject(SHA256.fullmatch(ident(n["assetHash"])))
        points = sequence(n.get("points"),20000)
        count += len(points)
        reject(count <= 20000)
        for point in points: vector(point)
        indices = sequence(n.get("indices"),60000)
        index_count += len(indices)
        reject(index_count <= 120000)
        reject(len(indices)%3==0 and all(type(j) is int and 0<=j<len(points) for j in indices))
        if kind=="mesh": reject(indices)
        if kind=="extrusion": reject(3<=len(points)<=256 and all(p[1]==0 for p in points))
        if kind in ("path","arrow","measurement"): reject(len(points)>=2)
    for key,n in nodes.items():
        seen = {key}
        while "parentID" in n:
            parent = n["parentID"]
            reject(parent in nodes and parent not in seen and len(seen)<12)
            seen.add(parent)
            n = nodes[parent]

    def unique(entries,limit):
        ids = set()
        for entry in sequence(entries,limit):
            reject(isinstance(entry,dict))
            key = ident(entry.get("id"))
            reject(key not in ids)
            ids.add(key)
            yield entry

    bindings = set()
    for p in unique(root.get("parameters"),256):
        node = nodes.get(ident(p.get("nodeID")))
        field = ident(p.get("field"))
        reject(node and (p["nodeID"],field) not in bindings)
        bindings.add((p["nodeID"],field))
        ident(p.get("unit"))
        for k in ("min","value","max"): value(field,p.get(k))
        reject(p["min"]<=p["value"]<=p["max"])
        current = node[field] if field not in fields else node[fields[field][0]][fields[field][1]]
        reject(p["value"]==current)
    tracks = [root.get("timeline")]
    for v in unique(root.get("variants"),32):
        text(v.get("title"),2048)
        tracks.append(v.get("changes"))
    total = 0
    for track in tracks:
        keys = set()
        for f in unique(track,4096):
            total += 1
            key = (ident(f.get("nodeID")),ident(f.get("field")),scalar(f.get("time"),0,86400))
            reject(total<=4096 and key[0] in nodes and key not in keys)
            keys.add(key)
            value(key[1],f.get("value"))


def exact_keys(obj, required, optional=()):
    reject(isinstance(obj, dict))
    reject(set(required) <= set(obj) <= set(required) | set(optional))

def number(value, low, high):
    reject(type(value) is int and low <= value <= high)
    return value

def uint64(value):
    reject(isinstance(value, str) and DECIMAL.fullmatch(value) is not None)
    reject(int(value) <= 18446744073709551615)
    return int(value)

def fraction(value):
    reject(type(value) in (int, float) and math.isfinite(value) and 0 <= value <= 1)

def validate_anchor(anchor):
    required = {"contentEngineID", "bookID", "editionID", "sourceVersion", "contentHash",
                "locationID", "contentType"}
    optional = {"documentID", "fileID", "page", "selection", "commentaryIDs", "layoutID",
                "tabID", "scroll", "pointer"}
    exact_keys(anchor, required, optional)
    for name, limit in {"contentEngineID":64, "bookID":256, "editionID":128,
                        "sourceVersion":128, "locationID":512}.items():
        ident(anchor[name], limit)
    reject(isinstance(anchor["contentHash"], str) and SHA256.fullmatch(anchor["contentHash"]) is not None)
    reject(anchor["contentType"] in {"text","pdf","image","document"})
    for name in ("documentID","fileID","layoutID","tabID"):
        if name in anchor: ident(anchor[name], 256)
    if "page" in anchor: number(anchor["page"],1,1_000_000)
    if "selection" in anchor:
        s=anchor["selection"];exact_keys(s,{"startUTF16","endUTF16"},{"quoteHash"})
        number(s["startUTF16"],0,10_000_000);number(s["endUTF16"],s["startUTF16"],10_000_000)
        if "quoteHash" in s: reject(isinstance(s["quoteHash"],str) and SHA256.fullmatch(s["quoteHash"]) is not None)
    if "commentaryIDs" in anchor:
        c=anchor["commentaryIDs"];reject(isinstance(c,list) and len(c)<=16)
        for item in c: ident(item,256)
        reject(len(set(c))==len(c))
    for name in ("scroll","pointer"):
        if name in anchor:
            item=anchor[name]
            exact_keys(item, {"elementID","fraction"} if name=="scroll" else {"elementID","x","y"})
            ident(item["elementID"],512)
            for key in (["fraction"] if name=="scroll" else ["x","y"]): fraction(item[key])
    reject(len(compact(anchor).encode())<=8192)
    return anchor

def validate_event(event):
    exact_keys(event, {"protocolVersion","eventID","roomID","presenterID","presenterEpoch",
                       "sequence","kind","anchor"})
    reject(type(event["protocolVersion"]) is int and event["protocolVersion"]==2)
    for key in ("eventID","roomID","presenterID"): ident(event[key])
    uint64(event["presenterEpoch"]);uint64(event["sequence"])
    reject(event["kind"] in {"anchor","snapshot"})
    validate_anchor(event["anchor"])
    reject(len(compact(event).encode())<=16384)
    return event

def parse_event(raw):
    """Validate the same byte-limited wire envelope as Swift and TypeScript."""
    try:
        encoded=raw.encode("utf-8") if isinstance(raw,str) else raw
        reject(isinstance(encoded,bytes) and len(encoded)<=16384)
        return validate_event(json.loads(encoded))
    except (ValueError,TypeError,UnicodeError,KeyError,OverflowError):
        raise APIError(400,"invalid_request") from None

def validate_link(value):
    text(value,2048)
    reject(not any(c.isspace() for c in value))
    url=urlsplit(value)
    reject(url.scheme=="https" and bool(url.hostname) and url.username is None and url.password is None)

def validate_rights(value):
    exact_keys(value, {"canShare","canCopy","license"}, {"sourceURL"})
    reject(value["canShare"] is True,403,"sharing_not_permitted")
    reject(type(value["canCopy"]) is bool)
    ident(value["license"],256)
    if "sourceURL" in value:
        text(value["sourceURL"],2048)
        u=urlsplit(value["sourceURL"])
        reject(u.scheme=="https" and bool(u.hostname) and u.username is None and u.password is None and not u.query and not u.fragment)
    return value

class Store:
    def __init__(self, db_path, storage_path, settings, clock=None, moderator=None):
        reject(settings.get("mode")=="private-staging",503,"canonical_issuer_not_configured")
        u=urlsplit(settings.get("url",""))
        reject(u.scheme=="wss" and bool(u.hostname) and not u.username and not u.password
               and not u.query and not u.fragment,503,"invalid_configuration")
        reject(isinstance(settings.get("key"),str) and bool(settings["key"])
               and isinstance(settings.get("secret"),str) and len(settings["secret"])>=32,
               503,"invalid_configuration")
        self.settings=settings
        self.db_path=Path(db_path)
        self.room_files=Path(settings["roomFiles"]) if "roomFiles" in settings else None
        if self.room_files:
            reject(self.room_files.is_dir() and not self.room_files.is_symlink(),503,"invalid_storage")
        self.storage=Path(storage_path)
        self.storage.mkdir(parents=True,exist_ok=True,mode=0o700)
        reject(not self.storage.is_symlink(),503,"invalid_storage")
        self.clock=clock or (lambda:int(time.time()))
        self.moderator=moderator
        self.max_file=min(int(settings.get("maxFileBytes",20*1024*1024)),MAX_FILE)
        self.max_room=min(int(settings.get("maxRoomBytes",100*1024*1024)),250*1024*1024)
        self.room_budget=self.max_room
        self.max_site=settings.get("maxSiteBytes",2*1024**3)
        self.free_floor=settings.get("minFreeBytes",4*1024**3)
        reject(all(type(v) is int and v>0 for v in (self.max_site,self.free_floor)),503,"invalid_configuration")
        self.room_ttl=min(int(settings.get("roomTTL",86400)),86400)
        reject(self.max_file>0 and self.max_room>=self.max_file and self.room_ttl>=600,
               503,"invalid_configuration")
        with self.db() as db:
            db.execute("PRAGMA journal_mode=WAL")
            db.executescript(SCHEMA)
            storage.install(db)
        os.chmod(self.db_path,0o600)

    def db(self):
        db=authority.connect(self.db_path)
        db.row_factory=sqlite3.Row
        db.execute("PRAGMA foreign_keys=ON")
        db.execute("PRAGMA recursive_triggers=ON")
        return contextlib.closing(db)

    @contextlib.contextmanager
    def transaction(self, new_files=None):
        with self.db() as db:
            db.execute("BEGIN IMMEDIATE")
            try:
                created=[]
                before=storage.totals(db)
                yield db
                after=storage.totals(db)
                growing=[room for room in after if after[room]>before.get(room,0)]
                if growing:
                    reject(sum(after.values())<=self.max_site and all(after[r]<=self.room_budget for r in growing),
                           413,"room_storage_limit")
                    reject(storage.enough_space(self,db,sum(after[r]-before.get(r,0) for r in growing)),
                           503,"service_unavailable")
                for path in new_files or ():
                    os.close(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600))
                    created.append(path)
                db.execute("COMMIT")
            except Exception:
                for path in created:path.unlink(missing_ok=True)
                db.execute("ROLLBACK")
                raise

    def known(self, token):
        reject(isinstance(token,str) and authority.CODE.fullmatch(token) is not None,401,"session_required")
        with self.db() as db:
            reject(db.execute("SELECT 1 FROM m_sessions WHERE hash=? AND expires>?",
                              (authority.digest(token),self.clock())).fetchone() is not None,401,"session_expired")

    def _auth(self, db, token, room_id=None, waiting=False, ended=False):
        reject(isinstance(token,str) and authority.CODE.fullmatch(token) is not None,401,"session_required")
        return self._session_auth(db,authority.digest(token),room_id,waiting,ended)

    def _session_auth(self, db, session_hash, room_id, waiting=False, ended=False):
        s=db.execute("SELECT * FROM m_sessions WHERE hash=? AND expires>?",
                     (session_hash,self.clock())).fetchone()
        reject(s is not None,401,"session_expired")
        reject(room_id is None or room_id==s["room"],403,"room_forbidden")
        m=db.execute("SELECT * FROM m_members WHERE room=? AND identity=?",
                     (s["room"],s["identity"])).fetchone()
        r=db.execute("SELECT * FROM m_rooms WHERE id=?",(s["room"],)).fetchone()
        reject(m is not None and r is not None and m["status"] not in {"removed","left"},
               403,"membership_revoked")
        reject(r["expires"]>self.clock(),410,"room_expired")
        reject(ended or not r["ended"],410,"room_ended")
        reject(waiting or m["status"]=="admitted",403,"admission_required")
        return m,r,s

    def _moderator(self, m):
        reject(m["role"] in {"host","cohost"},403,"moderator_required")

    def _event(self, db, room, kind, entity, actor, recipient=None):
        return db.execute("INSERT INTO m_events(room,kind,entity,actor,recipient,created) VALUES(?,?,?,?,?,?)",
                          (room,kind,entity,actor,recipient,self.clock())).lastrowid

    def _member(self, m):
        return {"identity":m["identity"],"displayName":m["name"],"role":m["role"],
                "admission":m["status"],"joinedAt":m["created"]*1000}

    def _named_media_token(self, token, member):
        # Only decorate a freshly minted producer JWT with the persisted member name.
        # Keep the original header, issuer, subject, grants and time claims unchanged.
        header, body, _ = token.split(".")
        claims=json.loads(base64.urlsafe_b64decode(body+"="*(-len(body)%4)))
        claims["name"]=member["displayName"]
        encoded=authority.b64(compact(claims).encode())
        unsigned=header+"."+encoded
        return unsigned+"."+authority.b64(hmac.new(self.settings["secret"].encode(),
                    unsigned.encode(),hashlib.sha256).digest())

    def _room(self, db, r):
        snapshot=json.loads(r["snapshot"]) if r["snapshot"] else None
        if snapshot is not None:
            # A persisted anchor never extends a selected public share's lifetime.
            # Keep the room/sequence intact while canonical responses revoke access.
            try:self._share(db,r["id"],snapshot["shareID"])
            except APIError as error:
                if error.code!="shared_content_unavailable":raise
                snapshot=None
        return {"roomID":r["id"],"title":r["title"],"hostIdentity":r["host"],
                "admissionPolicy":r["admission"],"presenterIdentity":r["presenter"],
                "presenterEpoch":str(r["epoch"]),"studySequence":r["study_seq"],
                "study":snapshot,
                "ended":bool(r["ended"]),"expiresAt":r["expires"]*1000,
                "recordingEnabled":False}

    def redeem(self, code, role, display_name="", title="בית המדרש", admission="hostApproval", legacy=False):
        reject(role in {"host","guest"})
        name=text(display_name,120,empty=True).strip() or ("מארח" if role=="host" else "אורח")
        title=text(title,240)
        reject(admission in {"hostApproval","open"})
        # Original authority owns code syntax, one-time consumption and identities.
        with self.db() as db:
            if role=="host":
                # The original allows 16 rooms a day. A room that has ended, or that stayed behind when a backup
                # was restored, no longer takes a place.
                db.execute("DELETE FROM rooms WHERE id NOT IN (SELECT id FROM m_rooms WHERE ended=0 AND expires>?)",(self.clock(),))
            if role=="guest" and isinstance(code,str) and authority.CODE.fullmatch(code):
                row=db.execute("SELECT room FROM codes WHERE hash=?",(authority.digest(code),)).fetchone()
                if row:
                    r=db.execute("SELECT * FROM m_rooms WHERE id=?",(row["room"],)).fetchone()
                    reject(r is not None and not r["ended"] and r["expires"]>self.clock(),403,"room_unavailable")
                    reject(not legacy or r["admission"]=="open",409,"client_upgrade_required")
            try:
                grant=authority.redeem(db,self.settings,code,"owner" if role=="host" else "guest",self.clock)
            except authority.Refusal as exc:
                raise APIError(exc.status,"invalid_or_expired_invitation") from None
        session=authority.fresh()
        now=self.clock()
        with self.transaction() as db:
            if role=="host":
                db.execute("INSERT INTO m_rooms(id,host,title,admission,presenter,created,expires) VALUES(?,?,?,?,?,?,?)",
                           (grant["roomID"],grant["identity"],title,"open" if legacy else admission,
                            grant["identity"],now,now+self.room_ttl))
                self._new_code(db,grant["roomID"])
            r=db.execute("SELECT * FROM m_rooms WHERE id=?",(grant["roomID"],)).fetchone()
            reject(r is not None and not r["ended"] and r["expires"]>now,403,"room_unavailable")
            status="admitted" if role=="host" or r["admission"]=="open" else "waiting"
            assigned="host" if role=="host" else "participant"
            db.execute("INSERT INTO m_members(room,identity,name,role,status,created) VALUES(?,?,?,?,?,?)",
                       (r["id"],grant["identity"],name,assigned,status,now))
            db.execute("INSERT INTO m_sessions VALUES(?,?,?,?)",
                       (authority.digest(session),r["id"],grant["identity"],r["expires"]))
            self._event(db,r["id"],"member",grant["identity"],grant["identity"])
            if status=="admitted":
                member=db.execute("SELECT * FROM m_members WHERE room=? AND identity=?",
                                  (r["id"],grant["identity"])).fetchone()
                grant["token"]=self._named_media_token(grant["token"],self._member(member))
        grant.update({"apiVersion":2,"sessionToken":session,"sessionExpiresAt":r["expires"]*1000,
                      "admission":status,"role":assigned})
        if status!="admitted": grant["token"]=None
        return grant

    def _new_code(self, db, room):
        # 12 digits are easy to say and to type on any keyboard. Attempts are limited per visitor, and
        # by default whoever enters still waits for the host.
        while True:
            digits=f"{secrets.randbelow(10**12):012}"
            code="-".join(digits[i:i+3] for i in range(0,12,3))
            if db.execute("SELECT 1 FROM m_meeting_codes WHERE code=?",(code,)).fetchone() is None:break
        db.execute("INSERT OR REPLACE INTO m_meeting_codes VALUES(?,?)",(room,code))
        return code

    def find_meeting(self, code):
        reject(isinstance(code,str) and MEETING_CODE.fullmatch(code) is not None,403,"meeting_not_found")
        with self.db() as db:
            row=db.execute("SELECT r.id FROM m_meeting_codes c JOIN m_rooms r ON r.id=c.room "
                           "WHERE c.code=? AND r.ended=0 AND r.expires>?",(code,self.clock())).fetchone()
        reject(row is not None,403,"meeting_not_found")
        return row["id"]

    def join_meeting(self, code, display_name):
        """The same code serves everybody until the room ends or the host replaces it."""
        room=self.find_meeting(code)
        name=text(display_name,120)
        with self.transaction() as db:
            counts=dict(db.execute("SELECT status,count(*) FROM m_members WHERE room=? GROUP BY status",(room,)).fetchall())
            reject(counts.get("waiting",0)<MAX_WAITING and counts.get("admitted",0)<MAX_ADMITTED,429,"meeting_full")
            # Identities still come only from the original authority, through a code used here and now.
            ticket=authority.fresh()
            db.execute("INSERT INTO codes SELECT ?,'guest',id,host,? FROM m_rooms WHERE id=?",
                       (authority.digest(ticket),self.clock()+60,room))
        return self.redeem(ticket,"guest",name)

    def resume_host(self, room, display_name):
        """The room's owner comes back as its host. An earlier window of theirs stops working."""
        name=text(display_name,120).strip()
        session=authority.fresh()
        with self.transaction() as db:
            r=db.execute("SELECT * FROM m_rooms WHERE id=? AND ended=0 AND expires>?",(room,self.clock())).fetchone()
            reject(r is not None,403,"meeting_not_found")
            db.execute("DELETE FROM m_sessions WHERE room=? AND identity=?",(room,r["host"]))
            db.execute("UPDATE m_members SET status='admitted',name=? WHERE room=? AND identity=?",(name,room,r["host"]))
            db.execute("INSERT INTO m_sessions VALUES(?,?,?,?)",(authority.digest(session),room,r["host"],r["expires"]))
            self._event(db,room,"member",r["host"],r["host"])
            member=self._member(db.execute("SELECT * FROM m_members WHERE room=? AND identity=?",(room,r["host"])).fetchone())
        token=self._named_media_token(authority.jwt(self.settings,room,r["host"],self.clock),member)
        return {"serverURL":self.settings["url"],"token":token,"roomID":room,"identity":r["host"],"hostIdentity":r["host"],
                "inviteCode":None,"expiresIn":authority.TTL,"apiVersion":2,"sessionToken":session,
                "sessionExpiresAt":r["expires"]*1000,"admission":"admitted","role":"host"}

    def meeting_code(self, token, room_id, replace=False):
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id);self._moderator(m)
            row=db.execute("SELECT code FROM m_meeting_codes WHERE room=?",(room_id,)).fetchone()
            # A room opened before this table existed has no code yet.
            return {"meetingCode":self._new_code(db,room_id) if replace or row is None else row["code"]}

    def session(self, token):
        with self.db() as db:
            m,r,s=self._auth(db,token,waiting=True,ended=True)
            room=self._room(db,r)
            if m["status"]=="waiting": room["study"]=None
            return {"apiVersion":2,"room":room,"member":self._member(m),
                    "sessionExpiresAt":s["expires"]*1000,"serverURL":self.settings["url"]}

    def media_token(self, token, room_id=None):
        with self.db() as db:
            m,r,_=self._auth(db,token,room_id)
            return {"serverURL":self.settings["url"],"token":self._named_media_token(
                        authority.jwt(self.settings,r["id"],m["identity"],self.clock),self._member(m)),
                    "expiresIn":authority.TTL,"roomID":r["id"],"identity":m["identity"],
                    "hostIdentity":r["host"]}

    def state(self, token, room_id):
        with self.db() as db:
            m,r,_=self._auth(db,token,room_id,waiting=True,ended=True)
            result=self._room(db,r)
            if m["status"]=="waiting": result["study"]=None
            result["self"]=self._member(m)
            return result

    def members(self, token, room_id):
        with self.db() as db:
            m,_,_=self._auth(db,token,room_id,waiting=True)
            rows=db.execute("SELECT * FROM m_members WHERE room=? ORDER BY created,identity",(room_id,)).fetchall()
            return {"members":[self._member(x) for x in rows if x["identity"]==m["identity"] or (m["status"]=="admitted" and (x["status"]=="admitted" or m["role"] in {"host","cohost"}))]}

    def invite(self, token, room_id, expires_in=900):
        number(expires_in,60,900)
        with self.transaction() as db:
            m,r,_=self._auth(db,token,room_id);self._moderator(m)
            db.execute("DELETE FROM codes WHERE expires<=?",(self.clock(),))
            count=db.execute("SELECT count(*) FROM codes WHERE room=?",(room_id,)).fetchone()[0]
            reject(count<32,429,"invite_limit")
            code=authority.fresh()
            expires=min(self.clock()+expires_in,r["expires"])
            db.execute("INSERT INTO codes VALUES(?,'guest',?,?,?)",
                       (authority.digest(code),room_id,r["host"],expires))
            return {"inviteCode":code,"expiresAt":expires*1000,"singleUse":True}

    def member_action(self, token, room_id, target, action, body, *, pnm_session=None):
        ident(target)
        with self.transaction() as db:
            if pnm_session is None:
                m,r,_=self._auth(db,token,room_id)
            else:
                m,r,_=self._session_auth(db,pnm_session,room_id)
                reject(action=="remove" and m["role"]=="host",403,"host_required")
            self._moderator(m)
            t=db.execute("SELECT * FROM m_members WHERE room=? AND identity=?",(room_id,target)).fetchone()
            reject(t is not None,404,"member_not_found")
            reject(target!=r["host"],403,"host_protected")
            if action=="admit":
                reject(t["status"] in {"waiting","admitted"},409,"member_unavailable")
                db.execute("UPDATE m_members SET status='admitted' WHERE room=? AND identity=?",(room_id,target))
            elif action=="role":
                exact_keys(body,{"role"});role=body["role"]
                reject(role in {"cohost","participant"})
                reject(m["role"]=="host",403,"host_required")
                reject(t["status"]=="admitted",409,"member_unavailable")
                db.execute("UPDATE m_members SET role=? WHERE room=? AND identity=?",(role,room_id,target))
            elif action=="remove":
                reject(m["role"]=="host" or t["role"] not in {"host","cohost"},403,"host_required")
                if t["status"]=="admitted":
                    reject(self.moderator is not None,503,"media_moderation_unavailable")
                    if pnm_session is None:
                        self.moderator("remove",room_id,target)
                    # They still know the meeting code, so from now on the host decides who enters.
                    db.execute("UPDATE m_rooms SET admission='hostApproval' WHERE id=?",(room_id,))
                db.execute("UPDATE m_members SET status='removed' WHERE room=? AND identity=?",(room_id,target))
                db.execute("DELETE FROM m_sessions WHERE room=? AND identity=?",(room_id,target))
                db.execute("DELETE FROM m_cards WHERE room=? AND identity=?",(room_id,target))
                if r["presenter"]==target:
                    db.execute("UPDATE m_rooms SET presenter=host,epoch=epoch+1,study_seq='0' WHERE id=?",(room_id,))
            else: raise APIError(404,"not_found")
            self._event(db,room_id,"member",target,m["identity"])
            return {"member":self._member(db.execute("SELECT * FROM m_members WHERE room=? AND identity=?",(room_id,target)).fetchone())}

    def presenter(self, token, room_id, target, expected_epoch):
        ident(target);uint64(expected_epoch)
        with self.transaction() as db:
            m,r,_=self._auth(db,token,room_id);self._moderator(m)
            reject(int(expected_epoch)==r["epoch"],409,"presenter_epoch_conflict")
            t=db.execute("SELECT * FROM m_members WHERE room=? AND identity=? AND status='admitted'",(room_id,target)).fetchone()
            reject(t is not None,404,"member_not_found")
            db.execute("UPDATE m_members SET role='participant' WHERE room=? AND role='presenter'",(room_id,))
            if t["role"] not in {"host","cohost"}:
                db.execute("UPDATE m_members SET role='presenter' WHERE room=? AND identity=?",(room_id,target))
            snapshot=json.loads(r["snapshot"]) if r["snapshot"] else None
            if snapshot:
                snapshot["event"].update({"eventID":str(uuid.uuid4()),"presenterID":target,"presenterEpoch":str(r["epoch"]+1),"sequence":"0","kind":"snapshot"})
            db.execute("UPDATE m_rooms SET presenter=?,epoch=epoch+1,study_seq='0',snapshot=? WHERE id=?",(target,compact(snapshot) if snapshot else None,room_id))
            self._event(db,room_id,"presenter",target,m["identity"])
            return self._room(db,db.execute("SELECT * FROM m_rooms WHERE id=?",(room_id,)).fetchone())

    def end_room(self, token, room_id, *, pnm_session=None):
        with self.transaction() as db:
            m,r,_=(self._auth(db,token,room_id) if pnm_session is None else
                   self._session_auth(db,pnm_session,room_id))
            reject(m["role"]=="host",403,"host_required")
            reject(self.moderator is not None,503,"media_moderation_unavailable")
            if pnm_session is None:
                self.moderator("end",room_id,None)
            db.execute("UPDATE m_rooms SET ended=1 WHERE id=?",(room_id,))
            db.execute("DELETE FROM codes WHERE room=?",(room_id,))
            self._event(db,room_id,"ended",room_id,m["identity"])
            return {"ended":True}

    def leave(self, token, room_id):
        with self.transaction() as db:
            m,r,_=self._auth(db,token,room_id,waiting=True,ended=True)
            if self.settings.get("pnm") and m["status"]=="admitted" and not r["ended"]:
                reject(self.moderator is not None,503,"media_moderation_unavailable")
                self.moderator("leave",room_id,m["identity"])
            db.execute("UPDATE m_members SET status='left' WHERE room=? AND identity=?",(room_id,m["identity"]))
            db.execute("DELETE FROM m_sessions WHERE room=? AND identity=?",(room_id,m["identity"]))
            db.execute("DELETE FROM m_cards WHERE room=? AND identity=?",(room_id,m["identity"]))
            self._event(db,room_id,"member",m["identity"],m["identity"])
            return {"left":True}

    def _message(self, db, row, viewer):
        reject(row is not None,404,"message_not_found")
        reject(row["recipient"] is None or viewer in {row["sender"],row["recipient"]},404,"message_not_found")
        reactions={}
        for item in db.execute("SELECT emoji,actor FROM m_reactions WHERE message=? ORDER BY emoji,actor",(row["id"],)):
            reactions.setdefault(item["emoji"],[]).append(item["actor"])
        return {"id":row["id"],"clientID":row["client_id"],"roomID":row["room"],"senderIdentity":row["sender"],
                "recipientIdentity":row["recipient"],"text":row["text"],"replyTo":row["reply_to"],
                "attachments":json.loads(row["attachments"]),"source":json.loads(row["source"]) if row["source"] else None,
                "sequence":row["seq"],"revision":row["revision"],"createdAt":row["created"]*1000,
                "updatedAt":row["updated"]*1000,"deleted":bool(row["deleted"]),"pinned":bool(row["pinned"]),
                "reactions":[{"emoji":e,"identities":ids} for e,ids in reactions.items()]}

    def chat(self, token, room_id, before=None, limit=50, query=None, after_revision=None):
        number(limit,1,100)
        if before is not None:number(before,1,2**63-1)
        if after_revision is not None:number(after_revision,0,2**63-1)
        if query is not None:text(query,256)
        reject(after_revision is None or (before is None and query is None),
               400,"invalid_change_cursor")
        with self.db() as db:
            # Rows and initial mutation high-water share one read snapshot.
            # Edits concurrent with the initial response remain observable.
            db.execute("BEGIN")
            m,_,_=self._auth(db,token,room_id)
            visible="room=? AND (recipient IS NULL OR sender=? OR recipient=?)"
            identity_args=[room_id,m["identity"],m["identity"]]
            sql="SELECT * FROM m_messages WHERE "+visible
            args=list(identity_args)
            if before is not None:sql+=" AND seq<?";args.append(before)
            if after_revision is not None:sql+=" AND revision>?";args.append(after_revision)
            if query is not None:
                sql+=" AND deleted=0 AND instr(lower(text),lower(?))>0";args.append(query)
            # Mutation order differs from a message's position in history.
            sql+=" ORDER BY "+("revision ASC" if after_revision is not None else "seq DESC")+" LIMIT ?"
            args.append(limit+1)
            rows=db.execute(sql,args).fetchall()
            more=len(rows)>limit;rows=rows[:limit]
            unread=db.execute("SELECT count(*) FROM m_messages WHERE room=? AND seq>? AND sender<>? AND deleted=0 AND (recipient IS NULL OR recipient=?)",
                              (room_id,m["read_seq"],m["identity"],m["identity"])).fetchone()[0]
            if after_revision is not None:
                return {"messages":[self._message(db,x,m["identity"]) for x in rows],
                        "nextCursor":None,"unread":unread,
                        "nextRevision":rows[-1]["revision"] if rows else after_revision,"hasMore":more}
            revision_cursor=db.execute("SELECT coalesce(max(revision),0) FROM m_messages WHERE "+visible,
                                       identity_args).fetchone()[0]
            return {"messages":[self._message(db,x,m["identity"]) for x in reversed(rows)],
                    "nextCursor":str(rows[-1]["seq"]) if more and rows else None,
                    "unread":unread,"revisionCursor":revision_cursor}

    def send_message(self, token, room_id, body):
        exact_keys(body,{"clientID","text"},{"recipientIdentity","replyTo","attachments","source"})
        ident(body["clientID"]);text(body["text"],8000,empty=True)
        attachments=body.get("attachments",[])
        reject(isinstance(attachments,list) and len(attachments)<=8)
        for a in attachments:ident(a)
        reject(bool(body["text"].strip()) or bool(attachments) or body.get("source") is not None)
        recipient=body.get("recipientIdentity")
        if recipient is not None:ident(recipient)
        reply=body.get("replyTo")
        if reply is not None:ident(reply)
        source=body.get("source")
        if source is not None:
            exact_keys(source,{"shareID","anchor"});ident(source["shareID"]);validate_anchor(source["anchor"])
        digest=payload_hash(body)
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id);actor=m["identity"]
            old=db.execute("SELECT * FROM m_messages WHERE room=? AND sender=? AND client_id=?",(room_id,actor,body["clientID"])).fetchone()
            if old:
                reject(old["payload_hash"]==digest,409,"idempotency_conflict")
                return self._message(db,old,actor)
            if recipient:
                reject(recipient!=actor)
                reject(db.execute("SELECT 1 FROM m_members WHERE room=? AND identity=? AND status='admitted'",(room_id,recipient)).fetchone() is not None,404,"recipient_unavailable")
            if reply:
                parent=db.execute("SELECT * FROM m_messages WHERE id=? AND room=?",(reply,room_id)).fetchone()
                self._message(db,parent,actor)
                # A private reply cannot quote a message into a different audience.
                reject(parent["recipient"] is None or {parent["sender"],parent["recipient"]}=={actor,recipient},
                       403,"reply_audience_mismatch")
            for item in attachments:
                self._shared_upload(db,room_id,item,actor)
                if recipient: self._shared_upload(db,room_id,item,recipient)
                else: self._shared_upload(db,room_id,item,None)
            if source:
                shared=self._share(db,room_id,source["shareID"],actor)
                self._share(db,room_id,source["shareID"],recipient)
                self._same_content(json.loads(shared["manifest"])["anchor"],source["anchor"])
            message_id=str(uuid.uuid4())
            seq=db.execute("SELECT coalesce(max(seq),0)+1 FROM m_messages WHERE room=?",(room_id,)).fetchone()[0]
            revision=self._event(db,room_id,"message",message_id,actor,recipient)
            db.execute("INSERT INTO m_messages(id,room,sender,recipient,client_id,payload_hash,text,reply_to,attachments,source,seq,revision,created,updated) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                       (message_id,room_id,actor,recipient,body["clientID"],digest,body["text"],reply,
                        compact(attachments),compact(source) if source else None,seq,revision,self.clock(),self.clock()))
            return self._message(db,db.execute("SELECT * FROM m_messages WHERE id=?",(message_id,)).fetchone(),actor)

    def message_action(self, token, room_id, message_id, action, body):
        ident(message_id)
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id);actor=m["identity"]
            row=db.execute("SELECT * FROM m_messages WHERE id=? AND room=?",(message_id,room_id)).fetchone()
            self._message(db,row,actor)
            if action=="edit":
                exact_keys(body,{"text","expectedRevision"});text(body["text"],8000)
                number(body["expectedRevision"],1,2**63-1)
                reject(row["sender"]==actor,403,"author_required")
                reject(not row["deleted"],409,"message_deleted")
                reject(row["revision"]==body["expectedRevision"],409,"revision_conflict")
                db.execute("UPDATE m_messages SET text=? WHERE id=?",(body["text"],message_id))
            elif action=="delete":
                reject(row["sender"]==actor or (row["recipient"] is None and m["role"] in {"host","cohost"}),403,"author_required")
                db.execute("UPDATE m_messages SET text='',attachments='[]',source=NULL,deleted=1,pinned=0 WHERE id=?",(message_id,))
                db.execute("DELETE FROM m_reactions WHERE message=?",(message_id,))
            elif action=="reaction":
                exact_keys(body,{"emoji","active"});text(body["emoji"],32);reject(type(body["active"]) is bool)
                reject(not row["deleted"],409,"message_deleted")
                count=db.execute("SELECT count(*) FROM m_reactions WHERE message=? AND actor=?",(message_id,actor)).fetchone()[0]
                existing=db.execute("SELECT 1 FROM m_reactions WHERE message=? AND actor=? AND emoji=?",(message_id,actor,body["emoji"])).fetchone()
                reject(not body["active"] or existing is not None or count<8,429,"reaction_limit")
                if body["active"]:db.execute("INSERT OR IGNORE INTO m_reactions VALUES(?,?,?)",(message_id,actor,body["emoji"]))
                else:db.execute("DELETE FROM m_reactions WHERE message=? AND actor=? AND emoji=?",(message_id,actor,body["emoji"]))
            elif action=="pin":
                exact_keys(body,{"pinned"});reject(type(body["pinned"]) is bool);self._moderator(m)
                reject(row["recipient"] is None,403,"private_pin_not_supported")
                reject(not row["deleted"],409,"message_deleted")
                db.execute("UPDATE m_messages SET pinned=? WHERE id=?",(int(body["pinned"]),message_id))
            else:raise APIError(404,"not_found")
            revision=self._event(db,room_id,"message",message_id,actor,row["recipient"])
            db.execute("UPDATE m_messages SET revision=?,updated=? WHERE id=?",(revision,self.clock(),message_id))
            return self._message(db,db.execute("SELECT * FROM m_messages WHERE id=?",(message_id,)).fetchone(),actor)

    def read_receipt(self, token, room_id, message_id):
        ident(message_id)
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id)
            row=db.execute("SELECT * FROM m_messages WHERE id=? AND room=?",(message_id,room_id)).fetchone()
            self._message(db,row,m["identity"])
            db.execute("UPDATE m_members SET read_seq=max(read_seq,?) WHERE room=? AND identity=?",(row["seq"],room_id,m["identity"]))
            return {"readThrough":row["seq"]}

    def typing(self, token, room_id, active=None):
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id)
            if active is not None:
                reject(type(active) is bool)
                db.execute("UPDATE m_members SET typing_until=? WHERE room=? AND identity=?",
                           (self.clock()+5 if active else 0,room_id,m["identity"]))
            rows=db.execute("SELECT identity FROM m_members WHERE room=? AND status='admitted' AND typing_until>? AND identity<>?",
                            (room_id,self.clock(),m["identity"]))
            return {"identities":[x["identity"] for x in rows]}

    def _same_content(self, original, candidate):
        fields=("contentEngineID","bookID","editionID","sourceVersion","contentHash","contentType")
        reject(all(original.get(x)==candidate.get(x) for x in fields),409,"source_identity_mismatch")

    def _share(self, db, room_id, share_id, viewer=None):
        row=db.execute("SELECT * FROM m_shares WHERE id=? AND room=? AND deleted=0 AND expires>?",(share_id,room_id,self.clock())).fetchone()
        reject(row is not None,404,"shared_content_unavailable")
        recipient=json.loads(row["manifest"]).get("recipientIdentity")
        reject(recipient is None or viewer in {recipient,row["owner"]},404,"shared_content_unavailable")
        return row

    def shares(self, token, room_id):
        with self.db() as db:
            m,_,_=self._auth(db,token,room_id)
            rows=db.execute("SELECT * FROM m_shares WHERE room=? AND deleted=0 AND expires>? ORDER BY created,id",(room_id,self.clock()))
            return {"shares":[self._share_view(x) for x in rows if json.loads(x["manifest"]).get("recipientIdentity") is None or m["identity"] in {x["owner"],json.loads(x["manifest"]).get("recipientIdentity")}]}

    def _share_view(self,row):
        return {**json.loads(row["manifest"]),"id":row["id"],"ownerIdentity":row["owner"],
                "createdAt":row["created"]*1000,"expiresAt":row["expires"]*1000}

    def publish_share(self, token, room_id, body):
        exact_keys(body,{"clientID","title","anchor","rights"},{"fileID","text","segments","expiresIn","payloadHash","recipientIdentity"})
        ident(body["clientID"]);text(body["title"],240);validate_anchor(body["anchor"]);validate_rights(body["rights"])
        if "payloadHash" in body: reject(isinstance(body["payloadHash"],str) and SHA256.fullmatch(body["payloadHash"]) is not None)
        if "recipientIdentity" in body: ident(body["recipientIdentity"])
        if "text" in body:
            text(body["text"],256*1024)
            reject(hashlib.sha256(body["text"].encode()).hexdigest()==body.get("payloadHash",body["anchor"]["contentHash"]),409,"content_hash_mismatch")
        if "segments" in body:
            segments=body["segments"];reject(isinstance(segments,list) and len(segments)<=500)
            for segment in segments:
                exact_keys(segment,{"locationID","text"});ident(segment["locationID"],512);text(segment["text"],16384)
            reject(len(compact(segments).encode())<=256*1024)
            reject(hashlib.sha256(compact(segments).encode()).hexdigest()==body.get("payloadHash",body["anchor"]["contentHash"]),409,"content_hash_mismatch")
        reject(not ("text" in body and "segments" in body))
        file_id=body.get("fileID")
        if file_id:ident(file_id)
        ttl=body.get("expiresIn",3600);number(ttl,60,86400)
        digest=payload_hash(body)
        with self.transaction() as db:
            m,r,_=self._auth(db,token,room_id)
            if body.get("recipientIdentity"):
                reject(body["recipientIdentity"]!=m["identity"] and db.execute("SELECT 1 FROM m_members WHERE room=? AND identity=? AND status='admitted'",(room_id,body["recipientIdentity"])).fetchone() is not None,404,"recipient_unavailable")
            old=db.execute("SELECT * FROM m_shares WHERE room=? AND owner=? AND client_id=?",(room_id,m["identity"],body["clientID"])).fetchone()
            if old:
                reject(old["payload_hash"]==digest,409,"idempotency_conflict")
                return self._share_view(old)
            reject(db.execute("SELECT count(*) FROM m_shares WHERE room=? AND deleted=0 AND expires>?",(room_id,self.clock())).fetchone()[0]<100,429,"share_limit")
            if file_id:
                upload=self._upload(db,room_id,file_id)
                reject(upload["owner"]==m["identity"] and upload["state"]=="complete",403,"file_unavailable")
                reject(upload["sha256"]==body.get("payloadHash",body["anchor"]["contentHash"]),409,"content_hash_mismatch")
                reject(json.loads(upload["rights"])==body["rights"],409,"rights_mismatch")
                ttl=min(ttl,upload["expires"]-self.clock())
            share_id=str(uuid.uuid4())
            db.execute("INSERT INTO m_shares VALUES(?,?,?,?,?,?,?,?,?,0)",
                       (share_id,room_id,m["identity"],body["clientID"],digest,compact(body),file_id,self.clock(),min(self.clock()+ttl,r["expires"])))
            self._event(db,room_id,"share",share_id,m["identity"])
            return self._share_view(db.execute("SELECT * FROM m_shares WHERE id=?",(share_id,)).fetchone())

    def delete_share(self,token,room_id,share_id):
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id)
            row=self._share(db,room_id,share_id,m["identity"])
            reject(row["owner"]==m["identity"] or m["role"] in {"host","cohost"},403,"author_required")
            db.execute("UPDATE m_shares SET deleted=1 WHERE id=?",(share_id,))
            self._event(db,room_id,"share",share_id,m["identity"])
            return {"deleted":True}

    def set_card(self,token,room_id,body):
        """Replace what this member chose to show on their participant card."""
        exact_keys(body,{"items"});items=body["items"]
        reject(isinstance(items,list) and len(items)<=20)
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id)
            seen=set()
            for item in items:
                reject(isinstance(item,dict))
                if item.get("kind")=="link":
                    exact_keys(item,{"kind","url","title"})
                    validate_link(item["url"]);text(item["title"],240)
                    key=item["url"]
                else:
                    exact_keys(item,{"kind","shareID","anchor"});reject(item["kind"]=="source")
                    ident(item["shareID"]);validate_anchor(item["anchor"])
                    # Only sources open to the whole room; a private source never reaches a card.
                    shared=self._share(db,room_id,item["shareID"])
                    self._same_content(json.loads(shared["manifest"])["anchor"],item["anchor"])
                    key=item["shareID"]
                reject(key not in seen);seen.add(key)
            if items:db.execute("INSERT OR REPLACE INTO m_cards VALUES(?,?,?)",(room_id,m["identity"],compact(items)))
            else:db.execute("DELETE FROM m_cards WHERE room=? AND identity=?",(room_id,m["identity"]))
            return {"items":items}

    def cards(self,token,room_id):
        with self.db() as db:
            self._auth(db,token,room_id)
            rows=db.execute("SELECT m.identity,m.name,c.items FROM m_members m LEFT JOIN m_cards c ON c.room=m.room AND c.identity=m.identity WHERE m.room=? AND m.status='admitted' ORDER BY m.created,m.identity",(room_id,)).fetchall()
            return {"cards":[{"identity":x["identity"],"displayName":x["name"],
                    "items":[v for v in (self._card_item(db,room_id,i) for i in json.loads(x["items"] or "[]")) if v]} for x in rows]}

    def _card_item(self,db,room_id,item):
        if item["kind"]=="link":return item
        try:manifest=json.loads(self._share(db,room_id,item["shareID"])["manifest"])
        except APIError:return None  # The source was removed or expired since it was put on the card.
        place=item["anchor"]["locationID"]
        excerpt=next((s["text"] for s in manifest.get("segments",[]) if s["locationID"]==place),"")
        return {**item,"title":manifest["title"],"excerpt":" ".join(excerpt.split())[:120]}

    def study(self, token, room_id, body):
        exact_keys(body,{"event","shareID"});event=validate_event(body["event"]);ident(body["shareID"])
        reject(event["roomID"]==room_id,403,"room_forbidden")
        digest=payload_hash(body)
        with self.transaction() as db:
            m,r,_=self._auth(db,token,room_id)
            reject(m["identity"]==r["presenter"]==event["presenterID"],403,"presenter_required")
            reject(uint64(event["presenterEpoch"])==r["epoch"],409,"presenter_epoch_conflict")
            old=db.execute("SELECT * FROM m_study_events WHERE room=? AND event_id=?",(room_id,event["eventID"])).fetchone()
            if old:
                reject(old["payload_hash"]==digest,409,"idempotency_conflict")
                return json.loads(old["payload"])
            reject(uint64(event["sequence"])>int(r["study_seq"]),409,"stale_study_event")
            shared=self._share(db,room_id,body["shareID"])
            self._same_content(json.loads(shared["manifest"])["anchor"],event["anchor"])
            db.execute("INSERT INTO m_study_events VALUES(?,?,?,?,?)",(room_id,event["eventID"],digest,compact(body),self.clock()))
            db.execute("UPDATE m_rooms SET study_seq=?,snapshot=? WHERE id=?",(event["sequence"],compact(body),room_id))
            # Bound the durable deduplication log; sequence guards older replay as well.
            db.execute("DELETE FROM m_study_events WHERE room=? AND rowid NOT IN (SELECT rowid FROM m_study_events WHERE room=? ORDER BY rowid DESC LIMIT 1000)",(room_id,room_id))
            self._event(db,room_id,"study",event["eventID"],m["identity"])
            return body

    def _upload(self,db,room_id,upload_id):
        row=db.execute("SELECT * FROM m_uploads WHERE id=? AND room=? AND expires>?",(upload_id,room_id,self.clock())).fetchone()
        reject(row is not None,404,"file_unavailable")
        return row

    def _file_path(self,upload_id):
        reject(str(uuid.UUID(upload_id))==upload_id)
        return self.storage/(upload_id+".part")

    def _upload_view(self,row):
        return {"id":row["id"],"filename":row["filename"],"mimeType":row["mime"],"size":row["size"],
                "sha256":row["sha256"],"received":row["received"],"state":row["state"],
                "expiresAt":row["expires"]*1000,"maxChunkBytes":MAX_CHUNK}

    def create_upload(self,token,room_id,body):
        exact_keys(body,{"clientID","filename","mimeType","size","sha256","rights"},{"expiresIn"})
        ident(body["clientID"]);text(body["filename"],240);reject("/" not in body["filename"] and "\\" not in body["filename"])
        reject(body["mimeType"] in MIME_TYPES);number(body["size"],1,self.max_file)
        reject(isinstance(body["sha256"],str) and SHA256.fullmatch(body["sha256"]) is not None)
        validate_rights(body["rights"]);ttl=body.get("expiresIn",3600);number(ttl,60,86400)
        files=[]
        with self.transaction(files) as db:
            m,r,_=self._auth(db,token,room_id)
            old=db.execute("SELECT * FROM m_uploads WHERE room=? AND owner=? AND client_id=?",(room_id,m["identity"],body["clientID"])).fetchone()
            if old:
                reject(all(old[k]==body[v] for k,v in [("filename","filename"),("mime","mimeType"),("size","size"),("sha256","sha256")])
                       and old["rights"]==compact(body["rights"]),409,"idempotency_conflict")
                reject(old["expires"]>self.clock(),410,"upload_expired")
                return self._upload_view(old)
            used=db.execute("SELECT coalesce(sum(size),0) FROM m_uploads WHERE room=? AND state<>'cancelled' AND expires>?",(room_id,self.clock())).fetchone()[0]
            reject(used+body["size"]<=self.max_room,413,"room_storage_limit")
            active=db.execute("SELECT count(*) FROM m_uploads WHERE room=? AND owner=? AND state='uploading' AND expires>?",(room_id,m["identity"],self.clock())).fetchone()[0]
            reject(active<4,429,"upload_limit")
            upload_id=str(uuid.uuid4());path=self._file_path(upload_id)
            files.append(path)
            db.execute("INSERT INTO m_uploads VALUES(?,?,?,?,?,?,?,?,0,'uploading',?,?,?)",
                       (upload_id,room_id,m["identity"],body["clientID"],body["filename"],body["mimeType"],body["size"],
                        body["sha256"],compact(body["rights"]),self.clock(),min(self.clock()+ttl,r["expires"])))
            return self._upload_view(db.execute("SELECT * FROM m_uploads WHERE id=?",(upload_id,)).fetchone())

    def upload_status(self,token,room_id,upload_id):
        with self.db() as db:
            m,_,_=self._auth(db,token,room_id);row=self._upload(db,room_id,upload_id)
            reject(row["owner"]==m["identity"],403,"author_required")
            return self._upload_view(row)

    def upload_chunk(self,token,room_id,upload_id,body):
        exact_keys(body,{"offset","bytesBase64"});number(body["offset"],0,self.max_file)
        reject(isinstance(body["bytesBase64"],str) and len(body["bytesBase64"])<=4*((MAX_CHUNK+2)//3))
        try:data=base64.b64decode(body["bytesBase64"],validate=True)
        except (ValueError,TypeError):raise APIError(400,"invalid_chunk") from None
        reject(0<len(data)<=MAX_CHUNK)
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id);row=self._upload(db,room_id,upload_id)
            reject(row["owner"]==m["identity"],403,"author_required")
            reject(row["state"]=="uploading",409,"upload_not_active")
            offset=body["offset"];path=self._file_path(upload_id)
            reject(offset+len(data)<=row["size"],413,"file_size_exceeded")
            reject(offset<=row["received"],409,"offset_conflict")
            with path.open("r+b") as f:
                if offset<row["received"]:
                    reject(offset+len(data)<=row["received"],409,"offset_conflict")
                    f.seek(offset);reject(f.read(len(data))==data,409,"chunk_conflict")
                    return self._upload_view(row)
                reject(path.stat().st_size>=row["received"],409,"storage_incomplete")
                reject(storage.enough_space(self,db,0),503,"service_unavailable")
                f.truncate(row["received"]);f.seek(offset);f.write(data);f.flush();os.fsync(f.fileno())
            db.execute("UPDATE m_uploads SET received=received+? WHERE id=?",(len(data),upload_id))
            return self._upload_view(db.execute("SELECT * FROM m_uploads WHERE id=?",(upload_id,)).fetchone())

    def complete_upload(self,token,room_id,upload_id):
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id);row=self._upload(db,room_id,upload_id)
            reject(row["owner"]==m["identity"],403,"author_required")
            reject(row["state"] in {"uploading","complete"},409,"upload_not_active")
            reject(row["received"]==row["size"],409,"upload_incomplete")
            path=self._file_path(upload_id)
            reject(path.stat().st_size==row["size"],409,"file_size_mismatch")
            with path.open("rb") as source:
                reject(hashlib.file_digest(source,"sha256").hexdigest()==row["sha256"],409,"content_hash_mismatch")
            db.execute("UPDATE m_uploads SET state='complete' WHERE id=?",(upload_id,))
            return self._upload_view(db.execute("SELECT * FROM m_uploads WHERE id=?",(upload_id,)).fetchone())

    def cancel_upload(self,token,room_id,upload_id):
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id);row=self._upload(db,room_id,upload_id)
            reject(row["owner"]==m["identity"] or m["role"] in {"host","cohost"},403,"author_required")
            db.execute("UPDATE m_uploads SET state='cancelled',received=0 WHERE id=?",(upload_id,))
            db.execute("UPDATE m_shares SET deleted=1 WHERE file_id=?",(upload_id,))
            self._file_path(upload_id).unlink(missing_ok=True)
            return {"cancelled":True}

    def retry_upload(self,token,room_id,upload_id):
        files=[]
        with self.transaction(files) as db:
            m,_,_=self._auth(db,token,room_id);row=self._upload(db,room_id,upload_id)
            reject(row["owner"]==m["identity"],403,"author_required")
            reject(row["state"]=="cancelled",409,"upload_not_cancelled")
            used=db.execute("SELECT coalesce(sum(size),0) FROM m_uploads WHERE room=? AND state<>'cancelled' AND expires>?",(room_id,self.clock())).fetchone()[0]
            reject(used+row["size"]<=self.max_room,413,"room_storage_limit")
            files.append(self._file_path(upload_id))
            db.execute("UPDATE m_uploads SET state='uploading',received=0 WHERE id=?",(upload_id,))
            return self._upload_view(db.execute("SELECT * FROM m_uploads WHERE id=?",(upload_id,)).fetchone())

    def _shared_upload(self,db,room_id,upload_id,viewer=None):
        row=self._upload(db,room_id,upload_id)
        reject(row["state"]=="complete",404,"file_unavailable")
        shares=db.execute("SELECT owner,manifest FROM m_shares WHERE room=? AND file_id=? AND deleted=0 AND expires>?",(room_id,upload_id,self.clock())).fetchall()
        reject(any(json.loads(item["manifest"]).get("recipientIdentity") is None or viewer in {item["owner"],json.loads(item["manifest"]).get("recipientIdentity")} for item in shares),404,"file_not_shared")
        return row

    def download(self,token,room_id,upload_id):
        with self.db() as db:
            m,_,_=self._auth(db,token,room_id);row=self._shared_upload(db,room_id,upload_id,m["identity"])
            path=self._file_path(upload_id)
            reject(path.exists() and not path.is_symlink(),404,"file_unavailable")
            with path.open("rb") as f:
                reject(path.stat().st_size==row["size"] and hashlib.file_digest(f,"sha256").hexdigest()==row["sha256"],
                       409,"content_hash_mismatch")
            return path,self._upload_view(row)

    def notes(self,token,room_id,share_id):
        with self.db() as db:
            m,_,_=self._auth(db,token,room_id);self._share(db,room_id,share_id,m["identity"])
            rows=db.execute("SELECT * FROM m_notes WHERE room=? AND share_id=? ORDER BY created,id",(room_id,share_id))
            return {"notes":[dict(x) for x in rows]}

    def write_note(self,token,room_id,share_id,body,note_id=None):
        exact_keys(body,{"text"}, {"expectedVersion","clientMutationID"});text(body["text"],16000,empty=True)
        mutation=ident(body["clientMutationID"]) if "clientMutationID" in body else None
        digest=payload_hash([share_id,note_id,body])
        with self.transaction() as db:
            m,_,_=self._auth(db,token,room_id);self._share(db,room_id,share_id,m["identity"])
            if mutation:
                key=(room_id,m["identity"],mutation)
                receipt=db.execute("SELECT * FROM m_note_receipts WHERE room=? AND author=? AND mutation=?",key).fetchone()
                if receipt:
                    reject(receipt["digest"]==digest,409,"idempotency_conflict")
                    # A newer edit may exist. Never replay an obsolete or deleted body.
                    return dict(db.execute("SELECT * FROM m_notes WHERE id=? AND room=? AND share_id=?",
                                           (receipt["note"],room_id,share_id)).fetchone())
            if note_id:
                number(body.get("expectedVersion"),1,2**31-1)
                row=db.execute("SELECT * FROM m_notes WHERE id=? AND room=? AND share_id=?",(note_id,room_id,share_id)).fetchone()
                reject(row is not None,404,"note_not_found");reject(row["author"]==m["identity"],403,"author_required")
                reject(row["version"]==body["expectedVersion"],409,"revision_conflict")
                db.execute("UPDATE m_notes SET body=?,version=version+1,updated=?,deleted=? WHERE id=?",
                           (body["text"],self.clock(),int(not body["text"].strip()),note_id))
            else:
                reject(bool(body["text"].strip()))
                note_id=str(uuid.uuid4())
                db.execute("INSERT INTO m_notes VALUES(?,?,?,?,?,1,?,?,0)",(note_id,room_id,share_id,m["identity"],body["text"],self.clock(),self.clock()))
            self._event(db,room_id,"note",note_id,m["identity"])
            result=dict(db.execute("SELECT * FROM m_notes WHERE id=?",(note_id,)).fetchone())
            if mutation:
                db.execute("INSERT INTO m_note_receipts VALUES(?,?,?,?,?,?)",(*key,digest,note_id,result["version"]))
            return result

    def _board(self,db,room,bid):
        row=db.execute("SELECT snapshot FROM m_boards WHERE room=? AND board=?",(room,bid)).fetchone()
        reject(row is not None,404,"board_not_found")
        return json.loads(row[0])

    def _board_editor(self,m,r):
        return not r["ended"] and (m["role"]=="host" or m["identity"]==r["presenter"])

    def board_list(self,token,room):
        with self.db() as db:
            self._auth(db,token,room,ended=True)
            result = {"boardIDs":[],"sceneIDs":[]}
            for bid,kind in db.execute(
                    "SELECT board,json_extract(snapshot,'$.elements[0].kind') FROM m_boards WHERE room=? ORDER BY rowid",(room,)):
                result["sceneIDs" if kind=="scene3D" else "boardIDs"].append(bid)
            return result

    def board_read(self,token,room,bid):
        with self.db() as db:
            m,r,_=self._auth(db,token,room,ended=True)
            return {"document":self._board(db,room,bid),"canEdit":self._board_editor(m,r)}

    def board_delta(self,token,room,bid,after):
        with self.db() as db:
            db.execute("BEGIN")
            m,r,_=self._auth(db,token,room,ended=True)
            current=self._board(db,room,bid)["revision"]
            number(after,0,current)
            rows=db.execute("""SELECT revision,actor,created,payload FROM m_board_ops
                WHERE room=? AND board=? AND revision>? ORDER BY revision LIMIT 32""",(room,bid,after))
            changes=[]
            size=0
            for row in rows:
                size+=len(row["payload"].encode())
                if changes and size>1048576:break
                changes.append({"revision":row["revision"],"authorID":row["actor"],
                                "createdAt":row["created"]*1000,"operation":json.loads(row["payload"])})
            return {"changes":changes,"revision":current,"canEdit":self._board_editor(m,r)}

    def board_share(self,token,room,bid,body):
        exact_keys(body,{"document"})
        doc=body["document"]
        exact_keys(doc,{"schemaVersion","id","accountID","workspaceID","ownerID","revision","elements","extensions"})
        reject(re.fullmatch(r"[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}",bid))
        with self.transaction() as db:
            m,r,_=self._auth(db,token,room)
            reject(m["role"]=="host",403,"host_required")
            reject(doc["accountID"]==doc["ownerID"]==m["identity"] and doc["workspaceID"]==room,
                   403,"board_scope")
            reject(doc["id"]==bid and doc["extensions"]=={})
            if doc["elements"] != []:
                validate_scene(doc)
            number(doc["schemaVersion"],1,1);number(doc["revision"],0,0)
            old=db.execute("SELECT snapshot FROM m_boards WHERE room=? AND board=?",(room,bid)).fetchone()
            if old:
                previous = json.loads(old[0])
                reject(is_scene(previous)==is_scene(doc),409,"board_conflict")
                if is_scene(doc):
                    reject(previous==doc,409,"board_conflict")
            if not old:
                reject(db.execute("SELECT count(*) FROM m_boards WHERE room=?",(room,)).fetchone()[0]<64,
                       413,"board_limit")
                db.execute("INSERT INTO m_boards VALUES(?,?,?)",(room,bid,compact(doc)))
                self._event(db,room,"board",bid,m["identity"])
            return {"document":self._board(db,room,bid),"canEdit":True}

    def _board_file(self,db,room,bid,digest):
        reject(isinstance(digest,str) and SHA256.fullmatch(digest))
        row=db.execute("""SELECT u.* FROM m_board_assets a JOIN m_uploads u ON
            a.upload=u.id AND a.room=u.room AND a.digest=u.sha256 WHERE a.room=? AND a.board=?
            AND a.digest=? AND u.state='complete' AND u.expires>?""",(room,bid,digest,self.clock())).fetchone()
        reject(row is not None,404,"asset_not_found")
        return row

    def board_asset(self,token,room,bid,digest,body=None):
        with self.db() as db:
            m,r,_=self._auth(db,token,room,ended=body is None)
            self._board(db,room,bid)
            if body is None:
                row=self._board_file(db,room,bid,digest)
                data=self._file_path(row["id"]).read_bytes()
                reject(hashlib.sha256(data).hexdigest()==digest,409,"content_hash_mismatch")
                return {"hash":digest,"mimeType":row["mime"],"data":base64.b64encode(data).decode()}
            reject(self._board_editor(m,r),403,"board_read_only")
        exact_keys(body,{"hash","mimeType","data"})
        reject(body["hash"]==digest and isinstance(body["data"],str))
        try:data=base64.b64decode(body["data"],validate=True)
        except ValueError:raise APIError(400,"invalid_asset") from None
        reject(len(data)<=MAX_CHUNK,413,"asset_too_large")
        reject(hashlib.sha256(data).hexdigest()==digest,409,"content_hash_mismatch")
        mime=body["mimeType"]
        reject((mime=="image/png" and data.startswith(b"\x89PNG\r\n\x1a\n")) or
               (mime=="image/jpeg" and data.startswith(b"\xff\xd8\xff")))
        with self.db() as db:
            m,r,_=self._auth(db,token,room)
            reject(self._board_editor(m,r),403,"board_read_only")
            try:
                self._board_file(db,room,bid,digest)
                return {"hash":digest}
            except APIError as error:
                if error.code!="asset_not_found":raise
        upload=self.create_upload(token,room,{"clientID":str(uuid.uuid4()),"filename":digest,
            "size":len(data),"mimeType":mime,"sha256":digest,"expiresIn":86400,
            "rights":{"canShare":True,"canCopy":False,"license":"room-board"}})
        uid=upload["id"]
        self.upload_chunk(token,room,uid,{"offset":0,"bytesBase64":body["data"]})
        self.complete_upload(token,room,uid)
        with self.transaction() as db:
            m,r,_=self._auth(db,token,room)
            reject(self._board_editor(m,r),403,"board_read_only")
            db.execute("INSERT OR REPLACE INTO m_board_assets VALUES(?,?,?,?)",(room,bid,digest,uid))
        return {"hash":digest}

    def _board_element(self,db,room,bid,e):
        reject(isinstance(e,dict) and {"id","kind","x","y","width","height","rotation","properties","extensions"}<=set(e))
        ident(e["id"]);ident(e["kind"])
        reject(e["kind"] in {"rectangle","ellipse","diamond","line","arrow","text","image","stroke"})
        for key in ("x","y","width","height","rotation"):
            v=e[key]
            reject(type(v) in (float,int) and -1000<=v<=1000)
        reject(e["width"]>=0 and e["height"]>=0)
        p=e["properties"]
        reject(isinstance(p,dict) and isinstance(e["extensions"],dict))
        if e["kind"]=="image":self._board_file(db,room,bid,p.get("assetHash"))
        if e["kind"]=="text":text(p.get("text"),65536,True)
        if "link" in p:
            link=text(p["link"],2048)
            reject(link.startswith("https://") and not any(c.isspace() for c in link))
        if e["kind"]=="stroke" or "points" in p:
            points=p.get("points")
            reject(isinstance(points,list) and 0<len(points)<=20000)
            for xyz in points:
                reject(isinstance(xyz,list) and len(xyz)==3)
                reject(all(type(v) in (int,float) and -1000<=v<=1000 for v in xyz))
                fraction(xyz[2])

    def board_commit(self,token,room,bid,op):
        exact_keys(op,{"operationID","boardID","expectedRevision","upsert","remove"})
        oid=ident(op["operationID"])
        try:reject(str(uuid.UUID(oid))==oid.lower())
        except ValueError:raise APIError(400,"invalid_operation") from None
        reject(op["boardID"]==bid)
        number(op["expectedRevision"],0,9007199254740990)
        reject(isinstance(op["upsert"],list) and isinstance(op["remove"],list))
        reject(0<len(op["upsert"])+len(op["remove"])<=1024)
        with self.transaction() as db:
            m,r,_=self._auth(db,token,room)
            reject(self._board_editor(m,r),403,"board_read_only")
            doc=self._board(db,room,bid)
            old=db.execute("SELECT * FROM m_board_ops WHERE room=? AND board=? AND op=?",(room,bid,oid)).fetchone()
            if old:
                reject(old["actor"]==m["identity"] and payload_hash(json.loads(old["payload"]))==payload_hash(op),
                       409,"idempotency_conflict")
                return {"operationID":oid,"revision":old["revision"]}
            reject(doc["revision"]==op["expectedRevision"],409,"board_conflict")
            scene = is_scene(doc)
            items={e["id"]:e for e in doc["elements"]}
            seen=set()
            for key in op["remove"]:
                ident(key);reject(key in items)
                del items[key];seen.add(key)
            for e in op["upsert"]:
                if scene:
                    reject(isinstance(e,dict) and isinstance(e.get("extensions"),dict))
                    ident(e.get("id"))
                    if e["id"]=="scene":
                        reject(isinstance(e.get("properties"),dict) and
                               e["properties"].get("metadata")==items["scene"]["properties"]["metadata"])
                else:
                    self._board_element(db,room,bid,e)
                key=e["id"]
                reject(key not in seen);seen.add(key)
                if key in items:
                    current=items[key]
                    reject(e["kind"]==current["kind"] and current["extensions"].keys()<=e["extensions"].keys())
                    for field in current.keys()-{"properties","extensions","x","y","width","height","rotation"}:
                        reject(e.get(field)==current[field])
                items[key]=e
            doc["revision"]+=1
            doc["elements"]=list(items.values())
            if scene: validate_scene(doc)
            snapshot=compact(doc);payload=compact(op)
            reject(len(items)<=10000 and len(snapshot.encode())<=8388608,413,"board_too_large")
            used=db.execute("SELECT coalesce(sum(length(cast(payload AS blob))),0) FROM m_board_ops WHERE room=?",
                            (room,)).fetchone()[0]
            reject(used+len(payload.encode())<=self.max_room,413,"board_log_limit")
            db.execute("UPDATE m_boards SET snapshot=? WHERE room=? AND board=?",(snapshot,room,bid))
            db.execute("INSERT INTO m_board_ops VALUES(?,?,?,?,?,?,?)",
                       (room,bid,oid,m["identity"],doc["revision"],self.clock(),payload))
            self._event(db,room,"board",bid,m["identity"])
            return {"operationID":oid,"revision":doc["revision"]}

    def cleanup(self):
        with self.transaction() as db:
            now=self.clock()
            storage.sweep_rooms(self,db,now)
            rows=db.execute("SELECT id FROM m_uploads WHERE expires<=? OR state='cancelled'",(now,)).fetchall()
            for row in rows:self._file_path(row["id"]).unlink(missing_ok=True)
            db.execute("UPDATE m_shares SET deleted=1 WHERE expires<=?",(now,))
            db.execute("UPDATE m_uploads SET state='expired',received=0 WHERE expires<=?",(now,))
            db.execute("DELETE FROM m_sessions WHERE expires<=?",(now,))
            db.execute("DELETE FROM codes WHERE expires<=?",(now,))
            # Delete all retained content of expired rooms, preserving only their closed identity.
            for room in db.execute("SELECT id FROM m_rooms WHERE expires<=?",(now,)).fetchall():
                rid=room["id"]
                db.execute("DELETE FROM m_reactions WHERE message IN (SELECT id FROM m_messages WHERE room=?)",(rid,))
                for table in ("m_meeting_codes","m_cards","m_board_assets","m_board_ops","m_boards","m_messages","m_note_receipts","m_notes","m_study_events","m_events","m_shares","m_uploads","m_sessions","m_members"):
                    db.execute("DELETE FROM "+table+" WHERE room=?",(rid,))
                db.execute("UPDATE m_rooms SET snapshot=NULL,title='',ended=1 WHERE id=?",(rid,))
            # Nothing ties a finished meeting, or a sign-in that is over, to an account.
            if db.execute("SELECT 1 FROM sqlite_master WHERE name='m_account_rooms'").fetchone():
                db.execute("DELETE FROM m_account_rooms WHERE room IN (SELECT id FROM m_rooms WHERE expires<=?)",(now,))
                for table in ("m_account_logins","m_account_sessions","m_account_erased"):
                    db.execute("DELETE FROM "+table+" WHERE expires<=?",(now,))
            return {"removedFiles":len(rows)}
