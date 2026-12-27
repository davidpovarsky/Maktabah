"""One short code per meeting, used by everybody, instead of a one-time link per person."""
import json
import unittest
from unittest.mock import patch
import test_accounts
import test_meetings_server as fixtures
import pnm
import store as store_module


class MeetingCodeTests(fixtures.Fixture):
    def code(self):
        return self.store.meeting_code(self.ht, self.room)["meetingCode"]

    def test_one_code_serves_everybody_and_the_host_still_decides(self):
        code = self.code()
        self.assertRegex(code, r"^\d{3}-\d{3}-\d{3}-\d{3}$")
        guests = [self.store.join_meeting(code, name) for name in ("אורי", "נועה", "אורי")]
        self.assertEqual({g["roomID"] for g in guests}, {self.room})
        self.assertEqual(len({g["identity"] for g in guests}), 3)
        self.assertEqual([(g["admission"], g["role"], g["token"]) for g in guests], [("waiting", "participant", None)] * 3)
        self.assertEqual(self.code(), code)
        self.denied("moderator_required", self.store.meeting_code, self.guest()["sessionToken"], self.room)

    def test_a_replaced_code_and_a_closed_room_let_nobody_in(self):
        old = self.code()
        new = self.store.meeting_code(self.ht, self.room, replace=True)["meetingCode"]
        self.assertNotEqual(old, new)
        for wrong in (old, "", None, new.replace("-", ""), new + "\n", "١٢٣-456-789-012"):
            self.denied("meeting_not_found", self.store.join_meeting, wrong, "אורח")
        self.store.join_meeting(new, "אורח")
        self.store.end_room(self.ht, self.room)
        self.denied("meeting_not_found", self.store.join_meeting, new, "אורח")
        expired = self.make_host()
        code = self.store.meeting_code(expired["sessionToken"], expired["roomID"])["meetingCode"]
        self.time += 86400
        self.denied("meeting_not_found", self.store.join_meeting, code, "אורח")
        self.store.cleanup()
        with self.store.db() as db:
            self.assertEqual(db.execute("SELECT count(*) FROM m_meeting_codes").fetchone()[0], 0)

    def test_somebody_removed_from_an_open_room_cannot_walk_back_in(self):
        host = self.make_host(admission="open")
        token, room = host["sessionToken"], host["roomID"]
        code = self.store.meeting_code(token, room)["meetingCode"]
        guest = self.store.join_meeting(code, "אורח")
        self.assertEqual(guest["admission"], "admitted")
        self.store.member_action(token, room, guest["identity"], "remove", {})
        self.assertEqual(self.store.join_meeting(code, "אורח")["admission"], "waiting")

    def test_the_waiting_list_is_limited(self):
        code = self.code()
        with patch.object(store_module, "MAX_WAITING", 2):
            for _ in range(2):
                self.store.join_meeting(code, "אורח")
            self.denied("meeting_full", self.store.join_meeting, code, "אורח")

    def test_sixteen_rooms_a_day_counts_only_rooms_that_are_still_open(self):
        for _ in range(20):
            host = self.make_host()
            self.store.end_room(host["sessionToken"], host["roomID"])
        with self.store.db() as db:
            db.executemany("INSERT INTO rooms VALUES(?,?)", [(f"study-before-restore-{i}", self.time) for i in range(16)])
        for _ in range(15):
            self.make_host()
        self.denied("invalid_or_expired_invitation", self.make_host)


class MeetingCodeHTTPTests(fixtures.HTTPTests):
    # Only the tests below: the inherited ones run in their own module.
    def test_guessing_is_stopped_per_visitor_even_when_the_next_guess_is_right(self):
        code = json.loads(self.request("GET", f"/v2/rooms/{self.room}/code", token=self.ht)[2])["meetingCode"]

        def join(value, address):
            status, _, raw = self.request("POST", "/v2/join", {"code": value, "displayName": "x"},
                                          headers={"X-Real-IP": address})
            return status, json.loads(raw).get("error")
        for _ in range(10):
            self.assertEqual(join("000-000-000-000", "192.0.2.1"), (403, "meeting_not_found"))
        self.assertEqual(join(code, "192.0.2.1"), (429, "try_later"))
        self.assertEqual(join(code, "192.0.2.2")[0], 200)
        self.assertEqual(self.request("POST", f"/v2/rooms/{self.room}/code", {"x": 1}, self.ht)[0], 400)
        new = json.loads(self.request("POST", f"/v2/rooms/{self.room}/code", {}, self.ht)[2])["meetingCode"]
        self.assertEqual(join(code, "192.0.2.2")[0], 403)
        self.assertEqual(join(new, "192.0.2.2")[0], 200)


