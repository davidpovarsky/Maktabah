"""What a member chose to show on their participant card, entirely synthetic."""
import unittest
import test_meetings_server as fixtures


class ParticipantCardTests(fixtures.Fixture):
    def items(self, token, identity):
        cards = self.store.cards(token, self.room)["cards"]
        return next(card["items"] for card in cards if card["identity"] == identity)

    def source(self, share, **kwargs):
        return {"kind": "source", "shareID": share["id"], "anchor": {**share["anchor"], **kwargs}}

    def test_nothing_is_shown_until_the_member_chooses_and_clearing_hides_it(self):
        guest = self.guest()
        self.share()
        self.assertEqual(self.items(guest["sessionToken"], self.host["identity"]), [])
        link = {"kind": "link", "url": "https://example.invalid/a?b=1", "title": "מאמר"}
        self.store.set_card(self.ht, self.room, {"items": [link]})
        self.assertEqual(self.items(guest["sessionToken"], self.host["identity"]), [link])
        self.assertEqual(self.items(guest["sessionToken"], guest["identity"]), [])
        self.store.set_card(self.ht, self.room, {"items": []})
        self.assertEqual(self.items(guest["sessionToken"], self.host["identity"]), [])

    def test_source_keeps_its_place_and_disappears_when_it_is_no_longer_shared(self):
        guest = self.guest()
        share = self.share()
        self.store.set_card(self.ht, self.room, {"items": [self.source(share, locationID="other")]})
        shown = self.items(guest["sessionToken"], self.host["identity"])[0]
        self.assertEqual((shown["title"], shown["anchor"]["locationID"]), (share["title"], "other"))
        self.store.delete_share(self.ht, self.room, share["id"])
        self.assertEqual(self.items(guest["sessionToken"], self.host["identity"]), [])

    def test_private_or_foreign_source_cannot_be_put_on_a_card(self):
        guest = self.guest()
        private = self.share(recipientIdentity=guest["identity"])
        self.denied("shared_content_unavailable", self.store.set_card, self.ht, self.room,
                    {"items": [self.source(private)]})
        other = self.share(content="other")
        self.denied("source_identity_mismatch", self.store.set_card, self.ht, self.room,
                    {"items": [{**self.source(other), "anchor": private["anchor"]}]})

    def test_only_plain_https_links_are_accepted(self):
        for url in ("http://example.invalid", "javascript:alert(1)", "https://", "https://u:p@example.invalid",
                    "https://example.invalid/a b", "data:text/html,x"):
            self.denied("invalid_request", self.store.set_card, self.ht, self.room,
                        {"items": [{"kind": "link", "url": url, "title": "x"}]})

    def test_waiting_guest_sees_no_cards_and_leaving_clears_one(self):
        waiting = self.guest(admit=False)
        self.denied("admission_required", self.store.cards, waiting["sessionToken"], self.room)
        guest = self.guest()
        link = {"kind": "link", "url": "https://example.invalid/", "title": "x"}
        self.store.set_card(guest["sessionToken"], self.room, {"items": [link]})
        self.store.member_action(self.ht, self.room, guest["identity"], "remove", {})
        self.assertEqual([c["identity"] for c in self.store.cards(self.ht, self.room)["cards"]], [self.host["identity"]])
        with self.store.db() as db:
            self.assertIsNone(db.execute("SELECT 1 FROM m_cards").fetchone())


if __name__ == "__main__":
    unittest.main()
