"""Typed absent-room handling; isolated fixtures only, never a live SFU call.

This tests canonical end semantics, not the unknown cause of the preserved
Firefox 503. Original invitation authority, room capacity and grants are reused.
"""
import io
import json
import pathlib
import sys
import unittest
import urllib.error
from unittest.mock import patch

sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[2]/"server"))
from broker import LiveKitModerator
from store import APIError
from test_meetings_server import Fixture

SETTINGS={"key":"unit-test-key","secret":"unit-test-secret-"*4,
          "adminURL":"http://127.0.0.1:18497","allowLocalhost":True}
NOT_FOUND=b'{"code":"not_found","msg":"requested room does not exist"}'

class Body(io.BytesIO):
    def __init__(self,raw):
        super().__init__(raw)
        self.read_limits=[]
    def read(self,size=-1):
        self.read_limits.append(size)
        return super().read(size)

def http_error(status,raw):
    body=Body(raw)
    error=urllib.error.HTTPError(
        SETTINGS["adminURL"]+"/twirp/livekit.RoomService/DeleteRoom",
        status,"unit fixture",{"Content-Type":"application/json"},body)
    return error,body

class AbsentRoomAdapterTests(unittest.TestCase):
    def setUp(self):
        self.adapter=LiveKitModerator(SETTINGS)

    def refusal(self,action,status,raw):
        error,body=http_error(status,raw)
        with patch("broker.urllib.request.build_opener") as builder:
            builder.return_value.open.side_effect=error
            with self.assertRaises(APIError) as caught:
                self.adapter(action,"unit-room","unit-member" if action=="remove" else None)
        self.assertEqual(caught.exception.status,503)
        self.assertEqual(caught.exception.code,"media_moderation_failed")
        self.assertTrue(body.closed)
        self.assertTrue(all(limit==65537 for limit in body.read_limits))

    def test_only_typed_missing_delete_succeeds_and_closes_bounded_body(self):
        error,body=http_error(404,NOT_FOUND)
        with patch("broker.urllib.request.build_opener") as builder:
            builder.return_value.open.side_effect=error
            self.assertIsNone(self.adapter("end","unit-room",None))
            request=builder.return_value.open.call_args.args[0]
            self.assertEqual(request.full_url,SETTINGS["adminURL"]+"/twirp/livekit.RoomService/DeleteRoom")
            self.assertEqual(json.loads(request.data),{"room":"unit-room"})
            self.assertEqual(builder.return_value.open.call_args.kwargs["timeout"],5)
            redirect_handler=builder.call_args.args[0]()
            self.assertIsNone(redirect_handler.redirect_request(None,None,302,"redirect",{},"https://example.invalid"))
        self.assertEqual(body.read_limits,[65537])
        self.assertTrue(body.closed)

    def test_exact_65536_byte_json_is_accepted(self):
        prefix=b'{"code":"not_found","msg":"'
        suffix=b'"}'
        raw=prefix+b" "*(65536-len(prefix)-len(suffix))+suffix
        self.assertEqual(len(raw),65536)
        error,body=http_error(404,raw)
        with patch("broker.urllib.request.build_opener") as builder:
            builder.return_value.open.side_effect=error
            self.adapter("end","unit-room",None)
        self.assertEqual(body.read_limits,[65537])
        self.assertTrue(body.closed)

    def test_remove_other_statuses_and_other_codes_remain_failures(self):
        cases=[
            ("remove",404,NOT_FOUND),
            ("end",302,NOT_FOUND),("end",400,NOT_FOUND),
            ("end",401,NOT_FOUND),("end",403,NOT_FOUND),
            ("end",500,NOT_FOUND),("end",503,NOT_FOUND),
            ("end",404,b'{"code":"bad_route"}'),
            ("end",404,b'{"code":"permission_denied"}'),
            ("end",404,b'{"code":"unknown"}'),
        ]
        for action,status,raw in cases:
            with self.subTest(action=action,status=status,body=raw):
                self.refusal(action,status,raw)

    def test_malformed_nonobject_and_oversized_bodies_remain_failures(self):
        cases=[
            b"",b"<html>not found</html>",b"not json",b"\xff",
            b'{"code":"not_found"',b"null",b"[]",b'"not_found"',
            b'{"code":404}',b'{"code":"NOT_FOUND"}',
            b'{"code":"bad_route","code":"not_found"}',
            b'{"code":"not_found","msg":NaN}',
            NOT_FOUND+b" "*(65537-len(NOT_FOUND)),
        ]
        for raw in cases:
            with self.subTest(bodyBytes=len(raw),bodyPrefix=raw[:40]):
                self.refusal("end",404,raw)

    def test_network_and_body_read_failures_remain_failures(self):
        for failure in [urllib.error.URLError("unit network failure"),
                        TimeoutError("unit timeout"),OSError("unit transport failure")]:
            with self.subTest(failure=type(failure).__name__):
                with patch("broker.urllib.request.build_opener") as builder:
                    builder.return_value.open.side_effect=failure
                    with self.assertRaises(APIError) as caught:
                        self.adapter("end","unit-room",None)
                self.assertEqual((caught.exception.status,caught.exception.code),
                                 (503,"media_moderation_failed"))
        error,body=http_error(404,NOT_FOUND)
        with patch.object(body,"read",side_effect=TimeoutError("unit read timeout")):
            with patch("broker.urllib.request.build_opener") as builder:
                builder.return_value.open.side_effect=error
                with self.assertRaises(APIError) as caught:
                    self.adapter("end","unit-room",None)
        self.assertEqual((caught.exception.status,caught.exception.code),
                         (503,"media_moderation_failed"))
        self.assertTrue(body.closed)

