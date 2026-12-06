#!/usr/bin/env python3
"""Application Clang projection controls; fixtures confer no app/runtime credit."""
import copy
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import original_editor_host_clang_context as host


class ApplicationClangControls(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve(strict=True)
        self.export = self.root / "build/distribution"
        self.obj = self.root / "build/DD/Build/Intermediates.noindex"
        self.obj.mkdir(parents=True)
        self.revision = "1" * 40
        self.context = {"producer_identity": {"fixture": True}, "module_maps": [], "header_search_paths": []}
        self.manifest = {"packages": {}, "prepared_local_hanlin_source": {
            "revision": self.revision, "declarations": {}}}
        self.pins = {}
        for name, package, tail, tracked in host.APPLICATION_MAPS:
            identity = "hanlin-ai" if package == "hanlin-ai-prepared" else package.lower()
            row = self.manifest["packages"].setdefault(package, {
                "identity": identity, "revision": self.revision, "original_tracked_declarations": {}})
            if package == "hanlin-ai-prepared":
                row["source_kind"] = "PINNED_GIT_PREPARED_LOCAL_HANLIN_DECLARATIONS"
                declarations = self.manifest["prepared_local_hanlin_source"]["declarations"]
                base = self.root / "Vendor/HanlinSDK"
            else:
                self.pins[identity] = self.revision
                declarations = row["original_tracked_declarations"]
                base = self.root / "build/SourcePackages/checkouts" / package
            sdk_root = self.export / "Clang/Packages" / package / tail
            host_root = base / tail
            sdk_root.mkdir(parents=True, exist_ok=True)
            host_root.mkdir(parents=True, exist_ok=True)
            names = host.NATIVE_SCRIPT_MODULES if name == host.NATIVE_SCRIPT_MODULES[0] else [name]
            raw = ("typedef struct { int value; } " + name + "Value;\n").encode()
            for directory in (sdk_root, host_root):
                (directory / "types.h").write_bytes(raw)
            declarations[tail + "/types.h"] = {"sha256": hashlib.sha256(raw).hexdigest(), "git_blob": "2" * 40}
            if tracked:
                relative = "Clang/Packages/" + package + "/" + tail + "/module.modulemap"
                content = "".join('module ' + n + ' { header "types.h" export * }\n' for n in names)
                for directory in (sdk_root, host_root):
                    (directory / "module.modulemap").write_text(content)
                declarations[tail + "/module.modulemap"] = {
                    "sha256": hashlib.sha256(content.encode()).hexdigest(), "git_blob": "3" * 40}
            else:
                relative = "Clang/GeneratedModuleMaps/" + name + ".modulemap"
                content = 'module ' + name + ' {\numbrella "../Packages/' + package + '/' + tail + '"\nexport *\n}'
                path = self.export / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(content)
            self.context["module_maps"].append(relative)
            self.context["header_search_paths"].append(sdk_root.relative_to(self.export).as_posix())
        while len(self.context["module_maps"]) < 32:
            self.context["module_maps"].append("Clang/Preserved/SDKOnly" + str(len(self.context["module_maps"])) + ".modulemap")
        while len(self.context["header_search_paths"]) < 33:
            self.context["header_search_paths"].append("Clang/Packages/SDKOnly" + str(len(self.context["header_search_paths"])))
        self.projected = {
            "producer_identity": self.context["producer_identity"],
            "status": "HOST_CLANG_CONTEXT_COMPOSED", "runtime_collisions": [],
            "module_maps": [(self.export / p).relative_to(self.root).as_posix() for p in self.context["module_maps"]],
            "header_search_paths": [(self.export / p).relative_to(self.root).as_posix() for p in self.context["header_search_paths"]],
            "reused_identical_host_modules": [{"module": n} for n in ("FBLPromises", "GoogleDataTransport", "nanopb", "FirebaseInstallations", "FirebaseCore")],
            "original_export_modified": False, "native_build_or_runtime_qualified": False,
        }
        self.proof = {"hanlin_source_mode": "application-v1",
                      "full_producer_and_application_proofs_preserved": True,
                      "host_hanlin_revision": self.revision, "hanlin_revision": self.revision,
                      "application_source_contract": {"fixture": True},
                      "compiled_source_inventory": {"fixture": True}}
        self.lock = self.root / "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        self.lock.parent.mkdir(parents=True)
        self.write_lock()
        self.save_manifest()
        patcher = patch("original_editor_clang_imports.read_clang_imports",
                        side_effect=lambda *_: {k: self.context[k] for k in ("module_maps", "header_search_paths")})
        patcher.start()
        self.addCleanup(patcher.stop)
        patcher = patch("subprocess.check_output", return_value=self.revision + "\n")
        self.git = patcher.start()
        self.addCleanup(patcher.stop)

    def save_manifest(self):
        path = self.export / "SourceProvenance/ClangImportContext.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(self.manifest))

    def write_lock(self):
        self.lock.write_text(json.dumps({"pins": [{"identity": k, "state": {"revision": v}} for k, v in self.pins.items()]}))

    def project(self):
        return host.project_application_context(self.root, self.export, self.context, self.projected,
                                                set(self.pins), self.proof)

    def generated_fixture(self, value):
        for row in value[host.APPLICATION_FIELD]["rows"]:
            if row["xcode_generated"]:
                path = self.obj / "GeneratedModuleMaps-iphonesimulator" / (row["module"] + ".modulemap")
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(row["expected_generated_utf8"])

    def observe(self, value):
        return host.observe_application_maps(self.root, value, self.obj, "iphonesimulator")

    def test_exact_projection_preserves_all_maps_roots_pods_and_no_acceptance(self):
        original = copy.deepcopy(self.projected)
        value = self.project()
        self.assertEqual(self.projected, original)
        self.assertEqual(len(value["module_maps"]), 32)
        self.assertEqual(len(value["header_search_paths"]), 33)
        self.assertEqual(value["module_maps"][15:], original["module_maps"][15:])
        self.assertEqual(value["header_search_paths"][15:], original["header_search_paths"][15:])
        self.assertEqual(value["reused_identical_host_modules"], original["reused_identical_host_modules"])
        self.assertEqual(len(value[host.APPLICATION_FIELD]["rows"]), 15)
        self.assertFalse(value[host.APPLICATION_FIELD]["native_or_runtime_acceptance"])
        self.assertEqual(self.git.call_count, 7)

    def test_same_header_bytes_cannot_override_different_host_lock(self):
        self.pins["yams"] = "4" * 40
        self.write_lock()
        with self.assertRaisesRegex(RuntimeError, "revisions differ"):
            self.project()

    def test_same_lock_cannot_override_actual_checkout(self):
        self.git.return_value = "4" * 40 + "\n"
        with self.assertRaisesRegex(RuntimeError, "checkout revision differs"):
            self.project()

    def test_shared_policy_must_admit_original_revision(self):
        with self.assertRaisesRegex(RuntimeError, "revisions differ"):
            host.project_application_context(self.root, self.export, self.context,
                                             self.projected, set(), self.proof)

    def test_changed_complete_hanlin_source_cannot_project(self):
        self.proof["host_hanlin_revision"] = "4" * 40
        with self.assertRaisesRegex(RuntimeError, "complete admitted Hanlin"):
            self.project()

    def test_missing_original_source_proof_cannot_project(self):
        self.proof["full_producer_and_application_proofs_preserved"] = False
        with self.assertRaisesRegex(RuntimeError, "complete admitted Hanlin"):
            self.project()

    def test_matching_names_with_changed_header_are_rejected(self):
        path = self.root / "build/SourcePackages/checkouts/Yams/Sources/CYaml/include/types.h"
        path.write_text("typedef long WrongABI;\n")
        with self.assertRaisesRegex(RuntimeError, "declaration bytes differ"):
            self.project()

    def test_escaping_header_is_rejected(self):
        path = self.root / "build/SourcePackages/checkouts/Yams/Sources/CYaml/include/types.h"
        path.unlink()
        path.symlink_to("/etc/hosts")
        with self.assertRaisesRegex(RuntimeError, "escaping"):
            self.project()

    def test_header_without_original_git_object_is_rejected(self):
        self.manifest["packages"]["Yams"]["original_tracked_declarations"]["Sources/CYaml/include/types.h"]["git_blob"] = ""
        self.save_manifest()
        with self.assertRaisesRegex(RuntimeError, "original Git object"):
            self.project()

    def test_missing_map_cannot_shrink_closure(self):
        self.context["module_maps"].pop()
        with self.assertRaisesRegex(RuntimeError, "closure differs"):
            self.project()

    def test_additional_module_in_native_script_map_is_rejected(self):
        spec = host.APPLICATION_MAPS[-1]
        path = self.export / "Clang/Packages" / spec[1] / spec[2] / "module.modulemap"
        path.write_text(path.read_text() + 'module Unexpected { header "types.h" }\n')
        with self.assertRaisesRegex(RuntimeError, "membership differs"):
            self.project()

    def test_existing_pod_projection_cannot_be_overwritten(self):
        self.projected["module_maps"][0] = "Pods/Headers/Public/Other/Other.modulemap"
        with self.assertRaisesRegex(RuntimeError, "overlaps another"):
            self.project()

    def test_generated_umbrella_relocation_must_be_unique(self):
        path = self.export / "Clang/GeneratedModuleMaps/TreeSitter.modulemap"
        path.write_text(path.read_text() + '\n// ../Packages/tree-sitter/lib/include\n')
        with self.assertRaisesRegex(RuntimeError, "ambiguous umbrella"):
            self.project()

    def test_observation_requires_real_generated_files(self):
        with self.assertRaises(FileNotFoundError):
            self.observe(self.project())

    def test_exact_generated_files_are_observed_without_acceptance(self):
        value = self.project()
        self.generated_fixture(value)
        observed = self.observe(value)
        self.assertEqual(len(observed["maps"]), 15)
        self.assertEqual(observed["generated_map_count"], 4)
        self.assertFalse(observed["native_or_runtime_acceptance"])
        self.assertTrue(observed["single_implementation_verification_required"])

    def test_changed_generated_umbrella_is_rejected(self):
        value = self.project()
        self.generated_fixture(value)
        path = self.obj / "GeneratedModuleMaps-iphonesimulator/TreeSitter.modulemap"
        path.write_text(path.read_text().replace("export *", "export TreeSitter"))
        with self.assertRaisesRegex(RuntimeError, "generated map differs"):
            self.observe(value)

    def test_changed_header_after_projection_is_rejected(self):
        value = self.project()
        self.generated_fixture(value)
        path = self.root / "Vendor/HanlinSDK/AI_HLY/Downstream/RuntimeCore/Node/Native/types.h"
        path.write_text("typedef long Changed;\n")
        with self.assertRaisesRegex(RuntimeError, "changed before native"):
            self.observe(value)

    def test_generated_directory_cannot_escape_owned_build(self):
        value = self.project()
        with self.assertRaisesRegex(RuntimeError, "outside its build"):
            host.observe_application_maps(self.root, value, self.root, "iphonesimulator")

    def test_generated_map_setting_cannot_be_redirected(self):
        value = self.project()
        self.generated_fixture(value)
        row = next(r for r in value[host.APPLICATION_FIELD]["rows"] if r["xcode_generated"])
        row["host_map"] = host.GENERATED_ROOT + "/Other.modulemap"
        with self.assertRaisesRegex(RuntimeError, "setting changed"):
            self.observe(value)

    def test_native_observation_cannot_lose_header_inventory(self):
        value = self.project()
        self.generated_fixture(value)
        value[host.APPLICATION_FIELD]["rows"][0]["declarations"] = {}
        with self.assertRaisesRegex(RuntimeError, "complete declarations"):
            self.observe(value)

    def test_generated_module_map_alias_is_rejected(self):
        value = self.project()
        self.generated_fixture(value)
        path = self.obj / "GeneratedModuleMaps-iphonesimulator/TreeSitter.modulemap"
        other = path.with_name("same-bytes.modulemap")
        path.rename(other)
        path.symlink_to(other.name)
        with self.assertRaisesRegex(RuntimeError, "is aliased"):
            self.observe(value)

    def test_untracked_host_umbrella_header_is_rejected_before_projection(self):
        path = self.root / "build/SourcePackages/checkouts/tree-sitter/lib/include/Extra.h"
        path.write_text("typedef long ExtraAPI;\\n")
        with self.assertRaisesRegex(RuntimeError, "membership differs"):
            self.project()

    def test_new_host_umbrella_header_is_rejected_before_native_acceptance(self):
        value = self.project()
        self.generated_fixture(value)
        path = self.root / "Vendor/HanlinSDK/Packages/HanlinQuickJS/Sources/CQuickJS/include/Extra.h"
        path.write_text("typedef long ExtraAPI;\\n")
        with self.assertRaisesRegex(RuntimeError, "membership differs"):
            self.observe(value)

    def test_wrong_platform_is_rejected(self):
        value = self.project()
        with self.assertRaisesRegex(RuntimeError, "platform"):
            host.observe_application_maps(self.root, value, self.obj, "macosx")

    def test_aliased_object_root_is_rejected(self):
        value = self.project()
        alias = self.root / "build/aliased-object-root"
        alias.symlink_to(self.obj, target_is_directory=True)
        with self.assertRaisesRegex(RuntimeError, "aliased"):
            host.observe_application_maps(self.root, value, alias, "iphonesimulator")

    def test_real_clang_rejects_both_owners_and_accepts_exact_canonical_map(self):
        value = self.project()
        clang = shutil.which("clang")
        self.assertIsNotNone(clang)
        sdk = self.export / self.context["module_maps"][0]
        canonical = self.root / value["module_maps"][0]
        source = self.root / "consumer.m"
        source.write_text("@import CAtomic;\nCAtomicValue actualValue;\n")
        base = [clang, "-fsyntax-only", "-fmodules", "-fimplicit-module-maps",
                "-fmodules-cache-path=" + str(self.root / "module-cache")]
        bad = subprocess.run(base + ["-fmodule-map-file=" + str(sdk),
                                      "-fmodule-map-file=" + str(canonical), str(source)],
                             capture_output=True, text=True)
        self.assertNotEqual(bad.returncode, 0)
        self.assertIn("redefinition of module", bad.stderr.lower())
        good = subprocess.run(base + ["-fmodule-map-file=" + str(canonical),
                                       "-fmodule-map-file=" + str(canonical), str(source)],
                              capture_output=True, text=True)
        self.assertEqual(good.returncode, 0, good.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
