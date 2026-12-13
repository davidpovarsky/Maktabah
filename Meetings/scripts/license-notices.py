#!/usr/bin/env python3
"""Retain installed and reviewed primary-source npm notices without inferring clearance.

Read-only inputs: pinned package metadata, installed notices, pristine LiveKit Meet
and the checksum-verified primary-source supplement. Writes only the two explicit
docs outputs. No downloads, dependency installation, upstream mutation or schedule.
"""
import argparse
import collections
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import platform
import re
import subprocess
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
STORE = ROOT / "node_modules/.pnpm"
MANIFEST = ROOT / "docs/license-notice-manifest.json"
NOTICES = ROOT / "docs/THIRD_PARTY_NOTICES.txt"
CODE_EXTENSIONS = {".js", ".mjs", ".cjs", ".ts", ".tsx", ".jsx", ".map", ".wasm", ".node"}
DOCUMENT = re.compile(r"(^|[._-])(licen[cs]es?|copying|notices?|copyright|ofl)([._-]|$)", re.I)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def relative(path):
    return path.relative_to(ROOT).as_posix()

def is_notice(name):
    lower = name.lower()
    return (Path(name).suffix.lower() not in CODE_EXTENSIONS and
            (DOCUMENT.search(name) or "thirdpartynotice" in lower or
             lower.startswith(("license", "licence", "copying", "notice", "copyright", "ofl"))))

def package_candidates():
    for group in sorted(STORE.iterdir()):
        modules = group / "node_modules"
        if not modules.is_dir():
            continue
        for child in sorted(modules.iterdir()):
            if child.name.startswith("@") and child.is_dir():
                yield from sorted(child.iterdir())
            else:
                yield child

def safe_read(path):
    raw = path.read_bytes()
    # Full source bytes are hashed before decoding, including original CR/LF.
    try:
        return raw, raw.decode("utf-8")
    except UnicodeDecodeError:
        return raw, None


