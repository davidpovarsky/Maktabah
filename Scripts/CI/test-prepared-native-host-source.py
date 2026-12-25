#!/usr/bin/env python3
"""Real-Git prepared-source controls; tiny producer/package fixtures, no app claim."""
import base64
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import plistlib
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))
spec = importlib.util.spec_from_file_location("prepared_host", CI / "prepared_native_host_source.py")
H = importlib.util.module_from_spec(spec)
spec.loader.exec_module(H)
HQ = runpy.run_path(str(CI / "hq-stage2-focused-apple.py"))
SDK = runpy.run_path(str(CI / "hq-original-editor-distribution.py"))
COMPOSED = runpy.run_path(str(CI / "reviewed_composed_notebook_vendor.py"))
REAL_RUN = runpy.run_path
fixture_spec = importlib.util.spec_from_file_location("original_expo_fixture", CI / "original_expo_fixture.py")
fixture = importlib.util.module_from_spec(fixture_spec)
fixture_spec.loader.exec_module(fixture)
EXPO_PACKET = fixture.packet()
EXPO = runpy.run_path(str(CI / "original_expo_provider_generation.py"))


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


class Fixture:
    def __init__(self):
        self.temp = tempfile.TemporaryDirectory(prefix="prepared-host-control-")
        self.root = Path(self.temp.name).resolve()
        self.evidence = self.root / "build/hq-stage2"
        self.evidence.mkdir(parents=True)
        self.init(self.root)
        self.put(".gitignore", "build/\nPods/\n")
        self.put(H.PROJECT, "// original canonical project fixture\n")
        self.put("Source/Original.swift", "let original = 1\n")
        self.original_privacy = {
            "NSPrivacyTracking": False, "NSPrivacyTrackingDomains": [],
            "NSPrivacyCollectedDataTypes": [],
            "NSPrivacyAccessedAPITypes": [{"NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
                                          "NSPrivacyAccessedAPITypeReasons": ["CA92.1"]}]}
        self.put(H.PRIVACY, plistlib.dumps(self.original_privacy))
        self.expo_graph = copy.deepcopy(EXPO_PACKET["graph"])
        self.expo_members = copy.deepcopy(EXPO_PACKET["members"])
        for name, encoded in EXPO_PACKET["files_base64"].items():
            raw = base64.b64decode(encoded).replace(EXPO_PACKET["original_root"].encode(), str(self.root).encode())
            self.put(name, raw)
        for member in self.expo_members:
            self.put(member["path"], base64.b64decode(EXPO_PACKET["pod_provider_base64"]))
        self.init(self.root / H.REACT_ROOT)
        self.put(H.REACT_ROOT + "/.gitignore", "node_modules/\n")
        self.put(H.REACT_ROOT + "/package-lock.json", '{"lockfileVersion":3}\n')
        self.react = self.commit(self.root / H.REACT_ROOT)
        self.init(self.root / "Vendor/HanlinSDK")
        self.put("Vendor/HanlinSDK/Package.swift", "// original SDK boundary fixture\n")
        self.sdk = self.commit(self.root / "Vendor/HanlinSDK")
        self.packages = {}
        for name in ("one", "two"):
            folder = self.root / "build/SourcePackages/checkouts" / name
            self.init(folder)
            (folder / "Package.swift").write_text("// original package " + name + "\n")
            self.packages[name] = self.commit(folder)
        lock = {"version": 3, "pins": [
            {"identity": name, "state": {"revision": revision}}
            for name, revision in self.packages.items()]}
        self.put(H.LOCK, json.dumps(lock) + "\n")
        for name in H.PRODUCERS:
            if name in (H.INPUTS, H.LOCK):
                continue
            self.put(name, (CI / Path(name).name).read_bytes() if name.startswith("Scripts/CI/") else "# fixture Podfile\n")
        self.put(H.MODULE, (CI / "prepared_native_host_source.py").read_bytes())
        source = self.commit(self.root)
        self.config = {"hanlin_source_mode": "application-v1", "application_source_sha": source,
            "hanlin_gitlink": self.sdk, "sefaria_gitlink": self.react,
            "application_trees": {name: self.git("rev-parse", "HEAD:" + name).decode().strip()
                                  for name in ("Source", "Vendor", "Maktabah.xcodeproj")}}
        self.put(H.INPUTS, json.dumps(self.config) + "\n")
        self.head = self.commit(self.root)
        self.put(H.PROJECT, plistlib.dumps(self.expo_graph))
        current_privacy = copy.deepcopy(self.original_privacy)
        current_privacy["NSPrivacyAccessedAPITypes"][0]["NSPrivacyAccessedAPITypeReasons"].append("1C8F.1")
        self.put(H.PRIVACY, plistlib.dumps(current_privacy))
        dependency = "Pods/Privacy/PrivacyInfo.xcprivacy"
        self.put(dependency, plistlib.dumps(current_privacy))
        dependency_sha = self.rec(dependency)["sha256"]
        dep_artifact = "privacy-dependency-inputs/" + dependency_sha + ".xcprivacy"
        self.put("build/hq-stage2/" + dep_artifact, (self.root / dependency).read_bytes())
        self.put("build/hq-stage2/privacy-original.xcprivacy", plistlib.dumps(self.original_privacy))
        self.put("build/hq-stage2/privacy-generated.xcprivacy", plistlib.dumps(current_privacy))
        self.put("build/hq-stage2/generated-Maktabah-project.pbxproj", (self.root / H.PROJECT).read_bytes())
        self.put("build/hq-stage2/generated-pods-project.diff", "fixture original generation diff\n")
        lock_raw = (self.root / H.LOCK).read_bytes()
        self.put(H.WORKSPACE_LOCK, lock_raw)
        self.put("build/hq-stage2/resolved-Package.resolved", lock_raw)
        self.put("build/hq-stage2/workspace-Package.resolved", lock_raw)
        self.put("Podfile.lock", "PODS:\n  - Fixture (1.0)\n\nCOCOAPODS: 1.17.0\n")
        self.put("Pods/Manifest.lock", (self.root / "Podfile.lock").read_bytes())
        self.put("build/hq-stage2/resolved-Podfile.lock", (self.root / "Podfile.lock").read_bytes())
        self.put(H.WORKSPACE, '<Workspace version="1.0"><FileRef location="group:Maktabah.xcodeproj"/><FileRef location="group:Pods/Pods.xcodeproj"/></Workspace>')
        self.put(".xcode.env", "export NODE_BINARY=$(command -v node)\n")
        node = self.put("build/fixture-node", '#!/bin/sh\ncase "$1" in\n--version) printf "v-fixture\\n";;\n--print) printf "%s\\n" "$0";;\n*) exit 2;;\nesac\n')
        node.chmod(0o755)
        self.put(".xcode.env.local", "export NODE_BINARY=" + str(node) + "\n")
        self.generators = {}
        for name in H.REACT_GENERATORS:
            raw = ("// controlled React generator boundary " + name + "\n").encode()
            self.put(H.REACT_ROOT + "/" + name, raw)
            self.generators[name] = sha(raw)
        ruby = self.ruby()
        project_sha = self.rec(H.PROJECT)["sha256"]
        def original_expo_fixture(command, label, environment):
            member = next(m for m in self.expo_members
                          if label == "expo-provider-" + m["target"] + ".log")
            target = self.expo_graph["objects"][member["target_id"]]
            phase = next(self.expo_graph["objects"][key] for key in target["buildPhases"]
                         if self.expo_graph["objects"][key].get("name") == "[Expo] Configure project")
            assert command == [phase["shellPath"], "-c", phase["shellScript"]]
            self.put(member["path"], base64.b64decode(EXPO_PACKET["post_xcode_providers_base64"][member["target"]]))
            return 0
        expo_generation = EXPO["prepare"](self.root, self.expo_graph, self.expo_members, source, original_expo_fixture)
        expo = {"status": "EXACT_ORIGINAL_EXPO_PROVIDER_TARGET_MEMBERSHIP",
                "project_sha256": project_sha, "targets": self.expo_members}
        self.put("build/hq-stage2/generated-expo-provider-membership.json", json.dumps(expo) + "\n")
        self.put("build/hq-stage2/generated-expo-provider-generation.json", json.dumps(expo_generation) + "\n")
        native = {"gitlink": self.react, "npm_lock_sha256": self.rec(H.REACT_ROOT + "/package-lock.json")["sha256"],
            "podfile_sha256": self.rec("Podfile")["sha256"], "node": "v-fixture", "cocoapods": "1.17.0", "ruby": "fixture",
            "original_editor_pod_ruby_context": ruby, "pod_lock_sha256": self.rec("Podfile.lock")["sha256"],
            "generated_project_sha256": project_sha, "workspace_sha256": self.rec(H.WORKSPACE)["sha256"],
            "generated_expo_providers": [{"path": m["path"], "sha256": self.rec(m["path"])["sha256"]}
                                         for m in self.expo_members],
            "expo_provider_generation": {"path": str(self.evidence / "generated-expo-provider-generation.json"),
                "sha256": self.rec("build/hq-stage2/generated-expo-provider-generation.json")["sha256"]},
            "expo_provider_membership": {"path": str(self.evidence / "generated-expo-provider-membership.json"),
                "sha256": self.rec("build/hq-stage2/generated-expo-provider-membership.json")["sha256"]},
            "staged_workspace_package_lock_sha256": sha(lock_raw)}
        original = plistlib.dumps(self.original_privacy)
        row = {"path": H.PRIVACY, "origin": "Original React Native CocoaPods privacy aggregation",
            "original_git_blob": self.git("rev-parse", "HEAD:" + H.PRIVACY).decode().strip(),
            "original_sha256": sha(original), "compiled_sha256": self.rec(H.PRIVACY)["sha256"],
            "all_other_declarations_unchanged": True, "all_original_reasons_retained": True,
            "added_reasons": [{"category": "NSPrivacyAccessedAPICategoryUserDefaults", "reason": "1C8F.1",
                "dependency_inputs": [{"pod_source": "installed Pods", "path": dependency,
                    "sha256": dependency_sha, "artifact_path": dep_artifact}]}]}
        actual = {}
        for entry in self.git("ls-tree", "-r", "-z", "HEAD", "--", "Source", "Vendor").split(b"\0"):
            if entry:
                metadata, path = entry.split(b"\t", 1)
                if metadata.split()[1] == b"blob":
                    name = path.decode()
                    actual[name] = self.git("hash-object", "--no-filters", name).decode().strip()
        self.put("build/hq-stage2/actual-source-inputs.json", json.dumps(actual) + "\n")
        self.report = {"status": "FAILED", "scope": "SIMULATOR_BUILD_FOR_REAL_UI",
            "checkout_sha": self.head, "application_source_sha": source,
            "application_trees": self.config["application_trees"],
            "inputs_sha256": self.rec(H.INPUTS)["sha256"], "hanlin_gitlink": self.sdk,
            "canonical_project_sha256": sha(self.git("show", "HEAD:" + H.PROJECT)),
            "validator_sha256": self.rec(H.HQ)["sha256"], "native_context": native,
            "generated_configuration": [row], "package_resolved_sha256": sha(lock_raw), "package_pins": self.packages,
            "actual_package_checkouts": {k: {"head": v, "status": "CLEAN"} for k, v in self.packages.items()},
            "actual_source_inputs_verified": len(actual)}

    @staticmethod
    def init(root):
        root.mkdir(parents=True, exist_ok=True)
        for argv in (["git", "init", "-q"], ["git", "config", "user.email", "fixture@example.invalid"],
                     ["git", "config", "user.name", "Source control fixture"]):
            subprocess.run(argv, cwd=root, check=True, capture_output=True)

    @staticmethod
    def commit(root):
        subprocess.run(["git", "add", "."], cwd=root, check=True, capture_output=True)
        subprocess.run(["git", "commit", "-qm", "fixture"], cwd=root, check=True, capture_output=True)
        return subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root)

    def put(self, name, raw):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw.encode() if isinstance(raw, str) else raw)
        return path

    def rec(self, name):
        return H.record(self.root, name)

    def ruby(self):
        def rec(name):
            return {"path": str(self.root / name), **self.rec(name)}
        executable = self.put("build/fixture-ruby", "fixture runtime\n")
        loaded = self.put("build/fixture-gem.gemspec", "fixture specification\n")
        program = self.put("build/fixture-pod", "fixture pod\n")
        common = {"program": rec("build/fixture-pod"),
            "observer": rec("Scripts/CI/hq-original-editor-ruby-context.rb"),
            "helper": rec("Scripts/CI/hq-original-editor-app-target.rb")}
        request = {"schema": 1, "nonce": "c" * 64, "parent_pid": 100, **common,
                   "receipt_path": str(self.evidence / "original-editor/pod-ruby-context.json")}
        source = rec("Scripts/CI/hq-original-editor-app-target.rb")
        gem = {"name": "xcodeproj", "version": "1.0", "full_gem_path": str(self.root / "build"),
               "loaded_from": rec("build/fixture-gem.gemspec"), "dependencies": [],
               "files": [source], "root_files": [source["path"]]}
        receipt = {"schema": 1, "nonce": request["nonce"], "parent_pid": 100, "pid": 101, "argv": ["install"],
            **common, "ruby_entry": rec("build/fixture-pod"), "original_exit_code": 0,
            "ruby": {"executable": rec("build/fixture-ruby"), "engine": "ruby", "version": "fixture",
                     "patchlevel": 0, "platform": "fixture"},
            "gem_home": str(self.root / "build"), "gem_paths": [str(self.root / "build")],
            "xcodeproj_closure": [gem], "cocoapods": {"name": "cocoapods", "version": "1.17.0",
                "loaded_from": rec("build/fixture-gem.gemspec")}}
        for name, value in (("pod-ruby-request.json", request), ("pod-ruby-context.json", receipt)):
            self.put("build/hq-stage2/original-editor/" + name, json.dumps(value) + "\n")
        request_path = str(self.evidence / "original-editor/pod-ruby-request.json")
        receipt_path = request["receipt_path"]
        return {"command": ["pod", "install"], "returncode": 0, "request_path": request_path,
                "request_sha256": sha(Path(request_path).read_bytes()), "receipt_path": receipt_path,
                "receipt_sha256": sha(Path(receipt_path).read_bytes())}


