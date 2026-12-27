#!/usr/bin/env python3
"""Private-staging HTTP adapter for the pristine iTorah invitation broker.

Production startup intentionally fails until the canonical identity handoff is
implemented and accepted. No user accounts or scheduler are created here.
"""
from __future__ import annotations
import argparse
import base64
import collections
import hashlib
import hmac
import ipaddress
import json
import os
import pathlib
import re
import sqlite3
import sys
import threading
import time
import urllib.error
import urllib.request
from http.server import HTTPServer
from socketserver import ThreadingMixIn
from urllib.parse import parse_qs, quote, unquote, urlsplit
try:
    from . import pnm
    from . import upstream_broker as authority
    from .accounts import Accounts, SESSION, read_cookie
    from .store import APIError, Store, compact, exact_keys, reject
except ImportError:
    import pnm
    import upstream_broker as authority
    from accounts import Accounts, SESSION, read_cookie
    from store import APIError, Store, compact, exact_keys, reject

class LiveKitModerator:
    """Server-to-server adapter: target comes only from protected configuration."""
    def __init__(self, settings):
        self.settings=settings
        self.base=settings.get("adminURL","").rstrip("/")
        u=urlsplit(self.base)
        reject(bool(u.hostname) and not u.username and not u.password and not u.query
               and not u.fragment and not u.path,503,"invalid_admin_configuration")
        reject(u.scheme=="https" or (u.scheme=="http" and u.hostname in {"127.0.0.1","::1","localhost"}
               and settings.get("allowLocalhost") is True),503,"invalid_admin_configuration")

    def __call__(self, action, room, identity):
        method={"remove":"RemoveParticipant","leave":"RemoveParticipant","end":"DeleteRoom"}.get(action)
        reject(method is not None)
        t=int(time.time())
        # Official RoomService contract: DeleteRoom needs roomCreate, while
        # RemoveParticipant needs roomAdmin scoped to this room. Service grants
        # never leave this adapter and are not participant join permissions.
        grant={"roomCreate":True} if action=="end" else {"roomAdmin":True,"room":room}
        claims={"iss":self.settings["key"],"sub":"itorah-meetings-broker","nbf":t-5,"exp":t+30,
                "video":grant}
        head=authority.b64(b'{"alg":"HS256","typ":"JWT"}')
        encoded=authority.b64(compact(claims).encode())
        unsigned=head+"."+encoded
        token=unsigned+"."+authority.b64(hmac.new(self.settings["secret"].encode(),unsigned.encode(),hashlib.sha256).digest())
        data={"room":room}
        if identity is not None:data["identity"]=identity
        req=urllib.request.Request(self.base+"/twirp/livekit.RoomService/"+method,
                data=compact(data).encode(),headers={"Authorization":"Bearer "+token,"Content-Type":"application/json"},
                method="POST")
        class NoRedirect(urllib.request.HTTPRedirectHandler):
            def redirect_request(self,*args,**kwargs):return None
        try:
            with urllib.request.build_opener(NoRedirect).open(req,timeout=5) as response:
                reject(response.status==200,503,"media_moderation_failed")
                reject(len(response.read(65537))<=65536,503,"media_moderation_failed")
        except urllib.error.HTTPError as error:
            # DeleteRoom reports a missing room as a typed Twirp 404. For an
            # authorized canonical end, the media-side result is already met.
            # A generic 404 (including bad_route), or an explicit moderator remove failure, is not.
            try:
                with error:
                    if action in {"end","leave"} and error.code==404:
                        raw=error.read(65537)
                        if len(raw)<=65536:
                            def unique_object(items):
                                result={}
                                for key,value in items:
                                    if key in result:
                                        raise ValueError("duplicate_json_key")
                                    result[key]=value
                                return result
                            def no_constant(_):
                                raise ValueError("invalid_json_constant")
                            body=json.loads(raw,object_pairs_hook=unique_object,parse_constant=no_constant)
                            if isinstance(body,dict) and body.get("code")=="not_found":
                                return
            except (ValueError,UnicodeError,RecursionError,urllib.error.URLError,TimeoutError,OSError):
                pass
            raise APIError(503,"media_moderation_failed") from None
        except (urllib.error.URLError,TimeoutError,OSError):
            raise APIError(503,"media_moderation_failed") from None

