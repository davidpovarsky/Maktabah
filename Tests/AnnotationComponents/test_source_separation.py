#!/usr/bin/env python3
"""Focused source reconstruction controls; no Swift, provider or native execution."""
import argparse
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--source-root", type=Path, default=Path(__file__).resolve().parents[2])
parser.add_argument("--git-root", type=Path, default=Path(__file__).resolve().parents[2])
options, remaining_args = parser.parse_known_args()
source_root = options.source_root.resolve()
git_root = options.git_root.resolve()
verifier_path = source_root / "Tests/AnnotationComponents/verify_packet.py"
spec = importlib.util.spec_from_file_location("original_annotation_packet", verifier_path)
verifier = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verifier)
original_git = verifier.git
# Fixtures carry actual source files; provenance still comes from genuine immutable Git objects.
verifier.git = lambda _fixture_root, *arguments: original_git(git_root, *arguments)
record = json.loads((source_root / "Tests/AnnotationComponents/source-separation.json").read_text())
annotation_path = record["annotation"]["remaining"]
resolution_path = record["annotation"]["moved"]
annotation_source = (source_root / annotation_path).read_bytes()
resolution_source = (source_root / resolution_path).read_bytes()
safe_env = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_OPTIONAL_LOCKS="0")


def original_bytes(revision, path):
    result = subprocess.run(["git", "-C", str(git_root), "show", revision + ":" + path],
                            env=safe_env, capture_output=True, check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.decode())
    return result.stdout


class AnnotationSourceSeparationTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="annotation-source-proof-")
        self.root = Path(self.temporary.name)
        self.current = copy.deepcopy(record)
        self.write(annotation_path, annotation_source)
        self.write(resolution_path, resolution_source)

    def tearDown(self):
        self.temporary.cleanup()

    def write(self, path, body):
        destination = self.root / path
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(body)

    def verify(self):
        verifier.verify_annotation_separation(self.root, self.current)

    def require_rejection_with_refreshed_current_hashes(self, label):
        # Emulate a refreshed outer source-inputs hash table, including moved-body hash.
        actual = {path: hashlib.sha256((self.root / path).read_bytes()).hexdigest()
                  for path in (annotation_path, resolution_path)}
        for path, expected in actual.items():
            self.assertEqual(hashlib.sha256((self.root / path).read_bytes()).hexdigest(), expected)
        moved = (self.root / resolution_path).read_bytes()
        prefix = self.current["annotation"]["newHeader"].encode()
        self.current["annotation"]["movedSHA256"] = hashlib.sha256(moved[len(prefix):]).hexdigest()
        with self.assertRaises(RuntimeError) as failure:
            self.verify()
        print(json.dumps({"control": label, "current_hash_checks": "PASS",
                          "original_source_proof": "REFUSED", "reason": str(failure.exception)}))

    def test_current_postimages_reconstruct_real_f14_and_donor_git_objects(self):
        self.verify()

    def test_original_donor_split_still_uses_unchanged_legacy_proof(self):
        donor = record["annotation"]["reconstruction"]["donor"]["commit"]
        self.current = json.loads(original_bytes(donor, "Tests/AnnotationComponents/source-separation.json"))
        self.write(annotation_path, original_bytes(donor, annotation_path))
        self.write(resolution_path, original_bytes(donor, resolution_path))
        self.verify()

    def test_each_dropped_extension_guard_refuses_after_current_hash_refresh(self):
        variants = {
            "dropped_title_guard": resolution_source.replace(b"#if !MAKTABAH_EXTENSION\n", b"", 1)
                .replace(b"#endif\n", b"", 1),
            "dropped_resolver_guard": resolution_source.replace(
                b"#if !MAKTABAH_EXTENSION\nenum CrossBackendAnnotationResolver",
                b"enum CrossBackendAnnotationResolver", 1).removesuffix(b"#endif\n"),
        }
        for label, body in variants.items():
            with self.subTest(label=label):
                self.current = copy.deepcopy(record)
                self.write(resolution_path, body)
                self.require_rejection_with_refreshed_current_hashes(label)

    def test_missing_or_duplicate_model_helper_refuses_after_current_hash_refresh(self):
        common, marker, extension = annotation_source.rpartition(b"\nextension Annotation {\n")
        self.assertTrue(marker)
        for label, body in [("missing_helper", common),
                            ("duplicate_helper", annotation_source + marker + extension)]:
            with self.subTest(label=label):
                self.current = copy.deepcopy(record)
                self.write(annotation_path, body)
                self.require_rejection_with_refreshed_current_hashes(label)

    def test_duplicate_helper_in_resolution_refuses_after_current_hash_refresh(self):
        _, _, extension = annotation_source.rpartition(b"\nextension Annotation {\n")
        self.write(resolution_path, resolution_source + b"\nextension Annotation {\n" + extension)
        self.require_rejection_with_refreshed_current_hashes("duplicate_helper_in_resolution")

    def test_changed_pure_body_cannot_relabel_original_blob(self):
        changed = annotation_source.replace(b'return Int(workKey)\n', b'return nil\n', 1)
        self.assertNotEqual(changed, annotation_source)
        self.write(annotation_path, changed)
        _, _, extension = changed.rpartition(b"\nextension Annotation {\n")
        self.current["annotation"]["reconstruction"]["pureHelperSHA256"] = hashlib.sha256(extension[:-2]).hexdigest()
        self.require_rejection_with_refreshed_current_hashes("changed_helper_with_refreshed_helper_hash")

    def test_changed_model_cannot_relabel_original_blob(self):
        changed = annotation_source.replace(b'id ?? 0', b'id ?? -1', 1)
        self.assertNotEqual(changed, annotation_source)
        self.write(annotation_path, changed)
        self.require_rejection_with_refreshed_current_hashes("changed_model")

    def test_origin_and_donor_commit_must_resolve_original_git_blob(self):
        bad_commit = "0" * 40
        for label in ("origin", "donor"):
            with self.subTest(label=label):
                self.current = copy.deepcopy(record)
                self.current["annotation"]["reconstruction"][label]["commit"] = bad_commit
                self.require_rejection_with_refreshed_current_hashes("foreign_" + label + "_commit")

    def test_schema2_requires_reconstruction_and_unknown_schema_refuses(self):
        for label in ("schema2_missing_reconstruction", "schema2_null_reconstruction",
                      "unknown_schema_with_valid_reconstruction"):
            with self.subTest(label=label):
                self.current = copy.deepcopy(record)
                if label == "schema2_missing_reconstruction":
                    del self.current["annotation"]["reconstruction"]
                elif label == "schema2_null_reconstruction":
                    self.current["annotation"]["reconstruction"] = None
                else:
                    self.current["schemaVersion"] = 99
                if label.startswith("schema2_"):
                    prefix = self.current["annotation"]["newHeader"].encode()
                    separator = self.current["annotation"]["trailingSeparator"].encode()
                    self.current["annotation"]["originalSHA256"] = hashlib.sha256(
                        annotation_source + separator + resolution_source[len(prefix):]
                    ).hexdigest()
                self.require_rejection_with_refreshed_current_hashes(label)



if __name__ == "__main__":
    print(json.dumps({"source_root": str(source_root), "git_root": str(git_root),
                      "verifier_sha256": hashlib.sha256(verifier_path.read_bytes()).hexdigest(),
                      "record_sha256": hashlib.sha256((source_root / "Tests/AnnotationComponents/source-separation.json").read_bytes()).hexdigest(),
                      "test_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                      "annotation_sha256": hashlib.sha256(annotation_source).hexdigest(),
                      "resolution_sha256": hashlib.sha256(resolution_source).hexdigest(),
                      "native_compilation": "NOT_RUN", "native_tests": "NOT_RUN"}))
    unittest.main(argv=[sys.argv[0], *remaining_args], verbosity=2)
