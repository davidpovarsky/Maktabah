#!/usr/bin/env python3
"""Focused PUBLIC/private witness controls. Synthetic data; no native execution."""
import ast
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[4]
POLICY_PATH = ROOT / "Tests/HQ/system-integration/runtime/runtime_policy.py"
HELPER_PATH = ROOT / "Tests/HQ/system-integration/runtime/test_runtime_policy.py"
spec = importlib.util.spec_from_file_location("original_public_policy", POLICY_PATH)
policy = importlib.util.module_from_spec(spec)
spec.loader.exec_module(policy)
tree = ast.parse(HELPER_PATH.read_text())
helper = next(node for node in tree.body if isinstance(node, ast.FunctionDef)
              and node.name == "synthetic_read_action_witnesses")
fixture_namespace = {"hashlib": hashlib, "json": json}
exec(compile(ast.Module(body=[helper], type_ignores=[]), str(HELPER_PATH), "exec"), fixture_namespace)

def make(backend="otzaria"):
    source = {"backend": backend, "workKey": "policy-only/source",
              "text": "מקור בקרה בלבד — e\u0301"}
    return {"source": source, **fixture_namespace["synthetic_read_action_witnesses"](backend, source)}

def raw(value):
    return json.loads(value["readActions"]["rawWitnessJSON"])

def bind(value, document):
    encoded = json.dumps(document, ensure_ascii=False, sort_keys=True)
    value["readActions"].update(rawWitnessJSON=encoded,
        rawWitnessSHA256=hashlib.sha256(encoded.encode()).hexdigest())
    return value

def position(value):
    p = value["position"]
    suffix = "line:" + str(p["integer"]) if p["kind"] == "legacyLine" else "ref:" + p["string"]
    return value["backend"] + "|" + value["workKey"] + "|" + suffix

def set_public_read(value, journey, locator, resolved=None):
    resolved = resolved or locator
    item = value["readActions"][journey]
    item["entries"][0] = {"backend": locator["backend"], "workKey": locator["workKey"],
                           "locator": position(locator)}
    item["read"]["locator"] = position(locator)
    item["read"]["resolvedLocator"] = position(resolved)
    item["read"]["compact"]["locator"] = position(resolved)

def root_case(start=0, backend="otzaria"):
    value = make(backend); document = raw(value)
    requested = copy.deepcopy(document["contentsRequestedLocator"])
    if backend == "otzaria":
        requested["position"]["integer"] = 0
        resolved = {"backend": backend, "workKey": "book:1",
                    "position": {"kind": "legacyLine", "integer": start}}
        public_requested = copy.deepcopy(resolved); public_requested["position"]["integer"] = 0
    else:
        requested["position"]["string"] = requested["workKey"]
        resolved = {"backend": backend, "workKey": requested["workKey"],
                    "position": {"kind": "canonicalRef", "string": requested["workKey"] + " " + str(start)}}
        public_requested = requested
        document["contentsNavigation"] = [{"locator": requested}, {"locator": resolved}]
    document["originalTOC"][0]["locator"] = requested
    document["contentsRequestedLocator"] = requested
    document["contentsResolvedLocator"] = resolved
    document["contentsSection"]["locator"] = resolved
    document["contentsSection"]["segments"][0]["locator"] = resolved
    set_public_read(value, "contents", public_requested, resolved)
    return bind(value, document)

