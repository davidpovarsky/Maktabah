"""Display-name JWT contract against temporary, synthetic membership fixtures.

No LiveKit process, existing runtime database, media client or production issuer
is used. Original issuer/identity/grants/timestamps and HS256 signatures are checked.
"""
import base64
import hashlib
import hmac
import http.client
import json
import threading
import unittest

from test_meetings_server import Fixture, SETTINGS
import upstream_broker as authority
from broker import Server
from store import compact


def payload(token):
    header, encoded, signature = token.split(".")
    claims = json.loads(base64.urlsafe_b64decode(encoded + "=" * (-len(encoded) % 4)))
    return header, encoded, signature, claims


class MediaDisplayNameTests(Fixture):
    def assert_named_grant(self, grant, session_token):
        member = self.store.session(session_token)["member"]
        header, encoded, signature, claims = payload(grant["token"])
        original = authority.jwt(SETTINGS, grant["roomID"], member["identity"], lambda: self.time)
        original_header, _, _, original_claims = payload(original)
        self.assertEqual(header, original_header)
        self.assertEqual(claims["name"], member["displayName"])
        self.assertEqual(claims["sub"], member["identity"])
        self.assertNotEqual(claims["sub"], member["displayName"])
        # No claim except LiveKit's name may differ, including future producer fields.
        self.assertEqual({key: value for key, value in claims.items() if key != "name"}, original_claims)
        self.assertEqual(set(claims), set(original_claims) | {"name"})
        self.assertEqual(grant["expiresIn"], authority.TTL)
        expected_signature = authority.b64(hmac.new(
            SETTINGS["secret"].encode(), (header + "." + encoded).encode(), hashlib.sha256
        ).digest())
        self.assertTrue(hmac.compare_digest(signature, expected_signature))
        return claims

    def test_host_initial_and_renewed_tokens_use_stored_unicode_name_without_policy_change(self):
        host = self.store.redeem(self.owner(), "host", "  רַבִּי · Reader 👋  ")
        member = self.store.session(host["sessionToken"])["member"]
        self.assertEqual(member["displayName"], "רַבִּי · Reader 👋")
        self.assert_named_grant(host, host["sessionToken"])
        self.time += 17
        renewed = self.store.media_token(host["sessionToken"])
        self.assert_named_grant(renewed, host["sessionToken"])

    def test_waiting_guest_receives_name_only_in_a_grant_after_authorized_admission(self):
        invite = self.store.invite(self.ht, self.room)["inviteCode"]
        guest = self.store.redeem(invite, "guest", "  לומדת · Guest  ")
        self.assertIsNone(guest["token"])
        self.denied("admission_required", self.store.media_token, guest["sessionToken"])
        self.store.member_action(self.ht, self.room, guest["identity"], "admit", {})
        grant = self.store.media_token(guest["sessionToken"])
        claims = self.assert_named_grant(grant, guest["sessionToken"])
        self.assertEqual(claims["name"], "לומדת · Guest")

    def test_open_room_and_legacy_initial_grants_also_use_their_own_persisted_name(self):
        host = self.store.redeem(self.owner(), "host", "", legacy=True)
        claims = self.assert_named_grant(host, host["sessionToken"])
        self.assertEqual(claims["name"], "מארח")
        guest = self.store.redeem(host["inviteCode"], "guest", "", legacy=True)
        self.assertEqual(guest["admission"], "admitted")
        claims = self.assert_named_grant(guest, guest["sessionToken"])
        self.assertEqual(claims["name"], "אורח")
        invite = self.store.invite(host["sessionToken"], host["roomID"])["inviteCode"]
        named = self.store.redeem(invite, "guest", "Open-room guest")
        claims = self.assert_named_grant(named, named["sessionToken"])
        self.assertEqual(claims["name"], "Open-room guest")

    def test_http_refresh_rejects_caller_name_and_identity_claims(self):
        server = Server(("127.0.0.1", 0), SETTINGS, self.base / "state.sqlite3", self.base / "files",
                        clock=lambda: self.time, moderator=lambda *args: self.calls.append(args))
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()

        def request(body, token):
            connection = http.client.HTTPConnection(*server.server_address, timeout=5)
            headers = {"Origin": SETTINGS["origins"][0], "Content-Type": "application/json"}
            if token:
                headers["Authorization"] = "Bearer " + token
            try:
                connection.request("POST", "/v2/media-token", compact(body).encode(), headers)
                response = connection.getresponse()
                return response.status, json.loads(response.read())
            finally:
                connection.close()

        try:
            for body in [{"name": "caller-asserted"}, {"displayName": "caller-asserted"},
                         {"identity": "caller-asserted"}]:
                with self.subTest(field=next(iter(body))):
                    status, result = request(body, self.ht)
                    self.assertEqual(status, 400)
                    self.assertEqual(result["error"], "invalid_request")
                    self.assertNotIn("token", result)
            self.assertEqual(request({}, None)[0], 401)
            status, grant = request({}, self.ht)
            self.assertEqual(status, 200)
            self.assert_named_grant(grant, self.ht)
        finally:
            server.shutdown()
            server.server_close()
            thread.join()


if __name__ == "__main__":
    unittest.main()
