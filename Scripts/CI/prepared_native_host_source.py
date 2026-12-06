"""Admit exact original post-preparation outputs, never an app/build result.

The original HQ retains the actual CocoaPods products and source observations.
This explicit phase proof authenticates those receipts and every current input.
The ordinary clean-source route and successful-build reuse contract are separate.
"""
import copy
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
import runpy
import subprocess
import xml.etree.ElementTree as ET

FIELD = "prepared_native_host_source"
SCHEMA = "otzaria.original-prepared-native-host-source/1"
SCOPE = "ORIGINAL_GENERATED_INPUTS_ONLY_NO_BUILD_OR_RUNTIME_ACCEPTANCE"
MODULE = "Scripts/CI/prepared_native_host_source.py"
HQ = "Scripts/CI/hq-stage2-focused-apple.py"
INPUTS = "Scripts/CI/hq-stage2-focused-apple.inputs.json"
PROJECT = "Maktabah.xcodeproj/project.pbxproj"
PRIVACY = "Source/PrivacyInfo.xcprivacy"
LOCK = "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
WORKSPACE = "Maktabah.xcworkspace/contents.xcworkspacedata"
WORKSPACE_LOCK = "Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved"
OUTPUTS = (PROJECT, PRIVACY, ".xcode.env", ".xcode.env.local", WORKSPACE, WORKSPACE_LOCK, "Podfile.lock")
TRACKED = {PROJECT, PRIVACY}
REACT_ROOT = "Vendor/SefariaMobile/Upstream"
REACT_GENERATORS = {
    "node_modules/react-native/scripts/react_native_pods.rb": "bd090959a5ff31edcd1c391a44a4e5f342969a33e11f9d4ecd457bda2a2eef73",
    "node_modules/react-native/scripts/cocoapods/utils.rb": "fbfc6134fcd70219565865d3bd3f3d16cd523e39fb34cc4da3fe2a9d83880f5f",
}
PRODUCERS = (HQ, "Scripts/CI/original_expo_provider_generation.py",
             "Scripts/CI/glog-textual-headers.rb",
             "Scripts/CI/hq-original-editor-distribution.py",
             "Scripts/CI/hq-original-editor-ruby-context.rb", "Scripts/CI/hq-original-editor-app-target.rb",
             "Podfile", LOCK, INPUTS)


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def canonical(value):
    return digest(json.dumps(value, sort_keys=True, separators=(",", ":")).encode())


