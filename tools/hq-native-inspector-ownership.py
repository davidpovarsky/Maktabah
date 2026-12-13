#!/usr/bin/env python3
"""Exercise the exact retained original Inspector owner; explicit app DTO doubles."""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
SOURCE = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneBindings.swift"
FIXTURE = "Tests/HQ/navigation/NativeInspectorOwnerFixtures.swift"
COORDINATOR = "Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift"
INITIAL = "Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift"
PAGING = "Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift"
PROTOCOLS = "Source/LibraryBackend/LibraryBackendProtocols.swift"
READER = "Source/Features/Reader/ViewModel/ReaderViewModel.swift"
EXPECTED = [
    "Creating a binding does not open the panel or change selection",
    "Opening the existing panel preserves source, selection and original Reader identity",
    "Repeated presentation stays on the same original panel and selection",
    "Missing active identity cannot fall back to the first Reader",
    "Non-Reader app mode cannot supply an inspector owner",
    "Loading content cannot advertise a ready inspector",
    "A section from another book cannot bind the active Reader",
    "An unrelated retained line anchor cannot select another book",
    "An unrelated selected locator cannot select another backend",
    "Closing the retained tab before commit prevents the effect",
    "Replacing a Reader under the same tab UUID prevents the effect",
    "Switching the active tab before commit prevents the effect",
    "A new content destination invalidates the old inspector request",
    "A changed private selection invalidates the old inspector request",
    "A changed source anchor invalidates the old inspector request",
    "A changed reading mode invalidates the old inspector request",
    "A changed backend invalidates the old inspector request",
    "Canonical file path without selection opens the original inspector",
    "Canonical selected line preserves the exact source key and anchor",
    "Original qualified numeric work key remains unchanged",
    "Existing Sefaria qualified reader remains available",
    "Current book ID must match the original tab book",
    "Current book must retain the exact canonical work key",
    "Current book must retain the exact backend",
    "An Otzaria reader without its current book is unavailable",
    "An Otzaria current book without a qualified locator is unavailable",
    "Canonical work cannot borrow an anchor from a different book ID",
    "Numeric selected locator cannot alias a canonical file path",
    "Unchanged text edition and original invocation preserve inspector ownership",
    "Changed text edition rejects an old inspector with identical visible fields",
    "Text edition A B A cannot revive the original inspector observation",
    "Original same-work reload retires an already retained inspector",
    "Pending original initial-content request prevents a fresh inspector binding",
    "Starting and cancelling original initial content cannot revive an old binding",
    "A text edition ABA inside the original effect callback prevents presentation"
]


def block(text, marker):
    if text.count(marker) != 1:
        raise ValueError("Require one exact original declaration: " + marker)
    start = text.index(marker)
    end = text.index("{", start) + 1
    depth = 1
    while depth:
        depth += (text[end] == "{") - (text[end] == "}")
        end += 1
    return text[start:end]


parser = argparse.ArgumentParser()
parser.add_argument("--artifacts-dir", type=Path, required=True)
args = parser.parse_args()
output = args.artifacts_dir.resolve()
output.mkdir(parents=True, exist_ok=True)
if any(output.iterdir()):
    raise SystemExit("Retain prior evidence; use an empty artifacts directory")
raw_inputs = {path: (ROOT / path).read_bytes() for path in (SOURCE, COORDINATOR, INITIAL, PAGING, PROTOCOLS, READER)}
raw = raw_inputs[SOURCE]
text = raw.decode("utf-8")
start = "// BEGIN NATIVE INSPECTOR OWNER BINDING"
end = "// END NATIVE INSPECTOR OWNER BINDING"
assert text.count(start) == text.count(end) == 1
actual = text[text.index(start):text.index(end) + len(end)]
fixture = (ROOT / FIXTURE).read_text(encoding="utf-8")
assert re.findall(r'check\("([^\"]+)"', fixture) == EXPECTED
assert fixture.count("// ACTUAL_INSPECTOR_BINDING") == 1
assert fixture.count("// ACTUAL_SUPPORT_DECLARATIONS") == 1
assert fixture.count("// ACTUAL_READER_VERSION_METHODS") == 1
extractions = {}