class Server(ThreadingMixIn,authority.Server):
    daemon_threads=True
    block_on_close=True
    allow_reuse_address=True
    request_queue_size=128
    channel_limit=96
    def __init__(self,addr,settings,dbpath,storage_path,clock=None,moderator=None):
        self.settings=settings
        self.dbpath=dbpath
        self.origins=set(settings.get("origins",[]))
        reject(len(self.origins)<=8,503,"invalid_origins")
        for origin in self.origins:
            u=urlsplit(origin)
            reject(bool(u.hostname) and not u.username and not u.password and not u.query and not u.fragment
                   and not u.path,503,"invalid_origin")
            reject(u.scheme=="https" or (u.scheme=="http" and u.hostname in {"localhost","127.0.0.1","::1"}
                   and settings.get("allowLocalhost") is True),503,"invalid_origin")
        self.path_prefix=settings.get("pathPrefix","")
        reject(self.path_prefix in {"","/meetings"},503,"invalid_path_prefix")
        self.rate_lock=threading.Lock()
        self.rate_buckets={}
        self.cleanup_lock=threading.Lock()
        self.last_cleanup=float("-inf")
        self.slots=threading.BoundedSemaphore(32)
        self.worker_lock=threading.Lock()
        self.requests={}
        self.channels={}
        if moderator is None and settings.get("adminURL"):
            moderator=LiveKitModerator(settings)
        self.store=Store(dbpath,storage_path,settings,clock=clock,moderator=moderator)
        self.accounts=Accounts(self.store,settings["accounts"]) if settings.get("accounts") else None
        HTTPServer.__init__(self,addr,Handler)

    def process_request(self,request,client_address):
        # Simultaneous study polls can briefly occupy the last HTTP slot.
        if not self.slots.acquire(timeout=1):
            request.close()
            return
        try:super().process_request(request,client_address)
        except BaseException:
            self.slots.release()
            raise

    def process_request_thread(self,request,client_address):
        try:super().process_request_thread(request,client_address)
        finally:
            with self.worker_lock:
                self.requests.pop(request,None)
                if self.channels.pop(request,None) is None:
                    self.slots.release()

    def claim_worker(self,request,address,session,*,channel=False):
        # The installed proxies share loopback. Only count direct, non-proxy peers by IP.
        peer=None if ipaddress.ip_address(address).is_loopback else address
        pool=self.channels if channel else self.requests
        with self.worker_lock:
            if session:
                used=sum(key==session for key,_ in pool.values())
                reject(used<(4 if channel else 8),429,"try_later")
            if peer:
                used=sum(ip==peer for _,ip in pool.values())
                reject(used<(88 if channel else 24),429,"try_later")
            if channel:
                reject(len(pool)<self.channel_limit,503,"service_unavailable")
                # Only a validated, single-use upgrade can transfer its worker.
                del self.requests[request]
                self.slots.release()
            pool[request]=(session,peer)

    def rate_limit(self,key,limit,count=True):
        now=time.monotonic()
        with self.rate_lock:
            if key not in self.rate_buckets and len(self.rate_buckets)>=4096:
                self.rate_buckets={k:v for k,v in self.rate_buckets.items() if v and v[-1]>=now-60}
                reject(len(self.rate_buckets)<4096,429,"try_later")
            bucket=self.rate_buckets.setdefault(key,collections.deque())
            while bucket and bucket[0]<now-60:bucket.popleft()
            reject(len(bucket)<limit,429,"try_later")
            if count:bucket.append(now)

    def serve_forever(self,poll_interval=0.5):
        # Idle rooms still expire. Keep SQLite and file I/O off the accept loop.
        stop=threading.Event()
        def sweep():
            while not stop.is_set():
                try:
                    self.cleanup_if_due()
                except (OSError,sqlite3.Error):
                    print("Room cleanup failed",file=sys.stderr)
                stop.wait(60)
        worker=threading.Thread(target=sweep,daemon=True)
        worker.start()
        try:super().serve_forever(poll_interval)
        finally:
            stop.set()
            worker.join()

    def cleanup_if_due(self):
        if time.monotonic()-self.last_cleanup<60:return
        if not self.cleanup_lock.acquire(blocking=False):return
        try:
            if time.monotonic()-self.last_cleanup>=60:
                self.store.cleanup()
                self.last_cleanup=time.monotonic()
        finally:self.cleanup_lock.release()

