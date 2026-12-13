"""Chosen-source revocation after an authorized share, entirely synthetic."""
import unittest
import test_meetings_server as fixtures


class ShareRevocationTests(fixtures.Fixture):
    def assert_hidden_and_room_preserved(self, guest, expected_sequence):
        for token in (self.ht, guest["sessionToken"]):
            state = self.store.state(token, self.room)
            session = self.store.session(token)
            self.assertIsNone(state["study"])
            self.assertIsNone(session["room"]["study"])
            self.assertEqual(state["studySequence"], expected_sequence)
            self.assertFalse(state["ended"])
            self.assertEqual(state["self"]["admission"], "admitted")

    def test_deleted_selected_source_is_hidden_without_ending_room_or_history(self):
        guest = self.guest()
        selected = self.share()
        self.store.study(self.ht, self.room, self.event(selected))
        message = self.message()
        self.assertIsNotNone(self.store.state(guest["sessionToken"], self.room)["study"])
        self.store.delete_share(self.ht, self.room, selected["id"])
        self.assert_hidden_and_room_preserved(guest, "1")
        self.assertEqual(self.store.chat(guest["sessionToken"], self.room)["messages"][0]["id"], message["id"])
        self.assertTrue(bool(self.store.media_token(guest["sessionToken"], self.room)["token"]))
        with self.store.db() as db:
            self.assertIsNotNone(db.execute("SELECT snapshot FROM m_rooms WHERE id=?", (self.room,)).fetchone()[0])

    def test_expired_selected_source_is_hidden_before_cleanup_runs(self):
        guest = self.guest()
        selected = self.share(expiresIn=60)
        self.store.study(self.ht, self.room, self.event(selected))
        self.time += 61
        # No cleanup worker or server request is needed for revocation visibility.
        self.assert_hidden_and_room_preserved(guest, "1")
        with self.store.db() as db:
            self.assertEqual(db.execute("SELECT deleted FROM m_shares WHERE id=?", (selected["id"],)).fetchone()[0], 0)

    def test_presenter_change_cannot_revive_revoked_source_and_new_selection_works(self):
        guest = self.guest()
        selected = self.share()
        self.store.study(self.ht, self.room, self.event(selected))
        self.store.delete_share(self.ht, self.room, selected["id"])
        granted = self.store.presenter(self.ht, self.room, guest["identity"], "1")
        self.assertIsNone(granted["study"])
        self.assertEqual(granted["presenterEpoch"], "2")
        self.assert_hidden_and_room_preserved(guest, "0")
        fresh = self.share(token=guest["sessionToken"], content="New explicitly selected fixture.")
        event = self.event(fresh, presenterID=guest["identity"], presenterEpoch="2", sequence="1")
        self.store.study(guest["sessionToken"], self.room, event)
        self.assertEqual(self.store.state(self.ht, self.room)["study"], event)
        self.assertEqual(self.store.session(guest["sessionToken"])["room"]["study"], event)


if __name__ == "__main__":
    unittest.main()
