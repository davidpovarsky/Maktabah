"""One authorized local room, no RTC join, canonical end against the real SFU."""
from __future__ import annotations
import argparse
import hashlib
import json
import pathlib
import subprocess
import time
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
BASE = "http://127.0.0.1:4318"
ORIGIN = "http://127.0.0.1:4317"

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def api(path, body=None, token=None):
    headers = {"Content-Type": "application/json", "Origin": ORIGIN}
    if token is not None:
        headers["Authorization"] = "Bearer " + token
    request = urllib.request.Request(BASE + path,
        data=None if body is None else json.dumps(body).encode(),
        headers=headers, method="GET" if body is None else "POST")
    try:
        response = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect).open(request, timeout=8)
    except urllib.error.HTTPError as error:
        response = error
    with response:
        raw = response.read(1048577)
        if len(raw) > 1048576:
            raise RuntimeError("Unexpected oversized fixture response")
        payload = json.loads(raw)
        return response.code, payload

def require(value, label):
    if not value:
        raise RuntimeError(label)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--broker-sha256", required=True)
    parser.add_argument("--restart-receipt", type=pathlib.Path, required=True)
    parser.add_argument("--receipt-directory", type=pathlib.Path, required=True)
    args = parser.parse_args()
    out = args.receipt_directory.resolve()
    allowed = (ROOT / "docs/evidence").resolve()
    require(allowed in out.parents and not out.exists(), "New owned receipt path required")
    require(sha(ROOT / "server/broker.py") == args.broker_sha256, "Broker source mismatch")
    restart = json.loads(args.restart_receipt.read_text())
    require(restart["brokerSourceSHA256"] == args.broker_sha256, "Loaded source receipt mismatch")
    current = json.loads((ROOT / ".runtime/acceptance/processes.json").read_text())
    process = next(row for row in current if row["name"] == "broker")
    require(process == restart["newBroker"], "Owned broker process receipt mismatch")
    stat = pathlib.Path("/proc") / str(process["pid"]) / "stat"
    require(stat.read_text().split()[21] == process["start"], "Owned process identity mismatch")
    out.mkdir()
    report = {
        "scope": "One authorized loopback host room, no RTC client or media acquisition",
        "startedAtUnix": time.time(),
        "driverSHA256": sha(pathlib.Path(__file__)),
        "brokerSourceSHA256": args.broker_sha256,
        "restartReceiptSHA256": sha(args.restart_receipt),
        "publicInternet": False, "physicalDevice": False, "canonicalProductionIdentity": False,
        "roomCreationAttempts": 0, "rtcJoinAttempts": 0, "apiCalls": [],
        "capOrAuthorityChanged": False,
    }
    token = room = None
    end_attempted = False
    try:
        status, health = api("/healthz")
        require(status == 200 and health["mode"] == "private-staging"
            and health["canonicalIssuerAccepted"] is False, "Wrong local fixture authority")
        issued = subprocess.run(["python3", "tests/e2e/local-stack.py", "issue-owner"],
            cwd=ROOT, capture_output=True, text=True, timeout=12, check=True)
        ticket = pathlib.Path(json.loads(issued.stdout)["path"]).resolve()
        require(ticket.parent == (ROOT / ".runtime/acceptance").resolve()
            and not ticket.is_symlink(), "Owner ticket path mismatch")
        try:
            code = ticket.read_text().strip()
        finally:
            ticket.unlink()
        report["roomCreationAttempts"] = 1
        status, grant = api("/v2/redeem", {"code": code, "role": "host",
            "displayName": "End before RTC acceptance",
            "title": "Canonical end before RTC", "admission": "hostApproval"})
        code = None
        report["apiCalls"].append({"operation": "hostRedemption", "status": status,
            "safeError": grant.get("error") if status != 200 else None})
        require(status == 200, "Authorized redemption failed; no retry or cap change")
        token, room = grant["sessionToken"], grant["roomID"]
        report["roomFingerprint"] = hashlib.sha256(room.encode()).hexdigest()
        status, state = api("/v2/rooms/" + room + "/state", token=token)
        require(status == 200 and state["ended"] is False, "Expected active canonical room")
        report["apiCalls"].append({"operation": "stateBefore", "status": status, "ended": state["ended"]})
        end_attempted = True
        status, result = api("/v2/rooms/" + room + "/end", {}, token=token)
        report["apiCalls"].append({"operation": "endWithoutRTCJoin", "status": status,
            "safeError": result.get("error") if status != 200 else None})
        require(status == 200, "Canonical end failed")
        status, state = api("/v2/rooms/" + room + "/state", token=token)
        require(status == 200 and state["ended"] is True, "Canonical end not persisted")
        report["apiCalls"].append({"operation": "stateAfter", "status": status, "ended": state["ended"]})
        report["canonicalEnded"] = True
        report["status"] = "PASS"
    except Exception as error:
        report["status"] = "FAIL"
        report["errorClass"] = type(error).__name__
        report["error"] = str(error)[:500]
    finally:
        if token and room and not end_attempted:
            try:
                status, result = api("/v2/rooms/" + room + "/end", {}, token=token)
                report["cleanupEndStatus"] = status
            except Exception as error:
                report["cleanupErrorClass"] = type(error).__name__
        token = room = None
        report["sourceUnchanged"] = sha(ROOT / "server/broker.py") == args.broker_sha256
        if not report["sourceUnchanged"]:
            report["status"] = "FAIL"
        report["finishedAtUnix"] = time.time()
        (out / "result.json").write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps({"status": report["status"], "receipt": str(out / "result.json"),
            "brokerSourceSHA256": args.broker_sha256, "roomCreationAttempts": report["roomCreationAttempts"],
            "canonicalEnded": report.get("canonicalEnded", False)}))
    raise SystemExit(0 if report["status"] == "PASS" else 1)

if __name__ == "__main__":
    main()
