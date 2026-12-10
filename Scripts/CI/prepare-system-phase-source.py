#!/usr/bin/env python3
"""Prepare a reviewed system phase's source identities, without runtime credit.

The separate, hash-bound review enumerates every change since the preceding
binding. This preparer does not accept arbitrary current files or edit a source
validator. Commit the resulting metadata, then run the original source verifier.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import subprocess
import sys

MANIFEST = "Scripts/CI/final-integration-source.inputs.json"
BUILD = "Scripts/CI/hq-stage2-focused-apple.inputs.json"
ADDITIONS = "Scripts/CI/hq-stage2-otzaria-test-additions.json"
PROJECT = "Maktabah.xcodeproj/project.pbxproj"
PROFILES = (
    "Scripts/CI/reader-full-v32-ui-observation.inputs.json",
    "Scripts/CI/reader-full-v40-ui-observation.inputs.json",
)
NATIVE = "Maktabah-iOSNativeTests"
VENDOR_PROVENANCE = (
    "Scripts/CI/final_integration_source.py",
    "Scripts/CI/reviewed_system_vendor.py",
    "Scripts/CI/reviewed-system-vendor.inputs.json",
)


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode()


class Preparation:
    def __init__(self, root, review, digest):
        self.root = Path(root).resolve(strict=True)
        path = Path(review).resolve(strict=True)
        raw = path.read_bytes()
        require(re.fullmatch(r"[a-f0-9]{64}", digest or "") and sha(raw) == digest,
                "The separate reviewed source plan changed")
        self.review = json.loads(raw)
        require(self.review.get("schema") == "otzaria.system-phase-source-review/1"
                and self.review.get("phase") in {"R2", "R3", "R4", "R5", "R6"},
                "Unexpected phase source review")
        self.review_sha256 = digest
        self.source = self.review["application_source_sha"]
        require(re.fullmatch(r"[a-f0-9]{40}", self.source or ""), "Unfrozen source")
        require(self.text("rev-parse", "HEAD") == self.source, "Use the exact reviewed source")
        preliminary_status = self.git("status", "--porcelain=v1", "--untracked-files=all")
        require(preliminary_status in (b"", b" M Vendor/HanlinSDK\n"),
                "Use a clean isolated worktree or only the unadmitted Hanlin worktree indication")
        sys.path.insert(0, str(self.root / "Scripts/CI"))
        self.binding = runpy.run_path(str(self.root / "Scripts/CI/final_integration_source.py"))
        self.application_transition = self.binding["application_vendor_transition"](
            self.root, self.source, self.review["reviewed_vendor_source"])
        self.application_vendor = None
        if self.application_transition is None:
            require(not self.text("status", "--porcelain"), "Use a clean isolated worktree")
            self.initial_host_status = b""
        else:
            # A full original inspection authenticates the managed submodule
            # before its narrowly scoped working-tree indication is admitted.
            self.application_vendor = self.binding["verify_reviewed_vendor"](
                self.root, self.source, self.review["reviewed_vendor_source"])
            self.initial_host_status = self.application_vendor["host_status"]
        self.pending = {}

    def git(self, *args):
        return subprocess.check_output(
            ["git", "-c", "gc.auto=0", "-C", str(self.root), *args],
            env=dict(os.environ, GIT_ATTR_NOSYSTEM="1"), timeout=120,
        )

    def text(self, *args):
        return self.git(*args).decode("utf-8").strip()

    def raw(self, path, revision=None):
        return self.git("show", (revision or self.source) + ":" + path)

    def value(self, path):
        return json.loads(self.raw(path))

    def object(self, revision, path):
        return self.binding["source_object"](self.root, revision, path)

    def ancestor(self, before, after):
        self.git("merge-base", "--is-ancestor", before, after)

    def stage(self, path, value):
        self.pending[path] = encoded(value)
        return self.pending[path]

    def check_delta(self, previous, roots, rows):
        actual = self.text("diff", "--name-only", previous, self.source, "--", *roots).splitlines()
        require(isinstance(rows, list) and [row["path"] for row in rows] == sorted(set(actual)),
                "Review every changed path, exactly once, in canonical order")
        for row in rows:
            path = row["path"]
            require(row["before"] == self.object(previous, path)
                    and row["after"] == self.object(self.source, path),
                    "A reviewed source object changed: " + path)
            require(isinstance(row.get("reason"), str) and row["reason"].strip(),
                    "Missing a concrete source review scope: " + path)
        return {row["path"]: row for row in rows}

    def prepare(self):
        value, build, additions = (self.value(path) for path in (MANIFEST, BUILD, ADDITIONS))
        previous = copy.deepcopy(value)
        require(sha(self.raw(MANIFEST)) == self.review["previous_manifest_sha256"],
                "The preceding source binding changed")
        self.binding["verify_shape"](value)
        roots = value["product_roots"]
        trees = {path: self.text("rev-parse", self.source + ":" + path) for path in roots}
        require(trees == self.review["application_trees"], "Reviewed product trees changed")
        native_tree = self.text("rev-parse", self.source + ":" + NATIVE)
        require(native_tree == self.review["native_test_tree"], "Reviewed native tests changed")
        self.ancestor(previous["application_source_sha"], self.source)
        changed = self.check_delta(previous["application_source_sha"], roots,
                                   self.review["reviewed_product_delta"])
        native = self.check_delta(previous["application_source_sha"], [NATIVE],
                                  self.review["reviewed_native_test_delta"])
        components = self.review["new_components"]
        require(isinstance(components, dict) and components, "Missing reviewed phase components")
        for name, revision in components.items():
            require(name not in value["accepted_components"]
                    and re.fullmatch(r"[a-f0-9]{40}", revision or ""),
                    "A prior component attribution cannot be replaced")
            self.ancestor(revision, self.source)
        value["accepted_components"].update(components)
        for row in native.values():
            revision = value["accepted_components"].get(row.get("component"))
            require(revision and self.object(revision, row["path"]) == row["after"],
                    "Native test changes must match a reviewed component verbatim")
        rows = {row["path"]: copy.deepcopy(row) for row in value["product_delta"]}
        historical = value["historical_application_source"]
        all_paths = self.text("diff", "--name-only", historical, self.source, "--", *roots).splitlines()
        for path in all_paths:
            if path in changed:
                review = changed[path]
                row = {"path": path, "before": self.object(historical, path),
                       "after": review["after"], "adoption": review["adoption"]}
                if review["adoption"] == "UNCHANGED_COMPONENT_OBJECT":
                    revision = value["accepted_components"].get(review.get("component"))
                    require(revision and self.object(revision, path) == row["after"],
                            "Changed source is not the exact reviewed component: " + path)
                    row["component"] = review["component"]
                else:
                    require(review["adoption"] == "EXPLICIT_REVIEWED_MERGE", "Unknown source adoption")
                    row["reason"] = review["reason"]
                rows[path] = row
            require(path in rows, "Missing historical product review: " + path)
            row = rows[path]
            if row["adoption"] == "EXPLICIT_REVIEWED_MERGE":
                row["component_objects"] = {
                    name: self.object(revision, path)
                    for name, revision in value["accepted_components"].items()
                }
                patch = self.git("diff", "--binary", "--full-index", "--no-ext-diff",
                                 historical, self.source, "--", path)
                row["patch"] = {"bytes": len(patch), "sha256": sha(patch)}
        value["product_delta"] = [rows[path] for path in all_paths]
        value["application_source_sha"], value["application_trees"] = self.source, trees
        value["previous_source_binding"] = {
            "manifest": MANIFEST, "manifest_source": self.source,
            "application_source_sha": previous["application_source_sha"],
            "manifest_object": self.object(self.source, MANIFEST),
            "sha256": sha(self.raw(MANIFEST)),
            "purpose": "Retain the complete preceding source review; no historical runtime credit.",
        }
        value["reviewed_vendor_source"] = copy.deepcopy(self.review["reviewed_vendor_source"])
        vendor = self.application_vendor
        if vendor is None:
            vendor = self.binding["verify_reviewed_vendor"](
                self.root, self.source, value["reviewed_vendor_source"])
        historical_build = json.loads(self.raw(BUILD, value["integration_base"]))
        proposed = copy.deepcopy(build)
        require(set(self.review["build_input_updates"]) <= {"embedded_js_overlay_paths"},
                "This preparer cannot change SDK, engine, resource, or corpus contracts")
        proposed.update(self.review["build_input_updates"])
        if self.application_transition is not None:
            pin = self.application_transition["hanlin_source"]
            require(re.fullmatch(r"[a-f0-9]{40}", pin or "")
                    and pin == self.text("rev-parse", self.source + ":Vendor/HanlinSDK")
                    and self.application_transition["hanlin_source_mode"] == "application-v1",
                    "Reviewed original application source transition changed")
            value["hanlin_source"] = pin
            proposed["hanlin_gitlink"] = pin
            proposed["hanlin_source_mode"] = "application-v1"
        value["reviewed_build_input_transition"] = self.binding["verify_reviewed_build_inputs"](
            historical_build, proposed, vendor)
        old_project_review = copy.deepcopy(additions["final_integrated_project_review"])
        project_blob = self.text("rev-parse", self.source + ":" + PROJECT)
        project_patch = self.git("diff", "--binary", "--full-index", "--no-ext-diff",
                                 previous["application_source_sha"], self.source, "--", PROJECT)
        require(b"Tests/OccurrenceSwift" not in self.raw(PROJECT), "Standalone tests entered app project")
        additions["excluded_build_inputs"][PROJECT] = project_blob
        additions["final_integrated_project_review"] = {
            "application_source_sha": self.source, "reviewed_project_blob": project_blob,
            "native_acceptance": "NOT_CLAIMED", "standalone_engine_tests_not_in_app_target": True,
            "previous_review_preserved": old_project_review,
            "project_delta_from_previous_review": {"bytes": len(project_patch), "sha256": sha(project_patch)},
            "source_review_scope": self.review["project_review_scope"],
        }
        self.binding["verify_shape"](value)
        self.binding["verify_rows"](self.root, value)
        self.binding["verify_additions"](
            json.loads(self.raw(ADDITIONS, value["integration_base"])), additions, project_blob)
        additions_raw = self.stage(ADDITIONS, additions)
        manifest_raw = self.stage(MANIFEST, value)
        proposed["application_source_sha"] = self.source
        proposed["application_trees"] = {name: trees[name] for name in roots if name != "Maktabah-iOSUITests"}
        proposed["otzaria_test_additions_sha256"] = sha(additions_raw)
        proposed["final_product_source"] = {"manifest": MANIFEST, "sha256": sha(manifest_raw)}
        self.binding["verify_build_binding"](historical_build, proposed, value, MANIFEST,
                                             sha(manifest_raw), sha(additions_raw), vendor)
        self.stage(BUILD, proposed)
        profiles = {}
        provenance = list(VENDOR_PROVENANCE)
        if self.application_transition is not None:
            for path in self.application_transition["profile_input_paths"]:
                if path not in provenance:
                    provenance.append(path)
        require(self.review["profile_input_additions"] == provenance,
                "Explicitly review the original dispatcher and additional Vendor admission inputs")
        for path in PROFILES:
            profile = self.value(path)
            inputs = list(profile["execution_input_paths"])
            require(len(inputs) == len(set(inputs)) and not set(inputs).intersection(PROFILES),
                    "Unexpected profile input dependency")
            added = [name for name in provenance if name not in inputs]
            inputs.extend(added)
            profile["execution_input_paths"] = inputs
            profile["application_source_sha"], profile["application_trees"] = self.source, trees
            profile["input_sha256"] = {
                name: sha(self.pending[name] if name in self.pending else self.raw(name)) for name in inputs
            }
            profile["source_status"] = self.review["phase"] + "_SOURCE_FROZEN_NEW_NATIVE_ACCEPTANCE_REQUIRED"
            raw = self.stage(path, profile)
            profiles[path] = {"bytes": len(raw), "sha256": sha(raw),
                              "execution_input_count": len(inputs), "added_provenance_inputs": added}
        receipt = {
            "schema": "otzaria.system-phase-source-preparation/1", "phase": self.review["phase"],
            "status": "SOURCE_BOUND_NATIVE_NOT_RUN", "application_source_sha": self.source,
            "application_trees": trees, "native_test_tree": native_tree,
            "separate_review_sha256": self.review_sha256, "review": self.review,
            "manifest_sha256": sha(manifest_raw), "profiles": profiles,
            "complete_product_delta_count": len(value["product_delta"]),
            "native_ui_executed": 0, "testflight_uploaded": False,
        }
        receipt_path = "Tests/HQ/system-integration/release/phase-source/" + self.review["phase"].lower() + "-prepared.json"
        self.stage(receipt_path, receipt)
        require(self.text("rev-parse", "HEAD") == self.source,
                "Source changed during preparation")
        if self.application_transition is None:
            require(not self.text("status", "--porcelain"), "Worktree changed during preparation")
        else:
            require(self.binding["verify_application_vendor_host_status"](
                        self.root, self.application_vendor) == self.initial_host_status,
                    "Managed application or outer worktree status changed during preparation")
        for path, raw in self.pending.items():
            destination = self.root / path
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(raw)
        print(json.dumps({key: receipt[key] for key in ("status", "phase", "application_source_sha", "manifest_sha256")}, indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True)
    parser.add_argument("--review", required=True)
    parser.add_argument("--review-sha256", required=True)
    args = parser.parse_args()
    Preparation(args.root, args.review, args.review_sha256).prepare()


if __name__ == "__main__":
    main()