class PreparedControls(unittest.TestCase):
    def setUp(self):
        self.f = Fixture()
        self.generators = patch.object(H, "REACT_GENERATORS", self.f.generators)
        self.generators.start()
        def original_modules(root, name):
            H.committed(root, name)
            return REAL_RUN(str(root / name)) if name == H.HQ else SDK
        self.modules = patch.object(H, "module", side_effect=original_modules)
        self.modules.start()

    def tearDown(self):
        self.modules.stop()
        self.generators.stop()
        self.f.temp.cleanup()

    def capture(self):
        self.f.report[H.FIELD] = H.capture(self.f.root, self.f.config, self.f.report, "build/hq-stage2")

    def verify(self):
        return H.verify(self.f.root, self.f.config, self.f.report)

    def test_glog_modulemap_producer_identity_is_required(self):
        import ast
        name = "Scripts/CI/glog-textual-headers.rb"
        self.assertIn(name, H.PRODUCERS)
        module = ast.parse((CI / "reviewed_selected15_vendor.py").read_text())
        local_inputs = next(ast.literal_eval(node.value) for node in module.body
            if isinstance(node, ast.Assign) and any(isinstance(target, ast.Name)
                and target.id == "LOCAL_RELEASE_INPUTS" for target in node.targets))
        self.assertIn(name, local_inputs)
        self.capture()
        self.verify()
        path = self.f.root / name
        raw = path.read_bytes()
        path.write_bytes(raw + b"\n# changed producer\n")
        with self.assertRaisesRegex(RuntimeError, "Prepared producer source changed"):
            self.verify()
        path.write_bytes(raw)
        path.unlink()
        with self.assertRaisesRegex(RuntimeError, "Missing or aliased original prepared input"):
            self.verify()
        path.write_bytes(raw)

    def test_exact_original_outputs_and_failed_parent_stay_source_only(self):
        self.capture()
        self.assertEqual(self.verify(), {(" M " if p in H.TRACKED else "?? ") + p for p in H.OUTPUTS})
        self.assertEqual(self.f.report["status"], "FAILED")
        self.assertFalse(self.f.report[H.FIELD]["app_build_accepted"])
        self.assertFalse(self.f.report[H.FIELD]["runtime_accepted"])

    def test_every_generated_output_payload_is_bound(self):
        self.capture()
        for name in H.OUTPUTS:
            with self.subTest(path=name):
                path = self.f.root / name; raw = path.read_bytes()
                path.write_bytes(raw + b"changed")
                with self.assertRaises(Exception): self.verify()
                path.write_bytes(raw)

    def test_exact_source_config_and_producer_mismatch(self):
        for key in ("checkout_sha", "application_source_sha", "inputs_sha256", "canonical_project_sha256",
                    "hanlin_gitlink", "validator_sha256"):
            with self.subTest(field=key):
                old = self.f.report[key]; self.f.report[key] = "0" * len(old)
                with self.assertRaises(RuntimeError): H.capture(self.f.root, self.f.config, self.f.report, "build/hq-stage2")
                self.f.report[key] = old

    def test_current_application_source_tamper_rejected(self):
        self.capture()
        self.f.put("Source/Original.swift", "let changed = 1\n")
        with self.assertRaisesRegex(RuntimeError, "application or Vendor source"): self.verify()

    def test_missing_failed_changed_and_foreign_pod_receipt(self):
        original = copy.deepcopy(self.f.report["native_context"]["original_editor_pod_ruby_context"])
        for change in (None, {**original, "returncode": 1}, {**original, "receipt_sha256": "0" * 64},
                       {**original, "request_path": "/tmp/foreign-original-pod.json"}):
            self.f.report["native_context"]["original_editor_pod_ruby_context"] = change
            with self.subTest(change=change), self.assertRaises(Exception):
                H.capture(self.f.root, self.f.config, self.f.report, "build/hq-stage2")

    def test_failed_pod_process_cannot_be_relabelled_by_outer_exit(self):
        path = Path(self.f.report["native_context"]["original_editor_pod_ruby_context"]["receipt_path"])
        value = json.loads(path.read_bytes()); value["original_exit_code"] = 1
        path.write_text(json.dumps(value))
        self.f.report["native_context"]["original_editor_pod_ruby_context"]["receipt_sha256"] = sha(path.read_bytes())
        with self.assertRaisesRegex(RuntimeError, "successful install"):
            H.capture(self.f.root, self.f.config, self.f.report, "build/hq-stage2")

    def test_package_pin_or_dirty_checkout_rejected(self):
        self.capture()
        old = self.f.report["actual_package_checkouts"]["one"]
        self.f.report["actual_package_checkouts"]["one"] = {"head": "0" * 40, "status": "CLEAN"}
        with self.assertRaisesRegex(RuntimeError, "resolved pin"): self.verify()
        self.f.report["actual_package_checkouts"]["one"] = old
        self.f.put("build/SourcePackages/checkouts/one/Package.swift", "// changed")
        with self.assertRaisesRegex(RuntimeError, "resolved pin"): self.verify()

    def test_unexplained_privacy_reason_rejected(self):
        current = plistlib.loads((self.f.root / H.PRIVACY).read_bytes())
        current["NSPrivacyAccessedAPITypes"][0]["NSPrivacyAccessedAPITypeReasons"].append("ABCD.1")
        raw = plistlib.dumps(current)
        self.f.put(H.PRIVACY, raw); self.f.put("build/hq-stage2/privacy-generated.xcprivacy", raw)
        self.f.report["generated_configuration"][0]["compiled_sha256"] = sha(raw)
        with self.assertRaisesRegex(RuntimeError, "lacks real dependency"):
            H.capture(self.f.root, self.f.config, self.f.report, "build/hq-stage2")

    def test_workspace_foreign_project_rejected(self):
        raw = b'<Workspace version="1.0"><FileRef location="group:Foreign.xcodeproj"/></Workspace>'
        self.f.put(H.WORKSPACE, raw)
        self.f.report["native_context"]["workspace_sha256"] = sha(raw)
        with self.assertRaisesRegex(RuntimeError, "foreign project"):
            H.capture(self.f.root, self.f.config, self.f.report, "build/hq-stage2")

    def test_output_alias_and_parent_alias_rejected(self):
        self.capture()
        path = self.f.root / ".xcode.env"; raw = path.read_bytes(); path.unlink()
        other = self.f.put("build/same-environment", raw); path.symlink_to(other)
        with self.assertRaisesRegex(RuntimeError, "aliased"): self.verify()
        path.unlink(); path.write_bytes(raw)
        workspace = self.f.root / "Maktabah.xcworkspace"
        moved = self.f.root / "build/foreign-workspace"; workspace.rename(moved); workspace.symlink_to(moved)
        with self.assertRaisesRegex(RuntimeError, "aliased"): self.verify()

    def test_missing_unknown_or_acceptance_payload_rejected(self):
        with self.assertRaisesRegex(RuntimeError, "explicit"): self.verify()
        self.capture()
        original = copy.deepcopy(self.f.report[H.FIELD])
        for changed in ({**original, "unknown": True}, {**original, "app_build_accepted": True},
                        {**original, "runtime_accepted": True}, {**original, "root": "/tmp/foreign"}):
            with self.subTest(keys=set(changed)-set(original)):
                self.f.report[H.FIELD] = changed
                with self.assertRaises(RuntimeError): self.verify()
        self.f.report[H.FIELD] = original

    def test_initial_source_gate_stays_strict_and_unknown_file_stays_rejected(self):
        self.capture()
        gate = {"require": H.require, "git": H.git, "sha": H.digest, "committed_bytes": H.committed}
        with self.assertRaisesRegex(RuntimeError, "Only original managed"):
            COMPOSED["application_host_status"](self.f.root, gate)
        gate["prepared_native_host_source"] = (self.f.config, self.f.report)
        def route(path, *args, **kwargs):
            if Path(path) == self.f.root / H.MODULE:
                return {"verify": H.verify}
            return REAL_RUN(path, *args, **kwargs)
        with patch.object(runpy, "run_path", side_effect=route):
            self.assertEqual(COMPOSED["application_host_status"](self.f.root, gate), "")
            self.f.put("unexpected.swift", "unowned change\n")
            with self.assertRaisesRegex(RuntimeError, "Only original managed"):
                COMPOSED["application_host_status"](self.f.root, gate)

    def test_original_editor_project_transition_is_exact(self):
        self.capture()
        before = self.f.rec(H.PROJECT)["sha256"]
        after_graph = copy.deepcopy(self.f.expo_graph)
        member = next(m for m in self.f.expo_members if m["target"] == "Maktabah-iOS")
        target = after_graph["objects"][member["target_id"]]
        configuration = after_graph["objects"][target["buildConfigurationList"]]["buildConfigurations"][0]
        after_graph["objects"][configuration]["buildSettings"]["FRAMEWORK_SEARCH_PATHS"] = "$(inherited) fixture"
        after_raw = plistlib.dumps(after_graph)
        after = sha(after_raw); self.f.put(H.PROJECT, after_raw)
        admission = {"source_sha": "f" * 40, "admission_path": "Scripts/CI/fixture.json"}
        prefix = "build/hq-stage2/original-editor/"
        admission_raw = (json.dumps(admission) + "\n").encode()
        self.f.put(prefix + "distribution-admission.json", admission_raw)
        self.f.put(prefix + "app-target-plan.json", json.dumps({
            "target": "Maktabah-iOS", "before_project_sha256": before, "receipt_sha256": sha(admission_raw)}))
        receipt = {"status": "APP_TARGET_ONLY_CONFIGURED", "target": "Maktabah-iOS",
            "before_project_sha256": before, "after_project_sha256": after, "all_other_objects_unchanged": True}
        self.f.put(prefix + "app-target-configuration.json", json.dumps(receipt))
        self.f.put(prefix + "generated-Maktabah-project.pbxproj", after_raw)
        self.f.report["original_editor_distribution"] = admission
        self.f.report["native_context"].update(pre_original_editor_project_sha256=before, generated_project_sha256=after)
        self.verify()
        self.f.report["original_editor_distribution"]["consumer_runtime_absence"] = {"fixture": True}
        self.verify()
        for key, value in (("before_project_sha256", "0"*64), ("after_project_sha256", "0"*64),
                           ("all_other_objects_unchanged", False), ("target", "Foreign")):
            wrong = {**receipt, key: value}
            self.f.put(prefix + "app-target-configuration.json", json.dumps(wrong))
            with self.subTest(field=key), self.assertRaisesRegex(RuntimeError, "project transition"):
                self.verify()

    def test_failed_preparation_is_not_successful_build_reuse(self):
        self.capture()
        self.f.put("build/hq-stage2/result.json", json.dumps(self.f.report))
        with self.assertRaisesRegex(RuntimeError, "successful HQ"):
            H.successful_build_report(self.f.root)
        original = runpy.run_path(str(CI / "mac-prepared-inputs.py"))
        with self.assertRaisesRegex(Exception, "successful original"):
            original["assert_qualified_receipt"](self.f.report)

    def test_repeated_capture_does_not_overwrite_original_proof(self):
        self.capture(); before = copy.deepcopy(self.f.report)
        with self.assertRaisesRegex(RuntimeError, "Preserve"):
            H.capture(self.f.root, self.f.config, self.f.report, "build/hq-stage2")
        self.assertEqual(self.f.report, before)



    def test_missing_expo_generation_proof_rejected(self):
        self.f.report["native_context"].pop("expo_provider_generation")
        with self.assertRaisesRegex(RuntimeError, "Expo target generation"):
            H.capture(self.f.root, self.f.config, self.f.report, "build/hq-stage2")

    def test_target_provider_bytes_remain_strict_after_capture(self):
        self.capture()
        member = self.f.expo_members[0]
        path = self.f.root / member["path"]
        path.write_bytes(path.read_bytes() + b"//changed")
        with self.assertRaisesRegex(RuntimeError, "provider changed after capture"):
            self.verify()

if __name__ == "__main__":
    unittest.main(verbosity=2)
