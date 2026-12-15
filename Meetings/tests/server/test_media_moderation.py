"""Server-held RoomService grants match LiveKit's documented method contract.
Actual forwarding and moderation is separately exercised by media-acceptance.mjs.
"""
import base64
import hashlib
import hmac
import json
import pathlib
import sys
import time
import unittest
from unittest.mock import patch
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[2]/"server"))
from broker import LiveKitModerator

class MediaModerationGrantTests(unittest.TestCase):
    def test_method_specific_server_grants_and_bounded_expiry(self):
        settings={"key":"test-key","secret":"unit-secret-"*4,"adminURL":"http://127.0.0.1:18497","allowLocalhost":True}
        adapter=LiveKitModerator(settings)
        calls=[]
        class Response:
            status=200
            def __enter__(self):return self
            def __exit__(self,*args):return False
            def read(self,limit):return b"{}"
        class Opener:
            def open(self,request,timeout):
                calls.append((request,timeout))
                return Response()
        with patch("broker.urllib.request.build_opener",return_value=Opener()):
            adapter("end","unit-room",None)
            adapter("remove","unit-room","unit-member")
        expected=[("DeleteRoom",{"roomCreate":True},{"room":"unit-room"}),
                  ("RemoveParticipant",{"roomAdmin":True,"room":"unit-room"},
                   {"room":"unit-room","identity":"unit-member"})]
        for (request,timeout),(method,grant,body) in zip(calls,expected):
            with self.subTest(method=method):
                self.assertEqual(request.full_url,settings["adminURL"]+"/twirp/livekit.RoomService/"+method)
                self.assertEqual(json.loads(request.data),body)
                self.assertEqual(timeout,5)
                token=request.get_header("Authorization").removeprefix("Bearer ")
                header,encoded,signature=token.split(".")
                claims=json.loads(base64.urlsafe_b64decode(encoded+"="*((-len(encoded))%4)))
                self.assertEqual(claims["video"],grant)
                self.assertEqual(claims["iss"],settings["key"])
                self.assertEqual(claims["sub"],"itorah-meetings-broker")
                self.assertLessEqual(claims["exp"]-int(time.time()),30)
                self.assertGreater(claims["exp"]-int(time.time()),20)
                signed=base64.urlsafe_b64encode(hmac.new(settings["secret"].encode(),
                    (header+"."+encoded).encode(),hashlib.sha256).digest()).decode().rstrip("=")
                self.assertTrue(hmac.compare_digest(signed,signature))
                self.assertNotIn("roomJoin",claims["video"])
                self.assertNotIn("roomList",claims["video"])

if __name__=="__main__":unittest.main()
