#!/usr/bin/env python3
"""Prepare verbatim VM index-owner and original installer-owner declarations.
Physical indexing, download/activation, picker/bookmark persistence and native
presentation are explicit boundaries. No full app or engine acceptance is claimed.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

BASELINE = "802058017d4c47e2388fc8716cd826988579cb6f"
PRODUCT = "Source/Otzaria/Search/OtzariaTextSearchViewModel.swift"
SERVICE = "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactService.swift"
MANIFEST = "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactManifest.swift"
MODELS = "Source/Otzaria/Search/OtzariaSearchModels.swift"
ACCESS = "Source/Otzaria/Core/OtzariaDatabaseAccessController.swift"
PROFILE = "Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift"
INDEX = "Source/Otzaria/Search/OtzariaSearchIndexManager.swift"
INDEXER = "Source/Otzaria/Search/OtzariaSearchIndexer.swift"
BRIDGE = "Source/Otzaria/App/OtzariaAppContainer.swift"
UI = "Source/ZayitSearch/UnifiedSearchWorkspaceView.swift"
FIXTURE = "Tests/HQ/library/OtzariaManagedInstallOwnerFixtures.swift"
MANAGED_CONTROLS = "Tests/HQ/library/OtzariaManagedInstallOwnerControls.swift"
OWNER_BOUNDARY = "Tests/HQ/search/OtzariaIndexOperationFixtures.swift"
OWNER_CONTROLS = "Tests/HQ/search/OtzariaIndexOperationControls.swift"

def sha(data):
    return hashlib.sha256(data).hexdigest()

def main(args):
    repo = args.repo.resolve()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    originals = out / "original-inputs"
    originals.mkdir()
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    ancestry = subprocess.run(["git", "-C", str(repo), "merge-base", "--is-ancestor", BASELINE, head])
    if ancestry.returncode:
        raise RuntimeError("Candidate must preserve the reviewed source baseline")
    cache = {}
    baseline_product = subprocess.check_output(["git", "-C", str(repo), "show", BASELINE + ":" + PRODUCT])
    candidate_product = (repo / PRODUCT).read_bytes()
    if sha(candidate_product) != args.expected_product_sha:
        raise RuntimeError("Candidate product identity differs")
    inputs = {
        "sourceHEAD": head, "baseline": BASELINE, "scope": __doc__,
        "productWorkingTreeSHA256": sha(candidate_product),
        "baselineProductSHA256": sha(baseline_product),
        "fullAppOrEngineAcceptance": False,
        "originalManagedOracleUnchanged": True,
        "newOwnerCases": 20, "managedCases": 17,
        "inputs": [], "variants": {}, "fixtures": []
    }
    def source(path):
        if path in cache:
            return cache[path]
        original = subprocess.check_output(["git", "-C", str(repo), "show", BASELINE + ":" + path])
        data = (repo / path).read_bytes() if (repo / path).exists() else original
        if path != PRODUCT and data != original:
            raise RuntimeError("Unreviewed dependency/retained oracle change: " + path)
        (originals / Path(path).name).write_bytes(data)
        cache[path] = data
        inputs["inputs"].append({"path": path, "bytes": len(data), "sha256": sha(data),
                                 "baselineSHA256": sha(original), "identicalToBaseline": data == original})
        return data
    for path in [PRODUCT, SERVICE, MANIFEST, MODELS, ACCESS, PROFILE, INDEX, INDEXER, BRIDGE, UI, FIXTURE, MANAGED_CONTROLS]:
        source(path)
    fixture = source(FIXTURE).decode()
    managed_controls = source(MANAGED_CONTROLS)
    boundary = (repo / OWNER_BOUNDARY).read_bytes()
    owner_controls = (repo / OWNER_CONTROLS).read_bytes()
    for path, data in [(OWNER_BOUNDARY, boundary), (OWNER_CONTROLS, owner_controls)]:
        inputs["fixtures"].append({"path": path, "bytes": len(data), "sha256": sha(data)})
        (originals / Path(path).name).write_bytes(data)

    def generate(label, product):
        excerpts = []
        def content(path):
            return product.decode() if path == PRODUCT else source(path).decode()
        def excerpt(path, text, prefix, start):
            full = content(path)
            if full[start:start + len(text)] != text:
                raise RuntimeError("Excerpt does not match source")
            excerpts.append({"path": path, "label": prefix, "line": full[:start].count("\n") + 1,
                             "bytes": len(text.encode()), "sha256": sha(text.encode()), "verbatim": True})
            return text
        def decl(path, prefix, indent=4, attribute=None):
            full = content(path)
            values = list(re.finditer(r"(?m)^" + " " * indent + re.escape(prefix), full))
            if len(values) != 1:
                raise RuntimeError("Expected one original declaration: " + prefix)
            start = values[0].start()
            end = full.index("\n" + " " * indent + "}", start) + indent + 2
            if attribute:
                value = " " * indent + attribute + "\n"
                if full[start-len(value):start] != value:
                    raise RuntimeError("Declaration attribute differs")
                start -= len(value)
            return excerpt(path, full[start:end], prefix, start)
        def line(path, prefix, indent=4):
            full = content(path)
            values = list(re.finditer(r"(?m)^" + " " * indent + re.escape(prefix) + r"[^\n]*", full))
            if len(values) != 1:
                raise RuntimeError("Expected one original field/getter: " + prefix)
            value = values[0]
            return excerpt(path, value.group(), prefix, value.start())

        has_owner = "    private struct IndexOperation: Sendable {" in product.decode()
        fields = [
            "@Published var isIndexing", "@Published var isInstallingArtifact",
            "@Published var status:", "@Published var errorMessage:", "@Published var indexStatusDetail:",
            "private let repository =", "private let artifactService =", "private let indexingService =",
            "private var currentTask:", "private var searchGeneration:", "private var statusGeneration =",
        ]
        helpers = []
        if has_owner:
            fields += ["private var indexTask:", "private var indexOperationID:"]
            helpers = [decl(PRODUCT, prefix) for prefix in [
                "private struct IndexOperation:", "private func beginIndexOperation(",
                "private func acceptsIndexPublication(", "private func finishIndexOperation("]]
        methods = [
            decl(PRODUCT, "func rebuildIndex("),
            decl(PRODUCT, "func cancelIndexing("),
            decl(PRODUCT, "private func installPrebuiltIndex("),
            decl(PRODUCT, "private func finishPaused("),
            decl(PRODUCT, "private func setPausedStatus("),
            decl(PRODUCT, "func installManagedArtifactAndWait(", attribute="@discardableResult"),
        ]
        # Current service owns removal as well as installation. Preserve its
        # actual admission field; the old fixture did not know this later field.
        service_fields = line(SERVICE, "private var isRemovingIndex")
        inserted = {
            "__ORIGINAL_VALUE_TYPES__": "\n\n".join([
                decl(SERVICE, "struct OtzariaSearchArtifactProgress:", 0),
                decl(MANIFEST, "enum OtzariaSearchArtifactError:", 0),
                decl(MODELS, "struct OtzariaIndexFingerprint:", 0),
                decl(MODELS, "enum OtzariaSearchIndexStatus:", 0),
                decl(MODELS, "enum OtzariaSearchError:", 0),
                decl(INDEXER, "struct OtzariaSearchIndexProgress:", 0),
            ]),
            "__ORIGINAL_SELECTION_SOURCE__": decl(ACCESS, "enum Source:"),
            "__ORIGINAL_SELECTION_OBSERVATION__": decl(ACCESS, "struct SelectionObservation:"),
            "__ORIGINAL_SELECTION_GETTERS__": line(ACCESS, "var currentURL:") + "\n" + line(ACCESS, "var source:"),
            "__ORIGINAL_OBSERVE_SELECTION__": decl(ACCESS, "func selectionObservation("),
            "__ORIGINAL_PUBLISH_SELECTION__": decl(ACCESS, "private func publishSelection("),
            "__ORIGINAL_BRIDGE_GETTERS__": line(BRIDGE, "var databasePath:") + "\n" + line(BRIDGE, "var databaseURL:"),
            "__ORIGINAL_PRODUCTION_ID__": line(PROFILE, "static let productionID"),
            "__ORIGINAL_FINGERPRINT__": decl(INDEX, "func currentFingerprint("),
            "__ORIGINAL_PROGRESS_ALIAS__": line(SERVICE, "typealias ProgressHandler"),
            "__ORIGINAL_SERVICE_INSTALL__": service_fields + "\n" + decl(SERVICE, "func install("),
            "__ORIGINAL_SERVICE_CANCEL__": decl(SERVICE, "func cancel("),
            "__ORIGINAL_VM_FIELDS__": "\n".join(line(PRODUCT, prefix) for prefix in fields),
            "__ORIGINAL_VM_IS_READY__": decl(PRODUCT, "var isReady:"),
            "__ORIGINAL_VM_INVALIDATE_READINESS__": decl(PRODUCT, "func invalidateSourceReadiness("),
            "__ORIGINAL_VM_INSTALL__": "\n\n".join(helpers + methods),
        }
        generated = fixture
        for marker, text in inserted.items():
            if generated.count(marker) != 1:
                raise RuntimeError("Original fixture marker differs: " + marker)
            generated = generated.replace(marker, text)
        if "__ORIGINAL_" in generated:
            raise RuntimeError("Unexpanded original source marker")
        # Observe the exact retained task, including all terminal/defer code.
        # The adapter only erases the task's Bool result; it cannot release it.
        adapter = (
            "        guard let task = indexTask else { return nil }\n"
            "        return Task { _ = await task.value }"
            if has_owner else "        currentTask"
        )
        boundary_text = boundary.decode()
        if boundary_text.count("__COMPLETION_ADAPTER__") != 1:
            raise RuntimeError("Completion observer marker differs")
        generated += "\n\n" + boundary_text.replace("__COMPLETION_ADAPTER__", adapter)
        directory = out / label
        directory.mkdir()
        (directory / "OriginalIndexOwners.swift").write_text(generated)
        (directory / "OtzariaIndexOperationControls.swift").write_bytes(owner_controls)
        inputs["variants"][label] = {
            "productSHA256": sha(product), "generatedSHA256": sha(generated.encode()),
            "originalOwnershipHelpers": has_owner, "excerpts": excerpts,
            "completionObserver": adapter, "completeOriginalEntrypoints": True,
            "fullViewModelCompiled": False
        }
        return generated

    generate("baseline", baseline_product)
    candidate_generated = generate("candidate", candidate_product)
    managed = out / "managed"
    managed.mkdir()
    (managed / "OriginalIndexOwners.swift").write_text(candidate_generated)
    (managed / "OtzariaManagedInstallOwnerControls.swift").write_bytes(managed_controls)
    inputs["managedControlSHA256"] = sha(managed_controls)
    inputs["driverSHA256"] = sha(Path(__file__).read_bytes())
    inputs["sourceSearchHandoffWitnesses"] = [
        "func search() increments searchGeneration and assigns currentTask",
        "func clear() increments searchGeneration and cancels currentTask",
        "The fixture handoff assigns that original generation/slot only; no search engine acceptance"
    ]
    (out / "prepare_index_operation.py").write_bytes(Path(__file__).read_bytes())
    (out / "INPUTS.json").write_text(json.dumps(inputs, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps({"prepared": str(out), "productSHA256": sha(candidate_product),
                      "baselineCases": 20, "candidateCases": 20, "managedCases": 17,
                      "inputs": len(inputs["inputs"]), "sourceOnly": True}))

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--expected-product-sha", required=True)
    main(parser.parse_args())
