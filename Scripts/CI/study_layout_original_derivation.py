"""Admit a reviewed fresh execution of the original two-provider input recipe.

Historical source reuse stays in study_layout_source_contract.original_pack.
This path accepts only a committed contract and exact digest-bound execution proof,
never an input-pack sidecar, environment override, or a self-reported PASS.
It grants independent source-input compatibility, not provider or UI acceptance.
"""
from pathlib import Path, PurePosixPath
import hashlib
import json
import re
import subprocess

CONTRACT = "Scripts/CI/study-original-provider-derivation.inputs.json"
PROOF_ROOT = "docs/hq-integration/20261206-original-provider-derivation/"

CURRENT_CONTRACT = "Scripts/CI/study-original-provider-derivation-20261209.inputs.json"
CURRENT_PROOF_ROOT = "docs/hq-integration/20261209-original-provider-derivation/"
HISTORICAL_CONTRACT = {"bytes": 4663, "sha256": "028f213f6b0003e4b0c8393e7254d4925a542d8d8ed8cd023c4ba9d84312a7e8"}

EXPO_CONTRACT = 'Scripts/CI/study-original-provider-derivation-20261209-expo.inputs.json'
EXPO_PROOF_ROOT = 'docs/hq-integration/20261209-expo-original-provider-derivation/'
EXPO_PREDECESSOR = {'bytes': 4977, 'sha256': 'c3981d1cb6a13ad67ec7da1556728d09591eca8e6a56b68d39d11af08bc79533'}
EXPO_PROVIDER_OBJECTS = {'Maktabah-iOSNativeTests/StudyLayoutEmbeddedOracleTests.swift': '887c4868b646de768a9e9d7108161db86b3604b9', 'Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift': '1f8e48c75023f40642ad087b1082aa836e6437f8', 'Source/LibraryBackend': '1db7ca0fe860de736624facb887f440dac5c319b', 'Source/Otzaria': '452d394cb1a88705bb631db1528a853d3f5b09f5', 'Source/Sefaria': '787b9eacb959724a89c536551eb3872515b05db2', 'Source/SefariaEmbedded': 'b925f53eba4267d49fcf8e3275865e16c1a2902e', 'Vendor/SefariaMobile/Upstream': '1e7db4c9ce517c89fbae294c4ce299b9822f2bdc'}

RELEASE_CONTRACT = 'Scripts/CI/study-original-provider-derivation-20261211-release.inputs.json'
RELEASE_PROOF_ROOT = 'docs/hq-integration/20261211-release-original-provider-derivation/'
RELEASE_PREDECESSOR = {'bytes': 4986, 'sha256': '04039dda0f70a1f7def8fdecc169c57842ea1536bd3f4295245f1a49de817f5b'}
RELEASE_PROVIDER_OBJECTS = {
    'Maktabah-iOSNativeTests/StudyLayoutEmbeddedOracleTests.swift': '887c4868b646de768a9e9d7108161db86b3604b9',
    'Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift': '1f8e48c75023f40642ad087b1082aa836e6437f8',
    'Source/LibraryBackend': '2701b6cc9eeb26adf4db99833b2a36ccff292718',
    'Source/Otzaria': 'db64adbdabbd23338137e74c90d4c77157795ae6',
    'Source/Sefaria': '52fbe2bc905ed61755bb46ba29ae86aed51f391a',
    'Source/SefariaEmbedded': 'd7ac1d0b8c162a6ae5798a3a3efa4692986400d3',
    'Vendor/SefariaMobile/Upstream': '1e7db4c9ce517c89fbae294c4ce299b9822f2bdc',
}

CORRECTED_RELEASE_CONTRACT = 'Scripts/CI/study-original-provider-derivation-20261213-release.inputs.json'
CORRECTED_RELEASE_PROOF_ROOT = 'docs/hq-integration/20261213-release-original-provider-derivation/'
CORRECTED_RELEASE_PREDECESSOR = {'bytes': 4995, 'sha256': 'c99b5a27932e0aafbaf4972be31f3c84fabd3ac4b3ad5e7d0582c386ec7da5ba'}
CORRECTED_RELEASE_PROVIDER_OBJECTS = {
    'Maktabah-iOSNativeTests/StudyLayoutEmbeddedOracleTests.swift': '887c4868b646de768a9e9d7108161db86b3604b9',
    'Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift': '1f8e48c75023f40642ad087b1082aa836e6437f8',
    'Source/LibraryBackend': '2701b6cc9eeb26adf4db99833b2a36ccff292718',
    'Source/Otzaria': 'ea339ba46ec4e90440ee48c8206526542960ef7e',
    'Source/Sefaria': '52fbe2bc905ed61755bb46ba29ae86aed51f391a',
    'Source/SefariaEmbedded': '970dd0423a3fab4eb1ed808ef73546fe08563ea5',
    'Vendor/SefariaMobile/Upstream': '1e7db4c9ce517c89fbae294c4ce299b9822f2bdc',
}

