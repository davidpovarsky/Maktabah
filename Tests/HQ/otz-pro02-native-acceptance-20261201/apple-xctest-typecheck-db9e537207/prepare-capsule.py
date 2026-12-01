#!/usr/bin/env python3
"""Prepare the exact reconstructed XCTest capsule. No compiler or UI execution."""
import argparse, hashlib, json, pathlib, shutil
def sha(data): return hashlib.sha256(data).hexdigest()
p = argparse.ArgumentParser()
p.add_argument("--output", required=True)
a = p.parse_args()
bundle = pathlib.Path(__file__).resolve().parent
seal = json.loads((bundle / "BUNDLE-MANIFEST.json").read_text())
for item in seal["files"]:
    data = (bundle / item["path"]).read_bytes()
    if len(data) != item["bytes"] or sha(data) != item["sha256"]:
        raise SystemExit("Frozen input differs: " + item["path"])
mapping = json.loads((bundle / "SOURCE-MAP.json").read_text())
output = pathlib.Path(a.output)
if str(output) != mapping["preparedMacCapsule"] or output.exists():
    raise SystemExit("Wrong output path or capsule already exists")
items = mapping["inputs"]
if len(items) != 37 or sum(x["origin"] == "owned-successor" for x in items) != 2:
    raise SystemExit("Require 35 original sources plus 2 owned changes")
names = {pathlib.Path(x["path"]).name for x in items}
if {x.name for x in (bundle / "Sources").glob("*.swift")} != names:
    raise SystemExit("Swift source membership differs")
for item in items:
    data = (bundle / "Sources" / pathlib.Path(item["path"]).name).read_bytes()
    if len(data) != item["candidate"]["bytes"] or sha(data) != item["candidate"]["sha256"]:
        raise SystemExit("Candidate source differs: " + item["path"])
    if item["origin"] == "unchanged-original" and item["candidate"]["sha256"] != item["baseline"]["sha256"]:
        raise SystemExit("Original source receipt differs: " + item["path"])
command = json.loads((bundle / "COMMAND.json").read_text())
for flag in ["-sdk", "-F", "-I", "-plugin-path"]:
    if not pathlib.Path(command[command.index(flag) + 1]).exists():
        raise SystemExit("Required original Apple dependency absent: " + flag)
output.mkdir()
(output / "Sources").mkdir()
(output / "ModuleCache").mkdir()
for item in items:
    name = pathlib.Path(item["path"]).name
    shutil.copyfile(bundle / "Sources" / name, output / "Sources" / name)
for name in ["SOURCE-MAP.json", "COMMAND.json", "baseline-apple-ui-typecheck.json"]:
    shutil.copyfile(bundle / name, output / name)
ready = {"candidate": mapping["candidate"], "sourceCount": 37, "byteIdenticalOriginalSources": 35,
         "exactOwnedChangedSources": 2, "commandSHA256": sha((output / "COMMAND.json").read_bytes()),
         "sourceMapSHA256": sha((output / "SOURCE-MAP.json").read_bytes()), "compilerExecuted": False,
         "nativeTestsExecuted": 0, "appBuilt": False, "simulatorStarted": False}
(output / "READY.json").write_text(json.dumps(ready, indent=2) + "\n")
print(json.dumps(ready, sort_keys=True))
