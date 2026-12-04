#!/usr/bin/env python3
"""Execute the original saved-note queue/callbacks against explicit UI boundaries and real SQLite."""
import argparse, datetime, hashlib, json, pathlib, re, subprocess, sys, time

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def function(text, marker):
    start = text.index(marker)
    opening = text.index("{", start)
    depth = 1
    index = opening + 1
    quote = False
    escaped = False
    comment = False
    while index < len(text):
        ch = text[index]
        if comment:
            if ch == "\n":
                comment = False
        elif quote:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                quote = False
        elif text[index:index+2] == "//":
            comment = True
            index += 1
        elif ch == '"':
            quote = True
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return text[start:index+1]
        index += 1
    raise ValueError("unterminated original source: " + marker)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=pathlib.Path, required=True)
    parser.add_argument("--source-ref", required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", required=True)
    parser.add_argument("--sqlite-header", default="/usr/include/sqlite3.h")
    args = parser.parse_args()
    root = args.root.resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    source_paths = {
        "coordinator": "Source/ChavrusaText/MiniApps/OtzariaMiniAppsCoordinator.swift",
        "models": "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift",
        "repository": "Source/Features/Annotations/Database/AnnotationRepository.swift",
        "plain": "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorStoragePolicy.swift",
        "sqlite": "Source/Core/Database/SQLiteDatabase.swift",
        "sqlite_support": "Tests/HQ/miniapps/SQLiteTextOnlyTestSupport.swift",
    }
    sources = {key: subprocess.check_output(["git", "-C", str(root), "show", args.source_ref + ":" + path])
               for key, path in source_paths.items()}
    coordinator = sources["coordinator"].decode()
    models = sources["models"].decode()
    repository = sources["repository"].decode()
    lifetime = models[models.index("enum AnnotationLocalEditorError:"):models.index("struct AnnotationLocalEditorBodyFormat:")]
    repo_markers = [
        "    func captureLocalEditorConnection()",
        "    func disconnect()",
        "    func disconnect(database:",
    ]
    repo_methods = [function(repository, marker) for marker in repo_markers]
    queue_markers = [
        "    private struct QueuedPresentation",
        "    private func enqueuePresentation(",
        "    private func drainPresentations(",
        "    private func showSavedNote(",
    ]
    queue_methods = [function(coordinator, marker) for marker in queue_markers]
    original_calls = re.findall(r"else \{ ((?:try )?showSavedNote\(commit\.annotation,[^\n]+)\ \}", coordinator)
    if len(original_calls) != 1:
        raise ValueError("expected one original consume-to-saved-note call")
    original_call = original_calls[0]
    fixture = """
@MainActor final class SavedNoteQueueFixture {
    private var presentationQueues: [String: [QueuedPresentation]] = [:]
    private var presentingScenes = Set<String>()
    private var queuedResults = Set<UUID>()
    let scene = UIWindowScene()
    let manager = iOSNavigationManager()
    let controller = UIViewController()
    var presenterAvailable = true
    private var errorCompletion: (() -> Void)?
    private(set) var errorCount = 0
    var pendingCount: Int { presentationQueues.values.reduce(0) { $0 + $1.count } }
    var queuedCount: Int { queuedResults.count }
    var isPresenting: Bool { !presentingScenes.isEmpty }
    var shownEditor: OtzariaMiniAppsResultHost<iOSAnnotationEditorSheet>? {
        controller.presented as? OtzariaMiniAppsResultHost<iOSAnnotationEditorSheet>
    }
    func enqueue(_ annotation: Annotation, profile: String) throws {
        let commit = TestCommitted(annotation: annotation)
        let result = TestResult(requestID: UUID())
        let document = TestDocument(profile: profile)
        _ = document
        ORIGINAL_CALL
    }
    func drain() { drainPresentations(key: scene.session.persistentIdentifier) }
    func finishError() { let callback = errorCompletion; errorCompletion = nil; callback?() }
    private func presenter(in scene: UIWindowScene?, sourceView: UIView? = nil) -> UIViewController? {
        presenterAvailable ? controller : nil
    }
    private func presentError(_ error: Error, sourceView: UIView?, onDismiss: @escaping () -> Void) -> Bool {
        guard presenterAvailable else { return false }
        errorCount += 1; errorCompletion = onDismiss; return true
    }
    ORIGINAL_QUEUE_METHODS
}
""".replace("ORIGINAL_CALL", original_call).replace("ORIGINAL_QUEUE_METHODS", "\n\n".join(queue_methods))
    tests = root / "Tests/HQ/miniapps/OtzariaMiniAppsSavedNotePresentationChecks.swift"
    template = tests.read_text()
    complete = template.replace("// __ORIGINAL_REPOSITORY_METHODS__", "\n\n".join(repo_methods))
    complete = complete.replace("// __ORIGINAL_QUEUE_FIXTURE__", fixture)
    files = {
        "OriginalLifetime.swift": "import Foundation\nimport Synchronization\n" + lifetime,
        "OriginalPlainWrite.swift": "import Foundation\nimport SQLite3\n"
            + "enum AnnotationPlainWriteError: Error { case requiresExpandedEditor, unavailable }\n"
            + function(sources["plain"].decode(), "enum AnnotationLocalEditorStoragePolicy"),
        "OriginalSQLite.swift": sources["sqlite"].decode(),
        "SQLiteSupport.swift": sources["sqlite_support"].decode(),
        "SavedNoteChecks.swift": complete,
    }
    for name, text in files.items():
        (output / name).write_text(text)
    module = output / "SQLite3"
    module.mkdir()
    (module / "module.modulemap").write_text(
        'module SQLite3 [system] { header "' + args.sqlite_header + '" link "sqlite3" export * }\n')
    binary = output / "checks"
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
               "-I", str(module), "-module-cache-path", str(output / "module-cache")]
    command += [str(output / name) for name in files]
    command += ["-o", str(binary)]
    report = {
        "schema": "otz-final05-saved-note-presentation-controls/1",
        "sourceRef": args.source_ref,
        "startedAtUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "command": command,
        "sourceInputs": {source_paths[k]: {"bytes": len(v), "sha256": digest(v)} for k, v in sources.items()},
        "testSourceSHA256": digest(tests.read_bytes()),
        "runnerSHA256": digest(pathlib.Path(__file__).read_bytes()),
        "extractedOriginalMethods": {marker: digest(method.encode()) for marker, method in
            zip(repo_markers + queue_markers, repo_methods + queue_methods)},
        "originalCall": original_call,
        "scope": "Exact original queue/saved-note callbacks, repository capture/disconnect, lifetime, plain-write guard and full SQLiteDatabase. Explicit UIKit/navigation/store boundaries and temporary SQLite libraries; plain-write error localization is a boundary. No native UI, full original AnnotationStore, CloudKit, SDK or full App acceptance.",
    }
    version = subprocess.run([args.swiftc, "--version"], capture_output=True, text=True, timeout=15)
    report["compilerVersion"] = version.stdout
    started = time.monotonic()
    compiled = subprocess.run(command, capture_output=True, text=True, timeout=120)
    report.update(compileExit=compiled.returncode, compileSeconds=time.monotonic() - started)
    (output / "compile.stdout").write_text(compiled.stdout)
    (output / "compile.stderr").write_text(compiled.stderr)
    if compiled.returncode == 0:
        started = time.monotonic()
        result = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
        (output / "run.stdout").write_text(result.stdout)
        (output / "run.stderr").write_text(result.stderr)
        report.update(runExit=result.returncode, runSeconds=time.monotonic() - started,
                      passed=sum(x.startswith("PASS ") for x in result.stdout.splitlines()),
                      failed=sum(x.startswith("FAIL ") for x in result.stdout.splitlines()))
    report["finishedAtUTC"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    (output / "RESULT.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report))
    return 0 if report.get("runExit") == 0 else 1

if __name__ == "__main__":
    sys.exit(main())