PRODUCER_ROOT = "Tests/HQ/study-layout/original-provider-derivation/"
ARCHIVE_SHA = "0f32327615302fa46d357205a4df246a2c2fdd344851ac9035dcf06c48ced156"
RECIPES = (
    ("source-inputs/extended-original/derive_original_extended_oracle.py",
     17226, "d0510c18818e6f2208937b00dac7c132f337979ce1f76851b31f69acb36396e7", 15,
     "f7a75534a56f1a5bcd34dfbfb618b3e84ba08187fee522d5160920f5eeed54b8"),
    ("source-inputs/extended-original/paired-mode/derive_original_paired_mode_oracle.py",
     6539, "a21d9366731c2c4dc216a405d476b93466648cd54fc88ddb1e5dee734dcdf873", 11,
     "529ab1dc641b60d105dd39e6c38e73cab63a1cd68acb06b6246c87a979627f6d"),
    ("source-inputs/extended-final-flat-46ff0188/seal_final_original_provider_pack.py",
     12485, "a080b0b244d3efb1ad40543a68245fbdfc6fd6bfd3553794805de1ee2d8f09eb", 52,
     "7d9eb7147cbd80d7248f2fa3e9d414f1fce3747feb5e92778ddfbd52078bec0f"),
)
FINAL_PARTIAL = "source-inputs/extended-final-flat-46ff0188/partial-original-provider-cases-extended-native.json"
FINAL_AUDIT = "source-inputs/extended-final-flat-46ff0188/original-provider-pack-audit.json"
AUDIT_SHA = "fb7b698e301568a623361e908214b0efae279f1997d31436da162c2fd1e3602b"
OTZARIA_PROOF = "otzaria-extended-selected-source-proof.json"
OTZARIA_PROOF_SHA = "2180474935606bbb68f27c8d445c0db136ca5682eb48593a39427aad2812c824"
PAIRED_FROM = "source-inputs/extended-original/paired-mode/partial-original-provider-cases-extended-paired.json"
PAIRED_TO = "source-inputs/partial-original-provider-cases-extended-paired.json"
PAIRED_SHA = "3ba09fa2967dd68e1c44756d91073ab2d5e16674a066839927c8621d5627cbfb"
PROOF_NAMES = (
    "DERIVATION-RESULT.json", "DERIVATION-ADMISSION.json", "DERIVATION-LEASE-CLOSED.json",
    "DERIVATION-COMMAND.json", "RECIPE-REVIEW.json", "SOURCE-CONTRACT-AUDIT.json",
    "RAW-INPUT-APPLICABILITY.json", "ORIGINAL-SEALER-AUDIT.json", "ORIGINAL-CUSTODY-RECOVERY.json",
) + tuple("STAGE-%02d-%s.%s" % (i, role, extension)
          for i in range(1, 4) for role, extension in
          (("CONTEXT", "json"), ("STDOUT", "json"), ("STDERR", "txt")))
PRODUCER_NAMES = ("prepare_original_recipe_review.py", "run_original_provider_derivation.py",
                  "ORIGINAL-CUSTODY.json") + tuple("recipes/" + row[0] for row in RECIPES)

def require(value, message):
    if not value:
        raise ValueError(message)

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def item(raw):
    return {"bytes": len(raw), "sha256": digest(raw)}