def extract(path, marker):
    value = block(raw_inputs[path].decode("utf-8"), marker)
    extractions[marker] = {"source": path, "sha256": hashlib.sha256(value.encode()).hexdigest(), "bytes": len(value.encode())}
    return value


support = "\n\n".join([
    extract(PROTOCOLS, "struct LibraryTextVersionSelection:"),
    extract(PROTOCOLS, "enum LibraryTextVersionIntent:"),
    extract(PAGING, "enum ReaderScrollTarget:"),
    raw_inputs[COORDINATOR].decode("utf-8"), raw_inputs[INITIAL].decode("utf-8")])
version_methods = "\n\n".join([
    extract(READER, "    @discardableResult\n    func applyTextVersion("),
    extract(READER, "    private func invalidateBackendTextContent(")])
unit = output / "ExactInspectorOwner.swift"
unit.write_bytes(fixture.replace("// ACTUAL_INSPECTOR_BINDING", actual)
                 .replace("// ACTUAL_SUPPORT_DECLARATIONS", support)
                 .replace("// ACTUAL_READER_VERSION_METHODS", version_methods).encode("utf-8"))
executable = output / ("inspector-owner.exe" if os.name == "nt" else "inspector-owner")
command = [shutil.which("swiftc"), "-swift-version", "6", "-strict-concurrency=complete",
           "-parse-as-library", str(unit), "-o", str(executable)]
build = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", timeout=120)
(output / "compile.log").write_bytes((build.stdout + build.stderr).encode("utf-8"))
run = None
if build.returncode == 0:
    run = subprocess.run([str(executable)], capture_output=True, text=True, encoding="utf-8", timeout=30)
    (output / "tests.log").write_bytes((run.stdout + run.stderr).encode("utf-8"))
passed = re.findall(r"^PASS (.+)$", run.stdout, re.M) if run else []
failed = re.findall(r"^FAIL (.+)$", run.stdout, re.M) if run else []
code = build.returncode or (run.returncode if run else 1)
executed = re.findall(r"^(?:PASS|FAIL) (.+)$", run.stdout, re.M) if run else []
unchanged = all((ROOT / path).read_bytes() == content for path, content in raw_inputs.items())
if passed != EXPECTED or executed != EXPECTED or failed or not unchanged:
    code = 1
report = {"observed_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
          "source_path": SOURCE, "source_sha256": hashlib.sha256(raw).hexdigest(),
          "actual_binding_sha256": hashlib.sha256(actual.encode()).hexdigest(),
          "fixture_sha256": hashlib.sha256(fixture.encode()).hexdigest(),
          "driver_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
          "source_inputs": {path: {"sha256": hashlib.sha256(content).hexdigest(), "bytes": len(content)}
                            for path, content in raw_inputs.items()},
          "extractions": extractions, "source_inputs_unchanged": unchanged,
          "expected": EXPECTED, "executed": executed,
          "command": command, "compile_exit": build.returncode, "warnings": build.stderr.count("warning:"),
          "test_exit": run.returncode if run else None, "passed": passed, "failed": failed,
          "status": "PASS" if code == 0 else "FAIL", "native_passes": 0,
          "boundary": "Exact app Inspector binding, original ReaderContentLoadCoordinator/InitialContentRequest, edition types and unchanged ReaderViewModel edition mutation bodies with real Swift6/MainActor. Explicit model/backend DTO doubles; the full ReaderViewModel is not compiled. No UIKit, Core permission, database or native presentation acceptance."}
(output / "RESULT.json").write_bytes((json.dumps(report, ensure_ascii=False, indent=2) + "\n").encode("utf-8"))
print(json.dumps(report, ensure_ascii=False))
raise SystemExit(code)
