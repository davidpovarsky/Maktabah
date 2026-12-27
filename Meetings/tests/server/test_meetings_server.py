"""Local authorization, durability and transfer tests; no public targets.

Fixtures are explicitly synthetic. Passing these tests is not physical-device,
public media, native Apple or production-issuer acceptance.
"""
import base64
import copy
import hashlib
import http.client
import json
import pathlib
import socket
import sys
import tempfile
import threading
import unittest
import uuid
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[2]/"server"))
from store import Store,APIError,validate_event,parse_event,compact
import upstream_broker as authority
from broker import Server
import pnm
from unittest.mock import patch

SETTINGS={"key":"unit-test-key","secret":"unit-test-secret-"*4,
          "url":"wss://rtc.example.invalid","mode":"private-staging",
          "origins":["https://meetings.example.invalid"]}
RIGHTS={"canShare":True,"canCopy":True,"license":"test-fixture"}
TEXT="קטע בדיקה מקומי — Testing only."
def anchor(content=TEXT):
    return {"contentEngineID":"test-fixture","bookID":"fixture-source","editionID":"fixture-edition",
            "sourceVersion":"1","contentHash":hashlib.sha256(content.encode()).hexdigest(),
            "locationID":"fixture-section","contentType":"text"}

class Fixture(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.base=pathlib.Path(self.temp.name)
        self.time=1_800_000_000
        self.calls=[]
        self.store=Store(self.base/"state.sqlite3",self.base/"files",SETTINGS,
                         clock=lambda:self.time,moderator=lambda *args:self.calls.append(args))
        self.host=self.make_host()
        self.room=self.host["roomID"]
        self.ht=self.host["sessionToken"]

    def tearDown(self):self.temp.cleanup()
    def owner(self):
        with self.store.db() as db:return authority.issue_owner(db,lambda:self.time)
    def make_host(self,**kwargs):return self.store.redeem(self.owner(),"host","מארח",**kwargs)
    def guest(self,admit=True,host=None):
        host=host or self.host
        code=self.store.invite(host["sessionToken"],host["roomID"])["inviteCode"]
        guest=self.store.redeem(code,"guest","אורח")
        if admit:self.store.member_action(host["sessionToken"],host["roomID"],guest["identity"],"admit",{})
        return guest
    def denied(self,code,call,*args,**kwargs):
        with self.assertRaises(APIError) as result:call(*args,**kwargs)
        self.assertEqual(result.exception.code,code)
    def share(self,token=None,content=TEXT,**kwargs):
        body={"clientID":str(uuid.uuid4()),"title":"מקור בדיקה","anchor":anchor(content),
              "rights":RIGHTS,"text":content}
        body.update(kwargs)
        return self.store.publish_share(token or self.ht,self.room,body)
    def event(self,share,**kwargs):
        event={"protocolVersion":2,"eventID":str(uuid.uuid4()),"roomID":self.room,
               "presenterID":self.host["identity"],"presenterEpoch":"1","sequence":"1",
               "kind":"anchor","anchor":share["anchor"]}
        event.update(kwargs)
        return {"event":event,"shareID":share["id"]}
    def message(self,token=None,**kwargs):
        body={"clientID":str(uuid.uuid4()),"text":"שלום"}
        body.update(kwargs)
        return self.store.send_message(token or self.ht,self.room,body)
    def upload(self,data=b"local test file",**kwargs):
        body={"clientID":str(uuid.uuid4()),"filename":"test.txt","mimeType":"text/plain",
              "size":len(data),"sha256":hashlib.sha256(data).hexdigest(),"rights":RIGHTS}
        body.update(kwargs)
        result=self.store.create_upload(self.ht,self.room,body)
        return result,data
    def fill(self,upload,data):
        self.store.upload_chunk(self.ht,self.room,upload["id"],{"offset":0,"bytesBase64":base64.b64encode(data).decode()})
        return self.store.complete_upload(self.ht,self.room,upload["id"])
    def publish_file(self,upload,data):
        a=anchor()
        a.update({"contentHash":hashlib.sha256(data).hexdigest(),"contentType":"document","fileID":upload["id"]})
        return self.store.publish_share(self.ht,self.room,{"clientID":str(uuid.uuid4()),"title":"קובץ",
                     "anchor":a,"rights":RIGHTS,"fileID":upload["id"]})

class StoreTests(Fixture):
    def test_pristine_authority_hash(self):
        digest=hashlib.sha256(pathlib.Path(authority.__file__).read_bytes()).hexdigest()
        self.assertEqual(digest,"0fd5faa7b52791f1f00ec39a3ca5464c43a8b45012fef0b8632ebeb956c98f55")

    def test_production_startup_fails_closed(self):
        with self.assertRaises(APIError) as error:
            Store(self.base/"other.db",self.base/"other",{**SETTINGS,"mode":"production"})
        self.assertEqual(error.exception.code,"canonical_issuer_not_configured")

    def test_waiting_has_no_media_token_or_shared_content(self):
        share=self.share();self.store.study(self.ht,self.room,self.event(share))
        guest=self.guest(admit=False);token=guest["sessionToken"]
        self.assertIsNone(guest["token"])
        self.assertIsNone(self.store.session(token)["room"]["study"])
        self.assertIsNone(self.store.state(token,self.room)["study"])
        for fn in [self.store.chat,self.store.shares]:
            self.denied("admission_required",fn,token,self.room)
        self.denied("admission_required",self.store.media_token,token)
        self.store.member_action(self.ht,self.room,guest["identity"],"admit",{})
        self.assertTrue(self.store.media_token(token)["token"])

    def test_original_identity_and_token_grants_remain_authoritative(self):
        guest=self.guest()
        grant=self.store.media_token(guest["sessionToken"])
        body=grant["token"].split(".")[1]
        claims=json.loads(base64.urlsafe_b64decode(body+"="*(-len(body)%4)))
        self.assertEqual(claims["sub"],guest["identity"])
        self.assertEqual(claims["video"]["room"],self.room)
        self.assertFalse(claims["video"]["roomAdmin"])
        self.assertFalse(claims["video"]["roomCreate"])

    def test_single_use_invitation_and_parallel_redemption(self):
        code=self.owner()
        def attempt(_):
            try:self.store.redeem(code,"host","host");return "ok"
            except APIError:return "refused"
        with ThreadPoolExecutor(max_workers=2) as pool:results=list(pool.map(attempt,range(2)))
        self.assertCountEqual(results,["ok","refused"])

    def test_legacy_grant_stays_small_and_open(self):
        host=self.make_host(legacy=True)
        self.assertLess(len(json.dumps(host).encode()),8192)
        guest=self.store.redeem(host["inviteCode"],"guest",legacy=True)
        self.assertEqual(guest["admission"],"admitted")
        self.assertTrue(guest["token"])
        self.assertIsNone(guest["inviteCode"])

    def test_legacy_cannot_bypass_waiting(self):
        self.denied("client_upgrade_required",self.store.redeem,self.host["inviteCode"],"guest",legacy=True)
        guest=self.store.redeem(self.host["inviteCode"],"guest")
        self.assertEqual(guest["admission"],"waiting")

    def test_expired_invitation(self):
        code=self.store.invite(self.ht,self.room,60)["inviteCode"]
        self.time+=61
        self.denied("invalid_or_expired_invitation",self.store.redeem,code,"guest")

    def test_unknown_and_cross_room_sessions_rejected(self):
        self.denied("session_required",self.store.session,"not-a-session")
        other=self.make_host()
        self.denied("room_forbidden",self.store.chat,self.ht,other["roomID"])

    def test_cancel_waiting_revokes_session(self):
        guest=self.guest(admit=False)
        self.assertTrue(self.store.leave(guest["sessionToken"],self.room)["left"])
        self.denied("session_expired",self.store.session,guest["sessionToken"])

    def test_host_only_role_and_protected_host(self):
        g=self.guest()
        self.denied("moderator_required",self.store.member_action,g["sessionToken"],self.room,self.host["identity"],"role",{"role":"cohost"})
        self.denied("host_protected",self.store.member_action,self.ht,self.room,self.host["identity"],"remove",{})
        self.store.member_action(self.ht,self.room,g["identity"],"role",{"role":"cohost"})
        self.assertEqual(self.store.session(g["sessionToken"])["member"]["role"],"cohost")

    def test_presenter_transfer_rejects_stale_epoch(self):
        guest=self.guest();share=self.share();event=self.event(share)
        self.store.study(self.ht,self.room,event)
        state=self.store.presenter(self.ht,self.room,guest["identity"],"1")
        self.assertEqual(state["presenterEpoch"],"2")
        self.denied("presenter_epoch_conflict",self.store.presenter,self.ht,self.room,self.host["identity"],"1")
        self.denied("presenter_required",self.store.study,self.ht,self.room,self.event(share,sequence="2"))
        new=self.event(share,presenterID=guest["identity"],presenterEpoch="2")
        self.assertEqual(self.store.study(guest["sessionToken"],self.room,new),new)

    def test_study_replay_sequence_and_source_identity(self):
        share=self.share();event=self.event(share)
        self.assertEqual(self.store.study(self.ht,self.room,event),event)
        self.assertEqual(self.store.study(self.ht,self.room,event),event)
        self.denied("stale_study_event",self.store.study,self.ht,self.room,self.event(share,sequence="0"))
        modified=copy.deepcopy(event);modified["event"]["anchor"]["editionID"]="other"
        modified["event"]["eventID"]=str(uuid.uuid4());modified["event"]["sequence"]="2"
        self.denied("source_identity_mismatch",self.store.study,self.ht,self.room,modified)

    def test_study_strict_wire_validation(self):
        event=self.event(self.share())["event"]
        for field,value in [("sequence","01"),("sequence","18446744073709551616"),("protocolVersion",2.0)]:
            changed=copy.deepcopy(event);changed[field]=value
            with self.subTest(field=field,value=value):
                with self.assertRaises(APIError):validate_event(changed)
        changed=copy.deepcopy(event);changed["unselectedPrivateFile"]="not allowed"
        with self.assertRaises(APIError):validate_event(changed)

    def test_shared_text_integrity_and_explicit_rights(self):
        self.denied("content_hash_mismatch",self.share,text="different")
        self.denied("sharing_not_permitted",self.share,rights={**RIGHTS,"canShare":False})
        share=self.share()
        self.assertEqual(share["text"],TEXT)

    def test_restart_preserves_session_history_and_snapshot(self):
        share=self.share();event=self.event(share);self.store.study(self.ht,self.room,event);msg=self.message()
        restored=Store(self.base/"state.sqlite3",self.base/"files",SETTINGS,clock=lambda:self.time)
        self.assertEqual(restored.chat(self.ht,self.room)["messages"][0]["id"],msg["id"])
        self.assertEqual(restored.state(self.ht,self.room)["study"],event)
        with restored.db() as db:
            hashes=[r[0] for r in db.execute("SELECT hash FROM m_sessions")]
        self.assertNotIn(self.ht,hashes)

    def test_direct_message_isolation_in_history_search_and_actions(self):
        a,b=self.guest(),self.guest()
        msg=self.message(a["sessionToken"],recipientIdentity=b["identity"],text="private fixture")
        self.assertEqual(self.store.chat(self.ht,self.room,query="private")["messages"],[])
        self.assertEqual(self.store.chat(b["sessionToken"],self.room)["messages"][0]["id"],msg["id"])
        self.denied("message_not_found",self.store.message_action,self.ht,self.room,msg["id"],"delete",{})
        self.denied("reply_audience_mismatch",self.message,a["sessionToken"],replyTo=msg["id"],text="group quote")

    def test_chat_idempotency_and_conflict(self):
        cid=str(uuid.uuid4())
        first=self.message(clientID=cid)
        second=self.message(clientID=cid)
        self.assertEqual(first["id"],second["id"])
        self.denied("idempotency_conflict",self.message,clientID=cid,text="changed")

    def test_chat_revision_author_edit_delete_and_pins(self):
        guest=self.guest()
        msg=self.message(guest["sessionToken"])
        self.denied("author_required",self.store.message_action,self.ht,self.room,msg["id"],"edit",
                    {"text":"other","expectedRevision":msg["revision"]})
        changed=self.store.message_action(guest["sessionToken"],self.room,msg["id"],"edit",
                                         {"text":"edited","expectedRevision":msg["revision"]})
        self.denied("revision_conflict",self.store.message_action,guest["sessionToken"],self.room,msg["id"],"edit",
                    {"text":"old","expectedRevision":msg["revision"]})
        self.store.message_action(self.ht,self.room,msg["id"],"pin",{"pinned":True})
        self.store.message_action(guest["sessionToken"],self.room,msg["id"],"reaction",{"emoji":"👍","active":True})
        deleted=self.store.message_action(self.ht,self.room,msg["id"],"delete",{})
        self.assertTrue(deleted["deleted"]);self.assertFalse(deleted["pinned"])
        self.assertEqual(deleted["text"],"");self.assertEqual(deleted["reactions"],[])
        self.assertGreater(changed["revision"],msg["revision"])

    def test_chat_cursor_unread_and_reaction_retry(self):
        guest=self.guest()
        messages=[self.message(text=str(i)) for i in range(5)]
        page=self.store.chat(guest["sessionToken"],self.room,limit=2)
        self.assertEqual([x["text"] for x in page["messages"]],["3","4"])
        self.assertIsNotNone(page["nextCursor"]);self.assertEqual(page["unread"],5)
        older=self.store.chat(guest["sessionToken"],self.room,before=int(page["nextCursor"]),limit=2)
        self.assertEqual([x["text"] for x in older["messages"]],["1","2"])
        self.store.read_receipt(guest["sessionToken"],self.room,messages[-1]["id"])
        self.assertEqual(self.store.chat(guest["sessionToken"],self.room)["unread"],0)
        for _ in range(2):
            result=self.store.message_action(guest["sessionToken"],self.room,messages[-1]["id"],"reaction",{"emoji":"👍","active":True})
        self.assertEqual(len(result["reactions"][0]["identities"]),1)

    def test_typing_expires(self):
        guest=self.guest()
        self.store.typing(self.ht,self.room,True)
        self.assertEqual(self.store.typing(guest["sessionToken"],self.room)["identities"],[self.host["identity"]])
        self.time+=6
        self.assertEqual(self.store.typing(guest["sessionToken"],self.room)["identities"],[])

    def test_source_card_requires_visible_published_source(self):
        share=self.share()
        msg=self.message(source={"shareID":share["id"],"anchor":share["anchor"]})
        self.assertEqual(msg["source"]["shareID"],share["id"])
        self.store.delete_share(self.ht,self.room,share["id"])
        self.denied("shared_content_unavailable",self.message,source={"shareID":share["id"],"anchor":share["anchor"]})

    def test_upload_resume_retry_integrity_and_explicit_publish(self):
        upload,data=self.upload()
        chunk={"offset":0,"bytesBase64":base64.b64encode(data[:4]).decode()}
        first=self.store.upload_chunk(self.ht,self.room,upload["id"],chunk)
        duplicate=self.store.upload_chunk(self.ht,self.room,upload["id"],chunk)
        self.assertEqual(first["received"],duplicate["received"])
        self.denied("offset_conflict",self.store.upload_chunk,self.ht,self.room,upload["id"],
                    {"offset":6,"bytesBase64":base64.b64encode(data[6:]).decode()})
        self.store.upload_chunk(self.ht,self.room,upload["id"],{"offset":4,"bytesBase64":base64.b64encode(data[4:]).decode()})
        self.store.complete_upload(self.ht,self.room,upload["id"])
        self.denied("file_not_shared",self.store.download,self.ht,self.room,upload["id"])
        self.publish_file(upload,data)
        path,info=self.store.download(self.ht,self.room,upload["id"])
        self.assertEqual(path.read_bytes(),data);self.assertEqual(info["sha256"],hashlib.sha256(data).hexdigest())

    def test_upload_cancel_retry_and_cleanup(self):
        upload,data=self.upload(expiresIn=60)
        self.store.cancel_upload(self.ht,self.room,upload["id"])
        self.assertFalse((self.base/"files"/(upload["id"]+".part")).exists())
        self.store.retry_upload(self.ht,self.room,upload["id"])
        self.fill(upload,data);self.publish_file(upload,data)
        self.time+=61
        self.denied("file_unavailable",self.store.download,self.ht,self.room,upload["id"])
        self.store.cleanup()
        self.assertFalse((self.base/"files"/(upload["id"]+".part")).exists())

    def test_corrupt_file_cannot_complete_or_download(self):
        upload,data=self.upload()
        self.fill(upload,data);self.publish_file(upload,data)
        path=self.base/"files"/(upload["id"]+".part")
        path.write_bytes(b"x"*len(data))
        self.denied("content_hash_mismatch",self.store.complete_upload,self.ht,self.room,upload["id"])
        self.denied("content_hash_mismatch",self.store.download,self.ht,self.room,upload["id"])

    def test_upload_size_and_room_limits(self):
        self.denied("invalid_request",self.upload,size=self.store.max_file+1)
        self.store.max_room=20
        self.upload(b"x"*15)
        self.denied("room_storage_limit",self.upload,b"x"*10)

    def test_note_lost_response_retries(self):
        share=self.share()["id"]
        write=lambda body,*ids:self.store.write_note(self.ht,self.room,share,body,*ids)
        create={"text":"first","clientMutationID":"new-1"}
        note=write(create)
        self.assertEqual(note,write(create))
        self.denied("idempotency_conflict",write,dict(create,text="different"))
        edit={"text":"second","expectedVersion":1,"clientMutationID":"edit-1"}
        updated=write(edit,note["id"])
        self.assertEqual(updated,write(edit,note["id"]))
        self.assertEqual(updated,write(create))
        self.assertEqual(updated["version"],2)
        self.denied("idempotency_conflict",write,dict(edit,expectedVersion=2),note["id"])
        with self.store.db() as db:
            self.assertEqual(db.execute("SELECT COUNT(*) FROM m_events WHERE kind='note'").fetchone()[0],2)

    def test_shared_notes_do_not_mutate_source(self):
        guest=self.guest();share=self.share()
        note=self.store.write_note(self.ht,self.room,share["id"],{"text":"הערה"})
        self.denied("author_required",self.store.write_note,guest["sessionToken"],self.room,share["id"],
                    {"text":"changed","expectedVersion":1},note["id"])
        updated=self.store.write_note(self.ht,self.room,share["id"],{"text":"updated","expectedVersion":1},note["id"])
        self.assertEqual(updated["version"],2)
        self.denied("revision_conflict",self.store.write_note,self.ht,self.room,share["id"],
                    {"text":"old","expectedVersion":1},note["id"])
        self.assertEqual(self.store.shares(self.ht,self.room)["shares"][0]["text"],TEXT)

    def test_moderation_has_real_adapter_gate(self):
        guest=self.guest()
        self.store.moderator=None
        self.denied("media_moderation_unavailable",self.store.member_action,self.ht,self.room,guest["identity"],"remove",{})
        self.assertEqual(self.store.session(guest["sessionToken"])["member"]["admission"],"admitted")
        self.denied("media_moderation_unavailable",self.store.end_room,self.ht,self.room)
        self.store.moderator=lambda *args:self.calls.append(args)
        self.store.member_action(self.ht,self.room,guest["identity"],"remove",{})
        self.assertEqual(self.calls[-1],("remove",self.room,guest["identity"]))
        self.denied("session_expired",self.store.session,guest["sessionToken"])
        self.store.end_room(self.ht,self.room)
        self.assertEqual(self.calls[-1],("end",self.room,None))
        self.denied("room_ended",self.store.media_token,self.ht)

    def test_room_retention_cleans_history_and_files(self):
        self.message()
        upload,data=self.upload();self.fill(upload,data);self.publish_file(upload,data)
        self.time+=86401;self.store.cleanup()
        with self.store.db() as db:
            self.assertEqual(db.execute("SELECT count(*) FROM m_messages").fetchone()[0],0)
            self.assertEqual(db.execute("SELECT count(*) FROM m_sessions").fetchone()[0],0)
        self.assertFalse(list((self.base/"files").iterdir()))

    def test_waiting_roster_and_epoch_snapshot_are_scoped(self):
        a=self.guest();waiting=self.guest(admit=False)
        roster=self.store.members(waiting["sessionToken"],self.room)["members"]
        self.assertEqual([m["identity"] for m in roster],[waiting["identity"]])
        share=self.share();self.store.study(self.ht,self.room,self.event(share,sequence="10"))
        state=self.store.presenter(self.ht,self.room,a["identity"],"1")
        event=state["study"]["event"]
        self.assertEqual((event["presenterID"],event["presenterEpoch"],event["sequence"],event["kind"]),
                         (a["identity"],"2","0","snapshot"))
        self.assertEqual(event["anchor"],share["anchor"])

    def test_private_file_visibility_matches_chat_audience(self):
        a,b=self.guest(),self.guest()
        upload,data=self.upload();self.fill(upload,data)
        source=anchor();source.update({"fileID":upload["id"],"contentType":"document","contentHash":upload["sha256"]})
        share=self.store.publish_share(self.ht,self.room,{"clientID":str(uuid.uuid4()),"title":"Private fixture",
              "anchor":source,"rights":RIGHTS,"fileID":upload["id"],"recipientIdentity":a["identity"]})
        self.assertEqual(self.store.shares(b["sessionToken"],self.room)["shares"],[])
        self.denied("file_not_shared",self.store.download,b["sessionToken"],self.room,upload["id"])
        self.assertEqual(self.store.download(a["sessionToken"],self.room,upload["id"])[0].read_bytes(),data)
        self.denied("file_not_shared",self.message,attachments=[upload["id"]])
        msg=self.message(recipientIdentity=a["identity"],attachments=[upload["id"]])
        self.assertEqual(msg["attachments"],[upload["id"]])
        self.denied("shared_content_unavailable",self.store.study,self.ht,self.room,self.event(share))
        self.denied("shared_content_unavailable",self.store.notes,b["sessionToken"],self.room,share["id"])

    def test_excerpt_payload_hash_keeps_canonical_content_identity(self):
        source=anchor();source["contentHash"]=hashlib.sha256(b"entire licensed test document").hexdigest()
        share=self.share(anchor=source,payloadHash=hashlib.sha256(TEXT.encode()).hexdigest())
        self.assertEqual(share["anchor"]["contentHash"],source["contentHash"])
        self.assertNotEqual(share["payloadHash"],source["contentHash"])

class IdleCleanupTests(Fixture):
    def test_idle_server_removes_expired_content_without_a_request(self):
        self.message()
        upload,data=self.upload()
        self.fill(upload,data)
        self.time+=86401
        finished=threading.Event()
        with Server(("127.0.0.1",0),SETTINGS,self.base/"state.sqlite3",self.base/"files",
                    clock=lambda:self.time) as server:
            cleanup=server.store.cleanup
            def observed():
                cleanup()
                finished.set()
            server.store.cleanup=observed
            thread=threading.Thread(target=server.serve_forever,daemon=True)
            thread.start()
            try:
                self.assertTrue(finished.wait(5),"no idle cleanup")
            finally:
                server.shutdown()
                thread.join()
        with self.store.db() as db:
            self.assertEqual(db.execute("SELECT count(*) FROM m_messages").fetchone()[0],0)
        self.assertFalse((self.store.storage/(upload["id"]+".part")).exists())

class HTTPTests(Fixture):
    def setUp(self):
        super().setUp()
        self.server=Server(("127.0.0.1",0),SETTINGS,self.base/"state.sqlite3",self.base/"files",
                           clock=lambda:self.time,moderator=lambda *args:self.calls.append(args))
        self.thread=threading.Thread(target=self.server.serve_forever,daemon=True);self.thread.start()
    def tearDown(self):
        self.doCleanups()
        self.server.shutdown();self.server.server_close();self.thread.join();super().tearDown()
    def request(self,method,path,data=None,token=None,headers=None):
        c=http.client.HTTPConnection(*self.server.server_address,timeout=5)
        hs={"Origin":"https://meetings.example.invalid"}
        if token:hs["Authorization"]="Bearer "+token
        body=None
        if data is not None:
            body=compact(data).encode();hs["Content-Type"]="application/json"
        hs.update(headers or {})
        c.request(method,path,body=body,headers=hs)
        response=c.getresponse();raw=response.read();result=(response.status,dict(response.getheaders()),raw)
        c.close();return result

    def test_pnm_cookie_and_revocation(self):
        self.server.store.settings={**SETTINGS,"pnm":{"studyOrigin":SETTINGS["origins"][0]}}
        path=f"/v2/rooms/{self.room}/pnm"
        guest=self.guest(False)
        with patch.object(pnm,"request",return_value={"token":"x"*200}) as api:
            self.assertEqual(self.request("POST",path,{},guest["sessionToken"])[0],403)
            self.assertEqual(self.request("POST",path,{"is_admin":True},self.ht)[0],400)
            api.assert_not_called()
            self.store.member_action(self.ht,self.room,guest["identity"],"admit",{})
            status,headers,raw=self.request("POST",path,{},guest["sessionToken"])
            self.assertEqual((status,raw),(200,b'{"ok":true}'))
            self.assertIn("Secure; SameSite=Strict; Path=/pnm/; Max-Age=86400",headers["Set-Cookie"])
            user=api.call_args.args[2]["user_info"]
            self.assertEqual(user["user_id"],guest["identity"])
            self.assertFalse(user["is_admin"])
            self.assertEqual(api.call_args.args[2]["room_id"],self.room)
            pnm.authorize(self.store,"x"*200)
            self.store.member_action(self.ht,self.room,guest["identity"],"remove",{})
            self.denied("membership_revoked",pnm.authorize,self.store,"x"*200)
            self.assertEqual(self.request("POST",path,{},guest["sessionToken"])[0],401)

    def channels(self, people):
        """Exercise the real broker relay, replacing only the two provider sockets."""
        self.server.store.settings={**SETTINGS,"pnm":{"studyOrigin":SETTINGS["origins"][0]}}
        grants=[]
        for person in people:
            with patch.object(pnm,"request",return_value={"token":uuid.uuid4().hex}):
                value,_=pnm.bootstrap(self.server.store,person["sessionToken"],self.room)
            grants.append((value,self.store.media_token(person["sessionToken"])["token"]))

        connect=socket.create_connection
        def provider(address,*args,**kwargs):
            if address not in (("127.0.0.1",8222),("127.0.0.1",7880)):
                return connect(address,*args,**kwargs)
            relay,peer=socket.socketpair()
            self.addCleanup(peer.close)
            peer.sendall(b"HTTP/1.1 101 Switching Protocols\r\nConnection: Upgrade\r\n\r\n")
            return relay
        self.enterContext(patch.object(socket,"create_connection",provider))
        def open_channel(index,media=False,status=101):
            grant,token=grants[index]
            path="/internal/media/rtc?access_token="+token if media else "/internal/nats/"
            client=connect(self.server.server_address,timeout=8)
            self.addCleanup(client.close)
            client.sendall((f"GET {path} HTTP/1.1\r\nOrigin: {SETTINGS['origins'][0]}\r\n"
                            f"Upgrade: websocket\r\nX-Meeting-Grant: {grant}\r\n\r\n").encode())
            with client.makefile("rb") as response:
                self.assertEqual(int(response.readline().split()[1]),status)
                while response.readline() not in (b"\r\n",b""):
                    pass
            return client
        return open_channel

    def test_forty_people_poll_while_eighty_channels_stay_open(self):
        people=[self.host]+[self.guest() for _ in range(39)]
        open_channel=self.channels(people)
        clients=[]
        for index in range(40):
            clients.append((open_channel(index),open_channel(index,True)))
            if index%10==9:
                self.assertEqual(self.request("GET","/healthz")[0],200)

        start=threading.Barrier(41,timeout=15)
        def poll(person):
            start.wait()
            return self.request("GET","/v2/session",token=person["sessionToken"])[0]
        with ThreadPoolExecutor(40) as pool:
            polls=[pool.submit(poll,person) for person in people]
            start.wait()
            self.assertEqual(self.request("GET","/healthz")[0],200)
            self.assertEqual([p.result() for p in polls],[200]*40)
        self.time+=121
        for pair in clients:
            for client in pair:
                client.setblocking(False)
                with self.assertRaises(BlockingIOError):
                    client.recv(1)
        self.store.member_action(self.ht,self.room,people[-1]["identity"],"remove",{})
        for client in clients[-1]:
            client.settimeout(4)
            self.assertEqual(client.recv(1),b"")
        self.assertEqual(self.request("GET","/healthz")[0],200)

    def test_channel_limit_is_per_session(self):
        open_channel=self.channels([self.host,self.guest()])
        for i in range(4):
            open_channel(0,i%2)
        open_channel(0,status=429)
        open_channel(1)
        self.assertEqual(self.request("GET","/healthz")[0],200)

    def test_full_channel_pool_preserves_http_and_releases_on_disconnect(self):
        self.server.channel_limit=1
        open_channel=self.channels([self.host,self.guest()])
        first=open_channel(0)
        open_channel(1,status=503)
        self.assertEqual(self.request("GET","/healthz")[0],200)
        first.shutdown(socket.SHUT_WR)
        self.assertEqual(first.recv(1),b"")
        for _ in range(200):
            with self.server.worker_lock:
                if not self.server.channels:
                    break
            threading.Event().wait(.01)
        self.assertFalse(self.server.channels)
        open_channel(1)

    def test_direct_address_limits_leave_room_for_other_peers(self):
        for channel,limit in ((False,24),(True,88)):
            pool=self.server.channels if channel else self.server.requests
            pool.update({i:(i,"192.0.2.1") for i in range(limit)})
            try:
                with self.assertRaises(APIError) as refused:
                    self.server.claim_worker(object(),"192.0.2.1","another",channel=channel)
                self.assertEqual(refused.exception.status,429)
            finally:
                pool.clear()

    def test_poll_limit_is_per_session(self):
        guest=self.guest()
        occupied=threading.Barrier(9,timeout=10)
        release=threading.Event()
        session=self.server.store.session
        def hold(token):
            if token==self.ht and not occupied.broken and not ready.is_set():
                occupied.wait()
                release.wait(10)
            return session(token)
        ready=threading.Event()
        with patch.object(self.server.store,"session",hold),ThreadPoolExecutor(8) as pool:
            polls=[pool.submit(self.request,"GET","/v2/session",token=self.ht) for _ in range(8)]
            try:
                occupied.wait()
                ready.set()
                self.assertEqual(self.request("GET","/v2/session",token=self.ht)[0],429)
                self.assertEqual(self.request("GET","/v2/session",token=guest["sessionToken"])[0],200)
            finally:
                release.set()
            self.assertEqual([p.result()[0] for p in polls],[200]*8)

    def test_simultaneous_polls_wait_for_a_busy_request_slot(self):
        # Use a single worker to reproduce the final occupied slot of a busy room.
        self.server.slots=threading.BoundedSemaphore(1)
        busy=threading.Event()
        finish=threading.Event()
        cleanup=self.server.cleanup_if_due
        def slow_poll():
            busy.set()
            finish.wait(5)
            cleanup()
        with patch.object(self.server,"cleanup_if_due",slow_poll),ThreadPoolExecutor(2) as pool:
            first=pool.submit(self.request,"GET","/healthz")
            try:
                self.assertTrue(busy.wait(5))
                second=pool.submit(self.request,"GET","/healthz")
                with self.assertRaises(TimeoutError):
                    second.result(timeout=0.1)
            finally:
                finish.set()
            self.assertEqual(first.result()[0],200)
            self.assertEqual(second.result()[0],200)

    def test_a_stranger_cannot_use_up_everybody_s_attempts(self):
        def join(code,address):
            return self.request("POST","/v2/redeem",{"code":code,"role":"guest","displayName":"Test"},
                                headers={"X-Real-IP":address})[0]
        code=self.store.invite(self.ht,self.room)["inviteCode"]
        tries=[join(authority.fresh(),"198.51.100.9") for _ in range(41)]
        self.assertEqual(tries,[403]*40+[429])
        self.assertEqual(join(code,"203.0.113.5"),200)
        # The addresses of one IPv6 network count as one visitor.
        tries=[join(authority.fresh(),f"2001:db8::{i:x}") for i in range(41)]
        self.assertEqual(tries[-1],429)

    def test_invented_sessions_do_not_fill_the_counters(self):
        for _ in range(20):
            self.assertEqual(self.request("GET","/v2/session",token=authority.fresh())[0],401)
        self.assertEqual(self.server.rate_buckets,{})
        self.assertEqual(self.request("GET","/v2/session",token=self.ht)[0],200)

    def test_http_admission_and_session_flow(self):
        code=self.store.invite(self.ht,self.room)["inviteCode"]
        status,headers,raw=self.request("POST","/v2/redeem",{"code":code,"role":"guest","displayName":"Test"})
        self.assertEqual(status,200)
        grant=json.loads(raw);self.assertIsNone(grant["token"])
        self.assertEqual(self.request("POST","/v2/media-token",{},grant["sessionToken"])[0],403)
        path=f"/v2/rooms/{self.room}/members/{grant['identity']}/admit"
        self.assertEqual(self.request("POST",path,{},self.ht)[0],200)
        self.assertEqual(self.request("POST","/v2/media-token",{},grant["sessionToken"])[0],200)
        self.assertEqual(headers["Cache-Control"],"no-store")

    def test_http_origin_and_identity_inputs_rejected(self):
        self.assertEqual(self.request("GET","/v2/session",token=self.ht,headers={"Origin":"https://not-authorized.invalid"})[0],403)
        self.assertEqual(self.request("GET",f"/v2/rooms/{self.room}/chat")[0],401)
        code=self.owner()
        status,_,_=self.request("POST","/v2/redeem",{"code":code,"role":"host","displayName":"Name","identity":"asserted"})
        self.assertEqual(status,400)

    def test_http_file_range_is_authorized_and_exact(self):
        upload,data=self.upload(b"0123456789")
        self.fill(upload,data);self.publish_file(upload,data)
        path=f"/v2/rooms/{self.room}/files/{upload['id']}"
        status,headers,raw=self.request("GET",path,token=self.ht,headers={"Range":"bytes=2-5"})
        self.assertEqual(status,206);self.assertEqual(raw,b"2345")
        self.assertEqual(headers["Content-Range"],"bytes 2-5/10")
        self.assertEqual(self.request("GET",path)[0],401)
        status,headers,raw=self.request("HEAD",path,token=self.ht)
        self.assertEqual(status,200);self.assertEqual(raw,b"")

    def test_http_chat_and_notes_endpoints(self):
        path=f"/v2/rooms/{self.room}"
        status,_,raw=self.request("POST",path+"/chat",{"clientID":str(uuid.uuid4()),"text":"שלום"},self.ht)
        self.assertEqual(status,200);msg=json.loads(raw)
        status,_,_=self.request("POST",path+"/chat/"+msg["id"]+"/edit",
                               {"text":"updated","expectedRevision":msg["revision"]},self.ht)
        self.assertEqual(status,200)
        status,_,raw=self.request("GET",path+"/chat?limit=1",token=self.ht)
        self.assertEqual(json.loads(raw)["messages"][0]["text"],"updated")
        share=self.share()
        status,_,raw=self.request("POST",path+"/shares/"+share["id"]+"/notes",{"text":"note"},self.ht)
        self.assertEqual(status,200);note=json.loads(raw)
        self.assertEqual(self.request("PATCH",path+"/shares/"+share["id"]+"/notes/"+note["id"],
                                      {"text":"edit","expectedVersion":1},self.ht)[0],200)

class WireCompatibilityTests(unittest.TestCase):
    def test_shared_swift_typescript_vectors(self):
        fixture=pathlib.Path(__file__).resolve().parents[1]/"contracts/fixtures/vectors.json"
        data=json.loads(fixture.read_text())
        for item in data["vectors"]:
            with self.subTest(vector=item["name"]):
                try:
                    parse_event(item["json"])
                    actual=True
                except APIError:
                    actual=False
                self.assertEqual(actual,item["valid"],item["name"])

if __name__=="__main__":unittest.main()