def tracked_bytes(root, relative, expected=None):
    """Read the exact reviewed Git object, also refusing dirty/aliased local bytes."""
    name = PurePosixPath(relative)
    require(isinstance(relative, str) and not name.is_absolute()
            and relative == name.as_posix() and ".." not in name.parts
            and "." not in name.parts and "\\" not in relative, "Invalid committed proof path")
    path = root / relative
    require(path.is_file() and not path.is_symlink() and path.resolve() == path
            and 0 <= path.stat().st_size <= 20_000_000, "Missing, aliased or oversized committed proof")
    raw = path.read_bytes()
    require(len(raw) <= 20_000_000, "Committed proof grew beyond its byte bound")
    committed = subprocess.check_output(["git", "show", "HEAD:" + relative], cwd=root)
    require(raw == committed, "Modified committed proof: " + relative)
    if expected is not None:
        require(set(expected) == {"bytes", "sha256"}
                and type(expected["bytes"]) is int and expected["bytes"] >= 0
                and re.fullmatch(r"[0-9a-f]{64}", expected["sha256"])
                and item(raw) == expected, "Reviewed proof digest differs: " + relative)
    return raw

# The reviewed digest is a CI input. Run captures stay in the evidence archive.
IDENTITY_CONTRACT = "Scripts/CI/study-original-provider-derivation-20261215-identity.inputs.json"
IDENTITY_PROOF_ROOT = ".reports/study-original-53dcc2c0/"
IDENTITY_PREDECESSOR = {"bytes": 5001, "sha256": "57329b43f9efff456ebae61f335d8bc0f92923ae0b6dada95c7f3dcad01a8e1c"}
IDENTITY_OBJECTS = {
    **CORRECTED_RELEASE_PROVIDER_OBJECTS,
    "Source/LibraryBackend": "85c61558b3f2e7da42f16e8143301b7ecb4b82fd",
    "Source/Otzaria": "e58fb654234e5ae017564f843ef26e18053f82c1",
}


def archive_input(root, name, expected):
    """The archive is untrusted. Only admit bytes pinned by the reviewed Git contract."""
    path = root / IDENTITY_PROOF_ROOT / name
    require(name in PROOF_NAMES and path.resolve() == path and path.is_file()
            and path.stat().st_size <= 20_000_000, "Missing or aliased archived input: " + name)
    with path.open("rb") as handle:
        data = handle.read(20_000_001)
    require(len(data) <= 20_000_000 and item(data) == expected, "Archived input digest differs: " + name)
    return data


def verify_work_identity(root, audit, prior):
    """Reconstruct the entire new file from the exact predecessor and two reviewed edits."""
    path = "Source/LibraryBackend/LibraryBackendModels.swift"
    checks = audit["checks"]
    require(audit["status"] == "SOURCE_SPANS_AUDITED_WITH_MISMATCHES"
            and audit["mismatchIndices"] == [1] and checks[0]["path"] == path
            and checks[0]["exactBytesEqual"] is False
            and all(row["exactBytesEqual"] is True for row in checks[1:])
            and len(prior["checks"]) == 15 and all(row["exactBytesEqual"] is True for row in prior["checks"])
            and set(prior["files"]) == set(audit["files"])
            and all(prior["files"][key]["current"] == audit["files"][key]["current"]
                    for key in prior["files"] if key != path),
            "Only the reviewed work identity change is supported")
    model = subprocess.check_output(["git", "show", prior["auditedSource"] + ":" + path], cwd=root)
    require(item(model) == prior["files"][path]["current"], "Predecessor model changed")
    for before, after in (
        (b"recentLocator.workKey == locator.workKey,",
         b"recentLocator.workKey.utf8.elementsEqual(locator.workKey.utf8),"),
        (b"locator.backend == backend, locator.workKey == workKey else { return nil }",
         b"locator.backend == backend,\n              locator.workKey.utf8.elementsEqual(workKey.utf8) else { return nil }"),
    ):
        require(model.count(before) == 1, "Non-unique work identity change")
        model = model.replace(before, after)
    require(model == tracked_bytes(root, path, audit["files"][path]["current"]),
            "Unexpected change outside the two identity guards")


