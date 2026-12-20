#!/usr/bin/env python3
"""Exact original background queries, identity codec and explicit service ports."""
import argparse, hashlib, json, re, subprocess
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--source-root", type=Path, required=True)
parser.add_argument("--baseline", required=True)
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()
root, output = args.source_root.resolve(), args.output.resolve()
assert re.fullmatch(r"[0-9a-f]{40}", args.baseline) and not output.exists()
output.mkdir(parents=True)
fixture = root / "Tests/HQ/background-query-cancellation"
relative = "Source/ChavrusaText/SystemIntegration/Background/Intents/MaktabahBackgroundEntities.swift"
def original(path):
    return subprocess.check_output(["git", "-C", str(root), "show", args.baseline + ":" + path])
def sha(raw): return hashlib.sha256(raw).hexdigest()
def declaration(text, marker):
    assert text.count(marker) == 1, marker
    start = text.index(marker); opening = text.index("{", start); depth = 0
    for i in range(opening, len(text)):
        if text[i] == "{": depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0: return text[start:i + 1]
    raise RuntimeError(marker)
receipt = {"baseline_commit": args.baseline, "product_path": relative,
    "scope": "EXACT_SIX_QUERY_METHODS_AND_ORIGINAL_IDENTITY_WITH_DECLARED_NONCOOPERATIVE_SERVICE",
    "native_runtime": "NOT_RUN", "original_library_service": "DECLARATION_PORT",
    "live_app_group": "NOT_OPENED", "network": "NOT_USED", "variants": {}, "domain": {}}
for variant, raw in [("baseline", original(relative)), ("candidate", (root / relative).read_bytes())]:
    dest = output / variant; dest.mkdir()
    (dest / "CompleteOriginal.swift").write_bytes(raw)
    text = raw.decode()
    start = text.index("struct MaktabahBackgroundBookQuery: EntityStringQuery {")
    query = text[start:text.rindex("\n#endif")] + "\n"
    assert query.count("func entities(") == 4 and query.count("func suggestedEntities(") == 2
    (dest / "OriginalQueries.swift").write_text("import Foundation\n\n" + query)
    receipt["variants"][variant] = {"complete_source_sha256": sha(raw),
        "exact_queries_sha256": sha(query.encode()), "query_source_start_line": text[:start].count("\n") + 1,
        "query_bodies_rewritten": False}
domain = output / "domain"; domain.mkdir()
contracts = "Source/Otzaria/Actions/Sources/OtzariaActionCore/Contracts/"
for name in ["ActionJSON.swift", "ActionRequest.swift", "ActionReferences.swift", "ActionSearch.swift"]:
    path = contracts + name; raw = original(path); (domain / name).write_bytes(raw)
    receipt["domain"][path] = {"sha256": sha(raw), "whole_source_exact": True}
identity = "Source/ChavrusaText/SystemIntegration/Background/Core/BackgroundEntityIdentity.swift"
raw = original(identity); (domain / "CompleteIdentity.swift").write_bytes(raw)
assert raw.count(b"import OtzariaActionCore\n") == 1
inline = raw.replace(b"import OtzariaActionCore\n", b"", 1)
(domain / "RuntimeIdentity.swift").write_bytes(inline)
receipt["domain"][identity] = {"sha256": sha(raw), "runtime_import_omission_only": True,
    "runtime_sha256": sha(inline)}
models = "Source/ChavrusaText/SystemIntegration/Background/Core/BackgroundActionSession.swift"
raw = original(models); text = raw.decode()
selected = [declaration(text, "public enum BackgroundActionFailure:"),
            declaration(text, "public struct BackgroundResolvedLocation:")]
body = "\n\n".join(selected) + "\n"
(domain / "RuntimeBackgroundModels.swift").write_text("import Foundation\n\n" + body)
(domain / "IOSBackgroundModels.swift").write_text("import Foundation\nimport OtzariaActionCore\n\n" + body)
(domain / "OriginalBackgroundActionSession.swift").write_bytes(raw)
receipt["domain"][models] = {"sha256": sha(raw), "declarations_exact": [
    {"sha256": sha(s.encode()), "bytes": len(s.encode())} for s in selected]}
for name in ["BackgroundQueryBoundary.swift", "BackgroundQueryCancellationChecks.swift"]:
    (output / name).write_bytes((fixture / name).read_bytes())
names = re.findall(r'rows.append\(await check\("([^"]+)"', (output / "BackgroundQueryCancellationChecks.swift").read_text())
assert len(names) == len(set(names)) == 30
# The COV-01 baseline already includes cancellation handling. Keep the
# original red cases when replaying the pre-cancellation baseline.
failures = ["active_book_batch101", "active_location_batch101"]
if receipt["variants"]["baseline"]["complete_source_sha256"] != "6785b2218fe2ee5a97923ca8dab053486fd67776061764853eb06af8dbbf8e94":
    failures = names[:13] + failures
oracle = {"names": names, "baseline_failures": failures, "candidate_failures": [],
          "baseline_pass_count": len(names) - len(failures), "candidate_pass_count": 30,
          "suspension_cases": names[8:13], "assertions_shared_between_variants": True}
(output / "ORACLE.json").write_text(json.dumps(oracle, indent=2) + "\n")
(output / "CAPTURE.json").write_text(json.dumps(receipt, indent=2) + "\n")
pins = {str(p.relative_to(output)): {"bytes": p.stat().st_size, "sha256": sha(p.read_bytes())}
        for p in output.rglob("*") if p.is_file()}
(output / "MANIFEST.json").write_text(json.dumps(pins, sort_keys=True, indent=2) + "\n")
print(json.dumps({"output": str(output), "files": len(pins), "receipt": receipt}))

