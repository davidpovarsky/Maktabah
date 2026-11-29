#!/usr/bin/env python3
"""Build a source-derived category capsule; never copy a replacement algorithm."""
import hashlib
import json
from pathlib import Path


def digest(value):
    return hashlib.sha256(value).hexdigest()


def declaration(text, marker):
    """Read a complete declaration, ignoring comments and quoted Swift text."""
    if text.count(marker) != 1:
        raise ValueError("Expected one original declaration: " + marker)
    start = text.index(marker)
    opening = text.index("{", start)
    index, depth = opening + 1, 1
    quote, line_comment, block_comment = False, False, 0
    while index < len(text):
        char, pair = text[index], text[index:index + 2]
        if line_comment:
            if char == "\n":
                line_comment = False
        elif block_comment:
            if pair == "/*":
                block_comment += 1; index += 1
            elif pair == "*/":
                block_comment -= 1; index += 1
        elif quote:
            if char == "\\":
                index += 1
            elif char == '"':
                quote = False
        elif pair == "//":
            line_comment = True; index += 1
        elif pair == "/*":
            block_comment = 1; index += 1
        elif char == '"':
            quote = True
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return text[start:index + 1]
        index += 1
    raise ValueError("Unclosed original declaration: " + marker)


def activate_ios(text):
    result, depth = [], 0
    for line in text.splitlines(keepends=True):
        directive = line.strip()
        if directive == "#if os(iOS)":
            depth += 1
        elif directive == "#endif":
            if not depth:
                raise ValueError("Unexpected conditional terminator")
            depth -= 1
        elif directive.startswith(("#if", "#else", "#elseif")):
            raise ValueError("Unexpected source condition: " + directive)
        else:
            result.append(line)
    if depth:
        raise ValueError("Unbalanced iOS condition")
    return "".join(result)


def generate(repo, destination):
    repo, destination = Path(repo), Path(destination)
    templates = repo / "Scripts/CI/library-query-source-controls"
    integration = "Source/ChavrusaText/UIRoutingHost/Integration/"
    tree = "Source/UI/iOS/Views/Common/iOSHierarchicalCollectionViewController.swift"
    model = "Source/Features/Library/ViewModel/LibraryViewModel.swift"
    binding = integration + "MaktabahNativeLibraryQueryBinding.swift"
    chunks, manifest = {}, []

    def take(token, path, marker, ios=False):
        original = (repo / path).read_text()
        block = declaration(original, marker)
        admitted = activate_ios(block) if ios else block
        chunks[token] = admitted
        manifest.append({"token": token, "path": path, "marker": marker,
                         "sourceSHA256": digest(original.encode()),
                         "declarationSHA256": digest(block.encode()),
                         "admittedSHA256": digest(admitted.encode()),
                         "transformation": "activate existing iOS guards" if ios else "none"})

    take("ORIGINAL_CATEGORY_DATA", "Source/Features/Library/Models/CategoryData.swift",
         "class CategoryData:", ios=True)
    take("ORIGINAL_LIBRARY_IDENTIFIERS", tree, "struct LibraryTreeItemIdentifier:")
    take("ORIGINAL_LIBRARY_ITEM", tree, "enum LibraryItem:")
    take("ORIGINAL_LIBRARY_ERROR", tree, "private enum LibrarySnapshotBuildError:")
    take("ORIGINAL_LIBRARY_PLAN", tree, "private struct LibrarySnapshotPlan {")
    take("ORIGINAL_CANONICAL_READER", tree, "static func nativeRoutingCanonicalCategories(")
    take("ORIGINAL_COMPONENT_OBSERVATION", integration + "MaktabahNativeComponentBinding.swift",
         "@MainActor final class MaktabahNativeComponentSourceObservation {")
    take("ORIGINAL_ROOT_PROPERTY", model, "var rootCategories:", ios=True)
    take("ORIGINAL_BASE_PROPERTY", model, "var baseCategories:", ios=True)
    take("ORIGINAL_BASE_SETTER", model, "func setBaseCategories(")
    take("ORIGINAL_QUERY_HOST", binding, "@MainActor private final class Host {")
    take("ORIGINAL_SCOPE_CATALOG", binding, "@MainActor private final class ScopeCatalog {")
    take("ORIGINAL_SCOPE_LOOKUP", binding, "func scopeCatalog(")
    take("ORIGINAL_QUERY_STALE", binding, "private func stale() -> UIRouteError {")
    path = integration + "MaktabahNativeLibraryListPublication.swift"
    original = (repo / path).read_text()
    start = original.index("@MainActor final class MaktabahNativeLibraryListPublication {")
    end = original.index("    @MainActor final class Witness", start)
    prefix = original[start:end]
    chunks["ORIGINAL_QUERY_BASE_PUBLICATION"] = prefix + "}\n"
    manifest.append({"token": "ORIGINAL_QUERY_BASE_PUBLICATION", "path": path,
                     "sourceSHA256": digest(original.encode()), "declarationSHA256": digest(prefix.encode()),
                     "transformation": "close exact original prefix before unrelated Witness declaration"})
    output = (templates / "Boundary.swift").read_text()
    for token, body in chunks.items():
        marker = "/* " + token + " */"
        if output.count(marker) != 1:
            raise ValueError("Missing or duplicate capsule slot: " + token)
        output = output.replace(marker, body)
    if "/* ORIGINAL_" in output:
        raise ValueError("Unfilled original-source slot")
    destination.mkdir(parents=True, exist_ok=False)
    (destination / "CanonicalLibraryCategorySource.swift").write_text(output)
    result = {"schema": "otzaria.category-scope-source-capsule.v1", "declarations": manifest,
              "generatedSHA256": digest(output.encode()),
              "boundaries": ["UIKit and native visibility", "Library loading and database",
                             "book records and normalized strings", "backend singleton fixture",
                             "notification names", "model lookup rebuild counter"],
              "notQualified": ["original full app", "original filter/debounce scheduling",
                               "native category UI", "production corpus", "performance", "TestFlight"]}
    (destination / "SOURCE_EXTRACTION.json").write_text(json.dumps(result, indent=2) + "\n")
    return result
