"""Durable chat deltas: old-history mutations and audience isolation."""
import unittest
from concurrent.futures import ThreadPoolExecutor
from test_meetings_server import Fixture

class ChatDeltaTests(Fixture):
    def test_old_edits_deletes_reactions_pins_beyond_fifty_and_private_isolation(self):
        a,b=self.guest(),self.guest()
        messages=[self.message(text="History "+str(i)) for i in range(75)]
        initial=self.store.chat(self.ht,self.room,limit=50)
        self.assertEqual(len(initial["messages"]),50)
        self.assertNotIn(messages[0]["id"],[m["id"] for m in initial["messages"]])
        baseline=initial["revisionCursor"]
        private=self.message(a["sessionToken"],text="Private test content",recipientIdentity=b["identity"])
        self.assertEqual(self.store.chat(self.ht,self.room)["revisionCursor"],baseline)
        edited=self.store.message_action(self.ht,self.room,messages[0]["id"],"edit",
            {"text":"Old visible edit","expectedRevision":messages[0]["revision"]})
        deleted=self.store.message_action(self.ht,self.room,messages[1]["id"],"delete",{})
        reacted=self.store.message_action(self.ht,self.room,messages[2]["id"],"reaction",{"emoji":"👍","active":True})
        pinned=self.store.message_action(self.ht,self.room,messages[3]["id"],"pin",{"pinned":True})
        first=self.store.chat(self.ht,self.room,after_revision=baseline,limit=2)
        self.assertEqual([m["id"] for m in first["messages"]],[edited["id"],deleted["id"]])
        self.assertTrue(first["hasMore"]);self.assertIsNone(first["nextCursor"])
        self.assertEqual(first["nextRevision"],deleted["revision"])
        second=self.store.chat(self.ht,self.room,after_revision=first["nextRevision"],limit=2)
        self.assertEqual([m["id"] for m in second["messages"]],[reacted["id"],pinned["id"]])
        self.assertFalse(second["hasMore"])
        self.assertEqual(second["nextRevision"],pinned["revision"])
        self.assertTrue(first["messages"][1]["deleted"])
        self.assertEqual(first["messages"][1]["text"],"")
        self.assertEqual(second["messages"][0]["reactions"][0]["emoji"],"👍")
        self.assertTrue(second["messages"][1]["pinned"])
        for viewer in [a,b]:
            visible=self.store.chat(viewer["sessionToken"],self.room,after_revision=baseline)
            self.assertIn(private["id"],[m["id"] for m in visible["messages"]])
        self.assertNotIn(private["id"],[m["id"] for m in first["messages"]+second["messages"]])
        empty=self.store.chat(self.ht,self.room,after_revision=second["nextRevision"])
        self.assertEqual(empty["messages"],[]);self.assertFalse(empty["hasMore"])
        self.assertEqual(empty["nextRevision"],second["nextRevision"])

    def test_mutation_between_delta_pages_is_not_lost(self):
        one,two,three=[self.message(text=str(i)) for i in range(3)]
        baseline=self.store.chat(self.ht,self.room)["revisionCursor"]
        first_edit=self.store.message_action(self.ht,self.room,one["id"],"edit",
            {"text":"First edit","expectedRevision":one["revision"]})
        second_edit=self.store.message_action(self.ht,self.room,two["id"],"edit",
            {"text":"Second edit","expectedRevision":two["revision"]})
        first_page=self.store.chat(self.ht,self.room,after_revision=baseline,limit=1)
        self.assertEqual(first_page["messages"][0]["id"],one["id"])
        again=self.store.message_action(self.ht,self.room,one["id"],"edit",
            {"text":"Concurrent second edit","expectedRevision":first_edit["revision"]})
        third_edit=self.store.message_action(self.ht,self.room,three["id"],"delete",{})
        cursor=first_page["nextRevision"];received=[]
        for _ in range(4):
            page=self.store.chat(self.ht,self.room,after_revision=cursor,limit=1)
            received.extend(page["messages"]);cursor=page["nextRevision"]
            if not page["hasMore"]:break
        self.assertEqual([m["revision"] for m in received],
                         [second_edit["revision"],again["revision"],third_edit["revision"]])
        self.assertEqual(received[1]["text"],"Concurrent second edit")
        self.assertTrue(received[2]["deleted"])

    def test_initial_history_and_revision_cursor_use_one_read_snapshot(self):
        message=self.message()
        def writer():
            current=message
            for i in range(40):
                current=self.store.message_action(self.ht,self.room,current["id"],"edit",
                    {"text":"Version "+str(i),"expectedRevision":current["revision"]})
        def reader():
            for _ in range(80):
                response=self.store.chat(self.ht,self.room)
                self.assertEqual(response["messages"][0]["revision"],response["revisionCursor"])
        with ThreadPoolExecutor(max_workers=2) as pool:
            futures=[pool.submit(writer),pool.submit(reader)]
            for future in futures:future.result()

    def test_delta_cannot_be_combined_with_search_or_history_cursor(self):
        self.message()
        self.denied("invalid_change_cursor",self.store.chat,self.ht,self.room,after_revision=0,query="text")
        self.denied("invalid_change_cursor",self.store.chat,self.ht,self.room,after_revision=0,before=10)

if __name__=="__main__":unittest.main()
