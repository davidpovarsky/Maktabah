#!/usr/bin/env python3
"""Private, invitation-only staging room broker. No user-controlled JWT claims."""
import argparse, base64, hashlib, hmac, json, os, pathlib, re, secrets, sqlite3, time
from http.server import BaseHTTPRequestHandler, HTTPServer
from collections import deque

CODE = re.compile(r"^[A-Za-z0-9_-]{43}$")
TTL = 600
INVITE_TTL = 900
def now(): return int(time.time())
def digest(value): return hashlib.sha256(value.encode("ascii")).hexdigest()
def fresh(): return secrets.token_urlsafe(32)
def b64(data): return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")
def connect(path):
    db = sqlite3.connect(path, timeout=4, isolation_level=None)
    db.execute("PRAGMA busy_timeout=4000")
    db.execute("CREATE TABLE IF NOT EXISTS codes (hash TEXT PRIMARY KEY, kind TEXT NOT NULL, room TEXT, host_id TEXT, expires INTEGER NOT NULL)")
    db.execute("CREATE TABLE IF NOT EXISTS rooms (id TEXT PRIMARY KEY, issued INTEGER NOT NULL)")
    return db
def issue_owner(db, clock=now):
    code = fresh()
    db.execute("INSERT INTO codes VALUES (?, 'owner', NULL, NULL, ?)", (digest(code), clock()+INVITE_TTL))
    return code
def jwt(settings, room, identity, clock=now):
    t = clock()
    claims = {"iss":settings["key"], "sub":identity, "nbf":t-5, "exp":t+TTL,
        "video":{"roomJoin":True,"room":room,"canPublish":True,"canSubscribe":True,
                 "canPublishData":True,"roomAdmin":False,"roomCreate":False,"roomList":False,
                 "canPublishSources":["camera","microphone","screen_share","screen_share_audio"]}}
    header=b64(b'{"alg":"HS256","typ":"JWT"}')
    body=b64(json.dumps(claims,separators=(",",":")).encode())
    unsigned=f"{header}.{body}"
    return unsigned+"."+b64(hmac.new(settings["secret"].encode(),unsigned.encode(),hashlib.sha256).digest())

class Refusal(Exception):
    def __init__(self,status):self.status=status

def redeem(db, settings, code, kind, clock=now):
    if not isinstance(code,str) or not CODE.fullmatch(code):raise Refusal(400)
    t=clock()
    db.execute("BEGIN IMMEDIATE")
    try:
        db.execute("DELETE FROM codes WHERE expires <= ?",(t,))
        db.execute("DELETE FROM rooms WHERE issued < ?",(t-86400,))
        row=db.execute("SELECT kind,room,host_id FROM codes WHERE hash=? AND expires>?",(digest(code),t)).fetchone()
        if row is None or row[0]!=kind:raise Refusal(403)
        invite=None
        if kind=="owner":
            if db.execute("SELECT COUNT(*) FROM rooms").fetchone()[0]>=16:raise Refusal(429)
            room="study-"+secrets.token_hex(16)
            identity="host-"+secrets.token_hex(12)
            host=identity
            invite=fresh()
            db.execute("INSERT INTO rooms VALUES (?,?)",(room,t))
            db.execute("INSERT INTO codes VALUES (?, 'guest', ?, ?, ?)",(digest(invite),room,host,t+INVITE_TTL))
        else:
            room,host=row[1],row[2]
            identity="guest-"+secrets.token_hex(12)
        result={"serverURL":settings["url"],"token":jwt(settings,room,identity,clock),
                "roomID":room,"identity":identity,"hostIdentity":host,"inviteCode":invite,"expiresIn":TTL}
        db.execute("DELETE FROM codes WHERE hash=?",(digest(code),))
        db.execute("COMMIT")
        return result
    except Exception:
        db.execute("ROLLBACK")
        raise

class Server(HTTPServer):
    def __init__(self, addr, settings, dbpath):
        super().__init__(addr, Handler);self.settings=settings;self.dbpath=dbpath;self.recent=deque()
    def get_request(self):
        s,a=super().get_request();s.settimeout(5);return s,a

class Handler(BaseHTTPRequestHandler):
    server_version="iTorahRTC"
    sys_version=""
    def log_message(self,*args):pass
    def reply(self,status,payload):
        body=json.dumps(payload,separators=(",",":")).encode()
        self.send_response(status)
        self.send_header("Content-Type","application/json")
        self.send_header("Cache-Control","no-store")
        self.send_header("X-Content-Type-Options","nosniff")
        self.send_header("Content-Length",str(len(body)))
        self.end_headers();self.wfile.write(body)
    def do_GET(self):
        if self.path=="/healthz":self.reply(200,{"status":"ok","mode":"private-staging"})
        else:self.reply(404,{"error":"not_found"})
    def do_POST(self):
        kind={"/v1/rooms":"owner","/v1/join":"guest"}.get(self.path)
        if kind is None:self.reply(404,{"error":"not_found"});return
        t=time.monotonic();q=self.server.recent
        while q and q[0]<t-60:q.popleft()
        if len(q)>=40:self.reply(429,{"error":"try_later"});return
        q.append(t)
        try:
            if self.headers.get("Transfer-Encoding"):raise Refusal(400)
            if self.headers.get_content_type()!="application/json":raise Refusal(415)
            length=int(self.headers.get("Content-Length","0"))
            if not 0<length<=1024:raise Refusal(400)
            data=json.loads(self.rfile.read(length))
            if not isinstance(data,dict) or set(data)!={"code"}:raise Refusal(400)
            with connect(self.server.dbpath) as db:
                result=redeem(db,self.server.settings,data["code"],kind)
            self.reply(200,result)
        except Refusal as e:self.reply(e.status,{"error":"invalid_or_expired" if e.status==403 else "request_rejected"})
        except (ValueError,TypeError,UnicodeError):self.reply(400,{"error":"request_rejected"})
        except Exception:self.reply(503,{"error":"service_unavailable"})

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",required=True)
    sub=p.add_subparsers(dest="action",required=True)
    s=sub.add_parser("serve");s.add_argument("--config",required=True);s.add_argument("--port",type=int,default=18483)
    issue=sub.add_parser("issue-owner");issue.add_argument("--output",required=True)
    a=p.parse_args()
    os.umask(0o077)
    if a.action=="issue-owner":
        out=pathlib.Path(a.output)
        # Only the local operator may provision a one-time owner ticket.
        fd=os.open(out,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
        with os.fdopen(fd,"w") as f, connect(a.db) as db:f.write(issue_owner(db)+"\n")
        print("Owner ticket written to protected file.")
    else:
        settings=json.loads(pathlib.Path(a.config).read_text())
        if not settings["url"].startswith("wss://") or len(settings["secret"])<32:raise SystemExit("Invalid configuration")
        with connect(a.db) as db:pass
        Server(("127.0.0.1",a.port),settings,a.db).serve_forever()
if __name__=="__main__":main()
