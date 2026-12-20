import base64
import hashlib
import uuid
from concurrent.futures import ThreadPoolExecutor
from test_meetings_server import Fixture, APIError, Store, SETTINGS


class BoardTests(Fixture):
    def setUp(self):
        super().setUp()
        self.bid = str(uuid.uuid4())
        self.doc = dict(schemaVersion=1,id=self.bid,ownerID=self.host["identity"],
                        accountID=self.host["identity"],workspaceID=self.room,
                        revision=0,elements=[],extensions={})
        self.store.board_share(self.ht,self.room,self.bid,{"document":self.doc})

    def edit(self,revision=0):
        return dict(boardID=self.bid,operationID=str(uuid.uuid4()),expectedRevision=revision,
                    upsert=[dict(id="title",kind="text",x=0,y=0,width=.2,height=.3,rotation=0,
                                 properties={"text":"בְּרֵאשִׁית One"},extensions={"future":{"v":3}})],
                    remove=[])

    def test_durable_late_join_and_replay(self):
        op = self.edit()
        ack = self.store.board_commit(self.ht,self.room,self.bid,op)
        self.assertEqual(ack,self.store.board_commit(self.ht,self.room,self.bid,op))
        restarted = Store(self.store.db_path,self.store.storage,SETTINGS,self.store.clock)
        late = self.guest()["sessionToken"]
        self.assertEqual(restarted.board_list(late,self.room)["boardIDs"],[self.bid])
        read = restarted.board_read(late,self.room,self.bid)
        self.assertFalse(read["canEdit"])
        self.assertEqual(read["document"]["elements"],op["upsert"])
        self.assertEqual(read["document"]["revision"],1)
        op["upsert"][0]["x"] = 1
        self.denied("idempotency_conflict",self.store.board_commit,self.ht,self.room,self.bid,op)
        self.denied("board_conflict",self.store.board_commit,self.ht,self.room,self.bid,self.edit())

    def test_concurrent_presenter_and_revoke(self):
        guest = self.guest()
        token = guest["sessionToken"]
        self.denied("board_read_only",self.store.board_commit,token,self.room,self.bid,self.edit())
        self.store.presenter(self.ht,self.room,guest["identity"],"1")
        def write(t):
            try:return self.store.board_commit(t,self.room,self.bid,self.edit())["revision"]
            except APIError as e:return e.code
        with ThreadPoolExecutor(2) as pool:
            self.assertCountEqual(pool.map(write,[self.ht,token]),[1,"board_conflict"])
        self.store.presenter(self.ht,self.room,self.host["identity"],"2")
        self.denied("board_read_only",self.store.board_commit,token,self.room,self.bid,self.edit(1))
        self.store.leave(token,self.room)
        with self.assertRaises(APIError):self.store.board_read(token,self.room,self.bid)

    def test_scope_invalid_and_atomic(self):
        other = self.make_host()
        self.denied("room_forbidden",self.store.board_read,other["sessionToken"],self.room,self.bid)
        self.denied("board_scope",self.store.board_share,self.ht,self.room,self.bid,
                    {"document":dict(self.doc,workspaceID="foreign")})
        op = self.edit()
        op["upsert"].append(dict(op["upsert"][0],id="bad",width=-1))
        self.denied("invalid_request",self.store.board_commit,self.ht,self.room,self.bid,op)
        self.assertEqual(self.store.board_read(self.ht,self.room,self.bid)["document"],self.doc)

    def test_image_hash_and_access(self):
        raw = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAACgAAAAeCAIAAADRv8uKAAAARklEQVR4nO3QQREAIBDDwKMCcIoQXPOlBtJPY2BnsvY9k0gRdQqDicT+CmOJo7zCWOIorzCWOMorjCWO8gpjiaO8wlix1Q8c0wFAtJ8HdgAAAABJRU5ErkJggg==")
        digest = hashlib.sha256(raw).hexdigest()
        body = dict(hash=digest,mimeType="image/png",data=base64.b64encode(raw).decode())
        self.denied("content_hash_mismatch",self.store.board_asset,self.ht,self.room,self.bid,digest,
                    dict(body,data=body["data"][:8]))
        self.store.board_asset(self.ht,self.room,self.bid,digest,body)
        token = self.guest()["sessionToken"]
        self.assertEqual(self.store.board_asset(token,self.room,self.bid,digest),body)
        self.denied("board_read_only",self.store.board_asset,token,self.room,self.bid,digest,body)
        op = self.edit()
        op["upsert"][0].update(kind="image",properties={"assetHash":digest})
        self.store.board_commit(self.ht,self.room,self.bid,op)
