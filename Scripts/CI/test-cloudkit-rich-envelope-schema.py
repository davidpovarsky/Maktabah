#!/usr/bin/env python3
"""Local schema controls only; never a production export or deployment receipt."""

from __future__ import annotations

import argparse
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


def render(records, *, exported=False):
    blocks = ["DEFINE SCHEMA"]
    for name, fields in records.items():
        declarations = []
        if exported:
            declarations.extend(['"___recordID" REFERENCE QUERYABLE', '"___createTime" TIMESTAMP'])
        declarations.extend(f'"{key}" {value}' for key, value in fields.items())
        if exported:
            declarations.append('GRANT WRITE TO "_creator"')
        blocks.append('RECORD TYPE "' + name + '" (\n    ' + ',\n    '.join(declarations) + '\n);')
    return '\n\n'.join(blocks) + '\n'


class SchemaControls(unittest.TestCase):
    verifier = None
    schema = None
    executable = None
    observations = []

    def setUp(self):
        self.actual = self.verifier.parse_schema(self.schema)

    def parse(self, records, *, exported=False):
        with tempfile.TemporaryDirectory(prefix="otzaria-schema-control-") as directory:
            path = Path(directory) / "fixture.ckdb"
            path.write_text(render(records, exported=exported), encoding="utf-8")
            return self.verifier.parse_schema(path)

    def reject(self, records, expected_fragment):
        failures = self.verifier.find_mismatches(self.parse(records))
        self.assertTrue(failures)
        self.assertTrue(any(expected_fragment in message for message in failures), failures)
        self.observations.append({"case": self._testMethodName,
                                  "required_refusal": expected_fragment, "failures": failures})

    def test_repository_schema_keeps_original_records_and_two_typed_fields(self):
        self.assertEqual(set(self.actual), {"Annotation", "SearchFolder", "SearchResult", "ReadingEntry"})
        self.assertEqual({key: len(value) for key, value in self.actual.items()},
                         {"Annotation": 18, "SearchFolder": 3, "SearchResult": 9, "ReadingEntry": 7})
        self.assertEqual(self.actual["Annotation"]["otzariaEnvelope"], "ASSET")
        self.assertEqual(self.actual["Annotation"]["otzariaEnvelopeMetadata"], "STRING")
        self.assertEqual(self.verifier.find_mismatches(self.actual), [])

    def test_old_35_field_schema_cannot_pass_the_production_verifier(self):
        del self.actual["Annotation"]["otzariaEnvelope"]
        del self.actual["Annotation"]["otzariaEnvelopeMetadata"]
        with tempfile.TemporaryDirectory(prefix="otzaria-schema-old-control-") as directory:
            path = Path(directory) / "original-35.ckdb"
            path.write_text(render(self.actual), encoding="utf-8")
            result = subprocess.run([sys.executable, str(self.executable), str(path)],
                                    capture_output=True, text=True, timeout=15)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("expected 37, found 35", result.stdout)
            self.assertIn("otzariaEnvelope", result.stdout)
            self.assertNotIn("verified semantically", result.stdout)
            self.observations.append({"case": self._testMethodName, "returncode": result.returncode,
                                      "stdout": result.stdout})

    def test_every_required_field_remains_required(self):
        for record, fields in self.actual.items():
            for field in fields:
                with self.subTest(record=record, field=field):
                    changed = copy.deepcopy(self.actual)
                    del changed[record][field]
                    self.reject(changed, record + " missing fields: " + field)

    def test_extra_custom_field_is_rejected_in_each_original_record(self):
        for record in self.actual:
            with self.subTest(record=record):
                changed = copy.deepcopy(self.actual)
                changed[record]["unreviewedField"] = "STRING"
                self.reject(changed, record + " unexpected custom fields: unreviewedField")

    def test_wrong_rich_field_types_are_rejected(self):
        for field, wrong in (("otzariaEnvelope", "BYTES"), ("otzariaEnvelopeMetadata", "ASSET")):
            with self.subTest(field=field):
                changed = copy.deepcopy(self.actual)
                changed["Annotation"][field] = wrong
                self.reject(changed, "Annotation." + field + ": expected")

    def test_same_total_does_not_allow_metadata_on_another_record(self):
        metadata = self.actual["Annotation"].pop("otzariaEnvelopeMetadata")
        self.actual["SearchResult"]["otzariaEnvelopeMetadata"] = metadata
        self.assertEqual(sum(map(len, self.actual.values())), 37)
        self.reject(self.actual, "Annotation missing fields: otzariaEnvelopeMetadata")

    def test_original_annotation_record_is_not_replaced(self):
        self.actual["RichAnnotation"] = self.actual.pop("Annotation")
        self.reject(self.actual, "missing record type: Annotation")

    def test_original_cloudkit_export_system_fields_remain_compatible(self):
        parsed = self.parse(self.actual, exported=True)
        self.assertEqual(parsed, self.actual)
        self.assertEqual(self.verifier.find_mismatches(parsed), [])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    root = args.repository.resolve()
    verifier_path = root / "Scripts/CI/verify-cloudkit-production-schema.py"
    schema_path = root / "CloudKit/ChavrusaText.ckdb"
    spec = importlib.util.spec_from_file_location("cloudkit_schema_verifier", verifier_path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    SchemaControls.verifier, SchemaControls.schema, SchemaControls.executable = module, schema_path, verifier_path
    args.output.mkdir(parents=True, exist_ok=False)
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(SchemaControls))
    receipt = {"schema": "otzaria.rich-envelope-schema-controls/1",
               "scope": "LOCAL_SCHEMA_COMPATIBILITY_AND_REFUSAL_CONTROLS_ONLY",
               "production_exported": False, "production_verified": False,
               "development_imported": False, "production_deployed": False,
               "native_qualified": False,
               "schema_sha256": hashlib.sha256(schema_path.read_bytes()).hexdigest(),
               "verifier_sha256": hashlib.sha256(verifier_path.read_bytes()).hexdigest(),
               "tests_run": result.testsRun, "failures": len(result.failures), "errors": len(result.errors),
               "skipped": len(result.skipped), "refusal_observations": SchemaControls.observations,
               "status": "PASS" if result.wasSuccessful() else "FAIL"}
    (args.output / "RESULT.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
    print(json.dumps({key: value for key, value in receipt.items() if key != "refusal_observations"}))
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