def selected_committed_derivation(root, current):
    """Keep the historical execution intact and select only a fixed successor.

    The caller supplies actual provider objects, never a manifest or proof path.
    All routes retain the original verification predicates below.
    """
    historical = json.loads(tracked_bytes(root, CONTRACT, HISTORICAL_CONTRACT))
    require(set(historical.get("proofs", {})) == set(PROOF_NAMES),
            "Historical derivation proof closure changed")
    for name in PROOF_NAMES:
        tracked_bytes(root, PROOF_ROOT + name, historical["proofs"][name])
    if historical.get("providerObjects") == current:
        return historical, PROOF_ROOT
    is_identity = current == IDENTITY_OBJECTS
    is_corrected_release = current == CORRECTED_RELEASE_PROVIDER_OBJECTS or is_identity
    is_release = current == RELEASE_PROVIDER_OBJECTS or is_corrected_release
    is_expo = current == EXPO_PROVIDER_OBJECTS
    successor = json.loads(tracked_bytes(
        root, CURRENT_CONTRACT, EXPO_PREDECESSOR if is_expo or is_release else None
    ))
    require(successor.get("predecessor") == {
                "contract": CONTRACT, "contractDigest": HISTORICAL_CONTRACT,
                "proofRoot": PROOF_ROOT,
            }, "Successor derivation lost its immutable historical predecessor")
    if is_expo or is_release:
        require(set(successor.get("proofs", {})) == set(PROOF_NAMES),
                "Previous derivation proof closure changed")
        for name in PROOF_NAMES:
            tracked_bytes(root, CURRENT_PROOF_ROOT + name, successor["proofs"][name])
        expo = json.loads(tracked_bytes(
            root, EXPO_CONTRACT, RELEASE_PREDECESSOR if is_release else None
        ))
        require(expo.get("predecessor") == {
                    "contract": CURRENT_CONTRACT, "contractDigest": EXPO_PREDECESSOR,
                    "proofRoot": CURRENT_PROOF_ROOT,
                }, "Successor derivation lost its immutable historical predecessor")
        if not is_release:
            return expo, EXPO_PROOF_ROOT
        require(set(expo.get("proofs", {})) == set(PROOF_NAMES),
                "Expo derivation proof closure changed")
        for name in PROOF_NAMES:
            tracked_bytes(root, EXPO_PROOF_ROOT + name, expo["proofs"][name])
        release = json.loads(tracked_bytes(
            root, RELEASE_CONTRACT, CORRECTED_RELEASE_PREDECESSOR if is_corrected_release else None
        ))
        require(release.get("predecessor") == {
                    "contract": EXPO_CONTRACT, "contractDigest": RELEASE_PREDECESSOR,
                    "proofRoot": EXPO_PROOF_ROOT,
                }, "Release derivation lost its immutable Expo predecessor")
        if not is_corrected_release:
            return release, RELEASE_PROOF_ROOT
        require(set(release.get("proofs", {})) == set(PROOF_NAMES),
                "Previous release derivation proof closure changed")
        for name in PROOF_NAMES:
            tracked_bytes(root, RELEASE_PROOF_ROOT + name, release["proofs"][name])
        corrected = json.loads(tracked_bytes(
            root, CORRECTED_RELEASE_CONTRACT, IDENTITY_PREDECESSOR if is_identity else None
        ))
        require(corrected.get("predecessor") == {
                    "contract": RELEASE_CONTRACT, "contractDigest": CORRECTED_RELEASE_PREDECESSOR,
                    "proofRoot": RELEASE_PROOF_ROOT,
                }, "Corrected release derivation lost its immutable predecessor")
        if not is_identity:
            return corrected, CORRECTED_RELEASE_PROOF_ROOT
        require(set(corrected["proofs"]) == set(PROOF_NAMES), "Corrected proof closure changed")
        for name in PROOF_NAMES:
            tracked_bytes(root, CORRECTED_RELEASE_PROOF_ROOT + name, corrected["proofs"][name])
        identity = json.loads(tracked_bytes(root, IDENTITY_CONTRACT, {'bytes': 5001, 'sha256': '40b6f95b19b9f19fb4ff764249e82113e4919d70ac51cbcc0c21480362093042'}))
        require(identity["predecessor"] == {
            "contract": CORRECTED_RELEASE_CONTRACT, "contractDigest": IDENTITY_PREDECESSOR,
            "proofRoot": CORRECTED_RELEASE_PROOF_ROOT,
        }, "Identity derivation lost its immutable predecessor")
        return identity, IDENTITY_PROOF_ROOT
    return successor, CURRENT_PROOF_ROOT

