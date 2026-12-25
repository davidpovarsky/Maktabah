"""Focused producer/source-guard controls; this fixture is not native acceptance."""
import base64
import copy
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("expo_generation", HERE / "original_expo_provider_generation.py")
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)
fixture_spec = importlib.util.spec_from_file_location("original_expo_fixture", HERE / "original_expo_fixture.py")
fixture = importlib.util.module_from_spec(fixture_spec)
fixture_spec.loader.exec_module(fixture)
PACKET = fixture.packet()

class OriginalTargetProviderTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.graph = copy.deepcopy(PACKET["graph"])
        self.members = copy.deepcopy(PACKET["members"])
        self.by_name = {m["target"]: m for m in self.members}
        for relative, encoded in PACKET["files_base64"].items():
            raw = base64.b64decode(encoded).replace(PACKET["original_root"].encode(), str(self.root).encode())
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(raw)
        self.bootstrap = base64.b64decode(PACKET["pod_provider_base64"])
        for member in self.members:
            path = self.root / member["path"]
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(self.bootstrap)
        self.outputs = {name: base64.b64decode(raw) for name, raw in PACKET["post_xcode_providers_base64"].items()}
        self.command("init", "-q")
        self.command("add", "Source")
        self.command("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                     "commit", "-q", "-m", "Exact original entitlement input fixture")
        self.source = self.command("rev-parse", "HEAD").strip().decode()
        self.calls = []

    def command(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, stderr=subprocess.DEVNULL)

    def invoke(self, command, label, environment):
        self.calls.append((command, label))
        names = [m["target"] for m in self.members
                 if label == "expo-provider-" + m["target"] + ".log"]
        self.assertEqual(len(names), 1)
        name = names[0]
        target = self.graph["objects"][self.by_name[name]["target_id"]]
        phase = next(self.graph["objects"][key] for key in target["buildPhases"]
                     if self.graph["objects"][key].get("name") == "[Expo] Configure project")
        self.assertEqual(command, [phase["shellPath"], "-c", phase["shellScript"]])
        (self.root / self.by_name[name]["path"]).write_bytes(self.outputs[name])
        return 0

    def prepare(self, invoke=None):
        return gate.prepare(self.root, self.graph, self.members, self.source, invoke or self.invoke)

    def verify(self, witness):
        return gate.verify(self.root, self.graph, self.members, self.source, witness)

    def reject(self, call):
        with self.assertRaises((RuntimeError, KeyError, ValueError)):
            call()

    def test_actual_six_target_input_and_five_plus_one_output_distinction(self):
        witness = self.prepare()
        self.assertEqual(len(self.calls), 6)
        self.assertEqual(len(self.verify(witness)), 6)
        rows = {x["target"]: x for x in witness["targets"]}
        self.assertEqual(rows["Maktabah-iOSNativeTests"]["prescribed_entitlements"], {})
        self.assertEqual(len({x["after_sha256"] for x in rows.values()}), 2)
        self.assertEqual(len({x["registry_sha256"] for x in rows.values()}), 1)
        self.assertEqual({x["before_sha256"] for x in rows.values()}, {gate.digest(self.bootstrap)})

    def test_identical_original_regeneration_bytes_remain_admitted(self):
        witness = self.prepare()
        for member in self.members:
            (self.root / member["path"]).write_bytes(self.outputs[member["target"]])
        self.assertEqual(len(self.verify(witness)), 6)

    def test_changed_registry_after_capture_rejected(self):
        witness = self.prepare()
        path = self.root / self.by_name["Maktabah-iOS"]["path"]
        path.write_bytes(path.read_bytes().replace(b"AssetModule.self", b"ForeignModule.self"))
        self.reject(lambda: self.verify(witness))

    def test_changed_registry_from_original_producer_rejected(self):
        self.outputs["Maktabah-iOS"] = self.outputs["Maktabah-iOS"].replace(b"AssetModule.self", b"ForeignModule.self")
        self.reject(self.prepare)

    def test_all_bootstrap_registries_changed_rejected(self):
        for member in self.members:
            (self.root / member["path"]).write_bytes(self.bootstrap.replace(b"AssetModule.self", b"ForeignModule.self"))
        self.reject(self.prepare)

    def test_missing_target_rejected_before_execution(self):
        self.members.pop()
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

    def test_duplicate_target_rejected(self):
        self.members[-1] = copy.deepcopy(self.members[0])
        self.reject(self.prepare)

    def test_missing_provider_rejected(self):
        (self.root / self.members[0]["path"]).unlink()
        self.reject(self.prepare)

    def test_aliased_provider_rejected(self):
        path = self.root / self.members[0]["path"]
        other = self.root / "foreign-provider.swift"
        other.write_bytes(path.read_bytes())
        path.unlink()
        path.symlink_to(other)
        self.reject(self.prepare)

    def test_cross_assigned_main_entitlement_source_rejected(self):
        target = self.graph["objects"][self.by_name["Maktabah-iOS"]["target_id"]]
        keys = self.graph["objects"][target["buildConfigurationList"]]["buildConfigurations"]
        for key in keys:
            self.graph["objects"][key]["buildSettings"]["CODE_SIGN_ENTITLEMENTS"] = "Source/ChavrusaText/SystemIntegration/Targets/SystemExtension.entitlements"
        self.reject(self.prepare)

    def test_native_test_receives_no_invented_entitlement(self):
        target = self.graph["objects"][self.by_name["Maktabah-iOSNativeTests"]["target_id"]]
        keys = self.graph["objects"][target["buildConfigurationList"]]["buildConfigurations"]
        for key in keys:
            self.graph["objects"][key]["buildSettings"]["CODE_SIGN_ENTITLEMENTS"] = "Source/ChavrusaText-iOS.entitlements"
        self.reject(self.prepare)

    def test_changed_tracked_entitlement_rejected(self):
        path = self.root / "Source/ChavrusaText-iOS.entitlements"
        path.write_bytes(path.read_bytes().replace(b"group.com.itorah.shared", b"group.foreign.shared"))
        self.reject(self.prepare)

    def test_wrong_provider_entitlement_literal_rejected(self):
        self.outputs["Maktabah-iOS"] = self.bootstrap
        self.reject(self.prepare)

    def test_native_test_nonempty_entitlement_rejected(self):
        self.outputs["Maktabah-iOSNativeTests"] = self.outputs["Maktabah-iOS"]
        self.reject(self.prepare)

    def test_entitlement_group_order_drift_rejected(self):
        raw = self.outputs["Maktabah-iOS"]
        a = b'"group.com.davidpovarsky.chavrusatext","group.com.davidpovarsky.itorah"'
        b = b'"group.com.davidpovarsky.itorah","group.com.davidpovarsky.chavrusatext"'
        self.assertIn(a, raw)
        self.outputs["Maktabah-iOS"] = raw.replace(a, b)
        self.reject(self.prepare)

    def test_wrong_original_command_target_rejected(self):
        member = self.by_name["Maktabah-iOS"]
        path = (self.root / member["path"]).parent / "expo-configure-project.sh"
        path.write_text(path.read_text().replace(str(self.root / member["path"]), str(self.root / "other.swift")))
        self.reject(self.prepare)

    def test_changed_script_after_capture_rejected(self):
        witness = self.prepare()
        path = self.root / witness["targets"][0]["script_path"]
        path.write_bytes(path.read_bytes() + b"\n")
        self.reject(lambda: self.verify(witness))

    def test_changed_pbx_input_after_capture_rejected(self):
        witness = self.prepare()
        row = witness["targets"][0]
        self.graph["objects"][row["phase_id"]]["inputPaths"].append("$(SRCROOT)/foreign")
        self.reject(lambda: self.verify(witness))

    def test_generation_after_sources_rejected(self):
        member = self.by_name["Maktabah-iOS"]
        target = self.graph["objects"][member["target_id"]]
        phases = target["buildPhases"]
        script = [key for key in phases if self.graph["objects"][key].get("name") == "[Expo] Configure project"][0]
        phases.remove(script)
        phases.append(script)
        self.reject(self.prepare)

    def test_cross_target_writer_rejected(self):
        def bad(command, label, env):
            rc = self.invoke(command, label, env)
            other = self.root / self.by_name["MaayanotSystemIntents"]["path"]
            other.write_bytes(b"foreign output")
            return rc
        self.reject(lambda: self.prepare(bad))

    def test_failed_original_script_rejected(self):
        self.reject(lambda: self.prepare(lambda *_: 1))

    def test_script_mutation_during_execution_rejected(self):
        def bad(command, label, env):
            rc = self.invoke(command, label, env)
            name = next(m["target"] for m in self.members if label == "expo-provider-" + m["target"] + ".log")
            path = (self.root / self.by_name[name]["path"]).parent / "expo-configure-project.sh"
            path.write_bytes(path.read_bytes() + b"\n")
            return rc
        self.reject(lambda: self.prepare(bad))

    def test_missing_generation_target_witness_rejected(self):
        witness = self.prepare()
        witness["targets"].pop()
        self.reject(lambda: self.verify(witness))

    def test_foreign_source_witness_rejected(self):
        witness = self.prepare()
        witness["application_source_sha"] = "f" * 40
        self.reject(lambda: self.verify(witness))

    def test_changed_before_registry_witness_rejected(self):
        witness = self.prepare()
        witness["targets"][0]["before_sha256"] = "f" * 64
        self.reject(lambda: self.verify(witness))

    def test_added_entitlement_method_rejected(self):
        self.outputs["Maktabah-iOS"] += gate.PREFIX + b'{}' + gate.SUFFIX
        self.reject(self.prepare)


    def test_changed_package_command_on_all_targets_rejected(self):
        for member in self.members:
            path = (self.root / member["path"]).parent / "expo-configure-project.sh"
            path.write_bytes(path.read_bytes().replace(b'"expo-keep-awake"', b'"foreign-package"'))
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

    def test_changed_original_shell_prelude_rejected(self):
        for member in self.members:
            path = (self.root / member["path"]).parent / "expo-configure-project.sh"
            path.write_bytes(path.read_bytes().replace(b"set -eo pipefail", b"set -e"))
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

    def test_changed_original_generator_before_execution_rejected(self):
        path = self.root / gate.GENERATOR
        path.write_bytes(path.read_bytes() + b"//changed")
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

    def test_changed_original_generator_after_capture_rejected(self):
        witness = self.prepare()
        path = self.root / gate.GENERATOR
        path.write_bytes(path.read_bytes() + b"//changed")
        self.reject(lambda: self.verify(witness))

    def test_changed_complete_capture_bytes_rejected(self):
        witness = self.prepare()
        witness["targets"][0]["after_base64"] = base64.b64encode(b"changed").decode()
        self.reject(lambda: self.verify(witness))


    def test_exact_pbx_login_wrapper_and_working_directory_bound(self):
        witness = self.prepare()
        self.assertEqual(len(self.verify(witness)), 6)
        for row in witness["targets"]:
            phase = self.graph["objects"][row["phase_id"]]
            self.assertEqual(row["invocation"], ["/bin/sh", "-c", phase["shellScript"]])
            self.assertIn('bash -l -c "./Pods/Target\\ Support\\ Files/', phase["shellScript"])
            self.assertEqual(row["working_directory"], str(self.root))

    def test_captured_login_wrapper_change_rejected(self):
        witness = self.prepare()
        witness["targets"][0]["invocation"][0] = "/bin/bash"
        self.reject(lambda: self.verify(witness))

    def test_captured_working_directory_change_rejected(self):
        witness = self.prepare()
        witness["targets"][0]["working_directory"] = str(self.root / "foreign")
        self.reject(lambda: self.verify(witness))

    def test_captured_pods_environment_change_rejected(self):
        witness = self.prepare()
        witness["targets"][0]["environment"]["PODS_ROOT"] = str(self.root / "foreign")
        self.reject(lambda: self.verify(witness))

    def test_original_login_wrapper_input_change_rejected(self):
        member = self.by_name["Maktabah-iOS"]
        target = self.graph["objects"][member["target_id"]]
        phase = next(self.graph["objects"][key] for key in target["buildPhases"]
                     if self.graph["objects"][key].get("name") == "[Expo] Configure project")
        phase["shellScript"] = phase["shellScript"].replace("bash -l -c", "bash -c")
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

    def test_wrong_original_project_root_rejected(self):
        member = self.by_name["Maktabah-iOS"]
        path = (self.root / member["path"]).parent / "expo-configure-project.sh"
        expected = '"--project-root" "' + str(self.root / "Vendor/SefariaMobile/Upstream") + '"'
        self.assertIn(expected, path.read_text())
        path.write_text(path.read_text().replace(expected, '"--project-root" "' + str(self.root) + '"'))
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

    def test_cross_assigned_target_name_rejected(self):
        member = self.by_name["Maktabah-iOS"]
        path = (self.root / member["path"]).parent / "expo-configure-project.sh"
        path.write_text(path.read_text().replace('--target-name "Maktabah-iOS"', '--target-name "MaayanotShare"'))
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

    def test_wrong_concrete_platform_rejected(self):
        member = self.by_name["Maktabah-iOS"]
        path = (self.root / member["path"]).parent / "expo-configure-project.sh"
        path.write_text(path.read_text().replace('--target-platform "ios"', '--target-platform "tvos"'))
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

    def test_untracked_provider_properties_rejected(self):
        (self.root / "Podfile.properties.json").write_text('{}\n')
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

    def test_properties_injected_after_capture_rejected(self):
        witness = self.prepare()
        (self.root / "Podfile.properties.json").write_text('{}\n')
        self.reject(lambda: self.verify(witness))

    def test_foreign_provider_properties_path_rejected(self):
        member = self.by_name["Maktabah-iOS"]
        path = (self.root / member["path"]).parent / "expo-configure-project.sh"
        path.write_text(path.read_text().replace(str(self.root / "Podfile.properties.json"), str(self.root / "foreign.json")))
        self.reject(self.prepare)
        self.assertEqual(self.calls, [])

if __name__ == "__main__":
    unittest.main(verbosity=2)
