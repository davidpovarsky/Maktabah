"""Isolated SQLite+blob snapshot/restore acceptance; no active service access.

Only synthetic fixture state under TemporaryDirectory is used. The writer is
quiesced for the matching database/blob snapshot. This is not a production
backup, archive-provider validation, or restoration of current identity grants.
"""
import base64
import contextlib
import hashlib
import json
import pathlib
import shutil
import sqlite3
import stat
import tempfile
import time
import unittest

import test_meetings_server as fixtures


class BackupRestoreTests(fixtures.Fixture):
    evidence = {}

    def tree_bytes(self):
        return sum(p.stat().st_size for p in self.base.rglob("*") if p.is_file())

    def bounded(self):
        size = self.tree_bytes()
        self.evidence["peakObservedFixtureBytes"] = max(
            size, self.evidence.get("peakObservedFixtureBytes", 0))
        self.assertLess(size, 1024 * 1024, "The entire isolated fixture must remain below 1 MiB")

    def tearDown(self):
        owned_root = self.base
        super().tearDown()
        type(self).evidence["fixtureRemoved"] = not owned_root.exists()

    @staticmethod
    def schema_hash(db):
        rows = db.execute(
            "SELECT type,name,tbl_name,sql FROM sqlite_master ORDER BY type,name"
        ).fetchall()
        return hashlib.sha256(json.dumps(rows, separators=(",", ":")).encode()).hexdigest()

    def test_isolated_wal_snapshot_restore_preserves_state_files_and_expiry(self):
        type(self).evidence = {
            "scope": "quiesced synthetic SQLite WAL + matching filesystem blobs",
            "activeBrokerAccess": False, "networkPortsUsed": False,
            "productionBackup": False, "postSnapshotRevocationRecovery": False,
            "fixtureBudgetBytes": 1024 * 1024,
        }
        self.assertTrue(self.base.resolve().is_relative_to(pathlib.Path(tempfile.gettempdir()).resolve()))
        self.assertEqual(self.store.db_path.parent, self.base)
        self.assertEqual(self.store.storage.parent, self.base)
        original_time = self.time
        guest_a, guest_b = self.guest(), self.guest()
        waiting = self.guest(admit=False)
        other_room = self.make_host()
        token_a, token_b = guest_a["sessionToken"], guest_b["sessionToken"]

        share = self.share()
        event = self.event(share)
        self.store.study(self.ht, self.room, event)
        self.message(text="Public snapshot fixture")
        private = self.message(token=token_a, recipientIdentity=guest_b["identity"],
                               text="Private snapshot fixture")
        self.store.write_note(self.ht, self.room, share["id"], {"text": "Selected source note"})

        complete, complete_data = self.upload(data=b"selected snapshot file\n" * 24)
        self.fill(complete, complete_data)
        self.publish_file(complete, complete_data)
        partial, partial_data = self.upload(data=b"resumable snapshot file\n" * 16)
        split = len(partial_data) // 2
        self.store.upload_chunk(self.ht, self.room, partial["id"],
            {"offset": 0, "bytesBase64": base64.b64encode(partial_data[:split]).decode()})
        expiring, expiring_data = self.upload(data=b"short-lived selected fixture", expiresIn=60)
        self.fill(expiring, expiring_data)
        self.publish_file(expiring, expiring_data)
        expiring_invite = self.store.invite(self.ht, self.room, expires_in=60)["inviteCode"]
        self.bounded()

        # Keep one owned connection open, so the last commit remains in WAL.
        # No HTTP server, worker or competing writer exists in this fixture.
        source = sqlite3.connect(self.store.db_path, isolation_level=None)
        snapshot = self.base / "snapshot"
        snapshot.mkdir(mode=0o700)
        snapshot_db = snapshot / "state.sqlite3"
        snapshot_files = snapshot / "files"
        before_backup = time.monotonic()
        try:
            self.assertEqual(source.execute("PRAGMA journal_mode").fetchone()[0], "wal")
            source.execute("PRAGMA wal_autocheckpoint=0")
            marker = self.message(text="Committed in WAL before snapshot")
            wal = pathlib.Path(str(self.store.db_path) + "-wal")
            self.assertTrue(wal.is_file())
            self.assertGreater(wal.stat().st_size, 0)
            self.evidence["walBytesAtSnapshot"] = wal.stat().st_size
            before = {
                "state": self.store.state(self.ht, self.room),
                "members": self.store.members(self.ht, self.room),
                "hostChat": self.store.chat(self.ht, self.room),
                "guestAChat": self.store.chat(token_a, self.room),
                "guestBChat": self.store.chat(token_b, self.room),
                "notes": self.store.notes(self.ht, self.room, share["id"]),
                "partial": self.store.upload_status(self.ht, self.room, partial["id"]),
            }
            schema = self.schema_hash(source)
            with contextlib.closing(sqlite3.connect(snapshot_db)) as destination:
                snapshot_db.chmod(0o600)

                def bounded_backup(status, remaining, total):
                    if time.monotonic() - before_backup > 10:
                        raise RuntimeError("Bounded isolated SQLite snapshot deadline")

                backup_api_started = time.monotonic()
                source.backup(destination, pages=16, progress=bounded_backup, sleep=.001)
                self.evidence["sqliteBackupSeconds"] = round(time.monotonic() - backup_api_started, 6)
                self.assertEqual(destination.execute("PRAGMA integrity_check").fetchall(), [("ok",)])
                self.assertEqual(destination.execute("PRAGMA foreign_key_check").fetchall(), [])
                self.assertEqual(self.schema_hash(destination), schema)
            # Matching filesystem state is copied only while the owned writer is
            # quiesced. SQLite backup alone does not atomically snapshot blobs.
            shutil.copytree(self.store.storage, snapshot_files)
            rows = source.execute("SELECT id,size,sha256,received,state FROM m_uploads").fetchall()
            complete_verified = 0
            for upload_id, size, digest, received, state in rows:
                path = snapshot_files / (upload_id + ".part")
                self.assertFalse(path.is_symlink())
                self.assertEqual(path.stat().st_size, received)
                self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
                if state == "complete":
                    self.assertEqual(received, size)
                    self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), digest)
                    complete_verified += 1
            self.assertEqual(complete_verified, 2)
            self.assertEqual(stat.S_IMODE(snapshot.stat().st_mode), 0o700)
            self.assertEqual(stat.S_IMODE(snapshot_files.stat().st_mode), 0o700)
            self.assertEqual(stat.S_IMODE(snapshot_db.stat().st_mode), 0o600)
            self.bounded()
        finally:
            source.close()

        self.evidence["snapshotSeconds"] = round(time.monotonic() - before_backup, 6)
        self.evidence["snapshotDatabaseBytes"] = snapshot_db.stat().st_size
        self.evidence["snapshotDatabaseSHA256"] = hashlib.sha256(snapshot_db.read_bytes()).hexdigest()
        self.evidence["schemaSHA256"] = schema
        self.evidence["completeBlobsVerified"] = complete_verified
        self.evidence["partialBlobsVerified"] = 1

        original_db_hash = hashlib.sha256(self.store.db_path.read_bytes()).hexdigest()
        original_blob_hashes = {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                                for p in self.store.storage.iterdir()}
        snapshot_blob_hashes = {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                                for p in snapshot_files.iterdir()}
        restored_root = self.base / "restored"
        restored_root.mkdir(mode=0o700)
        restored_db = restored_root / "state.sqlite3"
        restored_files = restored_root / "files"
        restore_started = time.monotonic()
        shutil.copy2(snapshot_db, restored_db)
        shutil.copytree(snapshot_files, restored_files)
        self.assertEqual(hashlib.sha256(restored_db.read_bytes()).hexdigest(),
                         self.evidence["snapshotDatabaseSHA256"])
        restored = fixtures.Store(restored_db, restored_files, fixtures.SETTINGS, clock=lambda: self.time)
        self.assertEqual(restored.state(self.ht, self.room), before["state"])
        self.assertEqual(restored.members(self.ht, self.room), before["members"])
        self.assertEqual(restored.chat(self.ht, self.room), before["hostChat"])
        self.assertEqual(restored.chat(token_a, self.room), before["guestAChat"])
        self.assertEqual(restored.chat(token_b, self.room), before["guestBChat"])
        self.assertEqual(restored.notes(self.ht, self.room, share["id"]), before["notes"])
        self.assertEqual(restored.upload_status(self.ht, self.room, partial["id"]), before["partial"])
        self.assertTrue(any(x["id"] == marker["id"] for x in restored.chat(self.ht, self.room)["messages"]))
        self.assertFalse(any(x["id"] == private["id"] for x in restored.chat(self.ht, self.room)["messages"]))
        self.denied("room_forbidden", restored.chat, other_room["sessionToken"], self.room)
        self.denied("admission_required", restored.chat, waiting["sessionToken"], self.room)
        self.assertIsNone(restored.state(waiting["sessionToken"], self.room)["study"])
        path, info = restored.download(token_a, self.room, complete["id"])
        self.assertEqual(path.read_bytes(), complete_data)
        self.assertEqual(info["sha256"], hashlib.sha256(complete_data).hexdigest())
        self.evidence["restoreAndStateVerificationSeconds"] = round(time.monotonic() - restore_started, 6)
        self.bounded()

        # A partial transfer resumes at the recorded byte offset in restored
        # storage; the snapshot and original source remain untouched.
        resumed = restored.upload_chunk(self.ht, self.room, partial["id"],
            {"offset": split, "bytesBase64": base64.b64encode(partial_data[split:]).decode()})
        self.assertEqual(resumed["received"], len(partial_data))
        restored.complete_upload(self.ht, self.room, partial["id"])
        self.assertEqual((restored_files / (partial["id"] + ".part")).read_bytes(), partial_data)
        self.denied("file_not_shared", restored.download, token_a, self.room, partial["id"])
        self.assertEqual((snapshot_files / (partial["id"] + ".part")).stat().st_size, split)
        self.assertEqual((self.store.storage / (partial["id"] + ".part")).stat().st_size, split)

        # Integrity is still enforced after restore. Corrupt only the disposable
        # restored fixture, observe refusal, then restore its selected bytes.
        path.write_bytes(b"x" * len(complete_data))
        self.denied("content_hash_mismatch", restored.download, token_a, self.room, complete["id"])
        path.write_bytes(complete_data)
        self.assertEqual(restored.download(token_a, self.room, complete["id"])[0].read_bytes(), complete_data)

        # A restored snapshot must use the current clock, not its capture time.
        self.time = original_time + 61
        self.denied("invalid_or_expired_invitation", restored.redeem,
                    expiring_invite, "guest", "Expired snapshot fixture")
        self.denied("file_unavailable", restored.download, token_a, self.room, expiring["id"])
        cleaned = restored.cleanup()
        self.assertEqual(cleaned["removedFiles"], 1)
        self.assertFalse((restored_files / (expiring["id"] + ".part")).exists())
        self.assertTrue((snapshot_files / (expiring["id"] + ".part")).exists())
        self.assertTrue((self.store.storage / (expiring["id"] + ".part")).exists())

        self.time = original_time + self.store.room_ttl + 1
        restored.cleanup()
        self.denied("session_expired", restored.chat, self.ht, self.room)
        with restored.db() as db:
            self.assertEqual(db.execute("SELECT count(*) FROM m_sessions").fetchone()[0], 0)
            self.assertEqual(db.execute("SELECT count(*) FROM codes").fetchone()[0], 0)
            self.assertEqual(db.execute("SELECT count(*) FROM m_messages").fetchone()[0], 0)
            self.assertEqual(db.execute("SELECT count(*) FROM m_shares").fetchone()[0], 0)
            self.assertEqual(db.execute("PRAGMA integrity_check").fetchall()[0][0], "ok")
            self.assertEqual(db.execute("PRAGMA foreign_key_check").fetchall(), [])
        self.assertEqual(list(restored_files.iterdir()), [])
        self.assertEqual(hashlib.sha256(snapshot_db.read_bytes()).hexdigest(),
                         self.evidence["snapshotDatabaseSHA256"])
        self.assertEqual(hashlib.sha256(self.store.db_path.read_bytes()).hexdigest(), original_db_hash)
        self.assertEqual({p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                          for p in self.store.storage.iterdir()}, original_blob_hashes)
        self.assertEqual({p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                          for p in snapshot_files.iterdir()}, snapshot_blob_hashes)
        self.bounded()
        self.evidence["checks"] = {
            "walCommitIncluded": True, "snapshotIntegrity": True, "foreignKeys": True,
            "schemaMatches": True, "databaseCopyHashMatches": True,
            "membershipAndPresenterSnapshot": True, "groupAndPrivateHistory": True,
            "crossRoomAndWaitingDenied": True, "notesPreserved": True,
            "selectedBlobHashesAndModes": True, "partialTransferResumed": True,
            "unselectedFileRemainsPrivate": True, "restoredCorruptionRefused": True,
            "expiredInviteAndFileRefused": True, "currentClockCleanup": True,
            "expiredSessionsAndHistoryCleared": True, "snapshotAndOriginalUnchanged": True,
        }


if __name__ == "__main__":
    unittest.main()
