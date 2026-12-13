"""Immutable original Study source contracts and independent text witnesses."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import unicodedata

ROOT = Path(__file__).resolve().parents[2]
ORIGINAL_SOURCE = "46ff01884809489a7f046f8c2c6ee712da23431b"
ORIGINAL_PARTIAL_SHA256 = "16dd91e196e44a39420978b580c0e375ec14a51acc6966c1ced385aad4f0824d"
PROVIDER_PATHS = (
    "Source/LibraryBackend", "Source/Otzaria", "Source/Sefaria",
    "Source/SefariaEmbedded", "Vendor/SefariaMobile/Upstream",
    "Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift",
    "Maktabah-iOSNativeTests/StudyLayoutEmbeddedOracleTests.swift",
)
BACKENDS = {"otzaria", "sefaria", "sefariaEmbedded"}
MAX_FILE_BYTES = 20_000_000
RPCS = (
    ("01-resource-before", "runtime.actionContract", None),
    ("02-source", "text.load", "Genesis 1"),
    ("03-target", "text.load", "Rashi on Genesis 1"),
    ("04-links", "relationships.links", "Genesis 1"),
    ("05-ramban-text", "text.load", "Ramban on Genesis 1:1"),
    ("06-ramban-versions", "text.versions", "Ramban on Genesis"),
    ("07-first-verse-links", "relationships.links", "Genesis 1:1"),
    ("08-catalog", "catalog.toc", None),
    ("09-source-toc", "navigation.textToc", "Genesis"),
    ("10-second-target", "text.load", "Sforno on Genesis 1:11"),
    ("11-resource-after", "runtime.actionContract", None),
)
RPCS_V2 = RPCS[:-1] + (
    ("11-rashi-dense", "text.load", "Rashi on Genesis 1:11"),
    ("12-rashi-later", "text.load", "Rashi on Genesis 1:16"),
    ("13-resource-after", "runtime.actionContract", None),
)


def require(value, message):
    if not value:
        raise ValueError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def bounded_bytes(path):
    path = Path(path).absolute()
    require(path.is_file() and not path.is_symlink()
            and path.resolve() == path and 0 < path.stat().st_size <= MAX_FILE_BYTES,
            "Missing, linked or oversized original source input: " + str(path))
    raw = path.read_bytes()
    require(0 < len(raw) <= MAX_FILE_BYTES, "Original evidence changed beyond its byte bound")
    return raw


def read_json(path, expected_sha256=None):
    raw = bounded_bytes(path)
    if expected_sha256 is not None:
        require(re.fullmatch(r"[0-9a-f]{64}", expected_sha256)
                and digest(raw) == expected_sha256, "Original evidence SHA256 mismatch: " + str(path))
    return json.loads(raw)


def evidence(path):
    raw = bounded_bytes(path)
    return {"relativePath": Path(path).name, "bytes": len(raw), "sha256": digest(raw)}


def basename(name):
    require(isinstance(name, str) and name and "/" not in name and "\\" not in name
            and ".." not in name and Path(name).name == name, "Source evidence must be a flat basename")
    return name


def verify_evidence(directory, item):
    path = Path(directory) / basename(item["relativePath"])
    raw = bounded_bytes(path)
    require(item.get("bytes") == len(raw) and item.get("sha256") == digest(raw),
            "Retained source evidence differs: " + path.name)
    return path


def git_object(root, source, path):
    result = subprocess.run(["git", "rev-parse", source + ":" + path], cwd=root,
                            text=True, capture_output=True, check=True)
    return result.stdout.strip()


def provider_objects(root, source="HEAD", paths=PROVIDER_PATHS):
    return {path: git_object(root, source, path) for path in paths}


def original_pack(path, root=ROOT):
    path = Path(path).absolute()
    data = read_json(path, ORIGINAL_PARTIAL_SHA256)
    require(data.get("schemaVersion") == 1 and data.get("kind") == "ACTUAL_PROVIDER_SOURCE_NOT_UI",
            "Unexpected original partial source contract")
    cases = data.get("cases", [])
    require(len(cases) == 2 and {row.get("backend") for row in cases} == {"otzaria", "sefaria"},
            "The retained partial pack must contain exactly its two actual providers")
    # Exact content/tree identity is required for source reuse. A newer unrelated
    # menu or release-tools commit does not change these provider observations.
    current = provider_objects(root)
    reused_paths = PROVIDER_PATHS[:4] + ("Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift",)
    original = provider_objects(root, ORIGINAL_SOURCE, reused_paths)
    if {key: current[key] for key in reused_paths} != original:
        # Fresh input compatibility needs the committed reviewed execution proof;
        # a caller-supplied sidecar or a new source constant grants no admission.
        from study_layout_original_derivation import verify_rederived_original
        verify_rederived_original(path, root, current)
    paths = {path.name: path}
    for case in cases:
        validate_case(case)
        for item in case["evidence"]:
            item_path = verify_evidence(path.parent, item)
            require(item_path.name not in paths or bounded_bytes(paths[item_path.name]) == bounded_bytes(item_path),
                    "Conflicting original evidence basename")
            paths[item_path.name] = item_path
    return data, paths, current


def reader_plain(raw):
    # Same independently audited plain-document transformation as the retained
    # source derivation. This does not import or execute the production renderer.
    text = re.sub(r"<br\s*/?>", "\n", raw, flags=re.I)
    text = re.sub(r"<[^>]+>", "", text)
    for old, new in [("&nbsp;", " "), ("&thinsp;", "\u2009"), ("&#8201;", "\u2009"),
                     ("&ensp;", "\u2002"), ("&emsp;", "\u2003"), ("&amp;", "&"),
                     ("&lt;", "<"), ("&gt;", ">"), ("&quot;", '"')]:
        text = text.replace(old, new)
    return re.sub(r"\{[psפס]\}", "\n", text).strip()


def quotation(raw):
    controls = {0x061c, 0x200e, 0x200f, *range(0x202a, 0x202f), *range(0x2066, 0x206a)}
    return " ".join("".join(char for char in unicodedata.normalize("NFD", raw)
        if ord(char) not in controls and not unicodedata.category(char).startswith("M")).split())


def excerpt(text, tail=False):
    words = list(re.finditer(r"\S+", text))
    require(words, "Original source excerpt is empty")
    chosen = words[max(0, len(words) - 15):] if tail else words[:15]
    value = text[chosen[0].start():chosen[-1].end()]
    require(len(quotation(value)) >= 10, "Original source excerpt is too short")
    return value


def utf16(text):
    return len(text.encode("utf-16-le")) // 2


def validate_case(case):
    backend = case.get("backend")
    require(backend in BACKENDS, "Unknown original provider")
    prefix = backend + "|" + case["workKey"] + "|"
    group = case["groupID"]
    require(case["sectionLocator"].startswith(prefix) and case["bookTitle"]
            and group.startswith(backend + "|") and group != backend + "|" + case["workKey"],
            "Source and commentary identities must be distinct and backend-qualified")
    require(case["first"]["sourceLocator"] != case["later"]["sourceLocator"]
            and case["first"]["targetLocator"] != case["later"]["targetLocator"]
            and case["secondWorkKey"] != case["workKey"], "Source controls must be distinct real records")
    for anchor in [case["first"], case["later"]]:
        require(anchor["sourceLocator"].startswith(prefix) and anchor["targetLocator"].startswith(group + "|"),
                "Anchor identity belongs to a different provider/work")
        for field in ["sourceExcerpt", "targetExcerpt", "sourceText", "targetText",
                      "sourcePlainText", "targetPlainText"]:
            require(isinstance(anchor.get(field), str) and len(quotation(anchor[field])) >= 10,
                    "Missing original canonical annotation document/excerpt: " + field)
    extended = case.get("extendedCoverage", {})
    order = extended.get("sectionSourceLocators", [])
    require(len(order) >= 3 and len(order) == len(set(order))
            and all(value.startswith(prefix) for value in order), "Missing complete original section order")
    anchors = extended.get("sectionAnchors", {})
    require(anchors.get("beginning", {}).get("sourceLocator") == order[0]
            and anchors.get("middle", {}).get("sourceLocator") in order[1:-1]
            and anchors.get("end", {}).get("sourceLocator") == order[-1], "Original section boundary witnesses differ")
    dense = extended.get("dense", {})
    targets = dense.get("primaryTargets", [])
    require(dense.get("sourceLocator") in (dense.get("navigation") or extended).get("sectionSourceLocators", order)
            and len(targets) > 3 and len({x["targetLocator"] for x in targets}) == len(targets),
            "Dense original source needs more than three distinct ordered targets")
    second = extended.get("secondGroupID", "")
    require(second.startswith(backend + "|") and second != group
            and dense.get("secondGroupTarget", {}).get("targetLocator", "").startswith(second + "|"),
            "Missing independently anchored second commentary group")
    long = extended.get("longCommentary", {})
    document, quote, tail = (long.get(name, "") for name in ["targetText", "selectionQuote", "tailExcerpt"])
    require(utf16(document) > 1200 and quote and document.count(quote) == 1 and document.endswith(tail)
            and len(quotation(tail)) >= 10 and long.get("targetPlainText") == quotation(document),
            "Missing exact long document, unique selection or true tail")
    if backend in {"sefaria", "sefariaEmbedded"}:
        parts = document.split("\n")
        require(long.get("textMode") == "both" and long.get("representation") == "laterFragment"
                and len(parts) >= 2 and utf16(parts[0]) > 1200
                and document.index(quote) > len(parts[0]), "Paired source needs a real later-fragment quotation")
    else:
        require(long.get("textMode") == "source" and long.get("representation") == "wholeDocument",
                "Otzaria original whole-document observation must remain explicit")
