"""Loopback only. Pipe stdout to the browser test harness, never to a saved log."""
import json
import pathlib
import tempfile
from test_meetings_server import Server, SETTINGS, authority

if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as temporary:
        root = pathlib.Path(temporary)
        settings = dict(SETTINGS, allowLocalhost=True, origins=["http://127.0.0.1:4317","http://localhost:4317"])
        with Server(("127.0.0.1",4318),settings,root/"board.sqlite",root/"uploads",
                    moderator=lambda *_: None) as server:
            store = server.store
            with store.db() as db:
                code = authority.issue_owner(db)
            host = store.redeem(code,"host","מורה")
            guest = store.redeem(host["inviteCode"],"guest","תלמיד")
            store.member_action(host["sessionToken"],host["roomID"],guest["identity"],"admit",{})
            code = store.invite(host["sessionToken"],host["roomID"])["inviteCode"]
            presenter = store.redeem(code,"guest","מציג")
            store.member_action(host["sessionToken"],host["roomID"],presenter["identity"],"admit",{})
            store.presenter(host["sessionToken"],host["roomID"],presenter["identity"],"1")
            additional = []
            for name in ("צופה א", "צופה ב"):
                invite = store.invite(host["sessionToken"],host["roomID"])["inviteCode"]
                viewer = store.redeem(invite,"guest",name)
                store.member_action(host["sessionToken"],host["roomID"],viewer["identity"],"admit",{})
                additional.append(viewer)
            print(json.dumps({"host":host,"guest":guest,"presenter":presenter,
                              "additionalGuests":additional}),flush=True)
            server.serve_forever()