def git(root, *args, input=None):
    return subprocess.check_output(["git", *args], cwd=root, input=input,
        env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0"), timeout=90)


def owned(root, name):
    require(isinstance(name, str) and name and PurePosixPath(name).as_posix() == name
            and not PurePosixPath(name).is_absolute() and ".." not in name.split("/")
            and "." not in name.split("/") and "\\" not in name, "Unsafe prepared source path")
    path = root / name
    require(path.is_file() and not path.is_symlink() and path.resolve() == path,
            "Missing or aliased original prepared input: " + name)
    return path


def record(root, name):
    raw = owned(root, name).read_bytes()
    return {"bytes": len(raw), "sha256": digest(raw)}


def committed(root, name):
    raw = owned(root, name).read_bytes()
    require(raw == git(root, "show", "HEAD:" + name), "Prepared producer source changed: " + name)
    return raw


def module(root, name):
    before = committed(root, name)
    result = runpy.run_path(str(root / name))
    require(committed(root, name) == before, "Prepared verifier changed during import")
    return result


def evidence_directory(root, value):
    require(isinstance(value, str) and value.startswith("build/") and ".." not in value.split("/")
            and "." not in value.split("/") and PurePosixPath(value).as_posix() == value,
            "Original preparation evidence must be an explicit build/ directory")
    path = root / value
    require(path.is_dir() and not path.is_symlink() and path.resolve() == path,
            "Aliased or absent original preparation evidence")
    return path


def relative_evidence(root, evidence, value):
    path = Path(value)
    require(path.is_absolute() and path.resolve() == path and path.is_relative_to(evidence),
            "Foreign or aliased prepared producer receipt")
    name = path.relative_to(root).as_posix()
    owned(root, name)
    return name


def validate_workspace(raw):
    value = ET.fromstring(raw)
    require(value.tag == "Workspace" and value.attrib == {"version": "1.0"}
            and [(c.tag, c.attrib, list(c)) for c in value] == [
                ("FileRef", {"location": "group:Maktabah.xcodeproj"}, []),
                ("FileRef", {"location": "group:Pods/Pods.xcodeproj"}, [])],
            "Generated workspace contains missing or foreign project references")


def validate_environment(root, native):
    require(owned(root, ".xcode.env").read_bytes() == b"export NODE_BINARY=$(command -v node)\n",
            "Generated React environment differs from its original producer")
    raw = owned(root, ".xcode.env.local").read_text()
    match = re.fullmatch(r"export NODE_BINARY=(/[-A-Za-z0-9_./@+]+)\n", raw)
    require(match is not None, "Generated local Node environment is not one exact executable")
    node = Path(match[1])
    require(node.is_file() and not node.is_symlink() and node.resolve() == node,
            "Generated Node executable is missing or aliased")
    require(subprocess.check_output([str(node), "--version"], text=True, timeout=30).strip() == native["node"]
            and subprocess.check_output([str(node), "--print", "process.argv[0]"], text=True, timeout=30).strip() == str(node),
            "Generated Node environment differs from the actual original runtime")
    inputs = {}
    for name, expected in REACT_GENERATORS.items():
        relative = REACT_ROOT + "/" + name
        row = record(root, relative)
        require(row["sha256"] == expected, "Original pinned React environment generator changed")
        inputs[relative] = row
    return {"executable": str(node), "bytes": node.stat().st_size,
            "sha256": digest(node.read_bytes()), "generators": inputs}


def validate_privacy(root, evidence, report, hq):
    original = git(root, "show", "HEAD:" + PRIVACY)
    current = owned(root, PRIVACY).read_bytes()
    require(owned(root, str((evidence / "privacy-original.xcprivacy").relative_to(root))).read_bytes() == original
            and owned(root, str((evidence / "privacy-generated.xcprivacy").relative_to(root))).read_bytes() == current,
            "Original CocoaPods privacy snapshots changed")
    rows = report.get("generated_configuration", [])
    require(isinstance(rows, list) and len(rows) == 1 and rows[0].get("path") == PRIVACY,
            "Missing or ambiguous original generated privacy declaration")
    row = rows[0]
    require(row.get("origin") == "Original React Native CocoaPods privacy aggregation"
            and row.get("original_git_blob") == git(root, "rev-parse", "HEAD:" + PRIVACY).decode().strip()
            and row.get("original_sha256") == digest(original)
            and row.get("compiled_sha256") == digest(current)
            and row.get("all_other_declarations_unchanged") is True
            and row.get("all_original_reasons_retained") is True,
            "Original privacy source or preservation receipt changed")
    observed, inputs = {}, {}
    for addition in row["added_reasons"]:
        key = (addition["category"], addition["reason"])
        require(key not in observed and addition["dependency_inputs"], "Duplicate or unproven privacy reason")
        observed[key] = addition["dependency_inputs"]
        for item in addition["dependency_inputs"]:
            path = owned(root, item["path"])
            raw = path.read_bytes()
            retained = relative_evidence(root, evidence, str(evidence / item["artifact_path"]))
            require(digest(raw) == item["sha256"] and owned(root, retained).read_bytes() == raw
                    and addition["reason"] in hq["privacy_categories"](plistlib.loads(raw)).get(addition["category"], set()),
                    "Generated privacy reason lost its actual original dependency")
            inputs[item["path"]] = record(root, item["path"])
            inputs[retained] = record(root, retained)
    require(hq["validate_privacy_delta"](plistlib.loads(original), plistlib.loads(current), observed)
            == row["added_reasons"], "Original privacy validator rejected the generated declarations")
    return inputs


def validate_actual_sources(root, evidence, report):
    expected = {}
    for entry in git(root, "ls-tree", "-r", "-z", "HEAD", "--", "Source", "Vendor").split(b"\0"):
        if not entry:
            continue
        metadata, path = entry.split(b"\t", 1)
        if metadata.split()[1] == b"blob":
            name = path.decode()
            owned(root, name)
            expected[name] = metadata.split()[2].decode()
    require(expected, "Prepared source inventory is empty")
    actual = git(root, "hash-object", "--no-filters", "--stdin-paths",
                 input=("\n".join(expected) + "\n").encode()).decode().splitlines()
    require(len(actual) == len(expected), "Prepared source inventory is incomplete")
    observed = dict(zip(expected, actual))
    require(all(observed[name] == blob for name, blob in expected.items() if name != PRIVACY),
            "Preparation changed a current application or Vendor source")
    path = relative_evidence(root, evidence, str(evidence / "actual-source-inputs.json"))
    require(json.loads(owned(root, path).read_bytes()) == observed
            and report.get("actual_source_inputs_verified") == len(expected),
            "Original actual source receipt differs from the prepared checkout")
    return record(root, path)


def validate_packages(root, report):
    lock = committed(root, LOCK)
    rows = json.loads(lock)["pins"]
    pins = {row["identity"]: row["state"]["revision"] for row in rows}
    require(pins and len(pins) == len(rows) and pins == report.get("package_pins")
            and digest(lock) == report.get("package_resolved_sha256")
            and owned(root, WORKSPACE_LOCK).read_bytes() == lock,
            "Original canonical/workspace package lock or pin identity changed")
    actual = report.get("actual_package_checkouts")
    require(isinstance(actual, dict) and set(actual) == set(pins), "Incomplete original resolved package receipt")
    folders = {}
    base = root / "build/SourcePackages/checkouts"
    require(base.is_dir() and base.resolve() == base, "Missing or aliased original checkouts")
    for path in base.iterdir():
        if path.is_dir():
            require(path.name.casefold() not in folders, "Ambiguous package checkout")
            folders[path.name.casefold()] = path
    for name, revision in pins.items():
        folder = folders.get(name.casefold())
        require(folder is not None and folder.resolve() == folder and not folder.is_symlink(),
                "Missing or aliased original package checkout: " + name)
        require(actual[name] == {"head": revision, "status": "CLEAN"}
                and git(folder, "rev-parse", "HEAD").decode().strip() == revision
                and not git(folder, "status", "--porcelain").strip(),
                "Prepared package source differs from the original resolved pin: " + name)
    return pins


def project_observation(root, evidence, report):
    native = report["native_context"]
    retained = relative_evidence(root, evidence, str(evidence / "generated-Maktabah-project.pbxproj"))
    original = owned(root, retained).read_bytes()
    current = owned(root, PROJECT).read_bytes()
    before = native.get("pre_original_editor_project_sha256")
    if before is None:
        require(current == original and native["generated_project_sha256"] == digest(original),
                "Prepared CocoaPods project differs from its original retained output")
    else:
        require(before == digest(original), "Original editor project lost its CocoaPods predecessor")
        prefix = evidence / "original-editor"
        plan = json.loads(owned(root, relative_evidence(root, prefix, str(prefix / "app-target-plan.json"))).read_bytes())
        receipt = json.loads(owned(root, relative_evidence(root, prefix, str(prefix / "app-target-configuration.json"))).read_bytes())
        final = owned(root, relative_evidence(root, prefix, str(prefix / "generated-Maktabah-project.pbxproj"))).read_bytes()
        admission = owned(root, relative_evidence(root, prefix, str(prefix / "distribution-admission.json"))).read_bytes()
        require(plan.get("target") == "Maktabah-iOS" and plan.get("before_project_sha256") == before
                and plan.get("receipt_sha256") == digest(admission)
                and receipt.get("status") == "APP_TARGET_ONLY_CONFIGURED"
                and receipt.get("target") == "Maktabah-iOS"
                and receipt.get("before_project_sha256") == before
                and receipt.get("after_project_sha256") == native["generated_project_sha256"] == digest(current)
                and receipt.get("all_other_objects_unchanged") is True and final == current
                and isinstance(report.get("original_editor_distribution"), dict)
                and all(report["original_editor_distribution"].get(k) == v for k, v in json.loads(admission).items())
                and set(report["original_editor_distribution"]) - set(json.loads(admission)) <= {"consumer_runtime_absence"},
                "Original editor project transition lacks its exact original plan/output/preservation")
    return record(root, retained)


def observe(root, config, report, output):
    root = Path(root)
    require(root.is_absolute() and root.resolve() == root and isinstance(report, dict),
            "Prepared source must use its physical application root")
    evidence = evidence_directory(root, output)
    head = git(root, "rev-parse", "HEAD").decode().strip()
    require(config == json.loads(committed(root, INPUTS))
            and config.get("hanlin_source_mode") == "application-v1"
            and report.get("checkout_sha") == head
            and report.get("application_source_sha") == config["application_source_sha"]
            and report.get("inputs_sha256") == digest(committed(root, INPUTS))
            and report.get("application_trees") == config["application_trees"]
            and all(git(root, "rev-parse", "HEAD:" + path).decode().strip() == tree
                    for path, tree in config["application_trees"].items()),
            "Prepared host source/configuration differs from its original preflight")
    canonical_project = git(root, "show", "HEAD:" + PROJECT)
    require(report.get("canonical_project_sha256") == digest(canonical_project)
            and report.get("hanlin_gitlink") == config["hanlin_gitlink"]
                == git(root, "rev-parse", "HEAD:Vendor/HanlinSDK").decode().strip(),
            "Prepared canonical project or original SDK pin changed")
    producers = {name: {"bytes": len(raw), "sha256": digest(raw)}
                 for name in PRODUCERS for raw in [committed(root, name)]}
    require(report.get("validator_sha256") == producers[HQ]["sha256"],
            "Prepared original HQ producer implementation changed")
    native = report.get("native_context")
    require(isinstance(native, dict) and native.get("podfile_sha256") == producers["Podfile"]["sha256"],
            "Prepared Podfile differs from the original source")
    require(native.get("gitlink") == config["sefaria_gitlink"]
                == git(root / REACT_ROOT, "rev-parse", "HEAD").decode().strip()
            and owned(root, REACT_ROOT + "/package-lock.json").read_bytes()
                == git(root / REACT_ROOT, "show", "HEAD:package-lock.json")
            and record(root, REACT_ROOT + "/package-lock.json")["sha256"] == native.get("npm_lock_sha256"),
            "Prepared React source or original npm lock changed")
    sdk = module(root, "Scripts/CI/hq-original-editor-distribution.py")
    ruby = native.get("original_editor_pod_ruby_context")
    require(isinstance(ruby, dict) and ruby.get("command") == ["pod", "install"]
            and ruby.get("returncode") == 0, "Missing or failed original pod observation")
    for field in ("request_path", "receipt_path"):
        relative_evidence(root, evidence, ruby[field])
    require(sdk["admit_pod_ruby_context"](root, ruby, ruby["returncode"]) == ruby,
            "Original pod producer/process/source observation differs")
    require(owned(root, "Podfile.lock").read_bytes() == owned(root, "Pods/Manifest.lock").read_bytes()
            and record(root, "Podfile.lock")["sha256"] == native["pod_lock_sha256"]
            and record(root, WORKSPACE)["sha256"] == native["workspace_sha256"],
            "Original installed Pods or workspace output changed")
    validate_workspace(owned(root, WORKSPACE).read_bytes())
    environment = validate_environment(root, native)
    hq = module(root, HQ)
    privacy = validate_privacy(root, evidence, report, hq)
    source_inputs = validate_actual_sources(root, evidence, report)
    pins = validate_packages(root, report)
    require(native["staged_workspace_package_lock_sha256"] == report["package_resolved_sha256"],
            "Original staged workspace lock differs")
    pod_project = project_observation(root, evidence, report)
    retained = {}
    names = ["generated-Maktabah-project.pbxproj", "privacy-original.xcprivacy", "privacy-generated.xcprivacy",
             "resolved-Podfile.lock", "resolved-Package.resolved", "workspace-Package.resolved",
             "actual-source-inputs.json", "generated-pods-project.diff",
             "original-editor/pod-ruby-request.json", "original-editor/pod-ruby-context.json"]
    for name in names:
        path = relative_evidence(root, evidence, str(evidence / name))
        retained[path] = record(root, path)
    require(owned(root, str((evidence / "resolved-Podfile.lock").relative_to(root))).read_bytes()
                == owned(root, "Podfile.lock").read_bytes()
            and all(owned(root, str((evidence / name).relative_to(root))).read_bytes() == committed(root, LOCK)
                    for name in ("resolved-Package.resolved", "workspace-Package.resolved")),
            "Retained original dependency locks changed")
    expo = native["expo_provider_membership"]
    name = relative_evidence(root, evidence, expo["path"])
    require(record(root, name)["sha256"] == expo["sha256"], "Original Expo membership receipt changed")
    membership = json.loads(owned(root, name).read_bytes())
    require(membership.get("status") == "EXACT_ORIGINAL_EXPO_PROVIDER_TARGET_MEMBERSHIP"
            and membership.get("project_sha256") == pod_project["sha256"],
            "Original Expo membership belongs to another generated project")
    generation = native.get("expo_provider_generation")
    require(isinstance(generation, dict), "Missing original Expo target generation evidence")
    generation_path = relative_evidence(root, evidence, generation["path"])
    require(record(root, generation_path)["sha256"] == generation["sha256"],
            "Original Expo target generation evidence changed")
    hq["verify_generated_expo_provider_witness"](report, membership)
    for row in native["generated_expo_providers"]:
        require(record(root, row["path"])["sha256"] == row["sha256"], "Original generated Expo source changed")
    retained[generation_path] = record(root, generation_path)
    retained[name] = record(root, name)
    outputs = {name: record(root, name) for name in OUTPUTS}
    outputs[PROJECT] = pod_project
    baseline_native = copy.deepcopy(native)
    baseline_native.pop("pre_original_editor_project_sha256", None)
    baseline_native["generated_project_sha256"] = pod_project["sha256"]
    return {"schema": SCHEMA, "scope": SCOPE, "root": str(root), "checkout_sha": head,
            "application_source_sha": config["application_source_sha"], "output": output,
            "inputs_sha256": report["inputs_sha256"], "canonical_project_sha256": digest(canonical_project),
            "producers": producers, "outputs": outputs, "retained": retained, "environment": environment,
            "native_context": baseline_native, "generated_configuration": copy.deepcopy(report["generated_configuration"]),
            "privacy_inputs": privacy, "actual_source_inputs": source_inputs,
            "package_pins": pins, "app_build_accepted": False, "runtime_accepted": False}


def capture(root, config, report, output):
    require(FIELD not in report, "Preserve the original prepared source phase proof")
    return observe(root, config, report, output)


def verify(root, config, report):
    require(isinstance(report, dict) and isinstance(report.get(FIELD), dict),
            "Prepared host requires its explicit original phase proof")
    proof = report[FIELD]
    require(proof.get("schema") == SCHEMA and proof.get("scope") == SCOPE
            and proof.get("app_build_accepted") is False and proof.get("runtime_accepted") is False,
            "Prepared source proof cannot confer build or runtime acceptance")
    observed = observe(root, config, report, proof.get("output"))
    require(observed == proof, "Original prepared source payload or provenance changed")
    return {(" M " if name in TRACKED else "?? ") + name for name in OUTPUTS}


def successful_build_report(root):
    """Explicit post-build callers may consume only the actual successful HQ."""
    path = owned(Path(root), "build/hq-stage2/result.json")
    report = json.loads(path.read_bytes())
    require(report.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS"
            and report.get("scope") == "SIMULATOR_BUILD_FOR_REAL_UI"
            and report.get("checkout_sha") == git(root, "rev-parse", "HEAD").decode().strip()
            and FIELD in report, "Post-build source verification requires its real same-SHA successful HQ")
    return report
