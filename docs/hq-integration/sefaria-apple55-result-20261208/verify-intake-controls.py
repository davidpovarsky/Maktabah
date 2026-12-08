#!/usr/bin/env python3
"""Two disposable intake faults; no Swift compiler or application executes."""
import hashlib
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[3]
SOURCE = "f816fcd7f1b6ed2c49393f91cc458998364d886c"
FOLDER = "docs/hq-integration/sefaria-apple55-result-20261208"
ARCHIVE = FOLDER + "/scaleway-xcode27-apple-foundation55.zip"


def rejected(call, message):
    try:
        call()
    except RuntimeError as error:
        if str(error) != message:
            raise
        return str(error)
    raise AssertionError("Changed evidence was accepted")


def main():
    results = []
    reuse = runpy.run_path(str(ROOT / "Scripts/CI/reuse-sefaria-toc-apple55.py"))
    original = runpy.run_path(str(ROOT / "Scripts/CI/sefaria-toc-apple55.py"))
    fn = reuse["admit_scaleway_result"]
    original_root = fn.__globals__["ROOT"]
    with tempfile.TemporaryDirectory(prefix="apple55-intake-faults-") as temporary:
        temporary = Path(temporary)
        bad_root = temporary / "corrupt-archive"
        archive = bad_root / ARCHIVE
        archive.parent.mkdir(parents=True)
        raw = (ROOT / ARCHIVE).read_bytes()
        archive.write_bytes(raw[:-1] + bytes([raw[-1] ^ 1]))
        assert hashlib.sha256(archive.read_bytes()).digest() != hashlib.sha256(raw).digest()
        fn.__globals__["ROOT"] = bad_root
        try:
            reason = rejected(lambda: fn(temporary / "unused-output", SOURCE, current=True),
                              "Sealed Scaleway Apple55 archive changed")
        finally:
            fn.__globals__["ROOT"] = original_root
        results.append({"case": "changed_pinned_archive_rejected", "status": "PASS", "reason": reason})

        fixture = temporary / "changed-source"
        subprocess.run(["git", "clone", "--shared", "--no-checkout", str(ROOT), str(fixture)],
                       check=True, capture_output=True)
        subprocess.run(["git", "update-ref", "--no-deref", "HEAD", SOURCE],
                       cwd=fixture, check=True, capture_output=True)
        sources = json.loads((ROOT / FOLDER / "REUSE-SOURCE-INPUTS.json").read_bytes())
        for name in sources:
            path = fixture / name
            path.parent.mkdir(parents=True, exist_ok=True)
            raw = subprocess.check_output(["git", "show", SOURCE + ":" + name], cwd=ROOT)
            path.write_bytes(raw)
        assert original["source_inputs"](fixture, SOURCE) == sources
        changed = "Source/Sefaria/Network/SefariaDTOs.swift"
        with (fixture / changed).open("ab") as stream:
            stream.write(b"\n// TEST_ONLY_INTAKE_FAULT_NOT_PRODUCT_SOURCE\n")
        reason = rejected(lambda: original["source_inputs"](fixture, SOURCE),
                          "Changed source input: " + changed)
        results.append({"case": "changed_current_source_rejected", "status": "PASS", "reason": reason})
    print(json.dumps({"scope": "DISPOSABLE_ADMISSION_CONTROLS_NOT_NATIVE_EVIDENCE",
                      "status": "PASS", "cases": results, "native_compiles": 0,
                      "native_test_executions": 0}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
