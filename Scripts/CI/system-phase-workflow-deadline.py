#!/usr/bin/env python3
"""Prepare/verify only the additive self-hosted system-phase job deadline.

The original production job remains the authority for all native and Release
acceptance. This module changes no selected case, per-case bound, or result.
"""
import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import subprocess

ROOT = Path(__file__).resolve().parents[2]
SELF_PATH = "Scripts/CI/system-phase-workflow-deadline.py"
WORKFLOW = ".github/workflows/sefaria-embedded-validation.yml"
JOB = "runtime27-release-production"
STAGES = "Scripts/CI/runtime27-release-stages.py"
POLICY = "Tests/HQ/system-integration/runtime/runtime_policy.py"
SELECTION = "Tests/HQ/system-integration/runtime/selected-methods.json"
MANIFEST = "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
BASE_SOURCE = "503a5eebe83da83d070c9e73d53dac674114f4bb"
BASE_JOB_SHA256 = "d06cc324c7d6a260ed9488fdada1aa7e60f24ca30ccfc4d6235d075af1c34b7e"
ORIGINAL_JOB_MINUTES = 300
ORIGINAL_PRODUCTION_SECONDS = 7200
ORIGINAL_RESTORATION_SECONDS = 4200
TOKEN_LIFETIME_MINUTES = 1440
SELF_HOSTED_JOB_LIMIT_MINUTES = 5 * 24 * 60
GUARD_NAME = "Validate source-bound system phase workflow deadline"
GUARD = """      - name: Validate source-bound system phase workflow deadline
        env:
          SYSTEM_WORKFLOW_SOURCE_SHA: ${{ github.workflow_sha }}
          SYSTEM_WORKFLOW_REF: ${{ github.workflow_ref }}
          SYSTEM_RUNNER_ENVIRONMENT: ${{ runner.environment }}
          SYSTEM_RUNNER_ROUTE: ${{ inputs.runner_route }}
        run: python3 Scripts/CI/system-phase-workflow-deadline.py verify --github --report build/artifacts/runtime27/system-phase-workflow-deadline.json
"""
CHECKOUT = """      - uses: actions/checkout@v4
        with:
          ref: ${{ inputs.hq_stage2_expected_sha }}
          fetch-depth: 0
"""
JOB_PATTERN = re.compile(r"(?ms)^  " + re.escape(JOB) + r":\n.*?(?=^  [A-Za-z0-9_-]+:\n|\Z)")
TIMEOUT_PATTERN = re.compile(r"(?m)^    timeout-minutes: [^\n]+\n")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git_bytes(repo, *arguments):
    environment = dict(os.environ, GIT_ATTR_NOSYSTEM="1")
    return subprocess.check_output(["git", *arguments], cwd=repo, env=environment,
                                   stderr=subprocess.PIPE, timeout=60)


def regular(repo, relative):
    repo = Path(repo).resolve()
    path = repo / relative
    require(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(repo),
            "Missing or redirected workflow input: " + relative)
    require(not any(parent.is_symlink() for parent in path.parents if parent != repo),
            "Workflow input has a symlink parent: " + relative)
    return path.read_bytes()


def committed(repo, relative):
    data = regular(repo, relative)
    require(data == git_bytes(repo, "show", "HEAD:" + relative),
            "Workflow input differs from its exact committed bytes: " + relative)
    return data


def original_bounds(source):
    assignments = {}
    for node in ast.parse(source).body:
        if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
            if node.targets[0].id in {"PRODUCTION_BUDGET_SECONDS", "INPUT_RESTORATION_BUDGET_SECONDS"}:
                require(node.targets[0].id not in assignments, "Duplicate original orchestration bound")
                assignments[node.targets[0].id] = ast.literal_eval(node.value)
    require(assignments == {"PRODUCTION_BUDGET_SECONDS": ORIGINAL_PRODUCTION_SECONDS,
                            "INPUT_RESTORATION_BUDGET_SECONDS": ORIGINAL_RESTORATION_SECONDS},
            "The original production/restoration bounds changed and need separate review")
    return assignments