class OriginalPublicIdentityControls(unittest.TestCase):
    def accept(self, value):
        self.assertEqual(policy.validate_read_action_inputs(value, require_compact=True), value["readActions"])

    def refuse(self, change, *, value=None):
        value = copy.deepcopy(value if value is not None else make())
        self.accept(value)
        document = raw(value)
        change(value, document)
        bind(value, document)
        with self.assertRaises(ValueError):
            policy.validate_read_action_inputs(value, require_compact=True)

    def test_numeric_public_source_preserves_original_private_catalog(self):
        value = make()
        self.accept(value)
        self.assertEqual(value["source"]["workKey"], "book:1")
        self.assertEqual(value["originalWork"]["locator"]["workKey"], "policy-only/source")
        self.assertEqual(raw(value)["contentsSection"]["locator"]["workKey"], "book:1")

    def test_legacy_private_public_contract_is_refused(self):
        value = json.loads((Path(__file__).parent / "fixtures/legacy-private-read-input.json").read_bytes())
        with self.assertRaises(ValueError):
            policy.validate_read_action_inputs(value, require_compact=True)

    def test_all_original_backends_remain_source_bound(self):
        for backend in policy.BACKENDS:
            with self.subTest(backend=backend):
                self.accept(make(backend))

    def test_every_roundtrip_field_is_required_and_unknown_fields_are_refused(self):
        fields = list(raw(make())["identityProofs"][0])
        for field in fields:
            with self.subTest(field=field):
                self.refuse(lambda value, doc: doc["identityProofs"][0].pop(field))
        self.refuse(lambda value, doc: doc["identityProofs"][0].update(inventedProof=True))

    def test_all_numeric_arguments_are_typed_and_bounded(self):
        for field in ("bookID", "roundTripBookID", "numericRoundTripBookID"):
            for bad in (True, 0, -1, 9_223_372_036_854_775_808, "1", 1.0):
                with self.subTest(field=field, bad=bad):
                    self.refuse(lambda value, doc: doc["identityProofs"][0].update({field: bad}))
        for bad in (False, 1, "0", 0.0):
            with self.subTest(argument=bad):
                self.refuse(lambda value, doc: doc["identityProofs"][0].update(expectedBookIdArgument=bad))

    def test_roundtrip_and_public_roots_cannot_be_relabelled(self):
        changes = (
            {"roundTripBookID": 2}, {"numericRoundTripBookID": 2},
            {"roundTripRoot": "otzaria|other|line:0"},
            {"numericRoundTripRoot": "otzaria|book:1|line:0"},
            {"canonicalRoot": "otzaria|policy-only/source|line:1"},
            {"publicWorkKey": "book:01"}, {"publicWorkKey": "policy-only/source"},
            {"publicRoot": "otzaria|policy-only/source|line:0"},
            {"publicRoot": "otzaria|book:1|line:1"},
            {"suppliedWorkKey": "book:99"}, {"suppliedWorkKey": "99"},
        )
        for update in changes:
            with self.subTest(update=update):
                self.refuse(lambda value, doc: doc["identityProofs"][0].update(update))

    def test_canonical_numeric_alias_must_name_the_actual_round_trip_book(self):
        for alias in ("book:99", "99", "+99", "  book:99  ", " 99 ", "-1", "0", "book:+99"):
            with self.subTest(alias=alias):
                def contradict(value, doc):
                    proof = doc["identityProofs"][-1]
                    proof["canonicalWorkKey"] = alias
                    root = "otzaria|" + alias + "|line:0"
                    proof["canonicalRoot"] = proof["roundTripRoot"] = proof["numericRoundTripRoot"] = root
                self.refuse(contradict)

    def test_canonical_private_aliases_preserve_original_int_parse_semantics(self):
        for alias in ("2", "book:2", "+2", "002", "  book:002  ", "/book:99",
                      "9223372036854775808", "book:9223372036854775808", "private/99"):
            with self.subTest(alias=alias):
                value = make()
                doc = raw(value)
                proof = doc["identityProofs"][-1]
                self.assertEqual(proof["bookID"], 2)
                proof["canonicalWorkKey"] = alias
                root = "otzaria|" + alias + "|line:0"
                proof["canonicalRoot"] = proof["roundTripRoot"] = proof["numericRoundTripRoot"] = root
                self.accept(bind(value, doc))

    def test_foundation_trims_zero_width_space_before_numeric_lookup(self):
        def contradict(value, doc):
            proof = doc["identityProofs"][-1]
            alias = "\u200bbook:99\u200b"
            proof["canonicalWorkKey"] = alias
            root = "otzaria|" + alias + "|line:0"
            proof["canonicalRoot"] = proof["roundTripRoot"] = proof["numericRoundTripRoot"] = root
        self.refuse(contradict)

    def test_foundation_preserves_python_only_control_characters_in_private_keys(self):
        for code in (0x1c, 0x1d, 0x1e, 0x1f):
            with self.subTest(code=code):
                value = make()
                doc = raw(value)
                proof = doc["identityProofs"][-1]
                alias = chr(code) + "book:99"
                proof["canonicalWorkKey"] = alias
                root = "otzaria|" + alias + "|line:0"
                proof["canonicalRoot"] = proof["roundTripRoot"] = proof["numericRoundTripRoot"] = root
                self.accept(bind(value, doc))

    def test_public_contract_marker_and_proof_bound_are_mandatory(self):
        self.refuse(lambda value, doc: doc.pop("publicIdentityContract"))
        self.refuse(lambda value, doc: doc.update(publicIdentityContract="different"))
        self.refuse(lambda value, doc: doc.update(identityProofs=[]))
        self.refuse(lambda value, doc: doc["identityProofs"].extend(copy.deepcopy(doc["identityProofs"])))

    def test_duplicate_conflicting_and_unconsumed_proofs_are_rejected(self):
        self.refuse(lambda value, doc: doc["identityProofs"].append(copy.deepcopy(doc["identityProofs"][0])))
        def conflicting(value, doc):
            proof = doc["identityProofs"][2]
            proof["canonicalWorkKey"] = "policy-only/source"
            proof["canonicalRoot"] = proof["roundTripRoot"] = proof["numericRoundTripRoot"] = "otzaria|policy-only/source|line:0"
        self.refuse(conflicting)
        def unused(value, doc):
            proof = copy.deepcopy(doc["identityProofs"][0])
            proof["suppliedWorkKey"] = "unconsumed-private-alias"
            doc["identityProofs"].append(proof)
        self.refuse(unused)

    def test_six_actual_supplied_keys_are_supported_without_unbounded_lookup(self):
        value = make(); document = raw(value)
        for book_id in (4, 5):
            canonical = "policy-only/related" + str(book_id)
            canonical_root = "otzaria|" + canonical + "|line:0"
            key = "book:" + str(book_id)
            document["identityProofs"].append({
                "suppliedWorkKey": key, "expectedBookIdArgument": 0, "bookID": book_id,
                "canonicalWorkKey": canonical, "canonicalRoot": canonical_root,
                "roundTripBookID": book_id, "roundTripRoot": canonical_root,
                "publicWorkKey": key, "publicRoot": "otzaria|" + key + "|line:0",
                "numericRoundTripBookID": book_id, "numericRoundTripRoot": canonical_root})
            locator = {"backend": "otzaria", "workKey": key, "position": {"kind": "legacyLine", "integer": 21}}
            document["originalRelationships"].append({"locator": locator, "title": "POLICY FIXTURE"})
            value["readActions"]["related"]["entries"].append({
                "backend": "otzaria", "workKey": key, "locator": position(locator)})
        value["readActions"]["catalog"]["totalWorkCount"] = 5
        self.accept(bind(value, document))

    def test_catalog_must_be_the_original_private_canonical_root(self):
        def alias(value, doc):
            proof = copy.deepcopy(doc["identityProofs"][0])
            proof["suppliedWorkKey"] = "/policy-only/source"
            doc["identityProofs"].append(proof)
            value["originalWork"]["locator"]["workKey"] = proof["suppliedWorkKey"]
            doc["catalogWindow"][1]["locator"]["workKey"] = proof["suppliedWorkKey"]
        self.refuse(alias)
        self.refuse(lambda value, doc: doc["catalogWindow"][1]["locator"]["position"].update(integer=5))

    def test_toc_and_normalizer_cannot_substitute_public_for_original_source(self):
        self.refuse(lambda value, doc: doc["originalTOC"][0]["locator"].update(workKey="book:1"))
        self.refuse(lambda value, doc: doc["originalNormalizedLocator"].update(workKey="policy-only/source"))
        self.refuse(lambda value, doc: value["originalSegment"]["locator"].update(workKey="policy-only/source"))

    def test_source_book_and_line_are_tied_to_actual_normalized_locator(self):
        def book(value, doc):
            value["source"]["bookID"] = 2
            value["readActions"]["reference"]["input"] = "2|11"
        self.refuse(book)
        def line(value, doc):
            value["source"]["lineIndex"] = 12
            value["readActions"]["reference"]["input"] = "1|12"
        self.refuse(line)

    def test_raw_relationship_numeric_identity_is_preserved(self):
        def substitute(value, doc):
            proof = copy.deepcopy(doc["identityProofs"][-1])
            proof["suppliedWorkKey"] = proof["canonicalWorkKey"]
            doc["identityProofs"].append(proof)
            doc["originalRelationships"][0]["locator"]["workKey"] = proof["canonicalWorkKey"]
        self.refuse(substitute)

    def test_original_section_segments_and_adjacency_cannot_cross_book_or_backend(self):
        for name in ("contents", "related"):
            for key in ("previous", "next"):
                with self.subTest(journey=name, adjacent=key):
                    self.refuse(lambda value, doc: doc[name + "Section"].update({
                        key: {"backend": "otzaria", "workKey": "book:99",
                              "position": {"kind": "legacyLine", "integer": 1}}}))
            with self.subTest(journey=name, duplicate=True):
                self.refuse(lambda value, doc: doc[name + "Section"]["segments"].append(
                    copy.deepcopy(doc[name + "Section"]["segments"][0])))
            with self.subTest(journey=name, foreign=True):
                self.refuse(lambda value, doc: doc[name + "Section"]["segments"][0]["locator"].update(backend="sefaria"))

    def test_original_zero_and_nonzero_first_units_are_preserved(self):
        for actual_first in (0, 1182):
            with self.subTest(actual_first=actual_first):
                self.accept(root_case(actual_first))

    def test_otzaria_root_cannot_be_replaced_with_guessed_nonzero_unit(self):
        value = root_case(0)
        def replace(value, doc):
            fake = {"backend": "otzaria", "workKey": "book:1",
                    "position": {"kind": "legacyLine", "integer": 1}}
            doc["contentsResolvedLocator"] = fake
            doc["contentsSection"]["segments"].append({"locator": fake, "primaryText": value["source"]["text"]})
            value["readActions"]["contents"]["read"]["resolvedLocator"] = position(fake)
            value["readActions"]["contents"]["read"]["compact"]["locator"] = position(fake)
        self.refuse(replace, value=value)
        self.refuse(lambda value, doc: doc["contentsNavigation"].append({"locator": copy.deepcopy(doc["contentsResolvedLocator"])}),
                    value=value)

    def test_raw_requested_and_resolved_records_are_required_and_exact(self):
        for journey in ("contents", "related"):
            for suffix in ("RequestedLocator", "ResolvedLocator", "Navigation"):
                with self.subTest(journey=journey, missing=suffix):
                    self.refuse(lambda value, doc: doc.pop(journey + suffix))
            with self.subTest(journey=journey, changed=True):
                self.refuse(lambda value, doc: doc[journey + "RequestedLocator"]["position"].update(integer=99))

    def test_other_engine_roots_use_actual_first_bounded_navigation_item(self):
        for backend in ("sefaria", "sefariaEmbedded"):
            with self.subTest(backend=backend):
                value = root_case(5, backend)
                self.accept(value)
                def use_second(value, doc):
                    second = copy.deepcopy(doc["contentsResolvedLocator"])
                    second["position"]["string"] = second["workKey"] + " 9"
                    doc["contentsNavigation"].append({"locator": second})
                    doc["contentsResolvedLocator"] = second
                    doc["contentsSection"]["locator"] = second
                    doc["contentsSection"]["segments"][0]["locator"] = second
                    value["readActions"]["contents"]["read"]["resolvedLocator"] = position(second)
                    value["readActions"]["contents"]["read"]["compact"]["locator"] = position(second)
                self.refuse(use_second, value=value)
                self.refuse(lambda value, doc: doc["contentsNavigation"][0]["locator"].update(workKey="foreign"),
                            value=value)

    def test_other_engines_cannot_borrow_numeric_owner_proofs(self):
        for backend in ("sefaria", "sefariaEmbedded"):
            with self.subTest(backend=backend):
                self.refuse(lambda value, doc: doc.update(publicIdentityContract="otzaria-original-book-id-v1"),
                            value=make(backend))

if __name__ == "__main__":
    unittest.main()
