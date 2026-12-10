#!/usr/bin/env python3
"""Compile the exact validation method with explicit filesystem/authority ports."""
import argparse, hashlib, json, pathlib, subprocess

def sha(data):
    return hashlib.sha256(data).hexdigest()

def extract(text, start, end):
    left = text.index(start)
    right = text.index(end, left)
    return text[left:right].rstrip() + "\n"

parser = argparse.ArgumentParser()
parser.add_argument("--source-root", type=pathlib.Path, required=True)
parser.add_argument("--source-ref")
parser.add_argument("--swiftc", required=True)
parser.add_argument("--output", type=pathlib.Path, required=True)
args = parser.parse_args()
args.output.mkdir(parents=True, exist_ok=False)
def source(path):
    if args.source_ref:
        return subprocess.check_output(["git", "-c", "gc.auto=0", "-c", "maintenance.auto=false",
            "-C", str(args.source_root), "show", args.source_ref + ":" + path])
    return (args.source_root / path).read_bytes()
distribution_path = "Source/ZayitSearch/ZayitSearchDistribution.swift"
identity_path = "Source/Otzaria/Bootstrap/OtzariaCorpusGenerationInstaller.swift"
distribution = source(distribution_path)
identity = source(identity_path)
manifest = extract(distribution.decode(), "struct ZayitSearchArtifactManifest:", "enum ZayitSearchPackageState:")
method = extract(distribution.decode(), "    func validateCompatibility(", "    func validateLexicalDatabase(")
file_identity = extract(identity.decode(), "struct OtzariaCorpusFileIdentity:", "/// Composition of the ORIGINAL")
fixture_path = args.source_root / "Tests/HQ/search/ZayitExternalDatabaseIdentityFixtures.swift"
fixture = fixture_path.read_bytes()
(args.output / "fixture-source.swift").write_bytes(fixture)
runner = pathlib.Path(__file__).read_bytes()
(args.output / "runner-source.py").write_bytes(runner)
version = subprocess.run([args.swiftc, "--version"], capture_output=True, check=True)
(args.output / "compiler-version.log").write_bytes(version.stdout + version.stderr)
compiler_path = pathlib.Path(args.swiftc).resolve()
assert fixture.decode().count("    // PRODUCTION_METHOD") == 1
projected = fixture.decode().replace("    // PRODUCTION_METHOD", method.rstrip())
projected = "import Foundation\n" + manifest + "\n" + file_identity + "\n" + projected
mount = args.output / "OriginalValidation.swift"
mount.write_text(projected)
(args.output / "distribution-source.swift").write_bytes(distribution)
(args.output / "file-identity-source.swift").write_bytes(identity)
binding = {
    "runner_sha256": sha(runner),
    "compiler": {"path": args.swiftc, "resolved": str(compiler_path), "sha256": sha(compiler_path.read_bytes()), "version": version.stdout.decode().strip()},
    "source_ref": args.source_ref or "worktree", "sources": [
        {"path": distribution_path, "bytes": len(distribution), "sha256": sha(distribution)},
        {"path": identity_path, "bytes": len(identity), "sha256": sha(identity)},
        {"path": str(fixture_path.relative_to(args.source_root)), "bytes": len(fixture), "sha256": sha(fixture)}],
    "method_sha256": sha(method.encode()), "identity_sha256": sha(file_identity.encode()),
    "projection_sha256": sha(projected.encode())
}
(args.output / "source-binding.json").write_text(json.dumps(binding, indent=2) + "\n")
compile_cmd = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               str(mount), "-o", str(args.output / "fixture")]
binding["compile_command"] = compile_cmd
binding["runtime_command"] = [str(args.output / "fixture"), str(args.output / "files"), str(args.output / "RESULT.json")]
(args.output / "source-binding.json").write_text(json.dumps(binding, indent=2) + "\n")
compiled = subprocess.run(compile_cmd, capture_output=True)
(args.output / "compile.stdout.log").write_bytes(compiled.stdout)
(args.output / "compile.stderr.log").write_bytes(compiled.stderr)
if compiled.returncode:
    print(compiled.stderr.decode())
    raise SystemExit(compiled.returncode)
result = subprocess.run([str(args.output / "fixture"), str(args.output / "files"),
                         str(args.output / "RESULT.json")], capture_output=True)
(args.output / "runtime.stdout.log").write_bytes(result.stdout)
(args.output / "runtime.stderr.log").write_bytes(result.stderr)
print(result.stdout.decode())
if (args.output / "RESULT.json").exists():
    report = json.loads((args.output / "RESULT.json").read_text())
    print(json.dumps({key: report[key] for key in ["suite", "passed", "failed", "total"]}))
raise SystemExit(result.returncode)