def verify_rederived_original(partial, root, current):
    from study_layout_source_contract import (
        ORIGINAL_SOURCE, ORIGINAL_PARTIAL_SHA256, PROVIDER_PATHS, provider_objects, read_json, bounded_bytes,
    )
    root = Path(root).resolve(strict=True)
    contract, proof_root = selected_committed_derivation(root, current)
    require(contract.get("schema") == 1 and contract.get("status") == "BOUND_ORIGINAL_INPUT_DERIVATION",
            "Original provider or Study acceptance source changed; rederive its source observations: fresh contract is UNBOUND")
    require(contract.get("kind") == "REVIEWED_INDEPENDENT_SOURCE_INPUT_CONTRACT"
            and contract.get("historicalSource") == ORIGINAL_SOURCE
            and contract.get("partialSHA256") == ORIGINAL_PARTIAL_SHA256
            and contract.get("nativeUIAcceptance") is False,
            "Invalid original derivation contract")
    source = contract.get("derivationSource", "")
    require(re.fullmatch(r"[0-9a-f]{40}", source)
            and set(current) == set(PROVIDER_PATHS)
            and contract.get("providerObjects") == current
            and provider_objects(root, source) == current,
            "Fresh original derivation belongs to changed provider/test objects")
    require(set(contract.get("proofs", {})) == set(PROOF_NAMES)
            and set(contract.get("producerFiles", {})) == set(PRODUCER_NAMES),
            "The complete reviewed execution/provenance closure is required")
    identity_release = proof_root == IDENTITY_PROOF_ROOT
    raw_proofs = {name: archive_input(root, name, contract["proofs"][name]) if identity_release
                  else tracked_bytes(root, proof_root + name, contract["proofs"][name])
                  for name in PROOF_NAMES}
    proofs = {name: json.loads(raw) for name, raw in raw_proofs.items() if name.endswith(".json")}
    producers = {name: tracked_bytes(root, PRODUCER_ROOT + name, contract["producerFiles"][name])
                 for name in PRODUCER_NAMES}
    execution = proofs["DERIVATION-RESULT.json"]
    identity = {"sourceSHA": source, "providerObjects": current}
    require(execution.get("schema") == 1
            and execution.get("kind") == "FRESH_ORIGINAL_TWO_PROVIDER_DERIVATION"
            and execution.get("status") == "FRESH_ORIGINAL_INPUT_DERIVATION_PASS_NOT_NATIVE_UI"
            and execution.get("sourceBefore") == identity and execution.get("sourceAfter") == identity
            and execution.get("workspaceInitiallyAbsent") is True
            and execution.get("historicalDerivedInputsCopied") is False
            and execution.get("historicalProvenanceRelabelled") is False
            and execution.get("applicationProviderExecuted") is False
            and execution.get("nativeUIAcceptance") is False,
            "Missing actual fresh original derivation/source preservation")
    environment = execution["environment"]
    require(environment.get("pythonOptimize") == 0 and environment.get("assertionsEnabled") is True
            and environment.get("runner") == item(producers["run_original_provider_derivation.py"])
            and environment.get("relocationHelper") == item(producers["prepare_original_recipe_review.py"]),
            "Original assertions or the reviewed execution code changed")
    recovery = proofs["ORIGINAL-CUSTODY-RECOVERY.json"]
    require(recovery.get("status") == "PASS_ORIGINAL_SEALER_AND_PROVIDER_ORACLE_RECOVERED"
            and recovery.get("archiveVerified") is True and recovery.get("archiveSHA256") == ARCHIVE_SHA
            and recovery.get("archiveBytes") == 4_433_119_550
            and execution.get("custody") == {**item(raw_proofs["ORIGINAL-CUSTODY-RECOVERY.json"]),
                                             "archiveSHA256": ARCHIVE_SHA},
            "Fresh derivation lost authenticated original source custody")
    custody = json.loads(producers["ORIGINAL-CUSTODY.json"])
    require(custody.get("recoveredArchive", {}).get("sha256") == ARCHIVE_SHA,
            "Tracked original recipe custody changed")
    review = proofs["RECIPE-REVIEW.json"]
    inputs = execution.get("rawInputsBefore", {})
    require(review.get("status") == "ORIGINAL_RECIPE_REVIEW_PREPARED_NOT_EXECUTED"
            and review.get("recoveryReceiptSHA256") == digest(raw_proofs["ORIGINAL-CUSTODY-RECOVERY.json"])
            and review.get("archiveSHA256") == ARCHIVE_SHA
            and inputs == execution.get("rawInputsAfter") == review.get("selectedRawInputs")
            and len(inputs) == 42 and sum(row["bytes"] for row in inputs.values()) == 36_316_250,
            "Original raw input inventory or before/after custody differs")
    require(execution.get("partial") == {"relativePath": FINAL_PARTIAL, "bytes": 73525,
                                        "sha256": ORIGINAL_PARTIAL_SHA256}
            and execution.get("originalAudit") == {"relativePath": FINAL_AUDIT,
                                                   "bytes": 8780, "sha256": AUDIT_SHA}
            and item(raw_proofs["ORIGINAL-SEALER-AUDIT.json"]) == {"bytes": 8780, "sha256": AUDIT_SHA},
            "The original fresh partial or unchanged sealer audit differs")
    require(execution.get("handoff") == {"from": PAIRED_FROM, "to": PAIRED_TO, "bytes": 73180,
                "sha256": PAIRED_SHA, "newSourceOutput": True, "destinationInitiallyAbsent": True},
            "The original paired handoff was not freshly generated")
    stages = execution.get("stages", [])
    require(len(stages) == 3, "All three original stages must execute in order")
    for index, ((recipe, size, sha256, count, assertions_sha), stage) in enumerate(zip(RECIPES, stages), 1):
        expected = {"bytes": size, "sha256": sha256}
        require(item(producers["recipes/" + recipe]) == expected
                and stage.get("index") == index and stage.get("recipe") == recipe
                and stage.get("script") == expected and stage.get("status") == "PASS"
                and stage.get("exit") == 0, "Original producer bytes/order/execution differ")
        context_name = "STAGE-%02d-CONTEXT.json" % index
        stdout_name = "STAGE-%02d-STDOUT.json" % index
        stderr_name = "STAGE-%02d-STDERR.txt" % index
        context = proofs[context_name]
        relocation = stage["relocation"]
        reviewed = review["originalScripts"][recipe]
        require(stage.get("context") == item(raw_proofs[context_name])
                and stage.get("stdout") == item(raw_proofs[stdout_name])
                and stage.get("stderr") == item(raw_proofs[stderr_name])
                and raw_proofs[stderr_name] == b""
                and stage.get("originalOutput") == proofs[stdout_name],
                "Actual original stage logs/context differ")
        require(context.get("kind") == "ORIGINAL_RECIPE_STAGE_CONTEXT"
                and context.get("recipe") == recipe and context.get("script") == expected
                and context.get("environment") == environment and context.get("relocation") == relocation
                and context.get("applicationProviderExecuted") is False
                and context.get("nativeUIAcceptance") is False,
                "Original child execution context differs")
        require(relocation.get("allOtherASTNodesEqual") is True
                and relocation.get("originalAssertionCount") == count
                and relocation.get("originalAssertionsSHA256") == assertions_sha
                and all(relocation.get(key) == reviewed.get(key) for key in
                    ("sourceASTSHA256", "relocatedASTSHA256", "soleASTChange",
                     "originalAssertionCount", "originalAssertionsSHA256", "allOtherASTNodesEqual"))
                and relocation["soleASTChange"].get("name") == "ROOT"
                and relocation["soleASTChange"].get("from") == custody["historicalRoot"]
                and relocation["soleASTChange"].get("to") == execution["runtimeRoot"],
                "A producer change exceeded the reviewed ROOT-only relocation")
    admission = proofs["DERIVATION-ADMISSION.json"]
    lease = proofs["DERIVATION-LEASE-CLOSED.json"]
    require(admission.get("sourceCommit") == source and admission.get("actualOutputWorkspace") == execution["workspace"]
            and admission["free_bytes"] >= admission["required_bytes"]
            and admission["required_bytes"] == 4 * 1024**3 + admission["own_incremental_bytes"]
                + sum(int(peer.get("estimate_incremental_bytes", 0)) for peer in admission["peers"])
            and admission["own_incremental_bytes"] == 512 * 1024**2
            and admission["reclaimable_ram_bytes"] >= admission["required_reclaimable_ram_bytes"] == 1024**3
            and admission.get("compiler_before") == []
            and lease.get("state") == "finished" and lease.get("exit_code") == 0
            and lease.get("estimate_incremental_bytes") == 0 and lease.get("child_pid") is None
            and lease.get("actualOutputWorkspace") == execution["workspace"],
            "Original resource admission or actual lease closure is missing")
    command = proofs["DERIVATION-COMMAND.json"]
    require(command.get("source") == source
            and command.get("runnerSHA256") == environment["runner"]["sha256"]
            and command.get("helperSHA256") == environment["relocationHelper"]["sha256"],
            "Actual original launch code/source binding differs")
    audit = proofs["SOURCE-CONTRACT-AUDIT.json"]
    require(audit.get("kind") == "ORIGINAL_PROVIDER_INPUT_SOURCE_CONTRACT_AUDIT"
            and audit.get("auditedSource") == source and audit.get("providerObjects") == current
            and audit.get("historicalSource") == ORIGINAL_SOURCE
            and audit.get("applicationProviderExecuted") is False and audit.get("nativeUIAcceptance") is False
            and len(audit.get("checks", [])) == 15,
            "Reviewed original source-contract audit is missing")
    if identity_release:
        prior = json.loads(tracked_bytes(root, CORRECTED_RELEASE_PROOF_ROOT + "SOURCE-CONTRACT-AUDIT.json",
                                        json.loads(tracked_bytes(root, CORRECTED_RELEASE_CONTRACT,
                                                                 IDENTITY_PREDECESSOR))["proofs"]["SOURCE-CONTRACT-AUDIT.json"]))
        verify_work_identity(root, audit, prior)
    else:
        require(audit.get("status") == "SOURCE_SPANS_AUDITED_PENDING_RAW_INPUT_APPLICABILITY"
                and all(check.get("exactBytesEqual") is True for check in audit["checks"]),
                "Reviewed original source-contract audit is missing")
    for name, binding in audit["files"].items():
        require(item(subprocess.check_output(["git", "show", "HEAD:" + name], cwd=root)) == binding["current"],
                "Audited original contract source changed: " + name)
    applicability = proofs["RAW-INPUT-APPLICABILITY.json"]
    normalizer = "Source/Otzaria/Core/String+OtzariaText.swift"
    require(applicability.get("status") == "ALL_RETAINED_ORACLE_RAW_TEXT_MATCHES_IDENTICAL"
            and applicability.get("source") == source and applicability.get("normalizerPath") == normalizer
            and applicability.get("normalizerSHA256") == audit["files"][normalizer]["current"]["sha256"]
            and applicability.get("observedRawRows") == 187 and applicability.get("changedRows") == []
            and len(applicability.get("rows", [])) == 187
            and all(row.get("sameMatchSpans") is True
                    and row.get("originalMatchSpans") == row.get("currentMatchSpans")
                    for row in applicability["rows"])
            and applicability.get("applicationProviderExecuted") is False
            and applicability.get("nativeUIAcceptance") is False,
            "Actual retained input compatibility is not established")
    # The fresh producer must recreate the same raw witnesses used by the
    # source audit. This is a mathematical input-compatibility check, not a
    # substitute for actual provider, hosted observer or native UI execution.
    partial = Path(partial)
    actual = read_json(partial.parent / OTZARIA_PROOF, OTZARIA_PROOF_SHA)
    rows = {(row["bookId"], row["lineIndex"]): row["rawText"] for row in actual["selectedOriginalRows"]}
    for book, line in ((28, 2143), (28, 2183), (3276, 756), (3276, 774)):
        path = partial.parent / ("otzaria-%d-%d-raw.txt" % (book, line))
        raw = bounded_bytes(path)
        key = (book, line)
        require(key not in rows or rows[key] == raw.decode(), "Original raw witness collision")
        rows[key] = raw.decode()
    require(len(rows) == 187 and {(row["bookId"], row["lineIndex"]) for row in applicability["rows"]} == set(rows),
            "Original raw witness inventory changed")
    for row in applicability["rows"]:
        text = rows[(row["bookId"], row["lineIndex"])]
        require(digest(text.encode()) == row["rawTextSHA256"]
                and len(text.encode()) == row["rawUTF8Bytes"], "Fresh original raw input changed")
    return {"kind": "FRESH_ORIGINAL_INPUT_COMPATIBILITY_VERIFIED_NOT_UI",
            "derivationSource": source, "providerObjects": current,
            "derivationReceiptSHA256": digest(raw_proofs["DERIVATION-RESULT.json"]),
            "nativeUIAcceptance": False}
