"""Derive Embedded study input only from the real resident RPC capture."""
import json
from pathlib import Path

from study_layout_source_contract import (
    RPCS, RPCS_V2, bounded_bytes, digest, excerpt, quotation, read_json,
    reader_plain, require, utf16, validate_case,
)

def read_capture(directory):
    directory = Path(directory).absolute()
    result = read_json(directory / "RESULT.json")
    require(result.get("status") == "PASS" and result.get("backend") == "sefariaEmbedded"
            and result.get("originalNativeRuntime") is True and result.get("studyGraphUsed") is False,
            "No passing original hosted Embedded RPC capture")
    epoch = result.get("sessionEpoch")
    require(type(epoch) is int and epoch >= 0, "Missing original runtime generation")
    rows = result.get("artifacts", [])
    labels = [row.get("label") for row in rows]
    contract = RPCS if labels == [x[0] for x in RPCS] else RPCS_V2
    require(labels == [x[0] for x in contract],
            "A complete ordered original RPC capture is mandatory")
    captured, paths = {}, [directory / "RESULT.json"]
    for row, (label, method, ref) in zip(rows, contract):
        request_path = directory / (label + "-request.json")
        response_path = directory / (label + "-response.json")
        payload_path = directory / (label + "-result.json")
        request = read_json(request_path, row["requestSHA256"])
        response = read_json(response_path, row["responseSHA256"])
        payload_raw = bounded_bytes(payload_path)
        require(row.get("method") == method and row.get("status") == "success"
                and row.get("sessionGeneration") == epoch
                and row.get("responseBytes") == len(bounded_bytes(response_path))
                and row.get("resultBytes") == len(payload_raw)
                and row.get("resultSHA256") == digest(payload_raw),
                "Original RPC capture hash, generation or method mismatch: " + label)
        require(response.get("status") == "success" and response.get("backendID") == "sefariaEmbedded"
                and response.get("sessionGeneration") == epoch
                and response.get("resultJson", "").encode() == payload_raw,
                "Captured result does not belong to the same successful original RPC envelope")
        if ref is not None:
            require(request.get("title" if method == "navigation.textToc" else "ref") == ref,
                    "Original RPC request identity mismatch")
        payload = json.loads(payload_raw)
        if method == "runtime.actionContract":
            require(payload.get("contract") == "chavrusa.actions.search-fidelity.v1"
                    and payload.get("searchFidelitySchema") == 1 and payload.get("resourcesStable") is True
                    and payload.get("nonce") == request.get("nonce") and request.get("nonce"),
                    "Original Embedded resource fence changed")
        captured[label] = payload
        paths.extend([request_path, response_path, payload_path])
    return result, captured, paths


def segments(payload, expected_section):
    require(isinstance(payload, dict), "Original text payload is not an object")
    text = payload.get("textContent", payload)
    section = text.get("sectionRef")
    rows = text.get("content")
    result = []
    if isinstance(rows, list) and rows:
        for index, row in enumerate(rows):
            require(isinstance(row, dict), "Malformed original text segment")
            ref = row.get("ref")
            if ref is None:
                require(section == expected_section, "Cannot reconstruct ref without exact original parent section")
                number = row.get("segmentNumber")
                number = number if isinstance(number, str) else str(index + 1)
                ref = section + ":" + number
            he, translated = row.get("he"), row.get("text")
            he = "" if he is None else he
            translated = "" if translated is None else translated
            require(isinstance(ref, str) and bool(ref) and isinstance(he, str) and isinstance(translated, str),
                    "Unsupported original segment fields")
            if reader_plain(he) or reader_plain(translated):
                result.append({"ref": ref, "he": he, "text": translated})
    else:
        require(section == expected_section, "Original array text has no exact parent section")
        primary, translated = text.get("he", []), text.get("text", [])
        require(isinstance(primary, list) and isinstance(translated, list)
                and all(isinstance(x, str) for x in primary + translated), "Unsupported original text arrays")
        for index in range(max(len(primary), len(translated))):
            he = primary[index] if index < len(primary) else ""
            en = translated[index] if index < len(translated) else ""
            if reader_plain(he) or reader_plain(en):
                result.append({"ref": section + ":" + str(index + 1), "he": he, "text": en})
    require(result and len({row["ref"] for row in result}) == len(result), "Empty or duplicate original segment identities")
    return result


def original_links(payload):
    rows = payload if isinstance(payload, list) else payload.get("links")
    require(isinstance(rows, list) and rows and all(isinstance(row, dict) for row in rows),
            "Original relationships response is missing")
    return rows


