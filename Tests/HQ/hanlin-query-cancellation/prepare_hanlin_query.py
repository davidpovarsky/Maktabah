#!/usr/bin/env python3
"""Capture exact original query bytes and explicit storage/presentation ports."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--source-root", type=Path, required=True)
parser.add_argument("--baseline", required=True)
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()
assert re.fullmatch(r"[0-9a-f]{40}", args.baseline)
root, output = args.source_root.resolve(), args.output.resolve()
assert not output.exists()
output.mkdir(parents=True)
relative = "Source/ChavrusaText/SystemIntegration/Hanlin/Intents/MaktabahHanlinConnectionEntity.swift"
policy = "Source/ChavrusaText/SystemIntegration/Hanlin/Core/MaktabahHanlinRequestPolicy.swift"
fixture = root / "Tests/HQ/hanlin-query-cancellation"
baseline = subprocess.check_output(["git", "-C", str(root), "show", args.baseline + ":" + relative])
candidate = (root / relative).read_bytes()
receipt = {"baseline_commit": args.baseline, "product_path": relative,
           "scope": "EXACT_ORIGINAL_QUERY_METHODS_WITH_EXPLICIT_STORAGE_AND_PRESENTATION_PORTS",
           "native_runtime": "NOT_RUN", "keychain": "NOT_OPENED", "network": "NOT_USED", "variants": {}}
for variant, raw in (("baseline", baseline), ("candidate", candidate)):
    destination = output / variant
    destination.mkdir()
    (destination / "CompleteOriginal.swift").write_bytes(raw)
    text = raw.decode()
    start = text.index("struct MaayanotHanlinConnectionQuery: EntityStringQuery {")
    end = text.rindex("\n#endif")
    query = text[start:end] + "\n"
    assert query.count("func entities(") == 2 and query.count("func suggestedEntities(") == 1
    (destination / "OriginalQuery.swift").write_text("import Foundation\n\n" + query)
    receipt["variants"][variant] = {"complete_source_sha256": hashlib.sha256(raw).hexdigest(),
                                    "exact_query_sha256": hashlib.sha256(query.encode()).hexdigest(),
                                    "query_source_start_line": text[:start].count("\n") + 1,
                                    "query_body_rewritten": False}
for path in [fixture / "HanlinQueryBoundary.swift", fixture / "HanlinQueryCancellationChecks.swift", root / policy]:
    (output / path.name).write_bytes(path.read_bytes())
names = re.findall(r'rows.append\(await check\("([^"]+)"', (output / "HanlinQueryCancellationChecks.swift").read_text())
assert len(names) == len(set(names)) == 16
oracle = {"names": names, "baseline_failures": names[:9], "candidate_failures": [],
          "baseline_pass_count": 7, "candidate_pass_count": 16}
(output / "ORACLE.json").write_text(json.dumps(oracle, indent=2) + "\n")
(output / "CAPTURE.json").write_text(json.dumps(receipt, indent=2) + "\n")
pins = {str(p.relative_to(output)): {"bytes": p.stat().st_size, "sha256": hashlib.sha256(p.read_bytes()).hexdigest()}
        for p in output.rglob("*") if p.is_file()}
(output / "MANIFEST.json").write_text(json.dumps(pins, sort_keys=True, indent=2) + "\n")
print(json.dumps({"output": str(output), "files": len(pins), "receipt": receipt}))