class Handler(authority.Handler):
    server_version="iTorahMeetings"
    sys_version=""
    def log_message(self,*args):
        # Paths, authorization codes, private message bodies and tokens are never logged.
        pass

    def _origin(self):
        values=self.headers.get_all("Origin",[])
        reject(len(values)<=1,400,"invalid_origin")
        origin=values[0] if values else None
        reject(origin is None or origin in self.server.origins,403,"origin_forbidden")
        return origin

    def _client(self):
        """The visitor's address. Behind the site's own proxies every connection comes from loopback."""
        address=ipaddress.ip_address(self.client_address[0])
        if address.is_loopback:
            values=self.headers.get_all("X-Real-IP",[])
            try:address=ipaddress.ip_address(values[0]) if len(values)==1 else address
            except ValueError:pass
        # One IPv6 visitor holds a whole /64.
        return str(ipaddress.ip_network((address,64),strict=False) if address.version==6 else address)

    def _security_headers(self):
        self.send_header("Cache-Control","no-store")
        self.send_header("X-Content-Type-Options","nosniff")
        self.send_header("Referrer-Policy","no-referrer")
        self.send_header("Vary","Origin")
        origin=self.headers.get("Origin")
        if origin in self.server.origins:
            self.send_header("Access-Control-Allow-Origin",origin)
            self.send_header("Access-Control-Expose-Headers","X-Content-SHA256,Content-Range,Accept-Ranges")

    def reply(self,status,payload):
        body=compact(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type","application/json; charset=utf-8")
        self._security_headers()
        self.send_header("Content-Length",str(len(body)))
        self.end_headers()
        if self.command!="HEAD":self.wfile.write(body)

    def _token(self):
        values=self.headers.get_all("Authorization",[])
        reject(len(values)==1 and values[0].startswith("Bearer "),401,"session_required")
        return values[0][7:]

    def _body(self,maximum=512*1024):
        reject(not self.headers.get("Transfer-Encoding"),400,"invalid_request")
        reject(self.headers.get_content_type()=="application/json",415,"json_required")
        lengths=self.headers.get_all("Content-Length",[])
        reject(len(lengths)==1 and lengths[0].isdigit(),400,"invalid_length")
        length=int(lengths[0]);reject(0<length<=maximum,413,"body_too_large")
        raw=self.rfile.read(length);reject(len(raw)==length,400,"incomplete_body")
        def unique(pairs):
            result={}
            for key,value in pairs:
                reject(key not in result,400,"duplicate_field")
                result[key]=value
            return result
        def constant(value):raise APIError(400,"invalid_number")
        value=json.loads(raw,object_pairs_hook=unique,parse_constant=constant)
        reject(isinstance(value,dict))
        return value

    def _route(self):
        self._origin()
        parsed=urlsplit(self.path)
        reject(len(self.path)<=4096 and not parsed.scheme and not parsed.netloc,400,"invalid_path")
        path=unquote(parsed.path)
        reject("%" not in path and "//" not in path and not any(p in {".",".."} for p in path.split("/")),
               400,"invalid_path")
        prefix=self.server.path_prefix
        if prefix:
            reject(path.startswith(prefix+"/"),404,"not_found")
            path=path[len(prefix):]
        query=parse_qs(parsed.query,keep_blank_values=True,strict_parsing=True)
        reject(all(len(v)==1 for v in query.values()))
        self.server.cleanup_if_due()
        method="GET" if self.command=="HEAD" else self.command
        if path in {"/internal/pnm-api","/internal/rtc-check"} and method=="GET":
            values=self.headers.get_all("Authorization",[])
            reject(len(values)<=1,403,"invalid_runtime_token")
            value=values[0] if values else None
            media=path=="/internal/rtc-check"
            if media:
                value=pnm.media_credential(self.headers.get("X-RTC-URI"),value)
            pnm.check_runtime(self.server.store,value,media=media)
            return {"ok":True}
        if path=="/internal/pnm-storage" and method=="POST":
            values=self.headers.get_all("Authorization",[])
            reject(len(values)==1 and not query,401,"session_required")
            room,*_=pnm.check_runtime(self.server.store,values[0])
            command=self._body(512)
            if "receipt" in command:
                exact_keys(command,{"receipt"})
                pnm.settle(self.server.store,room,command["receipt"])
                return {"ok":True}
            exact_keys(command,{"kind","size"})
            return {"receipt":pnm.reserve(self.server.store,room,command["kind"],command["size"])}
        if path=="/internal/pnm-moderation" and method=="POST":
            values=self.headers.get_all("Authorization",[])
            reject(len(values)==1 and not query,401,"session_required")
            reject(self._origin() and self._origin()==self.server.store.settings.get("pnm",{}).get("studyOrigin"),
                   403,"origin_required")
            command=self._body(2048)
            exact_keys(command,{"action","phase","room","target"})
            return pnm.moderate(self.server.store,values[0],command)
        if path=="/internal/pnm-check" and method=="GET":
            values=self.headers.get_all("Authorization",[])
            reject(len(values)==1,401,"session_required")
            pnm.authorize(self.server.store,values[0])
            return {"ok":True}
        if path=="/healthz" and method=="GET":
            return {"status":"ok","mode":"private-staging","apiVersion":2,
                    "recordingEnabled":False,"canonicalIssuerAccepted":False}
        if path in {"/v1/rooms","/v1/join","/v2/redeem"} and method=="POST":
            reject(not query)
            self.server.rate_limit("redeem:"+self._client(),40)
            body=self._body(1024 if path.startswith("/v1/") else 2048)
            if path.startswith("/v1/"):
                exact_keys(body,{"code"})
                return self.server.store.redeem(body["code"],"host" if path=="/v1/rooms" else "guest",legacy=True)
            exact_keys(body,{"code","role","displayName"},{"title","admission"})
            return self.server.store.redeem(body["code"],body["role"],body["displayName"],
                       body.get("title","בית המדרש"),body.get("admission","hostApproval"))
        if path=="/v2/join" and method=="POST":
            reject(not query)
            return self._join(self.server.store.join_meeting)
        if path=="/v2/account" or path.startswith("/v2/account/"):
            return self._account(method,path[len("/v2/account"):],query)
        if path in {"/internal/account/data","/internal/account/account"} and method=="DELETE":
            reject(self.server.accounts is not None and not query,404,"not_found")
            return self.server.accounts.erase(self.headers)
        token=self._token()
        # Only a real session gets a counter. Invented ones could fill the table and shut out everybody.
        self.server.store.known(token)
        self.server.rate_limit("session:"+hashlib.sha256(token.encode()).hexdigest(),360)
        store=self.server.store
        if path=="/v2/session" and method=="GET":
            reject(not query);return store.session(token)
        if path=="/v2/media-token" and method=="POST":
            exact_keys(self._body(),set());return store.media_token(token)
        parts=path.strip("/").split("/")
        reject(len(parts)>=4 and parts[:2]==["v2","rooms"],404,"not_found")
        room,resource=parts[2],parts[3]
        tail=parts[4:]
        body=self._body(17408 if resource=="study" else 512*1024) if method in {"POST","PATCH"} else {}
        if resource=="pnm" and not tail and method=="POST":
            exact_keys(body,set())
            reject(not query and self._origin() is not None,403,"origin_required")
            value,lifetime=pnm.bootstrap(store,token,room)
            payload=b'{"ok":true}'
            self.send_response(200)
            self._security_headers()
            self.send_header("Content-Type","application/json")
            self.send_header("Set-Cookie","pnm_access_token="+value+"; Secure; SameSite=Strict; Path=/pnm/; Max-Age="+str(lifetime))
            self.send_header("Content-Length",str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
            return None
        if resource=="boards":
            if len(tail)==2 and tail[1]=="operations" and method=="GET":
                reject(set(query)=={"after"} and query["after"][0].isascii() and
                       query["after"][0].isdigit() and len(query["after"][0])<=16)
                return store.board_delta(token,room,tail[0],int(query["after"][0]))
            reject(not query)
            if not tail and method=="GET":return store.board_list(token,room)
            if len(tail)==1 and method=="GET":return store.board_read(token,room,tail[0])
            if len(tail)==2 and method=="POST":
                if tail[1]=="share":return store.board_share(token,room,tail[0],body)
                if tail[1]=="operations":return store.board_commit(token,room,tail[0],body)
            if len(tail)==3 and tail[1]=="assets" and method in {"GET","POST"}:
                return store.board_asset(token,room,tail[0],tail[2],body if method=="POST" else None)
        if resource=="state" and not tail and method=="GET":return store.state(token,room)
        if resource=="members":
            if not tail and method=="GET":return store.members(token,room)
            if len(tail)==2 and method=="POST":
                if tail[1]!="role":exact_keys(body,set())
                return store.member_action(token,room,tail[0],tail[1],body)
        if resource=="presenter" and not tail and method=="POST":
            exact_keys(body,{"identity","expectedEpoch"})
            return store.presenter(token,room,body["identity"],body["expectedEpoch"])
        if resource=="invites" and not tail and method=="POST":
            exact_keys(body,set(),{"expiresIn"})
            return store.invite(token,room,body.get("expiresIn",900))
        if resource=="code" and not tail and method in {"GET","POST"}:
            exact_keys(body,set());reject(not query)
            return store.meeting_code(token,room,replace=method=="POST")
        if resource=="end" and not tail and method=="POST":
            exact_keys(body,set());return store.end_room(token,room)
        if resource=="leave" and not tail and method=="POST":
            exact_keys(body,set());return store.leave(token,room)
        if resource=="chat":
            if not tail and method=="GET":
                reject(set(query)<={"before","limit","query","afterRevision"})
                q=lambda k,d=None:query.get(k,[d])[0]
                return store.chat(token,room,int(q("before")) if q("before") else None,
                    int(q("limit",50)),q("query"),int(q("afterRevision")) if q("afterRevision") else None)
            if not tail and method=="POST":return store.send_message(token,room,body)
            if tail==["read"] and method=="POST":
                exact_keys(body,{"messageID"});return store.read_receipt(token,room,body["messageID"])
            if len(tail)==2 and method=="POST":
                if tail[1]=="delete":exact_keys(body,set())
                return store.message_action(token,room,tail[0],tail[1],body)
        if resource=="typing" and not tail:
            if method=="GET":return store.typing(token,room)
            if method=="POST":
                exact_keys(body,{"active"});return store.typing(token,room,body["active"])
        if resource=="shares":
            if not tail and method=="GET":return store.shares(token,room)
            if not tail and method=="POST":return store.publish_share(token,room,body)
            if len(tail)==1 and method=="DELETE":return store.delete_share(token,room,tail[0])
            if len(tail)>=2 and tail[1]=="notes":
                if len(tail)==2 and method=="GET":return store.notes(token,room,tail[0])
                if len(tail)==2 and method=="POST":return store.write_note(token,room,tail[0],body)
                if len(tail)==3 and method=="PATCH":return store.write_note(token,room,tail[0],body,tail[2])
        if resource=="cards" and not tail:
            if method=="GET":return store.cards(token,room)
            if method=="POST":return store.set_card(token,room,body)
        if resource=="study" and not tail and method=="POST":return store.study(token,room,body)
        if resource=="uploads":
            if not tail and method=="POST":return store.create_upload(token,room,body)
            if len(tail)==1 and method=="GET":return store.upload_status(token,room,tail[0])
            if len(tail)==1 and method=="DELETE":return store.cancel_upload(token,room,tail[0])
            if len(tail)==2 and method=="POST":
                if tail[1]=="chunks":return store.upload_chunk(token,room,tail[0],body)
                exact_keys(body,set())
                if tail[1]=="complete":return store.complete_upload(token,room,tail[0])
                if tail[1]=="retry":return store.retry_upload(token,room,tail[0])
        if resource=="files" and len(tail)==1 and method=="GET":
            self._download(*store.download(token,room,tail[0]));return None
        raise APIError(404,"not_found")

    def _join(self,enter):
        client=self._client()
        self.server.rate_limit("redeem:"+client,40)
        body=self._body(2048)
        exact_keys(body,{"code","displayName"})
        # Meeting codes are short. Whoever keeps guessing waits, even if the next guess is right.
        self.server.rate_limit("wrong:"+client,10,count=False)
        try:return enter(body["code"],body["displayName"])
        except APIError as error:
            if error.code=="meeting_not_found":self.server.rate_limit("wrong:"+client,10)
            raise

    def _account(self,method,action,query):
        accounts=self.server.accounts
        if (method,action)==("GET",""):
            return accounts.view(self.headers) if accounts else {"enabled":False,"signedIn":False,"canHost":False}
        reject(accounts is not None,404,"not_found")
        if method=="GET" and action in {"/login","/callback"}:
            self.server.rate_limit("login:"+self._client(),240)
            location,cookies=accounts.start() if action=="/login" else accounts.finish(query,self.headers)
            self.send_response(303)
            self.send_header("Location",location)
            self._cookies(cookies)
            return None
        # The cookie travels by itself, so a page on another site must not be able to use it.
        reject(method=="POST" and action in {"/logout","/rooms","/join"} and not query,404,"not_found")
        reject(self._origin() is not None,403,"origin_required")
        if action=="/join":
            return self._join(lambda code,name:accounts.join(self.headers,code,name))
        body=self._body(2048)
        if action=="/rooms":
            self.server.rate_limit("redeem:"+self._client(),40)
            return accounts.open_room(self.headers,body)
        exact_keys(body,set())
        self.send_response(204)
        self._cookies(accounts.logout(self.headers))
        return None

    def _cookies(self,cookies):
        self._security_headers()
        for cookie in cookies:self.send_header("Set-Cookie",cookie)
        self.send_header("Content-Length","0")
        self.end_headers()

    def _download(self,path,info):
        start,end=0,info["size"]-1
        status=200
        requested=self.headers.get("Range")
        if requested:
            match=re.fullmatch(r"bytes=(\d+)-(\d*)",requested)
            reject(match is not None,416,"invalid_range")
            start=int(match.group(1));end=int(match.group(2)) if match.group(2) else end
            reject(0<=start<=end<info["size"],416,"invalid_range");status=206
        self.send_response(status)
        self._security_headers()
        self.send_header("Content-Type",info["mimeType"])
        self.send_header("Content-Security-Policy","sandbox; default-src 'none'")
        self.send_header("Content-Disposition","attachment; filename*=UTF-8''"+quote(info["filename"],safe=""))
        self.send_header("Content-Length",str(end-start+1))
        self.send_header("Accept-Ranges","bytes")
        self.send_header("X-Content-SHA256",info["sha256"])
        if status==206:self.send_header("Content-Range",f"bytes {start}-{end}/{info['size']}")
        self.end_headers()
        if self.command=="HEAD":return
        with path.open("rb") as f:
            f.seek(start);remaining=end-start+1
            while remaining:
                chunk=f.read(min(65536,remaining))
                if not chunk:break
                self.wfile.write(chunk);remaining-=len(chunk)

    def _execute(self):
        try:
            identity=self.headers.get("Authorization") or read_cookie(self.headers,SESSION)
            key=hashlib.sha256(identity.encode()).digest() if identity else None
            self.server.claim_worker(self.connection,self.client_address[0],key)
            if self.command=="GET" and self.path.startswith(("/internal/nats/","/internal/media/")):
                return pnm.channel(self,self.server.store)
            result=self._route()
            if result is not None:self.reply(200,result)
        except APIError as exc:
            code="service_unavailable" if exc.code in {"room_storage_limit","board_log_limit"} else exc.code
            self.reply(exc.status,{"error":code})
        except (ValueError,TypeError,UnicodeError,KeyError,OverflowError):
            self.reply(400,{"error":"invalid_request"})
        except (BrokenPipeError,ConnectionResetError):
            pass
        except Exception:
            self.reply(503,{"error":"service_unavailable"})

    def do_GET(self):self._execute()
    def do_HEAD(self):self._execute()
    def do_POST(self):self._execute()
    def do_PATCH(self):self._execute()
    def do_DELETE(self):self._execute()
    def do_OPTIONS(self):
        try:
            self._origin()
            self.send_response(204)
            self._security_headers()
            self.send_header("Access-Control-Allow-Methods","GET, HEAD, POST, PATCH, DELETE, OPTIONS")
            self.send_header("Access-Control-Allow-Headers","Authorization, Content-Type, Range")
            self.send_header("Content-Length","0")
            self.end_headers()
        except APIError as exc:self.reply(exc.status,{"error":exc.code})

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--db",required=True)
    sub=parser.add_subparsers(dest="action",required=True)
    serve=sub.add_parser("serve")
    serve.add_argument("--config",required=True)
    serve.add_argument("--storage",required=True)
    serve.add_argument("--port",type=int,default=18487)
    issue=sub.add_parser("issue-owner")
    issue.add_argument("--output",required=True,help="new protected file, or - to print")
    issue.add_argument("--hours",type=float,help="how long the code stays valid, up to 72; the default is 15 minutes")
    cleanup=sub.add_parser("cleanup")
    cleanup.add_argument("--config",required=True)
    cleanup.add_argument("--storage",required=True)
    args=parser.parse_args()
    os.umask(0o077)
    if args.action=="issue-owner":
        reject(args.hours is None or 0<args.hours<=72)
        later=0 if args.hours is None else int(args.hours*3600)-authority.INVITE_TTL
        clock=lambda:int(time.time())+later
        if args.output=="-":
            with authority.connect(args.db) as db:print(authority.issue_owner(db,clock))
            return
        output=pathlib.Path(args.output)
        fd=os.open(output,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
        with os.fdopen(fd,"w") as stream, authority.connect(args.db) as db:
            stream.write(authority.issue_owner(db,clock)+"\n")
        print("Owner ticket written to protected file.")
        return
    settings=json.loads(pathlib.Path(args.config).read_text())
    if args.action=="cleanup":
        result=Store(args.db,args.storage,settings).cleanup()
        print(compact(result));return
    server=Server(("127.0.0.1",args.port),settings,args.db,args.storage)
    try:server.serve_forever()
    finally:server.server_close()
if __name__=="__main__":main()
