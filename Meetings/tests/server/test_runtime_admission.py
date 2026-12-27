"""Synthetic, signed provider fixtures only. No calls to active services."""
import jwt
from unittest.mock import patch
from test_meetings_server import Fixture, SETTINGS
import pnm
from store import Store


class RuntimeAdmission(Fixture):
    def setUp(self):
        super().setUp()
        self.pnm = {"key":"test-pnm", "secret":"test-private-pnm-"*3}
        self.store.settings = {**SETTINGS, "pnm":self.pnm}
        self.client = self.guest()
        self.identity = self.client["identity"]
        self.media = self.store.media_token(self.client["sessionToken"])["token"]
        self.web = self.issue()

    def issue(self, **change):
        claims = dict(iss=self.pnm["key"], sub=self.identity, room_id=self.room,
                      user_id=self.identity, exp=self.time+120, nbf=self.time)
        return jwt.encode({**claims, **change}, self.pnm["secret"], algorithm="HS256")

    def test_study_floor_preserves_only_nonadmin_media_channels(self):
        self.pnm["studyOrigin"]=SETTINGS["origins"][0]
        with patch.object(pnm,"request",return_value={"token":"x"*200}) as api:
            value,_=pnm.bootstrap(self.store,self.client["sessionToken"],self.room)
            self.assertFalse(api.call_args.args[2]["user_info"]["is_admin"])
        grant=pnm.authorize(self.store,value)
        for target in (self.identity,self.host["identity"]):
            state=self.store.state(self.ht,self.room)
            self.store.presenter(self.ht,self.room,target,state["presenterEpoch"])
            self.assertTrue(pnm.connected(self.store,grant))
            self.assertEqual(pnm.authorize(self.store,value)["identity"],self.identity)
        self.store.member_action(self.ht,self.room,self.identity,"role",{"role":"cohost"})
        self.assertFalse(pnm.connected(self.store,grant))
        self.denied("membership_revoked",pnm.authorize,self.store,value)
        self.assertFalse(pnm.same_transport_role("host","presenter"))
        self.assertFalse(pnm.same_transport_role("presenter","cohost"))

    def test_remove_denies_existing_and_renewed_credentials_across_restart(self):
        pnm.check_runtime(self.store,self.media,media=True)
        pnm.check_runtime(self.store,self.web)
        self.store.member_action(self.ht,self.room,self.identity,"remove",{})
        reopened=Store(self.base/"state.sqlite3",self.base/"files",self.store.settings,clock=lambda:self.time)
        self.denied("membership_revoked",pnm.check_runtime,reopened,self.media,media=True)
        self.denied("membership_revoked",pnm.check_runtime,reopened,self.web)
        self.denied("membership_revoked",pnm.check_runtime,reopened,self.issue(exp=self.time+300))

    def test_a_long_call_can_reconnect_until_the_member_leaves(self):
        self.pnm["studyOrigin"]=SETTINGS["origins"][0]
        with patch.object(pnm,"request",return_value={"token":"x"*200}):
            value,lifetime=pnm.bootstrap(self.store,self.client["sessionToken"],self.room)
        self.assertEqual(lifetime,86400)
        self.time+=3*3600
        self.assertEqual(pnm.authorize(self.store,value)["identity"],self.identity)
        self.store.leave(self.client["sessionToken"],self.room)
        self.denied("membership_revoked",pnm.authorize,self.store,value)

    def test_a_grant_ends_with_the_session(self):
        self.pnm["studyOrigin"]=SETTINGS["origins"][0]
        with patch.object(pnm,"request",return_value={"token":"x"*200}):
            value,lifetime=pnm.bootstrap(self.store,self.client["sessionToken"],self.room)
        self.time+=lifetime
        self.denied("membership_revoked",pnm.authorize,self.store,value)

    def test_denies_after_room_end(self):
        self.store.end_room(self.ht,self.room)
        self.denied("membership_revoked",pnm.check_runtime,self.store,self.media,media=True)
        self.denied("membership_revoked",pnm.check_runtime,self.store,self.web)

    def test_invalid_provider_claims_are_denied(self):
        for token in [self.media,self.issue(iss="another"),self.issue(exp=self.time),
                      self.issue(nbf=self.time+1),self.issue(user_id=self.host["identity"])]:
            self.denied("invalid_runtime_token",pnm.check_runtime,self.store,token)
        self.denied("membership_revoked",pnm.check_runtime,self.store,self.issue(is_admin=True))
        self.denied("invalid_runtime_token",pnm.check_runtime,self.store,self.web,media=True)

    def test_cross_channel_and_ambiguous_inputs_denied(self):
        self.denied("room_forbidden",pnm.check_runtime,self.store,self.media,media=True,
                    binding={"room":self.room,"identity":self.host["identity"]})
        self.assertEqual(pnm.media_credential("/rtc/v1?access_token=fixture",None),"fixture")
        self.assertEqual(pnm.media_credential("/rtc","Bearer fixture"),"fixture")
        for path,h in [("/rtc",None),("/rtc?access_token=x","Bearer y"),
                       ("/rtc?access_token=x&access_token=y",None)]:
            self.denied("invalid_runtime_token",pnm.media_credential,path,h)

    def test_transient_room_lock_recovers_without_duplicate_token(self):
        self.pnm["studyOrigin"]=SETTINGS["origins"][0]
        for code in ("pnm_timeout","pnm_transient"):
            with patch.object(pnm,"request",side_effect=[
                    pnm.APIError(502,code),{},{"token":"x"*200}]) as api:
                pnm.bootstrap(self.store,self.ht,self.room)
                self.assertEqual([c.args[1] for c in api.call_args_list],
                                 ["create","create","getJoinToken"])
                self.assertEqual(api.call_args_list[0].args,api.call_args_list[1].args)
                self.assertGreater(api.call_args_list[0].kwargs["timeout"],15)

    def test_no_retry_on_denial_or_ambiguous_token(self):
        self.pnm["studyOrigin"]=SETTINGS["origins"][0]
        for seq in ([pnm.APIError(502,"pnm_create_failed")],
                    [{},pnm.APIError(502,"pnm_timeout")]):
            with patch.object(pnm,"request",side_effect=seq) as api:
                self.denied(seq[-1].code,pnm.bootstrap,self.store,self.ht,self.room)
                self.assertEqual(api.call_count,len(seq))

    def test_revoke_during_room_creation_never_mints(self):
        self.pnm["studyOrigin"]=SETTINGS["origins"][0]
        def revoke(*args,**kwargs):
            self.store.member_action(self.ht,self.room,self.identity,"remove",{})
            return {}
        with patch.object(pnm,"request",side_effect=revoke) as api:
            self.denied("session_expired",pnm.bootstrap,self.store,self.client["sessionToken"],self.room)
            self.assertEqual(api.call_count,1)

    def test_original_host_actions_revoke_web_and_native(self):
        host=self.host["identity"]
        token=self.issue(sub=host,user_id=host,is_admin=True)
        command=dict(action="remove",room=self.room,target=self.identity,phase="check")
        self.denied("host_required",pnm.moderate,self.store,self.web,command)
        self.denied("room_forbidden",pnm.moderate,self.store,token,{**command,"room":"another"})
        pnm.moderate(self.store,token,command)
        pnm.check_runtime(self.store,self.media,media=True)
        pnm.moderate(self.store,token,{**command,"phase":"commit"})
        self.denied("membership_revoked",pnm.check_runtime,self.store,self.web)
        self.denied("membership_revoked",pnm.check_runtime,self.store,self.media,media=True)
        self.assertEqual(self.calls[-1],("leave",self.room,self.identity))
        pnm.moderate(self.store,token,dict(action="end",room=self.room,target=None,phase="commit"))
        self.denied("membership_revoked",pnm.check_runtime,self.store,token)
        self.assertEqual(self.calls[-1],("end",self.room,None))

    def test_confirmed_provider_removal_survives_rtc_reconciliation_failure(self):
        host=self.host["identity"]
        token=self.issue(sub=host,user_id=host,is_admin=True)
        def unavailable(*args):
            raise pnm.APIError(503,"media_moderation_failed")
        self.store.moderator=unavailable
        for action,target in (("remove",self.identity),("end",None)):
            command=dict(action=action,room=self.room,target=target,phase="commit")
            self.denied("media_moderation_failed",pnm.moderate,self.store,token,command)
            self.denied("membership_revoked",pnm.check_runtime,self.store,
                        self.web if target else token)
