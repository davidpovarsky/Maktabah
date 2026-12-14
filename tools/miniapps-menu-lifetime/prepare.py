#!/usr/bin/env python3
"""Prepare exact production declarations with explicit UIKit dispatch ports."""
import argparse
import hashlib
import json
from pathlib import Path


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def declaration(text, marker):
    if text.count(marker) != 1:
        raise ValueError("Unambiguous original declaration required: " + marker)
    start = text.index(marker)
    opening = text.index("{", start)
    depth = 0
    for index in range(opening, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return text[start:index + 1]
    raise ValueError("Incomplete original declaration: " + marker)


def prepare(args):
    here = Path(__file__).resolve().parent
    pins = json.loads((here / "PINS.json").read_text())
    output = Path(args.output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    sources = {}
    for role in ("baseline", "candidate", "lifetime"):
        raw = Path(getattr(args, role)).read_bytes()
        if sha(raw) != pins[role]:
            raise ValueError("Original source pin mismatch: " + role)
        sources[role] = raw.decode()
        (output / (role + "-original.swift")).write_bytes(raw)
    bindings = []

    def take(text, marker, role):
        value = declaration(text, marker)
        bindings.append({"role": role, "marker": marker, "exact_bytes": True,
                         "bytes": len(value.encode()), "sha256": sha(value.encode())})
        return value

    lifetime = take(sources["lifetime"], "final class AnnotationLocalEditorLifetime:", "lifetime")
    (output / "Lifetime.swift").write_text("import Foundation\nimport Synchronization\n\n" + lifetime + "\n")
    for role, name in (("baseline", "Baseline"), ("candidate", "Candidate")):
        text = sources[role]
        original_capture = declaration(text, "        private func captureAnnotationMenu(")
        if not original_capture.split("{", 1)[1].lstrip().startswith("retireAnnotationMenu()"):
            raise ValueError("Original capture must still retire the previous menu first")
        original_setup = """            let source = try? captureAnnotationMenu(textView: textView, sourceText: sourceText,
                existing: existing, reader: originalParent.viewModel)
"""
        if text.count(original_setup) != 1:
            raise ValueError("Original optional annotation capture boundary changed")
        setup_start = text.index(original_setup) + len(original_setup)
        setup_end = text.index("            let menuChildren:", setup_start)
        setup = text[setup_start:setup_end]
        bindings.append({"role": role, "marker": "post-annotation MiniApps capture statements",
                         "exact_bytes": True, "bytes": len(setup.encode()), "sha256": sha(setup.encode())})
        markers = ["        private var annotationMenuSource:", "        private var annotationMenuSelection:",
                   "        private var miniAppsMenuLifetime:", "        private var shareMenuSource:"]
        if role == "candidate":
            markers.append("        private var miniAppsMenuRetirements:")
        fields = []
        for marker in markers:
            if text.count(marker) != 1:
                raise ValueError("Original field changed: " + marker)
            value = text[text.index(marker):].split("\n", 1)[0]
            fields.append(value)
            bindings.append({"role": role, "marker": marker, "exact_bytes": True,
                             "bytes": len(value.encode()), "sha256": sha(value.encode())})
        retire = take(text, "        fileprivate func retireAnnotationMenu(", role)
        helper = take(text, "        private func captureMiniAppsMenuLifetime(", role) if role == "candidate" else ""
        action = take(text, "            let miniAppsAction = UIAction(", role)
        observer_count = "miniAppsMenuRetirements.count" if role == "candidate" else "0"
        shell = """import Foundation
import Combine

// Exact declarations listed in MANIFEST.json. Other code is a dispatch fixture.
@MainActor enum NAMESPACE {
    final class Coordinator: MiniAppsMenuHarness {
        var parent = ReaderParent(viewModel: ReaderViewModel())
FIELDS

RETIRE

HELPER

        func action(textView: UITextView, sourceText: String, sourceRange: NSRange) -> UIAction {
            let originalParent = parent
            // Port of the first unconditional call in captureAnnotationMenu.
            // The real optional annotation capture is verified in prepare.py;
            // neither AnnotationDB nor annotation/Share behavior is simulated.
            retireAnnotationMenu()
SETUP
ACTION
            return miniAppsAction
        }
        func retire() { retireAnnotationMenu() }
        var current: Bool { miniAppsMenuLifetime?.isCurrent == true }
        var observerCount: Int { OBSERVERCOUNT }
        var originalReader: ReaderViewModel { parent.viewModel }
    }
}
"""
        for key, value in {"NAMESPACE": name, "FIELDS": "\n".join(fields), "RETIRE": retire,
                           "HELPER": helper, "SETUP": setup, "ACTION": action,
                           "OBSERVERCOUNT": observer_count}.items():
            shell = shell.replace(key, value)
        (output / (name + ".swift")).write_text(shell)
    for name in ("PINS.json", "UIKitPorts.swift", "Fixture.swift", "run.py", "prepare.py"):
        (output / name).write_bytes((here / name).read_bytes())
    manifest = {"schema": 1, "source_pins": pins, "exact_declarations": bindings,
                "source_substitutions": [], "scope": "Source lifetime/callback component only",
                "ports": ["UIKit objects and event names", "UIAction dispatch", "Reader identity",
                          "nil annotation/Share source fields", "MiniApps presentation entry recorder"],
                "real_runtime": ["Foundation NotificationCenter", "Combine publisher", "Synchronization.Mutex"],
                "full_original_menu_compiled": False, "app_ui_acceptance": "NOT_RUN",
                "files": {p.name: {"sha256": sha(p.read_bytes()), "bytes": p.stat().st_size}
                          for p in sorted(output.iterdir()) if p.is_file()}}
    (output / "MANIFEST.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"prepared": str(output), "files": len(manifest["files"]),
                      "manifest_sha256": sha((output / "MANIFEST.json").read_bytes())}))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    for role in ("baseline", "candidate", "lifetime", "output"):
        parser.add_argument("--" + role, required=True)
    prepare(parser.parse_args())
