import base64
import hashlib
from concurrent.futures import ThreadPoolExecutor
from unittest.mock import patch

from test_meetings_server import APIError, Fixture, SETTINGS, Store
import test_board


class Limits(Fixture):
    def test_concurrent_site_reservations_across_rooms_and_retry(self):
        other = self.make_host()
        self.store.max_site = 100000
        def upload(host):
            try:
                data = b"x" * 75000
                result = self.store.create_upload(host["sessionToken"], host["roomID"], {
                    "clientID":"one", "filename":"one.txt", "size":len(data), "mimeType":"text/plain",
                    "rights":{"canShare":True,"canCopy":False,"license":"fixture"},
                    "sha256":hashlib.sha256(data).hexdigest()})
                return host, result
            except APIError as exc:
                self.assertEqual(exc.status, 413)
        with ThreadPoolExecutor(2) as pool:
            results = list(pool.map(upload, [self.host, other]))
        self.assertEqual(results.count(None), 1)
        self.assertEqual(len(list(self.store.storage.iterdir())), 1)
        host, item = next(x for x in results if x)
        args = host["sessionToken"], host["roomID"], item["id"]
        self.store.cancel_upload(*args)
        self.assertTrue(upload(other if host is self.host else self.host))
        self.denied("room_storage_limit", self.store.retry_upload, *args)

    def test_retained_utf8_manifest_and_note_survive_revocation_and_restart(self):
        share = self.share(content="א"*12000)
        self.store.write_note(self.ht,self.room,share["id"],{"text":"א"*8000})
        self.store.delete_share(self.ht,self.room,share["id"])
        self.store = Store(self.store.db_path,self.store.storage,dict(SETTINGS,maxSiteBytes=50000),self.store.clock)
        self.denied("room_storage_limit", self.message, text="x"*8000)
        self.time += 86401
        self.store.cleanup()
        host = self.make_host()
        self.room,self.ht = host["roomID"],host["sessionToken"]
        self.message(text="x"*8000)

    def test_room_total_includes_chat_and_small_cancelled_records(self):
        self.store.room_budget = 18000
        self.message(text="m"*7000)
        self.denied("room_storage_limit", self.share, content="x"*12000)
        with self.assertRaisesRegex(APIError,"room_storage_limit"):
            for _ in range(16):
                upload,_ = self.upload(b"a")
                self.store.cancel_upload(self.ht,self.room,upload["id"])

    def test_floor_rechecked_when_reserved_bytes_arrive(self):
        upload,data = self.upload()
        with patch("shutil.disk_usage") as space:
            space.return_value.free = 1
            self.denied("service_unavailable", self.fill, upload, data)
            self.denied("service_unavailable", self.share)
            self.denied("service_unavailable", self.upload)
            self.assertEqual(self.store.upload_status(self.ht,self.room,upload["id"])["received"],0)
            self.store.cancel_upload(self.ht,self.room,upload["id"])
        self.assertFalse(list(self.store.storage.iterdir()))

    def test_board_snapshot_log_and_asset_share_one_budget(self):
        self.bid = str(test_board.uuid.uuid4())
        doc = dict(schemaVersion=1,id=self.bid,ownerID=self.host["identity"],accountID=self.host["identity"],
                   workspaceID=self.room,revision=0,elements=[],extensions={})
        self.store.board_share(self.ht,self.room,self.bid,{"document":doc})
        self.store.max_site = 1
        self.denied("room_storage_limit",self.store.board_commit,self.ht,self.room,self.bid,
                    test_board.BoardTests.edit(self))
        data = b"\x89PNG\r\n\x1a\n"
        digest = hashlib.sha256(data).hexdigest()
        self.denied("room_storage_limit", self.store.board_asset,self.ht,self.room,self.bid,digest,
                    {"hash":digest,"mimeType":"image/png","data":base64.b64encode(data).decode()})
        self.assertEqual(self.store.board_read(self.ht,self.room,self.bid)["document"]["revision"],0)
        self.assertFalse(list(self.store.storage.iterdir()))

    def test_card_replacement_does_not_reset_upload_charge(self):
        self.store.max_site = 26000
        self.upload(b"x"*15000)
        for title in ("first", "next"):
            self.store.set_card(self.ht,self.room,{"items":[{"kind":"link","url":"https://example.org","title":title}]})
        self.denied("room_storage_limit",self.upload,b"x"*10000)