class AccountMeetingTests(test_accounts.AccountTests):
    def setUp(self):
        super().setUp()
        self.settings["accounts"]["hosting"] = "any"
        self.port = self.start(self.settings)

    def code_of(self, grant):
        return self.server.store.meeting_code(grant["sessionToken"], grant["roomID"])["meetingCode"]

    def join(self, code, cookie=None):
        response, data = self.call("POST", "/v2/account/join", {"code": code, "displayName": "דנה"}, cookie)
        return response.status, data

    def test_the_owner_returns_as_host_and_others_as_guests(self):
        dana = self.sign_in()
        first = self.room(dana)[1]
        code = self.code_of(first)
        self.server.store.leave(first["sessionToken"], first["roomID"])
        status, back = self.join(code, dana)
        self.assertEqual((status, back["role"], back["identity"], back["admission"]),
                         (200, "host", first["identity"], "admitted"))
        self.assertEqual(self.code_of(back), code)
        again = self.join(code, dana)[1]
        self.assertEqual(self.call("GET", "/v2/session", Authorization="Bearer " + back["sessionToken"])[0].status, 401)
        self.assertEqual(self.call("GET", "/v2/session", Authorization="Bearer " + again["sessionToken"])[0].status, 200)
        for cookie in (None, self.sign_in("noam")):
            status, guest = self.join(code, cookie)
            self.assertEqual((status, guest["role"], guest["admission"]), (200, "participant", "waiting"))
        self.assertEqual(self.call("POST", "/v2/account/join", {"code": code, "displayName": "x"}, dana,
                                   "https://other.example.invalid")[0].status, 403)

    def test_a_new_meeting_replaces_the_oldest_one_nobody_is_in(self):
        dana, noam = self.sign_in(), self.sign_in("noam")
        other = self.room(noam)[1]
        grants = [self.room(dana)[1] for _ in range(4)]
        used = {grants[0]["roomID"]}
        with patch.object(self.server.accounts, "_in_use", side_effect=lambda room: room in used):
            self.assertEqual(self.room(dana)[0], 429, "a room that has just been opened is never closed")
            later = self.server.store.clock() + 61
            self.server.store.clock = lambda: later
            self.assertEqual(self.room(dana)[0], 200)
        with self.server.store.db() as db:
            ended = [row["id"] for row in db.execute("SELECT id FROM m_rooms WHERE ended=1")]
        self.assertEqual(ended, [grants[1]["roomID"]])
        self.assertNotIn(other["roomID"], ended)

    def test_after_a_day_nothing_ties_the_account_to_its_meetings(self):
        self.room(self.sign_in(), title="נושא פרטי")
        later = self.server.store.clock() + 86401
        self.server.store.clock = lambda: later
        self.server.store.cleanup()
        with self.server.store.db() as db:
            for table in ("m_account_rooms", "m_account_sessions", "m_account_logins", "m_account_hosts", "m_members"):
                self.assertEqual(db.execute("SELECT count(*) FROM " + table).fetchone()[0], 0, table)
            self.assertEqual([row["title"] for row in db.execute("SELECT title FROM m_rooms")], [""])

    def test_a_room_counts_as_used_when_the_room_server_does_not_answer(self):
        self.assertTrue(self.server.accounts._in_use("study-x"))
        self.server.store.settings = {**self.server.store.settings,
                                      "pnm": {"origin": "http://127.0.0.1:9", "key": "k", "secret": "s"}}
        self.assertTrue(self.server.accounts._in_use("study-x"))
        with patch.object(pnm, "request", return_value={"status": True}):
            self.assertFalse(self.server.accounts._in_use("study-x"))


def load_tests(loader, _tests, _pattern):
    suite = unittest.TestSuite()
    for case in (MeetingCodeTests, MeetingCodeHTTPTests, AccountMeetingTests):
        suite.addTests(case(name) for name in vars(case) if name.startswith("test_"))
    return suite


if __name__ == "__main__":
    unittest.main()
