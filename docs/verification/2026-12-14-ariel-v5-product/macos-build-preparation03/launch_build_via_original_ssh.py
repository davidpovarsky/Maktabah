import os, sys, pathlib, hashlib, json, time, shlex, datetime
preparation = pathlib.Path("/mnt/development/projects/evidence/zayit-noam-v5-macos-packaging-7f1757a3/build-scope-preparation03")
stage_path = preparation / "stage_original_macos_build.py"
stage_bytes = stage_path.read_bytes()
stage_sha = "d0b83f6172522767fe662e9b4b65588015ece9509d3001e9e57ecde0fd09612c"
assert hashlib.sha256(stage_bytes).hexdigest() == stage_sha
payload_path = pathlib.Path(sys.argv[1]).resolve()
assert payload_path.parent == preparation and payload_path.name.startswith("PAYLOAD-")
payload_bytes = payload_path.read_bytes()
assert hashlib.sha256(payload_bytes).hexdigest() == sys.argv[2]
payload = json.loads(payload_bytes)
assert payload["admission_authorized"] is True
assert payload["operator_agent_id"] == "agent-f9f5e97be4914298805813b89af55a4b"
assert payload["operator_run_id"] == "chat-f2fe07f03b0942bc81f3fcc060643833"
assert payload["source_head"] == "6f82546ad71828c91cb900f7fb3ef7fd416a7e3d"
assert payload["controller_sha256"] == "466e50289e6a951e714030f0d830c3e11dc82756406885f887f8ec95067ec659"
assert hashlib.sha256(payload["runner"].encode()).hexdigest() == payload["controller_sha256"]
assert payload["own_new_bytes_budget"] == 24 * 2**30
assert payload["own_aggregate_rss_budget"] == 26 * 2**30
assert payload["whole_seconds_budget"] == 3600
assert time.time() < payload["entry_before_epoch"] <= time.time() + 300
remote_command = "/usr/bin/python3 -c " + shlex.quote(stage_bytes.decode()) + " " + shlex.quote(payload_bytes.decode())
argv = ["/usr/bin/sudo", "-u", "d_povarsky", "/usr/bin/ssh",
        "-o", "BatchMode=yes", "-o", "ConnectTimeout=6",
        "-o", "StrictHostKeyChecking=yes", "fleet-mac1", remote_command]
print(json.dumps({
    "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "operation": "launch-original-pinned-stage-via-authorized-ssh",
    "payload_path": str(payload_path), "payload_sha256": sys.argv[2],
    "stage_sha256": stage_sha, "controller_sha256": payload["controller_sha256"],
    "source_head": payload["source_head"],
    "scope": "Original private GraalVM DMG build; local intrinsic ad-hoc only; no Developer ID/notary/publication or global installation",
    "transport_qualification": "An SSH exit or timeout is transport evidence only; actual Mac admission/result and physical closure are required."
}), flush=True)
os.execv(argv[0], argv)
