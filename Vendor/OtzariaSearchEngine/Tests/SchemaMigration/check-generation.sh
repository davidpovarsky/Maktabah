#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../../.."
folder=$(mktemp -d)
src=Source/Otzaria/Search
xcrun swiftc -frontend -parse "$src/OtzariaSearchIndexManager.swift" "$src/OtzariaSearchIndexer.swift"
sed '/^final class OtzariaSearchIndexManager/,$d' "$src/OtzariaSearchIndexManager.swift" > "$folder/main.swift"
cat >>"$folder/main.swift" <<'SWIFT'
enum OtzariaSearchError: Error { case invalidEngineResponse(String) }
typealias Gen = OtzariaSourceIndexGeneration
let fm = FileManager.default
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let old = root.appendingPathComponent("managed-library", isDirectory: true)
let current = Gen.root(in: root)
let final = current.appendingPathComponent(old.lastPathComponent, isDirectory: true)
let stage = final.appendingPathExtension("building")
let backup = final.appendingPathExtension("previous")
func reject(_ operation: () throws -> Void) {
    do { try operation(); fatalError("expected rejection") } catch {}
}
func write(_ folder: URL, _ value: String) throws {
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(value.utf8).write(to: folder.appendingPathComponent("marker"))
}
func read(_ folder: URL) -> String {
    try! String(contentsOf: folder.appendingPathComponent("marker"), encoding: .utf8)
}
try write(old, "old")
try fm.createDirectory(at: current, withIntermediateDirectories: true)
for target in [final, stage, backup] {
    try Gen.validateLocation(target, within: root)
}
reject { try Gen.validateLocation(old, within: root) }
let alias = current.appendingPathComponent("alias")
try fm.createSymbolicLink(at: alias, withDestinationURL: old)
reject { try Gen.validateLocation(alias, within: root) }
func validate(_ paths: Set<String>, _ quarantine: Set<String>, _ done: Int?, _ docs: UInt64) throws {
    try Gen.requireCompleteMigration(expected: ["a","b"], indexed: paths, quarantined: quarantine,
                                     completed: done, planned: 2, documents: docs)
}
try validate(["a","b"], [], 2, 3)
reject { try validate(["a"], [], 2, 3) }
reject { try validate(["a","b"], ["b"], 2, 3) }
reject { try validate(["a","b"], [], nil, 3) }
reject { try validate(["a","b"], [], 1, 3) }
reject { try validate(["a","b"], [], 2, 1) }
func install() throws { try Gen.install(buildingURL: stage, finalURL: final, previousURL: backup) }
try write(stage, "first")
try install()
precondition(read(final) == "first" && read(old) == "old")
reject { try install() }
precondition(read(final) == "first")
try write(backup, "earlier")
try write(stage, "second")
try install()
let retained = try fm.contentsOfDirectory(at: current, includingPropertiesForKeys: nil)
    .filter { $0.lastPathComponent.contains(".retained-") }
precondition(retained.count == 1 && read(retained[0]) == "earlier")
precondition(read(final) == "second" && read(backup) == "first" && read(old) == "old")
print("PASS scope, symlink, completeness, installation, rollback and retention")
SWIFT
xcrun swiftc "$folder/main.swift" -o "$folder/verify"
"$folder/verify" "$folder"