def deadline(additional_seconds):
    require(type(additional_seconds) is int and additional_seconds >= 0,
            "Invalid source-owned additional orchestration budget")
    minutes = ORIGINAL_JOB_MINUTES + (additional_seconds + 59) // 60
    require(minutes < TOKEN_LIFETIME_MINUTES and minutes <= SELF_HOSTED_JOB_LIMIT_MINUTES,
            "Phase envelope cannot fit within the original token/job lifetime")
    return minutes


def budget(repo):
    repo = Path(repo).resolve()
    sources = {SELF_PATH: committed(repo, SELF_PATH), STAGES: committed(repo, STAGES)}
    original_bounds(sources[STAGES])
    manifest_exists = git_bytes(repo, "ls-tree", "--name-only", "HEAD", "--", MANIFEST).decode().strip() == MANIFEST
    require(manifest_exists == ((repo / MANIFEST).exists() or (repo / MANIFEST).is_symlink()),
            "Shipping phase manifest presence differs from the exact commit")
    if manifest_exists:
        for name in (POLICY, SELECTION, MANIFEST):
            sources[name] = committed(repo, name)
        document = json.loads(sources[MANIFEST])
        if document.get("engineSources"):
            name = document["engineSources"]
            sources[name] = committed(repo, name)
        if document.get("releasePhase") == "R6":
            name = "Tests/HQ/system-integration/runtime/hanlin_runtime_evidence.py"
            sources[name] = committed(repo, name)
        policy = runpy.run_path(str(repo / POLICY))
        selected = policy["orchestration_budget"](repo)
        require(selected.get("phase") in {"R2", "R3", "R4", "R5", "R6"}, "Unknown shipping system phase")
    else:
        selected = {"phase": None, "additionalSeconds": 0}
    minutes = deadline(selected["additionalSeconds"])
    require(manifest_exists or minutes == ORIGINAL_JOB_MINUTES, "Main-only R1 must retain its original deadline")
    return {
        "schema": "otzaria.system-phase-workflow-deadline/1",
        "phase": selected["phase"], "originalJobMinutes": ORIGINAL_JOB_MINUTES,
        "originalProductionSeconds": ORIGINAL_PRODUCTION_SECONDS,
        "originalRestorationSeconds": ORIGINAL_RESTORATION_SECONDS,
        "originalSetupArtifactMarginSeconds": ORIGINAL_JOB_MINUTES * 60
            - ORIGINAL_PRODUCTION_SECONDS - ORIGINAL_RESTORATION_SECONDS,
        "systemBudget": selected, "jobMinutes": minutes,
        "requiresSelfHosted": selected["phase"] is not None,
        "limits": {"githubTokenMinutes": TOKEN_LIFETIME_MINUTES,
                   "selfHostedJobMinutes": SELF_HOSTED_JOB_LIMIT_MINUTES},
        "sourceSHA256": {name: sha(data) for name, data in sources.items()},
        "originalWorkflowSource": BASE_SOURCE, "originalJobSHA256": BASE_JOB_SHA256,
        "nativeExecutions": 0, "releaseAcceptance": False,
        "scope": "Summed worst-case orchestration caps; unchanged native/UI cases remain mandatory",
    }


def render(data, plan):
    text = data.decode("utf-8")
    require("\r" not in text, "Workflow must use its canonical Git LF bytes")
    matches = list(JOB_PATTERN.finditer(text))
    require(len(matches) == 1, "Require exactly one original production job")
    match = matches[0]
    original = match.group(0)
    require(original.count(GUARD_NAME) == original.count(GUARD) <= 1,
            "Unexpected or altered phase deadline verifier")
    normalized = original.replace(GUARD, "")
    require(len(TIMEOUT_PATTERN.findall(normalized)) == 1, "Ambiguous original job deadline")
    normalized = TIMEOUT_PATTERN.sub("    timeout-minutes: 300\n", normalized)
    require(sha(normalized.encode("utf-8")) == BASE_JOB_SHA256,
            "Original production steps, assertions or per-step bounds changed")
    require(normalized.count(CHECKOUT) == 1, "Original exact checkout boundary changed")
    require("        timeout-minutes:" not in normalized,
            "An explicit step timeout would truncate this sequential phase envelope")
    if plan["phase"] is None:
        require(original == normalized, "Main-only R1 workflow must stay byte-identical")
        return data
    updated = TIMEOUT_PATTERN.sub("    timeout-minutes: " + str(plan["jobMinutes"]) + "\n", normalized)
    updated = updated.replace(CHECKOUT, CHECKOUT + GUARD)
    return (text[:match.start()] + updated + text[match.end():]).encode("utf-8")


