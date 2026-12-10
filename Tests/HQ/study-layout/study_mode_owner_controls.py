#!/usr/bin/env python3
"""Execute the exact Study mode controls with real SwiftUI.Binding.

Reader publication is a declared boundary; this is not rendered/native-app
acceptance. The production Binding method, complete preferences file and
original canonical locator declarations are retained in the evidence.
"""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import subprocess

CONTROL = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift"
PREFERENCES = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
FIXTURE = "Tests/HQ/study-layout/StudyModeOwnerControls.swift"


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--module-cache", type=Path, required=True)
    parser.add_argument("--source-ref")
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    out = args.output
    if not out.is_absolute() or out.exists() or out.parent.resolve(strict=True) != out.parent:
        raise RuntimeError("A fresh absolute evidence directory under the owned parent is required")
    out.mkdir()

    def read(relative):
        if args.source_ref:
            return subprocess.check_output(["git", "-C", str(root), "show", args.source_ref + ":" + relative])
        return (root / relative).read_bytes()

    sources = {p: read(p) for p in (CONTROL, PREFERENCES, MODELS)}
    control = sources[CONTROL].decode()
    method_start = control.index("    func setStudyLayoutMode(")
    method_end = control.index("\n}\n\n/// An additive native menu", method_start)
    methods = control[method_start:method_end]
    menu = control[control.index("struct LibraryStudyLayoutMenu: View {"):
                   control.index("struct LibraryStudyLayoutOptions: View {")]
    options = control[control.index("struct LibraryStudyLayoutOptions: View {"):]
    availability = "        if viewModel.studyLayoutAvailable || viewModel.studyLayoutPreferences.mode != .book {\n"
    menu_capture = menu[menu.index(availability) + len(availability):menu.index("            Menu {")]
    options_body = options.index("    var body: some View {\n") + len("    var body: some View {\n")
    options_capture = options[options_body:options.index("        ThemeSection", options_body)]
    for capture in (menu_capture, options_capture):
        if capture.strip() not in ("", "let work = viewModel.studyLayoutWorkIdentity"):
            raise RuntimeError("Unexpected original mode ownership capture")
    action_start = menu.index("                    Button {\n") + len("                    Button {\n")
    action_end = menu.index("                    } label: {", action_start)
    menu_action = menu[action_start:action_end]
    picker = options.index('Picker(text("Layout", "פריסה"), selection: ')
    binding_start = options.index("Binding(", picker)
    binding_end = options.index("            )) {", binding_start) + len("            )")
    mode_binding = options[binding_start:binding_end]
    models = sources[MODELS].decode()
    identity_marker = "/// A canonical reader destination:"
    if models.count(identity_marker) != 1:
        raise RuntimeError("Original canonical locator declaration boundary changed")
    identity = models[:models.index(identity_marker)]
    fixture_raw = (root / FIXTURE).read_bytes()
    template = fixture_raw.decode()
    fragments = {
        "/*__ORIGINAL_MODE_METHODS__*/": methods,
        "/*__ORIGINAL_MENU_CAPTURE__*/": menu_capture,
        "/*__ORIGINAL_MENU_ACTION__*/": menu_action,
        "/*__ORIGINAL_OPTIONS_CAPTURE__*/": options_capture,
        "/*__ORIGINAL_MODE_BINDING__*/": mode_binding,
    }
    fixture = template
    projection = []
    for marker, fragment in fragments.items():
        if fixture.count(marker) != 1:
            raise RuntimeError("Original mode insertion point changed")
        position = fixture.index(marker)
        fixture = fixture[:position] + fragment + fixture[position + len(marker):]
        projection.append((marker, fragment, position))
    restored = fixture
    for marker, fragment, position in reversed(projection):
        if restored[position:position + len(fragment)] != fragment:
            raise RuntimeError("Projected original fragment changed")
        restored = restored[:position] + marker + restored[position + len(fragment):]
    if restored != template:
        raise RuntimeError("Original projection is not exactly reversible")
    generated = {
        "CanonicalIdentity.swift": identity.encode(),
        "OriginalPreferences.swift": sources[PREFERENCES],
        "OriginalBindingControls.swift": fixture.encode(),
    }
    for name, raw in generated.items():
        (out / name).write_bytes(raw)
    for relative, raw in sources.items():
        destination = out / "original-source" / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(raw)
    metadata = {
        "source_ref": args.source_ref or subprocess.check_output(
            ["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip(),
        "sources": {p: {"bytes": len(raw), "sha256": sha(raw)} for p, raw in sources.items()},
        "fixture_sha256": sha(fixture_raw),
        "runner_sha256": sha(Path(__file__).read_bytes()),
        "mode_fragment_sha256": {marker: sha(fragment.encode()) for marker, fragment in fragments.items()},
        "original_mode_methods_and_actions_changed": False,
        "projection_inverse_exact": True,
        "identity_prefix_sha256": sha(identity.encode()),
        "generated": {name: {"bytes": len(raw), "sha256": sha(raw)} for name, raw in generated.items()},
        "native_framework": "SwiftUI.Binding",
        "boundaries": ["Reader publication, availability, and setter receiver"],
        "rendered_options": "NOT_RUN", "full_application_acceptance": False,
    }
    write_json(out / "SOURCE.json", metadata)
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
    toolchain = subprocess.run(["xcrun", "swiftc", "--version"], env=env, capture_output=True)
    (out / "toolchain.stdout.log").write_bytes(toolchain.stdout)
    (out / "toolchain.stderr.log").write_bytes(toolchain.stderr)
    if toolchain.returncode:
        raise RuntimeError("Original Apple compiler unavailable")
    compiler = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True, env=env).strip()
    metadata["compiler"] = {"path": compiler, "sha256": sha(Path(compiler).read_bytes())}
    metadata["toolchain_sha256"] = sha(toolchain.stdout + toolchain.stderr)
    write_json(out / "SOURCE.json", metadata)
    executable = out / "StudyModeOwnerChecks"
    command = ["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6",
        "-strict-concurrency=complete", "-warnings-as-errors", "-module-cache-path", str(args.module_cache),
        *[str(out / name) for name in generated], "-o", str(executable)]
    write_json(out / "compile-command.json", command)
    start = datetime.datetime.now(datetime.timezone.utc).isoformat()
    compiled = subprocess.run(command, env=env, capture_output=True, timeout=150)
    (out / "compile.stdout.log").write_bytes(compiled.stdout)
    (out / "compile.stderr.log").write_bytes(compiled.stderr)
    if compiled.returncode:
        write_json(out / "RESULT.json", {"status": "COMPILE_FAILED", "compile_returncode": compiled.returncode,
            "cases_executed": 0, "source": metadata, "started_at": start})
        print(compiled.stderr.decode(errors="replace"))
        return compiled.returncode
    executed = subprocess.run([str(executable)], env=env, capture_output=True, timeout=30)
    (out / "runtime.stdout.log").write_bytes(executed.stdout)
    (out / "runtime.stderr.log").write_bytes(executed.stderr)
    result = json.loads(executed.stdout)
    if (executed.returncode == 0) != (result.get("status") == "PASS"):
        raise RuntimeError("Actual process result/status mismatch")
    result.update(compile_returncode=compiled.returncode, runtime_returncode=executed.returncode,
                  started_at=start, finished_at=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                  executable_sha256=sha(executable.read_bytes()), source=metadata)
    write_json(out / "RESULT.json", result)
    print(json.dumps({k: result[k] for k in ["status", "passed", "failed", "total", "assertions",
                                          "compile_returncode", "runtime_returncode"]}))
    return executed.returncode


if __name__ == "__main__":
    raise SystemExit(main())
