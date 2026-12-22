#!/usr/bin/env python3
"""The system-target generator must not change what the project builds.

Runs Scripts/CI/system-integration-targets.py twice on a scratch copy of the current commit (with the
working copy's generator and manifest) and checks, without a Mac:
- every target builds the same files before and after (by resolved path, not by object ID),
- no phase builds a file twice,
- the second run changes nothing.
Usage: python3 Scripts/CI/test_system_integration_targets_idempotent.py
"""
import importlib.util, re, shutil, subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# In the manifest since 5df0acdd32 (R6 acceptance) but never yet in the project; they are first compiled in the
# next UI-test build. Remove this entry once the project has them.
PENDING = {("Maktabah-iOSUITests", "Sources"): {
    "Maktabah-iOSUITests/SystemIntegrationHanlinAcceptanceTests.swift",
    "Maktabah-iOSUITests/SystemIntegrationHanlinShortcuts.swift",
    "Maktabah-iOSUITests/SystemIntegrationHanlinSupport.swift"}}

def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

def membership(root):
    gen = load(root / "Scripts/CI/system-integration-targets.py", "gen")
    project = load(root / "Scripts/CI/system-integration-project.py", "proj").Project(root / "Maktabah.xcodeproj/project.pbxproj")
    paths = gen.resolved_file_paths(project)
    builds = gen.build_file_refs(project)
    result, duplicates = {}, []
    for tid, name, body in re.findall(r"(?ms)^\t\t([A-F0-9]{24}) /\* ([^*]+?) \*/ = \{\n\t\t\tisa = PBXNativeTarget;(.*?)^\t\t\};", project.text):
        phases = re.search(r"(?ms)buildPhases = \((.*?)\);", body).group(1)
        for phase, kind in re.findall(r"([A-F0-9]{24}) /\* (Sources|Resources) \*/", phases):
            files = [paths.get(ref, ref) for ref in gen.phase_file_refs(project, phase, builds)]
            duplicates += [(name, kind, f) for f in set(files) if files.count(f) > 1]
            result[(name, kind)] = set(files)
    return result, duplicates

def main():
    with tempfile.TemporaryDirectory() as scratch:
        copy = Path(scratch) / "tree"
        subprocess.run(["git", "-C", str(ROOT), "worktree", "add", "-q", "--detach", str(copy), "HEAD"], check=True)
        try:
            for relative in ("Scripts/CI/system-integration-targets.py", "Scripts/CI/system-integration-project.py",
                             "Source/ChavrusaText/SystemIntegration/Targets/targets.json",
                             "Source/ChavrusaText/SystemIntegration/Targets/engine-sources.txt"):
                shutil.copy(ROOT / relative, copy / relative)
            before, before_dups = membership(copy)
            pbx = copy / "Maktabah.xcodeproj/project.pbxproj"
            for run in (1, 2):
                subprocess.run([sys.executable, "Scripts/CI/system-integration-targets.py"], cwd=copy, check=True,
                               stdout=subprocess.DEVNULL)
                if run == 1:
                    first = pbx.read_text(encoding="utf-8")
            second = pbx.read_text(encoding="utf-8")
            after, after_dups = membership(copy)
        finally:
            subprocess.run(["git", "-C", str(ROOT), "worktree", "remove", "--force", str(copy)], check=False)
    failures = []
    for key in sorted(set(before) | set(after)):
        added, removed = after.get(key, set()) - before.get(key, set()), before.get(key, set()) - after.get(key, set())
        added -= PENDING.get(key, set())
        if added or removed:
            failures.append(f"{key}: adds {sorted(added)}, removes {sorted(removed)}")
    new_dups = sorted(set(after_dups) - set(before_dups))
    if new_dups:
        failures.append(f"duplicate build files: {new_dups}")
    if first != second:
        failures.append("the second run changed the project")
    for line in failures:
        print("FAIL", line)
    print("ok" if not failures else f"{len(failures)} problems")
    return 1 if failures else 0

if __name__ == "__main__":
    sys.exit(main())