def add_primary_supplement(packages, texts):
    """Retain curated primary texts without turning them into legal clearance."""
    path = ROOT / "docs/license-notice-sources/supplemental-manifest.json"
    raw = path.read_bytes()
    supplement = json.loads(raw)
    if supplement.get("schemaVersion") != 1:
        raise ValueError("Unsupported notice supplement schema")
    for input_path, expected in supplement["inputs"].items():
        if input_path not in {"package.json", "pnpm-lock.yaml", "docs/dependency-inventory.json"} or sha((ROOT / input_path).read_bytes()) != expected:
            raise ValueError("Notice version inputs changed: " + input_path)

    def read_source(record):
        source = ROOT / record["sourcePath"]
        allowed = (ROOT / "docs/license-notice-sources").resolve()
        if source.is_symlink() or not source.resolve().is_relative_to(allowed):
            raise ValueError("Notice source escaped its reviewed directory")
        data = source.read_bytes()
        if len(data) != record["bytes"] or sha(data) != record["sha256"]:
            raise ValueError("Notice source bytes changed: " + record["sourcePath"])
        return data

    evidence = {}
    for record in supplement["evidence"]:
        json.loads(read_source(record))
        if record["sourcePath"] in evidence:
            raise ValueError("Duplicate notice evidence path")
        evidence[record["sourcePath"]] = record

    version_collections = {}

    def version_collection(origin):
        """Check a retained exact-version collection without claiming binary closure.

        The collector retains version-tag URLs as tags. This validator binds their
        observed bytes to reviewed provenance and installed versions; it does not
        reinterpret a tag as an immutable commit or a top-level license as a full
        transitive/source-availability audit.
        """
        key = (origin["evidencePath"], origin["packageBindingPath"])
        if key in version_collections:
            return version_collections[key]
        if any(path not in evidence for path in key):
            raise ValueError("Version collection lacks checksum-verified provenance")
        collection = json.loads(read_source(evidence[key[0]]))
        binding = json.loads(read_source(evidence[key[1]]))
        base = (ROOT / key[0]).parent
        if (collection.get("schemaVersion") != 1 or
                collection.get("kind") != "exact-version-original-notice-source-collection" or
                collection.get("publicDistributionApproved") is not False or
                collection.get("coverage", {}).get("completeBundledNoticeCoverage") is not False or
                collection.get("coverage", {}).get("completeCorrespondingSource") is not False):
            raise ValueError("Version collection scope differs from the reviewed partial evidence")

        def retained_source(item):
            path = PurePosixPath(item["path"])
            if path.is_absolute() or ".." in path.parts or "\\" in str(path):
                raise ValueError("Version collection path escaped its evidence directory")
            source = base / path
            if source.is_symlink() or not source.resolve().is_relative_to(base.resolve()):
                raise ValueError("Version collection source has an unreviewed link")
            raw = source.read_bytes()
            if len(raw) != item["bytes"] or sha(raw) != item["sha256"]:
                raise ValueError("Version collection source bytes changed: " + str(path))
            return raw

        files = {}
        inventory_raw = (json.dumps(collection["files"], ensure_ascii=False, sort_keys=True,
                                    separators=(",", ":")) + "\n").encode("utf-8")
        if sha(inventory_raw) != collection["fileInventorySHA256"]:
            raise ValueError("Version collection inventory digest changed")
        for item in collection["files"]:
            if item["path"] in files:
                raise ValueError("Duplicate version collection file")
            retained_source(item)
            files[item["path"]] = item
        build = collection["buildBinding"]
        if any(binding.get(field) != value for field, value in build.items()):
            raise ValueError("Version collection package/artifact binding disagrees")
        artifact = ROOT / build["artifactReceiptPath"]
        if (artifact.is_symlink() or
                not artifact.resolve().is_relative_to((ROOT / "docs/evidence/build").resolve()) or
                sha(artifact.read_bytes()) != build["artifactReceiptSHA256"]):
            raise ValueError("Version collection artifact receipt changed")
        artifact_data = json.loads(artifact.read_bytes())
        if (artifact_data.get("buildID") != build["buildID"] or
                artifact_data.get("artifactBindingSHA256") != build["artifactBindingSHA256"]):
            raise ValueError("Version collection build identity changed")
        artifact_entries = {row["path"]: row for row in artifact_data["roots"]["standalone"]["entries"]}
        declared = collection["declaredVersions"]
        bound_packages = set()
        for package in binding["packages"]:
            package_key = package["name"] + "@" + package["version"]
            if package_key in bound_packages or package_key not in packages:
                raise ValueError("Version collection package missing or duplicated")
            bound_packages.add(package_key)
            metadata, versions = None, None
            for item in package["files"]:
                retained = retained_source(item)
                source = (ROOT / item["observedInput"]).resolve()
                if not source.is_relative_to(STORE.resolve()) or source.read_bytes() != retained:
                    raise ValueError("Version collection no longer matches installed package metadata")
                if source.name == "package.json":
                    metadata = json.loads(retained)
                elif source.name == "versions.json":
                    versions = json.loads(retained)
            if (not metadata or metadata.get("name") != package["name"] or
                    metadata.get("version") != package["version"] or
                    metadata.get("license") != "LGPL-3.0-or-later" or versions != declared):
                raise ValueError("Version collection declared dependency versions changed")
            for item in package["frozenArtifactFiles"]:
                if artifact_entries.get(item["path"]) != item:
                    raise ValueError("Version collection binary metadata lacks its captured artifact binding")
        expected_packages = {p["name"] + "@" + p["version"] for p in collection["packages"]}
        if bound_packages != expected_packages:
            raise ValueError("Version collection package scope differs from provenance")
        original = {}
        for item in collection["originalTexts"]:
            if item["path"] in original or not item["path"].startswith("licenses/"):
                raise ValueError("Version collection original-text path is duplicate or outside licenses")
            if (item.get("status") != "retrieved-exact-version-text" or
                    item["path"] not in files or
                    any(files[item["path"]][field] != item[field] for field in ("bytes", "sha256"))):
                raise ValueError("Original text has no matching retained-file observation")
            url = urlsplit(item["url"])
            if (url.scheme != "https" or url.username or url.password or
                    url.hostname not in {"raw.githubusercontent.com", "aomedia.googlesource.com",
                                         "gitlab.freedesktop.org", "gitlab.gnome.org", "gitlab.com"}):
                raise ValueError("Version text origin is outside the reviewed primary source hosts")
            original[item["path"]] = item
        if set(declared) - {item["component"] for item in original.values()}:
            raise ValueError("Version collection is missing a declared component's original text")
        version_collections[key] = (base, original)
        return version_collections[key]

    documents = {}
    for record in supplement["documents"]:
        if record["id"] in documents:
            raise ValueError("Duplicate supplemental notice ID")
        data = read_source(record)
        text = data.decode("utf-8")
        if b"\0" in data:
            raise ValueError("Binary notice is not silently decoded")
        origin = record["origin"]
        if origin["kind"] == "installed-source-prefix":
            source = (ROOT / origin["sourcePath"]).resolve()
            if not source.is_relative_to(STORE.resolve()) or origin["byteOffset"] != 0:
                raise ValueError("Installed notice prefix has an invalid origin")
            installed = source.read_bytes()
            if sha(installed) != origin["sourceSHA256"] or not installed.startswith(data):
                raise ValueError("Installed copyright notice no longer matches its verified prefix")
        elif origin["kind"] == "pinned-upstream-repository":
            revision = origin["revision"]
            if not re.fullmatch(r"[a-f0-9]{40}", revision) or not origin["url"].startswith("https://raw.githubusercontent.com/") or ("/" + revision + "/") not in origin["url"]:
                raise ValueError("Upstream notice is not bound to its recorded commit")
        elif origin["kind"] == "official-npm-archive-member":
            evidence_path = origin["evidencePath"]
            if evidence_path not in evidence:
                raise ValueError("Npm archive source lacks checksum-verified provenance")
            provenance = json.loads(read_source(evidence[evidence_path]))
            matches = [item for item in provenance.get("packages", [])
                       if item.get("name") == origin["packageName"] and item.get("version") == origin["packageVersion"]]
            if len(matches) != 1:
                raise ValueError("Npm archive version is not uniquely bound")
            package = matches[0]
            for key in ("registryURL", "tarballURL", "tarballSHA256", "tarballSHA1", "tarballIntegrity", "licenseTarMember"):
                if origin.get(key) != package.get(key):
                    raise ValueError("Npm archive provenance differs from the reviewed origin")
            if (not origin["registryURL"].startswith("https://registry.npmjs.org/") or
                    not origin["tarballURL"].startswith("https://registry.npmjs.org/") or
                    not re.fullmatch(r"[a-f0-9]{64}", origin["tarballSHA256"]) or
                    not re.fullmatch(r"[a-f0-9]{40}", origin["tarballSHA1"]) or
                    not origin["tarballIntegrity"].startswith("sha512-") or
                    origin["licenseTarMember"] != "package/LICENSE"):
                raise ValueError("Npm source is outside the reviewed archive/member form")
            if (package["licensePath"] != record["sourcePath"] or package["licenseSHA256"] != record["sha256"] or
                    package["licenseBytes"] != len(data) or package.get("dependencies") != {}):
                raise ValueError("Npm archive notice bytes or reviewed dependency scope changed")
            container = provenance["container"]
            metadata = (ROOT / container["metadataPath"]).resolve()
            if not metadata.is_relative_to(STORE.resolve()):
                raise ValueError("Bundled notice container escaped the installed package store")
            metadata_raw = metadata.read_bytes()
            installed = json.loads(metadata_raw)
            if (sha(metadata_raw) != container["metadataSHA256"] or
                    installed["name"] + "@" + installed["version"] != container["package"] or
                    installed.get("devDependencies", {}).get(package["name"]) != package["version"] or
                    sha((metadata.parent / "dist/index.js").read_bytes()) != container["bundleSHA256"]):
                raise ValueError("Observed bundled implementation no longer matches its reviewed notices")
        elif origin["kind"] == "version-scoped-primary-collection":
            base, original = version_collection(origin)
            item = original.get(origin["originalTextPath"])
            if (not item or record["sourcePath"] != relative(base / item["path"]) or
                    any(origin.get(field) != item.get(field) for field in ("component", "version", "url")) or
                    record["sha256"] != item["sha256"] or len(data) != item["bytes"]):
                raise ValueError("Version source text differs from its exact reviewed observation")
        elif origin["kind"] == "primary-license-publisher":
            if origin["url"] not in {"https://www.gnu.org/licenses/gpl-3.0.txt", "https://www.gnu.org/licenses/lgpl-3.0.txt"}:
                raise ValueError("Unreviewed license-publisher source")
        else:
            raise ValueError("Unknown primary notice origin")
        documents[record["id"]] = (record, data, text)

    seen = set()
    allowed_status = {"primary-license-text-retained", "partial-primary-notice-retained", "metadata-only-unresolved"}
    for entry in supplement["components"]:
        key = entry["component"]
        if key in seen or key not in packages or entry["status"] not in allowed_status:
            raise ValueError("Supplement component is duplicate, absent or invalid: " + key)
        seen.add(key)
        row = packages[key]
        if row["notices"]:
            raise ValueError("Supplement scope changed: installed notices now exist for " + key)
        if bool(entry["documents"]) == (entry["status"] == "metadata-only-unresolved"):
            raise ValueError("Supplement status disagrees with retained text")
        row["supplementalNotices"] = []
        row["noticeCoverage"] = entry["coverage"]
        row["sourceBinding"] = entry["sourceBinding"]
        row["remainingNoticeOrArtifactGates"] = entry["remainingGates"]
        row["status"] = entry["status"]
        for evidence_path in entry["evidence"]:
            row["additionalProvenance"].append(evidence[evidence_path])
        for identifier in entry["documents"]:
            record, data, text = documents[identifier]
            row["supplementalNotices"].append(record)
            reference = {"component": key, "sourcePath": record["sourcePath"],
                         "origin": record["origin"], "role": record["role"]}
            texts.setdefault(record["sha256"], {"bytes": data, "text": text, "references": []})["references"].append(reference)
    return {"sourcePath": relative(path), "sha256": sha(raw), "componentCount": len(seen),
            "documentCount": len(documents), "evidenceCount": len(evidence),
            "method": supplement["method"], "limitations": supplement["limitations"]}