class CanonicalEndAbsentTests(Fixture):
    def test_authorized_host_ends_canonical_room_and_removes_unused_invites(self):
        code=self.store.invite(self.ht,self.room)["inviteCode"]
        self.store.moderator=LiveKitModerator(SETTINGS)
        error,_=http_error(404,NOT_FOUND)
        with patch("broker.urllib.request.build_opener") as builder:
            builder.return_value.open.side_effect=error
            self.assertEqual(self.store.end_room(self.ht,self.room),{"ended":True})
            self.assertEqual(builder.return_value.open.call_count,1)
        self.assertTrue(self.store.state(self.ht,self.room)["ended"])
        with self.store.db() as db:
            self.assertEqual(db.execute("SELECT count(*) FROM codes WHERE room=?",(self.room,)).fetchone()[0],0)
        self.denied("room_ended",self.store.media_token,self.ht)
        self.denied("invalid_or_expired_invitation",self.store.redeem,code,"guest","unit guest")

    def test_nonhost_and_wrong_room_sessions_never_reach_media_adapter(self):
        guest=self.guest()
        other=self.make_host()
        self.store.moderator=LiveKitModerator(SETTINGS)
        with patch("broker.urllib.request.build_opener") as builder:
            self.denied("host_required",self.store.end_room,guest["sessionToken"],self.room)
            self.denied("room_forbidden",self.store.end_room,other["sessionToken"],self.room)
            self.denied("session_required",self.store.end_room,"invalid",self.room)
            builder.assert_not_called()
        self.assertFalse(self.store.state(self.ht,self.room)["ended"])

    def test_real_service_failures_keep_room_and_invitation_open(self):
        code=self.store.invite(self.ht,self.room)["inviteCode"]
        with self.store.db() as db:
            codes_before=sorted(tuple(row) for row in db.execute("SELECT * FROM codes WHERE room=?",(self.room,)))
        self.store.moderator=LiveKitModerator(SETTINGS)
        for status,raw in [(401,NOT_FOUND),(403,NOT_FOUND),(503,NOT_FOUND),
                           (404,b'{"code":"bad_route"}'),(404,b"<html>missing route</html>")]:
            with self.subTest(status=status,body=raw):
                error,_=http_error(status,raw)
                with patch("broker.urllib.request.build_opener") as builder:
                    builder.return_value.open.side_effect=error
                    self.denied("media_moderation_failed",self.store.end_room,self.ht,self.room)
                self.assertFalse(self.store.state(self.ht,self.room)["ended"])
                with self.store.db() as db:
                    self.assertEqual(sorted(tuple(row) for row in db.execute("SELECT * FROM codes WHERE room=?",(self.room,))),codes_before)
        guest=self.store.redeem(code,"guest","unit guest")
        self.assertEqual(guest["roomID"],self.room)

if __name__=="__main__":
    unittest.main()