def verify_github(repo, workflow, plan, environment):
    if plan["phase"] is None:
        return {"required": False}
    require(environment.get("GITHUB_ACTIONS") == "true"
            and environment.get("GITHUB_JOB") == JOB
            and environment.get("GITHUB_REPOSITORY") == "davidpovarsky/Maktabah",
            "Phase deadline check must run in its original GitHub production job")
    require(environment.get("SYSTEM_RUNNER_ENVIRONMENT") == "self-hosted"
            and environment.get("SYSTEM_RUNNER_ROUTE") == "system-integration",
            "System phases require the existing system-integration self-hosted route")
    source_sha = environment.get("SYSTEM_WORKFLOW_SOURCE_SHA", "")
    require(re.fullmatch(r"[0-9a-f]{40}", source_sha) is not None, "Missing actual workflow definition SHA")
    reference = environment.get("SYSTEM_WORKFLOW_REF", "")
    require(reference.startswith("davidpovarsky/Maktabah/" + WORKFLOW + "@")
            and len(reference.rsplit("@", 1)[-1]) > 0, "Unexpected actual workflow definition")
    require(git_bytes(repo, "show", source_sha + ":" + WORKFLOW) == workflow,
            "Actual running workflow differs from the checked-out source-bound deadline")
    return {"required": True, "workflowSourceSHA": source_sha, "workflowRef": reference,
            "runnerEnvironment": "self-hosted", "runnerRoute": "system-integration"}


def prepare(repo):
    repo = Path(repo).resolve()
    plan = budget(repo)
    tracked = git_bytes(repo, "show", "HEAD:" + WORKFLOW)
    expected = render(tracked, plan)
    actual = regular(repo, WORKFLOW)
    require(actual in (tracked, expected), "Workflow contains an unrelated uncommitted change")
    changed = actual != expected
    if changed:
        (repo / WORKFLOW).write_bytes(expected)
    return {**plan, "status": "SOURCE_PREPARATION_ONLY", "changed": changed,
            "workflow": WORKFLOW, "beforeSHA256": sha(tracked), "afterSHA256": sha(expected)}


def verify(repo, *, github=False, environment=None):
    repo = Path(repo).resolve()
    plan = budget(repo)
    workflow = committed(repo, WORKFLOW)
    require(render(workflow, plan) == workflow, "Workflow deadline was not generated for the current phase")
    actual = verify_github(repo, workflow, plan, os.environ if environment is None else environment) if github else None
    return {**plan, "status": "SOURCE_DEADLINE_VERIFIED_NO_EXECUTION_CREDIT",
            "checkoutSHA": git_bytes(repo, "rev-parse", "HEAD").decode().strip(),
            "workflow": WORKFLOW, "workflowSHA256": sha(workflow), "github": actual}


def write_report(repo, name, result):
    path = Path(name)
    require(not path.is_absolute() and path.parts[:1] == ("build",)
            and ".." not in path.parts, "Deadline receipt must be in owned build output")
    destination = Path(repo) / path
    require(not destination.is_symlink() and not any(p.is_symlink() for p in destination.parents),
            "Deadline receipt path is redirected")
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("command", choices=("prepare", "verify"))
    parser.add_argument("--repo", type=Path, default=ROOT)
    parser.add_argument("--github", action="store_true")
    parser.add_argument("--report")
    args = parser.parse_args()
    require(not args.github or args.command == "verify", "GitHub context is only checked by verification")
    try:
        result = prepare(args.repo) if args.command == "prepare" else verify(args.repo, github=args.github)
    except Exception as error:
        if args.report:
            write_report(args.repo, args.report, {
                "schema": "otzaria.system-phase-workflow-deadline/1", "status": "SOURCE_DEADLINE_REFUSED",
                "errorType": type(error).__name__, "error": str(error),
                "nativeExecutions": 0, "releaseAcceptance": False,
            })
        raise
    if args.report:
        write_report(args.repo, args.report, result)
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