def linked(rows, work, anchor):
    result, seen = [], set()
    for row in rows:
        expanded = row.get("anchorRefExpanded")
        expanded = [] if expanded is None else [expanded] if isinstance(expanded, str) else expanded
        require(isinstance(expanded, list) and all(isinstance(value, str) and value for value in expanded),
                "Malformed original expanded anchors")
        # The original adapter prefers a nonempty expanded list; an unrelated
        # scalar anchor cannot override its provider-authored coverage.
        anchors = expanded if expanded else [row.get("anchorRef")]
        if row.get("sourceWorkKey") != work or anchor not in anchors:
            continue
        ref = row_ref(row)
        require(isinstance(ref, str) and ref.startswith(work + " ")
                and row.get("backend") in (None, "sefariaEmbedded"),
                "Unproven original related work or provider identity")
        if ref not in seen:
            result.append(row); seen.add(ref)
    require(result, "Missing original linked work at " + anchor + ": " + work)
    return result


def row_ref(row):
    return row["sourceRef"] if row.get("sourceRef") is not None else row.get("ref")


def group_title(rows):
    values = []
    for row in rows:
        title = row.get("collectiveTitle")
        require(isinstance(title, dict) and isinstance(title.get("he"), str) and title["he"],
                "Original Hebrew commentary title is unavailable")
        if title["he"] not in values:
            values.append(title["he"])
    require(len(values) == 1, "Original commentary title is ambiguous")
    return values[0]


def catalog_title(catalog, work):
    require(isinstance(catalog, list), "Original catalog response is not an array")
    matches = []
    def visit(rows):
        for row in rows:
            require(isinstance(row, dict), "Malformed original catalog node")
            if row.get("title") == work:
                matches.append(row)
            if "contents" in row:
                require(isinstance(row["contents"], list), "Malformed original category")
                visit(row["contents"])
    visit(catalog)
    require(len(matches) == 1 and isinstance(matches[0].get("heTitle"), str) and matches[0]["heTitle"],
            "Unique original Hebrew catalog work unavailable: " + work)
    return matches[0]["heTitle"]


def rashi_targets(captured, first, dense, later):
    if "11-resource-after" in captured:
        # Legacy captures must still prove coverage from the chapter response alone.
        return {row["ref"]: row for row in segments(captured["03-target"], "Rashi on Genesis 1")}

    targets = {}
    for label, section, links in (
        ("03-target", "Rashi on Genesis 1:1", first),
        ("11-rashi-dense", "Rashi on Genesis 1:11", dense),
        ("12-rashi-later", "Rashi on Genesis 1:16", later),
    ):
        payload = captured[label]
        text = payload.get("textContent", payload)
        require(text.get("sectionRef") == section, "Unexpected original commentary section: " + label)
        rows = segments(payload, section)
        refs = {row["ref"] for row in rows}
        require(refs == {row_ref(link) for link in links}
                and all(ref.rpartition(":")[0] == section for ref in refs),
                "Original commentary texts and linked identities differ: " + section)
        targets.update((row["ref"], row) for row in rows)
    return targets


