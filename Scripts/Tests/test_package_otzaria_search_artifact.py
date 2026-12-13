import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


SCRIPT = Path(__file__).parents[1] / "package-otzaria-search-artifact.py"
SPEC = importlib.util.spec_from_file_location("otzaria_packager", SCRIPT)
assert SPEC and SPEC.loader
PACKAGER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PACKAGER)
REPAIR_SCRIPT = Path(__file__).parents[1] / "repair-otzaria-search-artifact-manifest.py"
REPAIR_SPEC = importlib.util.spec_from_file_location("otzaria_manifest_repair", REPAIR_SCRIPT)
assert REPAIR_SPEC and REPAIR_SPEC.loader
REPAIR = importlib.util.module_from_spec(REPAIR_SPEC)
REPAIR_SPEC.loader.exec_module(REPAIR)
ZAYIT_SCRIPT = Path(__file__).parents[1] / "package-zayit-search-artifact.py"
ZAYIT_SPEC = importlib.util.spec_from_file_location("zayit_packager", ZAYIT_SCRIPT)
assert ZAYIT_SPEC and ZAYIT_SPEC.loader
ZAYIT_PACKAGER = importlib.util.module_from_spec(ZAYIT_SPEC)
ZAYIT_SPEC.loader.exec_module(ZAYIT_PACKAGER)


class PackageableFilesTests(unittest.TestCase):
    def test_schema12_bundles_only_engine_sidecars(self):
        with tempfile.TemporaryDirectory() as temporary:
            index = Path(temporary)
            for name in PACKAGER.ENGINE_SIDECARS | {"otzaria_book_order.lock", "otzaria_search_identity.json",
                                                    "otzaria_prebuilt_installation.json", "otzaria_checkpoint.json"}:
                (index / name).write_bytes(b"{}")
            files, _ = PACKAGER.packageable_files(index)
            self.assertEqual({f.name for f in files}, PACKAGER.ENGINE_SIDECARS)

    def test_schema12_requires_matching_metadata_and_all_sidecars(self):
        with tempfile.TemporaryDirectory() as temporary:
            index = Path(temporary)
            for name in PACKAGER.ENGINE_SIDECARS:
                (index / name).write_bytes(b"{}")
            metadata = dict(format="otzaria-search-index", schema_version=12,
                            engine_version="7.6.1", tantivy_version="0.27.0")
            (index / "otzaria_index_meta.json").write_text(json.dumps(metadata))
            upstream = dict(index_schema_version=12, engine_package_version="7.6.1",
                            commit="a" * 40, default_generation_order=5)
            identity = dict(indexSchemaVersion=12, engineVersion="7.6.1", upstreamCommit="a" * 40,
                            defaultGenerationOrder=5, adapterVersion="0.1.0")
            self.assertEqual(PACKAGER.engine_metadata(index, upstream, identity), metadata)
            with self.assertRaisesRegex(RuntimeError, "differs"):
                PACKAGER.engine_metadata(index, upstream, dict(identity, indexSchemaVersion=4))
            (index / "otzaria_book_order.json").write_bytes(b"")
            with self.assertRaisesRegex(RuntimeError, "sidecar"):
                PACKAGER.engine_metadata(index, upstream, identity)

    def test_runtime_locks_are_not_counted_as_extracted_files(self):
        with tempfile.TemporaryDirectory() as temporary:
            index = Path(temporary)
            (index / "meta.json").write_bytes(b"{}")
            for name in sorted(PACKAGER.RUNTIME_LOCK_FILENAMES):
                (index / name).touch()

            files, omitted = PACKAGER.packageable_files(index)

            self.assertEqual([path.name for path in files], ["meta.json"])
            self.assertEqual(
                {path.name for path in omitted},
                PACKAGER.RUNTIME_LOCK_FILENAMES,
            )

    def test_unknown_empty_file_is_rejected(self):
        with tempfile.TemporaryDirectory() as temporary:
            index = Path(temporary)
            (index / "meta.json").write_bytes(b"{}")
            (index / "unexpected.empty").touch()

            with self.assertRaisesRegex(RuntimeError, "unexpected empty package files"):
                PACKAGER.packageable_files(index)

    def test_managed_json_file_is_rejected(self):
        with tempfile.TemporaryDirectory() as temporary:
            index = Path(temporary)
            (index / "meta.json").write_bytes(b"{}")
            (index / ".managed.json").write_bytes(b'{"installed": true}')

            with self.assertRaisesRegex(RuntimeError, "forbidden runtime management file"):
                PACKAGER.packageable_files(index)

    def test_zayit_packager_rejects_managed_json(self):
        with tempfile.TemporaryDirectory() as temporary:
            index = Path(temporary)
            (index / "meta.json").write_bytes(b"{}")
            (index / ".managed.json").write_bytes(b'{"installed": true}')

            with self.assertRaisesRegex(RuntimeError, "forbidden runtime management file"):
                ZAYIT_PACKAGER.packageable_files(index)

    def test_zayit_packager_excludes_dotfiles(self):
        with tempfile.TemporaryDirectory() as temporary:
            index = Path(temporary)
            (index / "meta.json").write_bytes(b"{}")
            (index / "segment.fast").write_bytes(b"data")
            (index / ".DS_Store").write_bytes(b"junk")

            files = ZAYIT_PACKAGER.packageable_files(index)
            self.assertEqual(sorted(p.name for p in files), ["meta.json", "segment.fast"])

    def test_published_manifest_layout_is_repaired_without_changing_parts(self):
        fixture = Path(__file__).parents[2] / "Vendor" / "OtzariaSearchEngine" / "Tests" / "ArtifactPolicyHarness" / "Fixtures" / "otzaria-search-manifest-v22-fixed.json"
        corrected = __import__("json").loads(fixture.read_text(encoding="utf-8"))
        broken = __import__("json").loads(fixture.read_text(encoding="utf-8"))
        broken["artifactIdentity"] = "38472bbf000c9e670286bedb66d68a3914dfafde55d038cb8b9d0e4851e05577"
        broken["lexicalArtifact"]["fileCount"] = 10

        repaired, original_identity = REPAIR.repaired_manifest(broken)

        self.assertEqual(original_identity, broken["artifactIdentity"])
        self.assertEqual(repaired, corrected)


if __name__ == "__main__":
    unittest.main()
