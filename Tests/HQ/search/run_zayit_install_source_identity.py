#!/usr/bin/env python3
"""Run source-bound async installation admission controls with explicit ports."""
import argparse, hashlib, json, pathlib, subprocess
def sha(data): return hashlib.sha256(data).hexdigest()
def extract(text, start, end):
    left = text.index(start); right = text.index(end, left)
    return text[left:right].rstrip() + "\n"
p = argparse.ArgumentParser()
p.add_argument("--source-root", type=pathlib.Path, required=True)
p.add_argument("--source-ref")
p.add_argument("--swiftc", required=True)
p.add_argument("--output", type=pathlib.Path, required=True)
a = p.parse_args()
a.output.mkdir(parents=True, exist_ok=False)
def source(path):
    if a.source_ref:
        return subprocess.check_output(["git", "-c", "gc.auto=0", "-c", "maintenance.auto=false",
            "-C", str(a.source_root), "show", a.source_ref + ":" + path])
    return (a.source_root / path).read_bytes()
distribution_path = "Source/ZayitSearch/ZayitSearchDistribution.swift"
identity_path = "Source/Otzaria/Bootstrap/OtzariaCorpusGenerationInstaller.swift"
distribution = source(distribution_path); identity = source(identity_path)
manifest = extract(distribution.decode(), "struct ZayitSearchArtifactManifest:", "enum ZayitSearchPackageState:")
perform = extract(distribution.decode(), "    private func performInstall(", "    /// Uses the SAME release resolver")
promote = extract(distribution.decode(), "    func promote(", "    func digest(")
file_identity = extract(identity.decode(), "struct OtzariaCorpusFileIdentity:", "/// Composition of the ORIGINAL")
fixture_path = a.source_root / "Tests/HQ/search/ZayitInstallSourceIdentityFixtures.swift"
fixture = fixture_path.read_bytes()
projected = fixture.decode().replace("    // PRODUCTION_PERFORM", perform.rstrip()).replace("    // PRODUCTION_PROMOTE", promote.rstrip())
projected = "import Foundation\n" + manifest + "\n" + file_identity + "\n" + projected
mount = a.output / "OriginalInstall.swift"; mount.write_text(projected)
(a.output / "distribution-source.swift").write_bytes(distribution)
(a.output / "file-identity-source.swift").write_bytes(identity)
(a.output / "fixture-source.swift").write_bytes(fixture)
runner = pathlib.Path(__file__).read_bytes()
(a.output / "runner-source.py").write_bytes(runner)
version = subprocess.run([a.swiftc, "--version"], capture_output=True, check=True)
(a.output / "compiler-version.log").write_bytes(version.stdout + version.stderr)
compiler_path = pathlib.Path(a.swiftc).resolve()
binding = {"source_ref": a.source_ref or "worktree", "sources": [
    {"path": distribution_path, "bytes": len(distribution), "sha256": sha(distribution)},
    {"path": identity_path, "bytes": len(identity), "sha256": sha(identity)},
    {"path": str(fixture_path.relative_to(a.source_root)), "bytes": len(fixture), "sha256": sha(fixture)}],
    "perform_sha256": sha(perform.encode()), "promote_sha256": sha(promote.encode()),
    "identity_sha256": sha(file_identity.encode()), "projection_sha256": sha(projected.encode()),
    "runner_sha256": sha(runner), "compiler": {"path": a.swiftc, "resolved": str(compiler_path),
        "sha256": sha(compiler_path.read_bytes()), "version": version.stdout.decode().strip()}}
compile_cmd = [a.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               str(mount), "-o", str(a.output / "fixture")]
runtime_cmd = [str(a.output / "fixture"), str(a.output / "files"), str(a.output / "RESULT.json")]
binding["compile_command"] = compile_cmd; binding["runtime_command"] = runtime_cmd
(a.output / "source-binding.json").write_text(json.dumps(binding, indent=2) + "\n")
compiled = subprocess.run(compile_cmd, capture_output=True)
(a.output / "compile.stdout.log").write_bytes(compiled.stdout)
(a.output / "compile.stderr.log").write_bytes(compiled.stderr)
if compiled.returncode:
    print(compiled.stderr.decode()); raise SystemExit(compiled.returncode)
result = subprocess.run(runtime_cmd, capture_output=True)
(a.output / "runtime.stdout.log").write_bytes(result.stdout)
(a.output / "runtime.stderr.log").write_bytes(result.stderr)
print(result.stdout.decode())
if (a.output / "RESULT.json").exists():
    report = json.loads((a.output / "RESULT.json").read_text())
    print(json.dumps({key: report[key] for key in ["suite", "passed", "failed", "total"]}))
raise SystemExit(result.returncode)
