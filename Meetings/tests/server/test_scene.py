import copy
import json
from pathlib import Path
import uuid
from concurrent.futures import ThreadPoolExecutor
from test_meetings_server import Fixture, APIError, Store, SETTINGS


class SceneTests(Fixture):
    def setUp(self):
        super().setUp()
        self.doc = json.loads(Path(__file__).with_name("mavoy.json").read_text(encoding="utf8"))
        self.bid = self.doc["id"]
        self.doc.update(workspaceID=self.room, ownerID=self.host["identity"], accountID=self.host["identity"])
        self.store.board_share(self.ht, self.room, self.bid, {"document":self.doc})

    def edit(self, rev=0):
        item = copy.deepcopy(self.doc["elements"][-1])
        item["properties"]["node"]["position"][0] = 1 + rev
        return dict(boardID=self.bid, operationID=str(uuid.uuid4()), expectedRevision=rev,
                    upsert=[item], remove=[])

    def test_race_revoke_replay_restart(self):
        guest = self.guest()
        token = guest["sessionToken"]
        self.assertEqual(self.store.board_list(token,self.room),{"boardIDs":[],"sceneIDs":[self.bid]})
        self.denied("board_read_only",self.store.board_commit,token,self.room,self.bid,self.edit())
        self.store.presenter(self.ht,self.room,guest["identity"],"1")
        def write(t):
            op = self.edit()
            try:
                ack = self.store.board_commit(t,self.room,self.bid,op)
                self.assertEqual(ack,self.store.board_commit(t,self.room,self.bid,op))
                return ack["revision"]
            except APIError as error:
                return error.code
        with ThreadPoolExecutor(2) as pool:
            self.assertCountEqual(pool.map(write,[self.ht,token]),[1,"board_conflict"])
        self.store.presenter(self.ht,self.room,self.host["identity"],"2")
        self.denied("board_read_only",self.store.board_commit,token,self.room,self.bid,self.edit(1))
        restarted = Store(self.store.db_path,self.store.storage,SETTINGS,self.store.clock)
        late = self.guest()["sessionToken"]
        self.assertEqual(restarted.board_read(late,self.room,self.bid)["document"]["revision"],1)
        self.assertEqual(len(restarted.board_delta(late,self.room,self.bid,0)["changes"]),1)
        self.store.leave(token,self.room)
        with self.assertRaises(APIError): restarted.board_read(token,self.room,self.bid)

    def test_corrupt_edits_atomic(self):
        op = self.edit()
        op["upsert"][0]["extensions"] = {"untrusted":{"sessionToken":"synthetic"}}
        self.denied("invalid_request",self.store.board_commit,self.ht,self.room,self.bid,op)
        self.denied("board_conflict",self.store.board_share,self.ht,self.room,self.bid,
                    {"document":dict(self.doc,elements=[])})
        for fields in ({"parentID":"marker"},{"rotation":[0]*4},{"size":[0,1,2]},
                       {"assetHash":"file:///etc"},{"kind":"script"},{"indices":[0,1,2]}):
            op = self.edit()
            op["upsert"][0]["properties"]["node"].update(fields)
            self.denied("invalid_request",self.store.board_commit,self.ht,self.room,self.bid,op)
        self.denied("invalid_request",self.store.board_commit,self.ht,self.room,self.bid,
                    dict(self.edit(),remove=["scene"]))
        self.assertEqual(self.store.board_read(self.ht,self.room,self.bid)["document"],self.doc)

    def test_end_room_preserves_scene_read_only(self):
        self.store.board_commit(self.ht,self.room,self.bid,self.edit())
        self.store.end_room(self.ht,self.room)
        restart = Store(self.store.db_path,self.store.storage,SETTINGS,self.store.clock)
        shared = restart.board_read(self.ht,self.room,self.bid)
        self.assertFalse(shared["canEdit"])
        self.assertEqual(shared["document"]["revision"],1)
        with self.assertRaises(APIError):
            restart.board_commit(self.ht,self.room,self.bid,self.edit(1))
