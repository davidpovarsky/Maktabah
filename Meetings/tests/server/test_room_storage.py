import json
import uuid
from unittest.mock import patch
from concurrent.futures import ThreadPoolExecutor
from test_meetings_server import Fixture, SETTINGS, Store, APIError, pnm


class RoomStorage(Fixture):
    def setUp(self):
        super().setUp()
        self.sid = str(uuid.uuid4())
        self.path = self.base / "room-files"
        self.path.mkdir()
        settings = dict(SETTINGS, roomFiles=str(self.path), maxSiteBytes=220000,
                        pnm={"studyOrigin":SETTINGS["origins"][0]})
        self.store = Store(self.store.db_path,self.store.storage,settings,self.store.clock,lambda *_:None)
        self.bind(self.sid)

    def bind(self, sid):
        with patch.object(pnm,"request",side_effect=[{"room_info":{"sid":sid}},{"token":"t"*100}]):
            pnm.bootstrap(self.store,self.ht,self.room)

    def reserve(self, kind="chunk", size=110000):
        return pnm.reserve(self.store, self.room, kind, size)

    def test_concurrent_pending_survives_restart_and_counts_against_reader(self):
        def attempt(_):
            try:return self.reserve()
            except APIError as error:self.assertEqual(error.status,413)
        with ThreadPoolExecutor(2) as pool:
            self.assertEqual(list(pool.map(attempt,range(2))).count(None),1)
        self.store = Store(self.store.db_path,self.store.storage,self.store.settings,self.store.clock)
        self.denied("room_storage_limit",self.upload,b"z"*105000)
        self.denied("room_storage_limit",self.reserve)

    def test_partials_merged_copies_and_recreated_room_use_same_budget(self):
        receipt = self.reserve()
        folder = self.path/self.sid/"tmp"/"file"
        folder.mkdir(parents=True)
        (folder/"part1").write_bytes(b"x"*105000)
        pnm.settle(self.store,self.room,receipt)
        self.denied("room_storage_limit",self.reserve,"merge",1)
        self.bind(str(uuid.uuid4()))
        self.denied("room_storage_limit",self.reserve,"base64",105000)
        self.time+=86401
        self.store.cleanup()
        self.assertFalse((self.path/self.sid).exists())
        with self.store.db() as db:
            self.assertFalse(db.execute("SELECT 1 FROM m_pnm_pending").fetchall())

    def test_two_people_upload_while_a_file_is_merged(self):
        self.store.max_site = 10**6
        def pending(receipt):
            with self.store.db() as db:
                return db.execute("SELECT bytes FROM m_pnm_pending WHERE id=?",(receipt,)).fetchone()[0]
        chunk = self.reserve("chunk",50000)
        merge = self.reserve("merge",1)
        self.assertGreaterEqual(pending(merge),pending(chunk))
        before = pending(merge)
        late = self.reserve("chunk",60000)
        self.assertEqual(pending(merge),before+pending(late))
        for receipt in (chunk,late,merge):pnm.settle(self.store,self.room,receipt)
        # The copies count too: a part that no longer fits together with them is refused whole.
        self.store.max_site = 300000
        merge = self.reserve("merge",1)
        before = pending(merge)
        self.denied("room_storage_limit",self.reserve,"chunk",150000)
        self.assertEqual(pending(merge),before)

    def test_part_removed_while_measuring(self):
        import os
        folder = self.path/self.sid/"tmp"/"file"
        folder.mkdir(parents=True)
        (folder/"part1").write_bytes(b"x")
        (self.path/self.sid/"kept").write_bytes(b"x"*9000)
        receipt = self.reserve("chunk",1)
        scan = os.scandir
        class Listed:
            """Directory read before the provider deleted its parts."""
            def __init__(self,path):
                with scan(path) as entries:self.entries=list(entries)
                if path==folder:
                    (folder/"part1").unlink();folder.rmdir()
            def __enter__(self):return self
            def __iter__(self):return iter(self.entries)
            def __exit__(self,*_):pass
        with patch("os.scandir",Listed):pnm.settle(self.store,self.room,receipt)
        with self.store.db() as db:
            self.assertGreaterEqual(db.execute("SELECT bytes FROM m_pnm_folders").fetchone()[0],9000)
            self.assertFalse(db.execute("SELECT 1 FROM m_pnm_pending").fetchall())

    def test_many_tiny_files_are_charged(self):
        for i in range(60):
            try:receipt = self.reserve("base64",1)
            except APIError as error:
                self.assertEqual(error.status,413)
                break
            folder = self.path/self.sid
            folder.mkdir(exist_ok=True)
            (folder/str(i)).write_bytes(b"x")
            pnm.settle(self.store,self.room,receipt)
        else:self.fail("tiny files not charged")

    def test_no_sid_from_browser_and_no_reservation_after_end(self):
        with self.assertRaises(APIError):self.bind("../other")
        self.store.end_room(self.ht,self.room)
        with self.assertRaises(APIError):self.reserve()

    def test_floor_on_separate_volume(self):
        from types import SimpleNamespace
        with patch("shutil.disk_usage",side_effect=lambda p:SimpleNamespace(free=1 if p==self.path else 10**11)):
            self.denied("service_unavailable",self.reserve)

    def test_http_runtime_identity_and_reader_error(self):
        import jwt
        import threading
        from test_meetings_server import HTTPTests, Server
        config = self.store.settings
        config["pnm"].update(key="fixture",secret=uuid.uuid4().hex)
        self.server = Server(("127.0.0.1",0),config,self.store.db_path,self.store.storage,clock=self.store.clock)
        thread = threading.Thread(target=self.server.serve_forever,daemon=True)
        thread.start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        token = jwt.encode(dict(iss="fixture",sub=self.host["identity"],room_id=self.room,
                                user_id=self.host["identity"],exp=self.time+60),config["pnm"]["secret"])
        def post(value):
            return HTTPTests.request(self,"POST","/internal/pnm-storage",value,headers={"Authorization":token})
        self.assertEqual(post(dict(kind="chunk",size=42,room="other"))[0],400)
        status,_,body = post(dict(kind="chunk",size=182000))
        self.assertEqual(status,200)
        status,_,error = HTTPTests.request(self,"POST",f"/v2/rooms/{self.room}/chat",
                                          {"clientID":"id","text":"x"*7000},self.ht)
        self.assertEqual((status,json.loads(error)),(413,{"error":"service_unavailable"}))
        self.assertEqual(post(json.loads(body))[0],200)
        self.assertEqual(post(json.loads(body))[0],400)

    def test_interleaved_completions_do_not_strand_a_reservation(self):
        first,second = self.reserve(size=70000),self.reserve(size=70000)
        folder = self.path/self.sid
        folder.mkdir()
        for name in ("first","second"):
            (folder/name).write_bytes(b"x"*70000)
        pnm.settle(self.store,self.room,first)
        pnm.settle(self.store,self.room,second)
        with self.store.db() as db:
            self.assertEqual(db.execute("SELECT count(*) FROM m_pnm_pending").fetchone()[0],0)

    def test_late_write_after_expiry_is_swept_again(self):
        self.reserve(size=1)
        self.time += 86401
        self.store.cleanup()
        folder = self.path/self.sid
        folder.mkdir()
        (folder/"late").write_bytes(b"x")
        self.store.cleanup()
        self.assertFalse(folder.exists())
