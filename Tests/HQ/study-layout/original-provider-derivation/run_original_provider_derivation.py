#!/usr/bin/env python3
"""Run the authenticated original provider recipes in a fresh owned directory.

The recipes remain byte-exact on disk. Only their ROOT AST literal is relocated.
This derives independent test inputs; it never executes an application provider,
hosted observer, UI test, installer, or release workflow.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import os
import platform
import re
import subprocess
import sys

import prepare_original_recipe_review as original

PROVIDER_PATHS = (
    "Source/LibraryBackend", "Source/Otzaria", "Source/Sefaria",
    "Source/SefariaEmbedded", "Vendor/SefariaMobile/Upstream",
    "Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift",
    "Maktabah-iOSNativeTests/StudyLayoutEmbeddedOracleTests.swift",
)
REVIEW_HELPER_SHA = "955bd2dfb58386edac41ce5afdc089c833959cf7b7b3018b4e5634b7a5e01029"
STAGES = tuple(original.SCRIPTS)
PAIRED_FROM = "source-inputs/extended-original/paired-mode/partial-original-provider-cases-extended-paired.json"
PAIRED_TO = "source-inputs/partial-original-provider-cases-extended-paired.json"
FINAL_PARTIAL = "source-inputs/extended-final-flat-46ff0188/partial-original-provider-cases-extended-native.json"
FINAL_AUDIT = "source-inputs/extended-final-flat-46ff0188/original-provider-pack-audit.json"
FINAL_AUDIT_SHA = "fb7b698e301568a623361e908214b0efae279f1997d31436da162c2fd1e3602b"
GENERATED_BEFORE_STAGE = (
    "source-inputs/extended-original/otzaria-full-canonical-paragraph-scan.json",
    "source-inputs/extended-original/otzaria-extended-selected-source-proof.json",
    "source-inputs/extended-original/sefaria-extended-selected-source-proof.json",
    "source-inputs/extended-original/partial-original-provider-cases-extended.json",
    PAIRED_FROM, PAIRED_TO,
    "source-inputs/extended-original/paired-mode/sefaria-ramban-both-original-witness.json",
    FINAL_PARTIAL, FINAL_AUDIT,
)

def require(value, message):
    if not value:
        raise ValueError(message)

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def exact_file(path, maximum=50_000_000):
    path = Path(path).absolute()
    require(path.is_file() and not path.is_symlink() and path.resolve() == path,
            "Missing or linked source file: " + str(path))
    raw = path.read_bytes()
    require(0 <= len(raw) <= maximum, "Source file exceeds declared byte bound")
    return raw

def record(path):
    raw = exact_file(path)
    return {"bytes": len(raw), "sha256": sha(raw)}

def write_new(path, raw):
    path = Path(path)
    require(not path.exists() and not path.is_symlink(), "Refusing to overwrite: " + str(path))
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("xb") as stream:
        stream.write(raw)
    return record(path)

def write_json(path, value):
    return write_new(path, (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode())

def git(repo, *args):
    return subprocess.check_output(["git", *args], cwd=repo, text=True, timeout=30).strip()

def source_identity(repo, expected):
    require(re.fullmatch(r"[0-9a-f]{40}", expected), "Require an exact frozen source SHA")
    require(git(repo, "rev-parse", "HEAD") == expected, "Source checkout differs from the authorized freeze")
    require(not git(repo, "status", "--porcelain"), "Source checkout is dirty")
    return {"sourceSHA": expected,
            "providerObjects": {path: git(repo, "rev-parse", expected + ":" + path) for path in PROVIDER_PATHS}}

def environment():
    require(platform.system() == "Darwin", "Use the original Mac execution environment")
    require(sys.flags.optimize == 0 and __debug__, "Original assert statements must remain enabled")
    require(sha(exact_file(Path(original.__file__).resolve())) == REVIEW_HELPER_SHA,
            "The reviewed ROOT-only relocation helper changed")
    return {"pythonExecutable": str(Path(sys.executable).resolve()),
            "pythonVersion": sys.version, "pythonOptimize": sys.flags.optimize,
            "assertionsEnabled": __debug__, "host": platform.node(),
            "platform": platform.platform(),
            "runner": record(Path(__file__).resolve()),
            "relocationHelper": record(Path(original.__file__).resolve())}

def recovery_records(recovered, receipt_path):
    raw = exact_file(receipt_path)
    receipt = json.loads(raw)
    require(receipt.get("status") == "PASS_ORIGINAL_SEALER_AND_PROVIDER_ORACLE_RECOVERED"
            and receipt.get("archiveVerified") is True
            and receipt.get("archiveSHA256") == original.ARCHIVE_SHA
            and receipt.get("archiveBytes") == 4_433_119_550,
            "Require the actual authenticated original recovery receipt")
    all_records = {}
    for item in receipt["selectedFiles"]:
        path = Path(item["path"])
        require(path.is_relative_to(recovered), "Recovered member escaped its source directory")
        relative = path.relative_to(recovered).as_posix()
        require(relative not in all_records, "Duplicate recovered member")
        all_records[relative] = {key: item[key] for key in ("bytes", "sha256")}
    selected = {path: item for path, item in all_records.items() if original.input_member(path)}
    require(len(selected) == 42 and sum(x["bytes"] for x in selected.values()) == 36_316_250,
            "The reviewed original raw-input inventory changed")
    require(not set(GENERATED_BEFORE_STAGE).intersection(selected),
            "Historical generated observations cannot seed a fresh run")
    return selected, {"bytes": len(raw), "sha256": sha(raw), "archiveSHA256": original.ARCHIVE_SHA}

def execute_stage(args):
    observed = environment()
    runtime = args.runtime_root.absolute()
    require(runtime.resolve() == runtime, "Runtime root is aliased")
    require(args.recipe in STAGES, "Unknown original recipe")
    script = runtime / args.recipe
    raw = original.source_bytes(runtime, args.recipe)
    tree, proof = original.relocation_tree(raw, str(runtime))
    context = {"kind": "ORIGINAL_RECIPE_STAGE_CONTEXT", "recipe": args.recipe,
               "script": {"bytes": len(raw), "sha256": sha(raw)}, "environment": observed,
               "relocation": proof, "startedAt": now(),
               "applicationProviderExecuted": False, "nativeUIAcceptance": False}
    write_json(args.stage_context, context)
    # compile(..., optimize=0) also protects the dynamically executed original
    # asserts from optimization inherited through any future launcher.
    code = compile(tree, str(script), "exec", optimize=0)
    namespace = {"__file__": str(script), "__name__": "__main__", "__package__": None}
    exec(code, namespace)

def derive(args):
    observed = environment()
    recovered = args.recovered.resolve(strict=True)
    repo = args.source_repo.resolve(strict=True)
    source_before = source_identity(repo, args.source_sha)
    selected, custody = recovery_records(recovered, args.recovery_receipt)
    work = args.work_root.absolute()
    require(str(work).startswith("/Users/m1/builds/otz-study-original-provider-derivation-")
            and work.resolve() == work and ".." not in work.parts,
            "Use a distinct owned original-provider workspace")
    require(not work.exists() and not work.is_symlink(), "Retain the existing derivation attempt")
    runtime = work / "provider-oracle"
    # Validate the exact allowed relocation before creating any output.
    relocations = {relative: original.relocation_tree(
        original.source_bytes(recovered, relative), str(runtime))[1] for relative in STAGES}
    work.mkdir()
    report = {"schema": 1, "kind": "FRESH_ORIGINAL_TWO_PROVIDER_DERIVATION",
        "status": "RUNNING", "startedAt": now(), "environment": observed,
        "sourceBefore": source_before, "custody": custody,
        "workspace": str(work), "runtimeRoot": str(runtime),
        "workspaceInitiallyAbsent": True, "historicalDerivedInputsCopied": False,
        "historicalProvenanceRelabelled": False,
        "rawInputsBefore": {}, "stages": [], "handoff": None,
        "applicationProviderExecuted": False, "nativeUIAcceptance": False}
    outcome = None
    try:
        for relative, expected in selected.items():
            raw = exact_file(recovered / relative)
            require({"bytes": len(raw), "sha256": sha(raw)} == expected,
                    "Recovered raw input changed: " + relative)
            require(write_new(runtime / relative, raw) == expected,
                    "Copied raw input differs: " + relative)
            report["rawInputsBefore"][relative] = expected
        for relative in GENERATED_BEFORE_STAGE:
            require(not (runtime / relative).exists(), "Historical generated output was present")
        report["zstdLibrary"] = {"path": str(Path("/opt/homebrew/lib/libzstd.dylib").resolve(strict=True)),
                                **record(Path("/opt/homebrew/lib/libzstd.dylib").resolve(strict=True))}
        write_json(work / "SOURCE-BEFORE.json", source_before)
        write_json(work / "RAW-INPUTS-BEFORE.json", report["rawInputsBefore"])
        write_json(work / "ENVIRONMENT.json", observed)
        env = dict(os.environ)
        env.pop("PYTHONOPTIMIZE", None)
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        for index, relative in enumerate(STAGES, 1):
            if index == 3:
                generated = exact_file(runtime / PAIRED_FROM)
                expected = original.INTERMEDIATES[PAIRED_FROM]
                require(sha(generated) == expected, "Fresh paired handoff digest differs")
                copied = write_new(runtime / PAIRED_TO, generated)
                report["handoff"] = {"from": PAIRED_FROM, "to": PAIRED_TO,
                    **copied, "newSourceOutput": True, "destinationInitiallyAbsent": True}
            context = work / ("STAGE-%02d-CONTEXT.json" % index)
            stdout_path = work / ("STAGE-%02d-STDOUT.json" % index)
            stderr_path = work / ("STAGE-%02d-STDERR.txt" % index)
            command = [sys.executable, "-B", str(Path(__file__).resolve()), "execute-stage",
                "--runtime-root", str(runtime), "--recipe", relative, "--stage-context", str(context)]
            stage = {"index": index, "recipe": relative, "command": command,
                     "startedAt": now(), "status": "RUNNING", "script": selected[relative],
                     "relocation": relocations[relative]}
            report["stages"].append(stage)
            with stdout_path.open("xb") as stdout, stderr_path.open("xb") as stderr:
                result = subprocess.run(command, cwd=work, env=env, stdout=stdout, stderr=stderr, timeout=240)
            stage.update(finishedAt=now(), exit=result.returncode,
                         status="PASS" if result.returncode == 0 else "FAIL",
                         stdout=record(stdout_path), stderr=record(stderr_path))
            require(result.returncode == 0, "Original producer failed: " + relative)
            stage["context"] = record(context)
            source_context = json.loads(exact_file(context))
            require(source_context["script"] == selected[relative]
                    and source_context["relocation"] == relocations[relative]
                    and source_context["environment"] == observed,
                    "Actual child source, relocation or assertion environment differs")
            stage["originalOutput"] = json.loads(exact_file(stdout_path))
        report["rawInputsAfter"] = {relative: record(runtime / relative) for relative in selected}
        require(report["rawInputsAfter"] == report["rawInputsBefore"], "Original raw inputs changed")
        report["sourceAfter"] = source_identity(repo, args.source_sha)
        require(report["sourceAfter"] == source_before, "Frozen source changed during derivation")
        for relative, digest in original.INTERMEDIATES.items():
            require(record(runtime / relative)["sha256"] == digest, "Original intermediate/output digest differs")
        require(record(runtime / FINAL_AUDIT)["sha256"] == FINAL_AUDIT_SHA,
                "The original sealer audit differs")
        report["generatedFiles"] = {path.relative_to(runtime).as_posix(): record(path)
            for path in sorted(runtime.rglob("*")) if path.is_file()
            and path.relative_to(runtime).as_posix() not in selected}
        require(not any(path.is_symlink() for path in runtime.rglob("*")), "Unexpected derived link")
        report["partial"] = {"relativePath": FINAL_PARTIAL, **record(runtime / FINAL_PARTIAL)}
        report["originalAudit"] = {"relativePath": FINAL_AUDIT, **record(runtime / FINAL_AUDIT)}
        write_json(work / "RAW-INPUTS-AFTER.json", report["rawInputsAfter"])
        write_json(work / "SOURCE-AFTER.json", report["sourceAfter"])
        report["status"] = "FRESH_ORIGINAL_INPUT_DERIVATION_PASS_NOT_NATIVE_UI"
    except BaseException as error:
        report["status"] = "FRESH_ORIGINAL_INPUT_DERIVATION_FAILED_PRESERVED"
        report["error"] = {"type": type(error).__name__, "message": str(error)}
        outcome = error
    finally:
        report["finishedAt"] = now()
        result = write_json(work / "RESULT.json", report)
        print(json.dumps({"status": report["status"], "work": str(work),
                          "result": result, "producerStages": len(report["stages"]),
                          "nativeUIAcceptance": False}))
    if outcome is not None:
        raise outcome

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    execute = commands.add_parser("execute-stage")
    execute.add_argument("--runtime-root", required=True, type=Path)
    execute.add_argument("--recipe", required=True)
    execute.add_argument("--stage-context", required=True, type=Path)
    run = commands.add_parser("derive")
    run.add_argument("--source-repo", required=True, type=Path)
    run.add_argument("--source-sha", required=True)
    run.add_argument("--recovered", required=True, type=Path)
    run.add_argument("--recovery-receipt", required=True, type=Path)
    run.add_argument("--work-root", required=True, type=Path)
    args = parser.parse_args()
    execute_stage(args) if args.command == "execute-stage" else derive(args)

if __name__ == "__main__":
    main()
