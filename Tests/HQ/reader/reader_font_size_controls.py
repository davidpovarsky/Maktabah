#!/usr/bin/env python3
"""Check the Reader slider's declared values against its original binding/model.

The complete fontSizeBinding and changeFontSize(by:) source bodies are compiled
verbatim. A small Binding test double and storage-only TextViewState shell replace
SwiftUI and the unrelated renderer/preferences. This is a portable value-contract
regression, not native slider gestures, drawing, persistence, or full app acceptance.
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess

VIEW = "Source/Features/Reader/iOS/ViewOptionsView.swift"
MODEL = "Source/Core/TextProcessing/TextViewState.swift"


def declaration(source, signature):
    start = source.index(signature)
    cursor = source.index("{", start) + 1
    depth = 1
    while depth:
        if cursor >= len(source):
            raise ValueError("Unterminated source declaration")
        depth += (source[cursor] == "{") - (source[cursor] == "}")
        cursor += 1
    return source[start:cursor]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", required=True, type=pathlib.Path)
    parser.add_argument("--view-source", type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--swiftc", required=True)
    args = parser.parse_args()
    view_path = args.view_source or args.source_root / VIEW
    model_path = args.source_root / MODEL
    view = view_path.read_text()
    model = model_path.read_text()
    binding = declaration(view, "    private var fontSizeBinding: Binding<CGFloat> {")
    change = declaration(model, "    func changeFontSize(by delta: CGFloat) {")
    sliders = re.findall(r"Slider\(value: fontSizeBinding, in: ([\d.]+) \.\.\. ([\d.]+), step: ([\d.]+)\)", view)
    if len(sliders) != 1:
        raise ValueError("Expected one original font-size Slider with explicit range/step")
    lower, upper, step = sliders[0]
    program = r"""
import Foundation

// Explicit SwiftUI boundary double: only get/set forwarding is supplied.
struct Binding<Value> {
    let get: () -> Value
    let set: (Value) -> Void
    init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        self.get = get
        self.set = set
    }
    var wrappedValue: Value {
        get { get() }
        nonmutating set { set(newValue) }
    }
}
final class TextViewState {
    var fontSize: CGFloat
    init(_ size: CGFloat) { fontSize = size }
""" + change + r"""
}
struct ReaderOptionsFixture {
    let state: TextViewState
""" + binding + r"""
    func slide(to value: CGFloat) { fontSizeBinding.wrappedValue = value }
    var displayedValue: CGFloat { fontSizeBinding.wrappedValue }
}

@main struct FontSizeControls {
    static func main() {
        let lower: CGFloat = LOWER
        let upper: CGFloat = UPPER
        let step: CGFloat = STEP
        var checks: [[String: Any]] = []
        func expect(_ condition: Bool, _ name: String, _ observed: String) {
            checks.append(["name": name, "passed": condition, "observed": observed])
        }
        let state = TextViewState(19)
        let options = ReaderOptionsFixture(state: state)
        options.slide(to: lower)
        expect(options.displayedValue == lower, "declaredMinimumIsReachable", "\(options.displayedValue)")
        options.slide(to: upper)
        expect(options.displayedValue == upper, "declaredMaximumIsReachable", "\(options.displayedValue)")
        var unreachable: [String] = []
        var value = lower
        while value <= upper {
            options.slide(to: value)
            if options.displayedValue != value { unreachable.append("\(value)->\(options.displayedValue)") }
            value += step
        }
        expect(unreachable.isEmpty, "everyDeclaredStepRoundTrips", unreachable.description)
        expect(lower == 14, "minimumMatchesOriginalReaderPolicy", "\(lower)")
        expect(upper == 48, "maximumMatchesOriginalReaderPolicy", "\(upper)")
        expect(step == 2, "preservesOriginalTwoPointStep", "\(step)")
        options.slide(to: 30)
        expect(state.fontSize == 30 && options.displayedValue == 30, "bindingWritesOriginalModel", "\(state.fontSize)")
        state.changeFontSize(by: 2)
        expect(options.displayedValue == 32, "bindingObservesModelChanges", "\(options.displayedValue)")
        state.changeFontSize(by: -1000)
        expect(options.displayedValue == 14, "modelKeepsLowerClamp", "\(options.displayedValue)")
        state.changeFontSize(by: 1000)
        expect(options.displayedValue == 48, "modelKeepsUpperClamp", "\(options.displayedValue)")
        let failed = checks.filter { $0["passed"] as? Bool == false }.count
        let data = try! JSONSerialization.data(withJSONObject: [
            "pass": checks.count - failed, "fail": failed, "checks": checks
        ], options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([10]))
        exit(failed == 0 ? 0 : 1)
    }
}
"""
    program = program.replace("LOWER", lower).replace("UPPER", upper).replace("STEP", step)
    args.output.mkdir(parents=True, exist_ok=False)
    swift = args.output / "FontSizeControls.swift"
    swift.write_text(program)
    receipt = {
        "view_source": str(view_path),
        "view_sha256": hashlib.sha256(view_path.read_bytes()).hexdigest(),
        "model_source": str(model_path),
        "model_sha256": hashlib.sha256(model_path.read_bytes()).hexdigest(),
        "binding_sha256": hashlib.sha256(binding.encode()).hexdigest(),
        "model_method_sha256": hashlib.sha256(change.encode()).hexdigest(),
        "program_sha256": hashlib.sha256(swift.read_bytes()).hexdigest(),
        "boundary": "Exact original binding/model bodies and declared slider values; Binding/storage doubles; no native UI, persistence or app acceptance.",
    }
    binary = args.output / "FontSizeControls"
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete",
               "-parse-as-library", str(swift), "-o", str(binary)]
    compiled = subprocess.run(command, capture_output=True, text=True, timeout=60)
    (args.output / "compile.log").write_text(compiled.stdout + compiled.stderr)
    receipt["compile_command"] = command
    receipt["compile_returncode"] = compiled.returncode
    if compiled.returncode:
        receipt["status"] = "COMPILE_FAILED"
    else:
        executed = subprocess.run([str(binary)], capture_output=True, text=True, timeout=15)
        (args.output / "execution.log").write_text(executed.stdout + executed.stderr)
        receipt["execution_returncode"] = executed.returncode
        receipt["result"] = json.loads(executed.stdout)
        receipt["status"] = "PASS" if executed.returncode == 0 and receipt["result"]["fail"] == 0 else "FAIL"
    (args.output / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt, indent=2))
    return 0 if receipt["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