def derive_embedded(result, captured):
    backend = "sefariaEmbedded"
    def locator(work, ref):
        return backend + "|" + work + "|ref:" + ref
    source_rows = segments(captured["02-source"], "Genesis 1")
    source = {row["ref"]: row for row in source_rows}
    secondary = {row["ref"]: row for row in segments(captured["10-second-target"], "Sforno on Genesis 1:11")}
    paired = {row["ref"]: row for row in segments(captured["05-ramban-text"], "Ramban on Genesis 1:1")}
    links = original_links(captured["04-links"])
    first_links = original_links(captured["07-first-verse-links"])
    for ref in ["Genesis 1:1", "Genesis 1:11", "Genesis 1:16"]:
        require(ref in source, "Requested source anchor absent from original provider: " + ref)
    require(source_rows[0]["ref"] == "Genesis 1:1" and len(source_rows) > 16,
            "Capture must contain the complete original section starting at Genesis1:1")
    order = [locator("Genesis", row["ref"]) for row in source_rows]
    first = linked(links, "Rashi on Genesis", "Genesis 1:1")
    later = linked(links, "Rashi on Genesis", "Genesis 1:16")
    dense = linked(links, "Rashi on Genesis", "Genesis 1:11")
    target = rashi_targets(captured, first, dense, later)
    second = linked(links, "Sforno on Genesis", "Genesis 1:11")
    long_links = linked(first_links, "Ramban on Genesis", "Genesis 1:1")
    long_ref = "Ramban on Genesis 1:1:1"
    require(long_ref in paired and any(row_ref(row) == long_ref for row in long_links),
            "Same original long segment and source anchor are not both present")
    require(len(dense) > 3 and all(row_ref(row) in target for row in dense)
            and row_ref(second[0]) in secondary, "Original dense/second-group target texts are missing")
    def anchor(ref, relationships):
        row = source[ref]
        related = next((x for x in relationships if row_ref(x) in target), None)
        require(related is not None, "Actual linked Rashi segment is missing")
        source_text = reader_plain(row["he"])
        target_text = reader_plain(target[row_ref(related)]["he"])
        return {"sourceLocator": locator("Genesis", ref), "sourceExcerpt": excerpt(source_text),
                "targetLocator": locator("Rashi on Genesis", row_ref(related)), "targetExcerpt": excerpt(target_text),
                "sourceText": source_text, "targetText": target_text,
                "sourcePlainText": source_text, "targetPlainText": target_text}
    primary_raw, translation_raw = paired[long_ref]["he"], paired[long_ref]["text"]
    proof = result.get("pairedSegment", {})
    require(proof.get("source") == "SAME_ORIGINAL_EMBEDDED_TEXT_LOAD_SEGMENT"
            and proof.get("ref") == long_ref
            and proof.get("primaryRawSHA256") == digest(primary_raw.encode())
            and proof.get("translationRawSHA256") == digest(translation_raw.encode())
            and proof.get("primaryRawUTF16") == utf16(primary_raw)
            and proof.get("translationRawUTF16") == utf16(translation_raw),
            "Paired original language identity/hashes differ from the real native capture")
    primary, translation = reader_plain(primary_raw), reader_plain(translation_raw)
    require(primary and translation, "Both original languages are required")
    document = primary + "\n" + translation
    quote = excerpt(translation)
    require(document.count(quote) == 1, "Original later-language selection is not unique")
    title = catalog_title(captured["08-catalog"], "Genesis")
    second_title = catalog_title(captured["08-catalog"], "Exodus")
    catalog_title(captured["08-catalog"], "Rashi on Genesis")
    catalog_title(captured["08-catalog"], "Sforno on Genesis")
    catalog_title(captured["08-catalog"], "Ramban on Genesis")
    def witness(row):
        return {"sourceLocator": locator("Genesis", row["ref"]), "sourceExcerpt": excerpt(reader_plain(row["he"]))}
    case = {"backend": backend, "bookTitle": title, "workKey": "Genesis",
        "sectionLocator": locator("Genesis", "Genesis 1"), "tocPath": [],
        "groupID": backend + "|Rashi on Genesis", "groupTitle": group_title(first + later + dense),
        "first": anchor("Genesis 1:1", first), "later": anchor("Genesis 1:16", later),
        "secondBookTitle": second_title, "secondWorkKey": "Exodus",
        "extendedCoverage": {
            "sectionSourceLocators": order,
            "sectionAnchors": {"beginning": witness(source_rows[0]),
                "middle": witness(source_rows[len(source_rows)//2]), "end": witness(source_rows[-1])},
            "secondGroupID": backend + "|Sforno on Genesis", "secondGroupTitle": group_title(second),
            "dense": {"sourceLocator": locator("Genesis", "Genesis 1:11"),
                "sourceExcerpt": excerpt(reader_plain(source["Genesis 1:11"]["he"])),
                "primaryTargets": [{"targetLocator": locator("Rashi on Genesis", row_ref(row)),
                    "targetExcerpt": excerpt(reader_plain(target[row_ref(row)]["he"]), tail=index == len(dense)-1)}
                    for index, row in enumerate(dense)],
                "secondGroupTarget": {"targetLocator": locator("Sforno on Genesis", row_ref(second[0])),
                    "targetExcerpt": excerpt(reader_plain(secondary[row_ref(second[0])]["he"]))}},
            "longCommentary": {"sourceLocator": locator("Genesis", "Genesis 1:1"),
                "sourceExcerpt": excerpt(reader_plain(source["Genesis 1:1"]["he"])),
                "targetLocator": locator("Ramban on Genesis", long_ref), "targetText": document,
                "targetPlainText": quotation(document), "selectionQuote": quote, "tailExcerpt": excerpt(document, tail=True),
                "textMode": "both", "representation": "laterFragment",
                "navigation": {"bookTitle": title, "workKey": "Genesis", "sectionLocator": locator("Genesis", "Genesis 1"),
                    "tocPath": [], "groupID": backend + "|Ramban on Genesis", "groupTitle": group_title(long_links),
                    "sectionSourceLocators": order}}}}
    validate_case(case)
    return case