def collect():
    root_package = json.loads((ROOT / "package.json").read_text())
    packages, by_path = {}, {}
    for candidate in package_candidates():
        path = candidate.resolve()
        if not path.is_relative_to(STORE.resolve()) or not (path / "package.json").is_file():
            continue
        data = json.loads((path / "package.json").read_text())
        if not data.get("name") or not data.get("version"):
            continue
        key = data["name"] + "@" + data["version"]
        by_path[path] = key
        row = packages.setdefault(key, {"key": key, "name": data["name"], "version": data["version"],
            "licenseMetadata": data.get("license", "UNKNOWN"), "repository": data.get("repository"),
            "instances": {}, "notices": [], "licenseReferences": [], "additionalProvenance": [],
            "reachableFrom": set(), "dependencyEdges": [], "peerDependencyMetadata": data.get("peerDependencies", {}),
            "peerDependencyMeta": data.get("peerDependenciesMeta", {}),
            "platform": {k: data[k] for k in ("os", "cpu", "libc") if k in data},
            "typeDefinitions": data["name"].startswith("@types/") or data["name"] in {"csstype", "undici-types"}})
        row["instances"][path] = data
    edge_cache = {}
    def dependency_key(parent, name):
        # Follow the actual pnpm dependency symlink, never guess a semver resolution.
        modules = parent.parent
        while modules != ROOT and modules.name != "node_modules":
            modules = modules.parent
        candidate = (modules / name).resolve()
        if candidate in by_path:
            return by_path[candidate]
        direct = (ROOT / "node_modules" / name).resolve()
        return by_path.get(direct)

    for key, row in packages.items():
        edges = {}
        for path, data in row["instances"].items():
            for field in ("dependencies", "optionalDependencies"):
                for name, spec in data.get(field, {}).items():
                    target = dependency_key(path, name)
                    edges[(field, name, target)] = {"name": name, "declared": spec,
                        "kind": field, "installedTarget": target}
        row["dependencyEdges"] = sorted(edges.values(), key=lambda e: (e["kind"], e["name"], e["installedTarget"] or ""))
        edge_cache[key] = [e["installedTarget"] for e in row["dependencyEdges"] if e["installedTarget"]]

    direct_sets = {}
    for scope, field in (("production-dependency-graph", "dependencies"), ("development-dependency-graph", "devDependencies")):
        start = [by_path.get((ROOT / "node_modules" / name).resolve()) for name in root_package.get(field, {})]
        direct_sets[scope] = set(k for k in start if k)
        queue = collections.deque(direct_sets[scope])
        seen = set()
        while queue:
            key = queue.popleft()
            if key in seen:
                continue
            seen.add(key)
            packages[key]["reachableFrom"].add(scope)
            queue.extend(edge_cache.get(key, []))

    texts, rejected = {}, []
    for key, row in sorted(packages.items()):
        observed_paths = set()
        for package_path in sorted(row["instances"]):
            for current, dirs, files in os.walk(package_path, followlinks=False):
                dirs[:] = sorted(d for d in dirs if d not in {"node_modules", ".git"} and not (Path(current) / d).is_symlink())
                for name in sorted(files):
                    source = Path(current) / name
                    in_notice_directory = any(part.lower() in {"license", "licenses", "licence", "licences", "notices", "copyright"} for part in source.relative_to(package_path).parts[:-1])
                    if (not is_notice(name) and not (in_notice_directory and source.suffix.lower() not in CODE_EXTENSIONS)) or source.is_symlink():
                        continue
                    path = relative(source)
                    if path in observed_paths:
                        continue
                    observed_paths.add(path)
                    raw, text = safe_read(source)
                    record = {"packageRelativePath": source.relative_to(package_path).as_posix(),
                              "sourcePath": path, "bytes": len(raw), "sha256": sha(raw)}
                    if text is None or b"\0" in raw:
                        rejected.append({"component": key, **record, "reason": "Not a UTF-8 text notice; not silently decoded or substituted"})
                        continue
                    row["notices"].append(record)
                    texts.setdefault(record["sha256"], {"bytes": raw, "text": text, "references": []})["references"].append(
                        {"component": key, "sourcePath": path})
            for provenance_name in ("versions.json", "sbom.cdx.json"):
                source = package_path / provenance_name
                if source.is_file():
                    raw = source.read_bytes()
                    extra = {"sourcePath": relative(source), "sha256": sha(raw), "bytes": len(raw),
                             "role": "Additional dependency provenance, not a substitute for license/copyright notices"}
                    try:
                        value = json.loads(raw)
                        if isinstance(value, dict) and isinstance(value.get("components"), list):
                            extra["declaredComponentCount"] = len(value["components"])
                    except (json.JSONDecodeError, UnicodeDecodeError):
                        pass
                    if extra not in row["additionalProvenance"]:
                        row["additionalProvenance"].append(extra)
        if not row["notices"]:
            for package_path in sorted(row["instances"]):
                for source in sorted(package_path.glob("README*")):
                    if not source.is_file():
                        continue
                    raw, text = safe_read(source)
                    if text is None:
                        continue
                    lines = [{"line": n, "text": line} for n, line in enumerate(text.splitlines(), 1)
                             if re.search(r"licen[cs]|copyright|notice|LGPL|Apache|BSD|MIT", line, re.I)]
                    if lines:
                        row["licenseReferences"].append({"sourcePath": relative(source), "sha256": sha(raw),
                                                       "matchingLines": lines[:20]})
        row["status"] = "observed-notice-text-retained" if row["notices"] else "metadata-only-unresolved"
        reach = row["reachableFrom"]
        row["usageClass"] = ("production-dependency-graph" if "production-dependency-graph" in reach else
                             "development-only" if "development-dependency-graph" in reach else "unclassified-installed")
        row["directDependency"] = any(key in s for s in direct_sets.values())
        row["platformPackage"] = bool(row["platform"])
        row["reachableFrom"] = sorted(reach)
        row["instances"] = [{"packagePath": relative(p), "packageJsonSHA256": sha((p / "package.json").read_bytes())}
                            for p in sorted(row["instances"])]
        row["notices"].sort(key=lambda n: n["sourcePath"])

    upstream = ROOT / "upstream/livekit-meet"
    upstream_rows = []
    if upstream.is_dir():
        commit = subprocess.run(["git", "-C", str(upstream), "rev-parse", "HEAD"],
                                check=True, capture_output=True, text=True).stdout.strip()
        key = "livekit-examples/meet@git:" + commit
        row = {"key": key, "source": "pinned pristine upstream source", "revision": commit,
               "notices": []}
        for source in sorted(upstream.iterdir()):
            if source.is_file() and is_notice(source.name):
                raw, text = safe_read(source)
                if text is not None and b"\0" not in raw:
                    record = {"sourcePath": relative(source), "bytes": len(raw), "sha256": sha(raw)}
                    row["notices"].append(record)
                    texts.setdefault(record["sha256"], {"bytes": raw, "text": text, "references": []})["references"].append(
                        {"component": key, "sourcePath": relative(source)})
        upstream_rows.append(row)

    supplemental_sources = add_primary_supplement(packages, texts)
    components = [packages[k] for k in sorted(packages)]
    unresolved = [{"component": r["key"], "licenseMetadata": r["licenseMetadata"], "usageClass": r["usageClass"],
                   "platform": r["platform"], "action": "Collect exact corresponding notices and applicable redistribution/source information, or document exclusion from the delivered artifact. Metadata alone is not clearance."}
                  for r in components if r["status"] == "metadata-only-unresolved"]
    partial = [{"component": r["key"], "coverage": r["noticeCoverage"], "remainingGates": r["remainingNoticeOrArtifactGates"]}
               for r in components if r["status"] == "partial-primary-notice-retained"]
    artifact_review = [{"component": r["key"], "usageClass": r["usageClass"], "platform": r["platform"],
                        "remainingGates": r["remainingNoticeOrArtifactGates"]}
                       for r in components if r.get("remainingNoticeOrArtifactGates")]
    platform_components = [r["key"] for r in components if r["platformPackage"]]
    manifest = {"schemaVersion": 2,
        "scope": "Actual installed npm metadata/notices and reviewed checksum-verified primary-source notices; development/platform packages included",
        "inputs": {p: sha((ROOT / p).read_bytes()) for p in ("package.json", "pnpm-lock.yaml", "docs/dependency-inventory.json")},
        "classificationMethod": "Traverse installed dependencies and optionalDependencies from root production/dev declarations. Peer declarations are retained separately and do not automatically convert dev tools into runtime components. Production reachability is not proof of inclusion or execution in a deployed bundle.",
        "sourceScan": "Recursively retain UTF-8 LICENSE/LICENCE/COPYING/NOTICE/copyright/OFL documents and notice-directory contents, excluding node_modules symlinks and executable/source-map files such as Lucide's copyright icon.",
        "aggregateMethod": "Each byte-identical document appears once, with all component/source references. Source bytes are SHA-256 hashed; bodies are retained verbatim.",
        "components": components, "upstreamSources": upstream_rows, "unresolved": unresolved,
        "supplementalSources": supplemental_sources, "partialNoticeCoverage": partial, "artifactReview": artifact_review,
        "rejectedNoticeCandidates": rejected,
        "summary": {"npmComponents": len(components), "withObservedNoticeText": sum(r["status"] == "observed-notice-text-retained" for r in components),
                    "primaryLicenseTextRetained": sum(r["status"] == "primary-license-text-retained" for r in components),
                    "partialPrimaryNoticeRetained": len(partial), "metadataOnlyUnresolved": len(unresolved),
                    "componentsWithSomeNoticeText": sum(bool(r["notices"] or r.get("supplementalNotices")) for r in components),
                    "supplementalNoticeReferences": sum(len(r.get("supplementalNotices", [])) for r in components),
                    "artifactReviewComponents": len(artifact_review), "uniqueNoticeDocuments": len(texts),
                    "observedNoticeFiles": sum(len(r["notices"]) for r in components) + sum(len(r["notices"]) for r in upstream_rows),
                    "usageClasses": dict(collections.Counter(r["usageClass"] for r in components)),
                    "platformPackages": platform_components,
                    "typeDefinitionPackages": [r["key"] for r in components if r["typeDefinitions"]]},
        "publicationGate": {"status": "notice-and-artifact-review-required" if unresolved or rejected or partial or artifact_review else "notice-texts-retained-not-legal-clearance",
            "note": "Preserve this aggregate with the applicable distribution. Resolve the retained metadata-only and partial entries for files that actually ship; review the explicit artifactReview items and all applicable bundled notices/source obligations. Primary-package license retention does not establish complete binary provenance or release inclusion. This inventory is not legal approval, license-compatibility approval or proof that every obligation is satisfied."},
        "outsideScope": ["Native Swift dependencies and their binary artifacts", "LiveKit server and its Go dependencies",
                         "Downloaded browser engines and OS/toolchain libraries", "A legal assessment of derivative-work or license compatibility",
                         "Proof of the final server/client/native distribution's exact file inclusion"]}
    header = ["iTorah Meetings — observed third-party license and notice retention",
              "Generated offline from the installed pinned tree and reviewed checksum-verified primary-source notices.",
              "This file retains actual notice text; it is not legal clearance.",
              "",
              "Installed npm components: " + str(len(components)),
              "Primary-package license text supplements: " + str(sum(r["status"] == "primary-license-text-retained" for r in components)),
              "Partial primary-notice supplements: " + str(len(partial)),
              "Metadata-only unresolved packages: " + str(len(unresolved)),
              "See license-notice-manifest.json for SHA-256 provenance, usage/platform classification and publication gates.",
              "",
              "UNRESOLVED METADATA-ONLY ENTRIES"]
    for entry in unresolved:
        header.append("- " + entry["component"] + " | metadata=" + json.dumps(entry["licenseMetadata"], ensure_ascii=False) +
                      " | " + entry["usageClass"] + (" | platform package" if entry["platform"] else ""))
    header += ["", "PARTIAL PRIMARY-NOTICE COVERAGE"]
    for entry in partial:
        header.append("- " + entry["component"] + " | " + entry["coverage"])
    header += ["", "REMAINING NOTICE / ARTIFACT REVIEW"]
    for entry in artifact_review:
        header.append("- " + entry["component"] + " | " + entry["usageClass"])
        header.extend("  " + action for action in entry["remainingGates"])
    header += ["", "The texts below reproduce exact installed or checksum-recorded primary-source bytes. Supplemental origins distinguish immutable commit refs, version tags and their limited roles. No missing copyright holder or license grant has been invented.", ""]
    aggregate = ("\n".join(header) + "\n").encode("utf-8")
    documents = []
    for digest, doc in sorted(texts.items()):
        refs = sorted(doc["references"], key=lambda r: (r["component"], r["sourcePath"]))
        prefix = "\n" + "=" * 78 + "\nDOCUMENT SHA-256: " + digest + "\n"
        prefix += "\n".join("Component: " + r["component"] + "\nSource: " + r["sourcePath"] +
                    ("\nOrigin: " + json.dumps(r["origin"], ensure_ascii=False, sort_keys=True) if r.get("origin") else "") +
                    ("\nRole: " + r["role"] if r.get("role") else "") for r in refs)
        prefix += "\n" + "-" * 78 + "\n"
        aggregate += prefix.encode("utf-8")
        offset = len(aggregate)
        aggregate += doc["bytes"]
        documents.append({"sha256": digest, "bytes": len(doc["bytes"]), "aggregateBodyOffset": offset,
                          "references": refs})
        aggregate += b"\n"
    manifest["documents"] = documents
    manifest["aggregate"] = {"path": "docs/THIRD_PARTY_NOTICES.txt", "bytes": len(aggregate), "sha256": sha(aggregate)}
    # Verify every retained document against its exact byte slice in the aggregate.
    for doc in documents:
        start = doc["aggregateBodyOffset"]
        assert sha(aggregate[start:start + doc["bytes"]]) == doc["sha256"]
    return manifest, aggregate

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Verify outputs match current installed inputs; write nothing")
    args = parser.parse_args()
    manifest, aggregate = collect()
    encoded = (json.dumps(manifest, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
    if args.check:
        if not MANIFEST.is_file() or not NOTICES.is_file() or MANIFEST.read_bytes() != encoded or NOTICES.read_bytes() != aggregate:
            raise SystemExit("Notice artifacts differ from the current installed inputs; regenerate and review.")
    else:
        MANIFEST.parent.mkdir(parents=True, exist_ok=True)
        MANIFEST.write_bytes(encoded)
        NOTICES.write_bytes(aggregate)
    print(json.dumps({"mode": "check" if args.check else "write", **manifest["summary"],
                      "aggregateBytes": len(aggregate), "aggregateSHA256": sha(aggregate),
                      "publicationGate": manifest["publicationGate"]["status"]}, ensure_ascii=False))
if __name__ == "__main__":
    main()
