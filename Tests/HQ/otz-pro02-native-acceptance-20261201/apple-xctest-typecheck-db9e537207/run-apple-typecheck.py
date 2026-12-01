#!/usr/bin/env python3
"""Root-only single real Apple XCTest SDK typecheck. No app, UI or Simulator job."""
import datetime, hashlib, json, pathlib, subprocess, sys, time
def sha(data): return hashlib.sha256(data).hexdigest()
if len(sys.argv) != 2: raise SystemExit("Usage: run-apple-typecheck.py <exact capsule>")
capsule = pathlib.Path(sys.argv[1])
bundle = pathlib.Path(__file__).resolve().parent
seal = json.loads((bundle / "BUNDLE-MANIFEST.json").read_text())
for item in seal["files"]:
    data = (bundle / item["path"]).read_bytes()
    if len(data) != item["bytes"] or sha(data) != item["sha256"]:
        raise SystemExit("Frozen input differs: " + item["path"])
map_bytes = (capsule / "SOURCE-MAP.json").read_bytes()
cmd_bytes = (capsule / "COMMAND.json").read_bytes()
if map_bytes != (bundle / "SOURCE-MAP.json").read_bytes() or cmd_bytes != (bundle / "COMMAND.json").read_bytes():
    raise SystemExit("Prepared command or map differs")
mapping, command = json.loads(map_bytes), json.loads(cmd_bytes)
ready = json.loads((capsule / "READY.json").read_text())
if str(capsule) != mapping["preparedMacCapsule"] or ready["candidate"] != mapping["candidate"]:
    raise SystemExit("Wrong capsule or candidate")
if sha(cmd_bytes) != ready["commandSHA256"] or sha(map_bytes) != ready["sourceMapSHA256"]:
    raise SystemExit("Prepared seals differ")
if (capsule / "RESULT.json").exists() or (capsule / "typecheck.log").exists():
    raise SystemExit("Refusing to overwrite a previous attempt")
names = {pathlib.Path(x["path"]).name for x in mapping["inputs"]}
if {x.name for x in (capsule / "Sources").glob("*.swift")} != names:
    raise SystemExit("Prepared Swift source membership differs")
for item in mapping["inputs"]:
    data = (capsule / "Sources" / pathlib.Path(item["path"]).name).read_bytes()
    if len(data) != item["candidate"]["bytes"] or sha(data) != item["candidate"]["sha256"]:
        raise SystemExit("Prepared source differs: " + item["path"])
version = subprocess.check_output(["xcrun", "swiftc", "--version"], text=True).strip()
sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
if sdk != command[command.index("-sdk") + 1]:
    raise SystemExit("Installed default SDK differs from the frozen original invocation")
started = datetime.datetime.now(datetime.timezone.utc).isoformat()
clock = time.monotonic()
with (capsule / "typecheck.log").open("xb") as log:
    result = subprocess.run(command, cwd=capsule, stdout=log, stderr=subprocess.STDOUT)
elapsed = time.monotonic() - clock
log = (capsule / "typecheck.log").read_bytes()
lines = log.decode("utf-8", errors="replace").splitlines()
receipt = {"kind": "original-37-file-xctest-apple-sdk-typecheck", "candidate": mapping["candidate"],
           "startedAt": started, "finishedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
           "exitCode": result.returncode, "elapsedSeconds": elapsed, "swiftVersion": version, "sdk": sdk,
           "command": command, "commandSHA256": sha(cmd_bytes), "sourceMapSHA256": sha(map_bytes),
           "inputs": mapping["inputs"], "logBytes": len(log), "logSHA256": sha(log),
           "errorCount": sum(": error:" in x or x.startswith("error:") for x in lines),
           "warningCount": sum(": warning:" in x or x.startswith("warning:") for x in lines),
           "realAppleFrameworks": True, "substituteHostOrAPIStubs": False, "fullAppCompiled": False,
           "nativeTestsExecuted": 0, "simulatorStarted": False, "releaseAdmissionGranted": False}
(capsule / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
print(json.dumps({k: receipt[k] for k in ["candidate", "exitCode", "elapsedSeconds", "logBytes",
                                       "logSHA256", "errorCount", "warningCount", "nativeTestsExecuted"]}))
sys.exit(result.returncode)
