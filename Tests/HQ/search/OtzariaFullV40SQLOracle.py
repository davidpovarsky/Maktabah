#!/usr/bin/env python3
"""Independent full-v40 SQL oracle using the authenticated original scanner.

Source-derived input adaptation of the original partition runner at SHA-256
3416b43bc5bf0afea64c54f90b335b12176a9eb61d103a4037f01e55ab66c4e4.
QA only: no engine loaded, no index read, no app installed. Original row
coverage, ordering, CR/LF, scalar parity and resume checks are preserved.
"""
import argparse
import datetime
import hashlib
import importlib.util
import json
from pathlib import Path
import sqlite3
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
spec = importlib.util.spec_from_file_location("original_sql_global", ROOT / "tools/hq-otzaria-full-sql-occurrence-oracle.py")
original = importlib.util.module_from_spec(spec)
spec.loader.exec_module(original)

# Exact canonical full-v40 fixture; never accept an arbitrary user database.
ORIGINAL_PARTITION_SHA = "3416b43bc5bf0afea64c54f90b335b12176a9eb61d103a4037f01e55ab66c4e4"
ORIGINAL_MODULE_SHA = "492fff2382d5061fabae15ea39dae75af49800a062cb44e46c444c682faa7dcb"
ORIGINAL_SCANNER_SHA = "9b1fd4d1db7433d0a60a0fa7c05d5861aca1142bd76ecb71d51b9d51fee31c9d"
ORIGINAL_VALIDATION_SHA = "c74d173ab2dc64658ae595c6b1fbeea93e78aecaf24d1ee67d9b886da630da8a"
ORIGINAL_VALIDATION = ROOT / "docs/hq-integration/index-read-qualification-20261120/raw/full-sql-global-oracle/REGEX_FULL_MINI_AND_CR_PARITY.json.gz"
original.DATABASE = Path("/Users/m1/validation/otz-final01-corpus-v40-20261203/seforim.db")
original.DATABASE_SHA = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
original.DLL = Path("/Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/sql-oracle-inputs/dependencies/libzstd.1.5.7.dylib")
original.BUILD = Path("/Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/sql-oracle")
MAX_OUTPUT_BYTES = 256 * 1024 * 1024

BUILD = original.BUILD
QUERIES = original.QUERIES
SIZE = 100000
VALIDATION = BUILD / "input-validation/ORIGINAL_V40_INPUT_VALIDATION.json"


def sha(path):
    return original.sha(path)


def sources():
    return {"sourceSHA256": sha(Path(__file__)),
            "originalOracleModuleSHA256": sha(ROOT / "tools/hq-otzaria-full-sql-occurrence-oracle.py"),
            "scannerSHA256": sha(ROOT / "tools/otzaria_original_sql_oracle.py")}


def save_new(path, value):
    assert not path.exists(), "preserve prior evidence: " + str(path)
    data = json.dumps(value, ensure_ascii=False, indent=2) + "\n"
    with path.open("x", encoding="utf-8", newline="\n") as output:
        output.write(data)


def scalar(text):
    result = dict.fromkeys(QUERIES, 0)
    for terms in original.token_positions(text):
        for query in QUERIES:
            result[query] += query in terms
    return result


def verify_text(raw):
    assert "\n" not in raw, "LF changes original producer document boundaries"
    normalized = original.normalize(raw)
    canonical = original.display_text(raw)
    assert " ".join(normalized.split()) == canonical
    actual = original.unquoted_counts(normalized)
    assert actual == scalar(canonical)
    return actual



def validate(upstream_checkout):
    """Fresh macOS source/31 controls; reuse the sealed broader old controls."""
    start = time.monotonic()
    import ctypes
    import gzip
    import platform
    import unicodedata
    assert sys.platform == "darwin", "This authorized run is on Scaleway Mac only"
    expected = {
        "tools/hq-otzaria-full-sql-occurrence-partitions.py": ORIGINAL_PARTITION_SHA,
        "tools/hq-otzaria-full-sql-occurrence-oracle.py": ORIGINAL_MODULE_SHA,
        "tools/otzaria_original_sql_oracle.py": ORIGINAL_SCANNER_SHA,
    }
    assert all(sha(ROOT / path) == digest for path, digest in expected.items())
    old_raw = gzip.decompress(ORIGINAL_VALIDATION.read_bytes())
    assert hashlib.sha256(old_raw).hexdigest() == ORIGINAL_VALIDATION_SHA
    historical = json.loads(old_raw)
    assert historical["passed"] is True
    assert historical["sourceSHA256"] == ORIGINAL_PARTITION_SHA
    assert historical["originalOracleModuleSHA256"] == ORIGINAL_MODULE_SHA
    assert historical["scannerSHA256"] == ORIGINAL_SCANNER_SHA
    assert historical["engineLoaded"] is False and historical["indexRead"] is False
    assert historical["originalProducer"] == "265a14ea54f959a3e266d6e8acfa3a3b98101d68"
    checkout = upstream_checkout.resolve(strict=True)
    commit = subprocess.check_output(["git", "-C", str(checkout), "rev-parse", "HEAD"], text=True).strip()
    assert commit == "d5d59d1269bdf87fb0a6901cf31941726a0c699b"
    engine = checkout / "rust/src/api/search_engine.rs"
    normalizer = checkout / "rust/src/hebrew_query.rs"
    assert sha(engine) == "59a6ae51a038780d8a78d19952087b735e096373394347affc02160765973f75"
    assert sha(normalizer) == "b35c99632818e9d6ff3e9ceec066d624380e399d9a8b845a27f7240ba58e068b"
    # d5 adds only its 42-line occurrence API in this engine file; ingestion
    # and the entire Hebrew normalizer are byte-identical to original265.
    assert "let lines: Vec<&str> = text.split('\\n').collect();" in engine.read_text()
    fold = normalizer.read_text().split("fn fold_strip_collapse(", 1)[1].split("pub fn normalize_text_for_indexing", 1)[0]
    assert "if c.is_whitespace()" in fold and "out.push(' ');" in fold
    assert list(historical["originalProducerSourceSHA256"].values()).count(sha(normalizer)) == 1
    old_controls = original.self_check()
    cr_controls = ["בראשית\rאברהם", "\rבראשית\r\rאברהם\r", "בראשית\r בראשית",
                   "אב\rרהם", 'א"ב\rרהם', "בראשית<br>\rאברהם", "בְּרֵאשִׁית\rאַבְרָהָם",
                   "אברהם\rאברהם", "x\rאברהם", "אברהם\rx", "\r"]
    for raw in cr_controls:
        verify_text(raw)
    assert verify_text(cr_controls[0]) == {"בראשית": 1, "אברהם": 1}
    assert verify_text("אב\rרהם") == {"בראשית": 0, "אברהם": 0}
    for raw in ("בראשית\nאברהם", "בראשית\r\nאברהם"):
        try:
            verify_text(raw)
        except AssertionError:
            pass
        else:
            raise AssertionError("LF document-boundary gate was weakened")

    assert sha(original.DLL) == "f07bd1a16d06bc648ba2111516487cb6156abacbcc14f995228fcd82fc5dc2d1"
    library = ctypes.CDLL(str(original.DLL))
    library.ZSTD_versionNumber.restype = ctypes.c_uint
    assert library.ZSTD_versionNumber() == 10507
    # Qualify the exact original C decoder on actual canonical v40 dictionaries
    # before admitting the full scan; these 32 controls are reported separately.
    assert original.DATABASE.stat().st_size == 4355063808
    assert sha(original.DATABASE) == original.DATABASE_SHA
    con = sqlite3.connect(original.DATABASE.as_uri() + "?mode=ro&immutable=1", uri=True)
    decoder = None
    decoder_rows = 0
    decoded_digest = hashlib.sha256()
    try:
        con.execute("PRAGMA query_only=ON")
        assert con.execute("PRAGMA query_only").fetchone() == (1,)
        decoder = original.OriginalZstd(con, original.DLL)
        for line_id, compressed in con.execute("SELECT l.id,lc.content FROM line l JOIN line_content lc ON lc.id=l.id WHERE typeof(lc.content)='blob' ORDER BY l.id LIMIT 32"):
            raw = decoder.decode(compressed)
            decoded_digest.update(f"{line_id}\0".encode())
            decoded_digest.update(raw.encode())
            decoded_digest.update(b"\0")
            decoder_rows += 1
        assert decoder_rows == decoder.reference_checks == 32
        decoder_controls = decoder.reference_checks
    finally:
        if decoder is not None:
            decoder.close()
        con.close()

    report = dict(
        passed=True, status="FOCUSED_ORIGINAL_SCANNER_CONTROLS_PASS_NOT_CORPUS_ACCEPTANCE",
        freshControls=old_controls + len(cr_controls) + 2,
        independentScannerControls=old_controls, regexGrammarControls=0,
        newCRControls=len(cr_controls), retainedLFRejectionControls=2,
        reusedRegexGrammarControls=historical["regexGrammarControls"],
        reusedOriginalMiniSQLRows=historical["actualSQLRows"],
        reusedValidationSHA256=ORIGINAL_VALIDATION_SHA,
        originalSources=expected, upstreamCheckout=str(checkout), producerCommit=commit,
        producerSourceSHA256={
            "rust/src/api/search_engine.rs": sha(engine),
            "rust/src/hebrew_query.rs": sha(normalizer),
        },
        pythonVersion=platform.python_version(), unicodeDataVersion=unicodedata.unidata_version,
        zstdLibrary=str(original.DLL.resolve(strict=True)), zstdLibrarySHA256=sha(original.DLL),
        sqliteVersion=sqlite3.sqlite_version, seconds=round(time.monotonic()-start,3),
        decoderPreflightControls=decoder_controls, decoderPreflightRows=decoder_rows,
        decodedSampleSHA256=decoded_digest.hexdigest(), databaseSHA256=original.DATABASE_SHA,
        engineLoaded=False, indexRead=False, databaseOpened=True, databaseMutated=False,
        **sources())
    VALIDATION.parent.mkdir(parents=True, exist_ok=True)
    save_new(VALIDATION, report)
    print(json.dumps(report, ensure_ascii=False), flush=True)


def output_budget():
    total = sum(path.stat().st_size for path in BUILD.rglob("*") if path.is_file())
    assert total <= MAX_OUTPUT_BYTES, "Preserve completed checkpoints; authorized output budget exhausted"
    return total


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--validate-only", action="store_true")
    parser.add_argument("--upstream-checkout", type=Path, required=True)
    parser.add_argument("--attempt")
    parser.add_argument("--resume", action="store_true")
    parser.add_argument("--deadline-seconds", type=int, default=3300)
    args = parser.parse_args()
    if args.validate_only:
        return validate(args.upstream_checkout)
    assert args.attempt and all(c in "abcdefghijklmnopqrstuvwxyz0123456789-_" for c in args.attempt)
    validation = json.loads(VALIDATION.read_text(encoding="utf-8"))
    assert validation["passed"] and all(validation[key] == value for key,value in sources().items())
    assert validation["upstreamCheckout"] == str(args.upstream_checkout.resolve(strict=True))
    assert validation["producerCommit"] == "d5d59d1269bdf87fb0a6901cf31941726a0c699b"
    out = BUILD / "full-sql-global-oracle" / args.attempt
    assert args.resume == out.exists(), "existing attempt requires explicit resume"
    out.mkdir(exist_ok=True)
    assert not (out / "RESULT.json").exists()
    start = time.monotonic()
    assert original.DATABASE.stat().st_size == 4355063808 and sha(original.DATABASE) == original.DATABASE_SHA
    con = sqlite3.connect(original.DATABASE.as_uri() + "?mode=ro&immutable=1", uri=True)
    con.execute("PRAGMA query_only=ON"); con.execute("PRAGMA cache_size=-65536")
    assert con.execute("PRAGMA query_only").fetchone() == (1,)
    con.execute("PRAGMA temp_store=MEMORY")
    mmap_bytes = con.execute("PRAGMA mmap_size=4294967296").fetchone()[0]
    decoder = original.OriginalZstd(con, original.DLL)
    metadata = dict(databaseSHA256=original.DATABASE_SHA, partitionRows=SIZE, queries=list(QUERIES),
                    validationSHA256=sha(VALIDATION), **sources())
    if args.resume:
        assert json.loads((out/"START.json").read_text()) == metadata
    else:
        save_new(out/"START.json", metadata)
    parts, last_id, rows, candidates = [], 0, 0, 0
    for p in sorted(out.glob("partition-*.json")):
        part=json.loads(p.read_text(encoding="utf-8"))
        assert p.name == f"partition-{len(parts):04}.json" and part["complete"]
        assert part["firstRowOrdinal"] == rows and part["previousLineID"] == last_id
        assert part["sourceIdentity"] == metadata and 0 < part["rows"] <= SIZE
        parts.append(part); rows+=part["rows"]; candidates+=part["candidateRows"]; last_id=part["lastLineID"]
    current=None
    try:
        for line_id, compressed in con.execute("SELECT l.id,lc.content FROM line l JOIN line_content lc ON lc.id=l.id WHERE l.id>? ORDER BY l.id",(last_id,)):
            if current is None:
                current=dict(firstRowOrdinal=rows,previousLineID=last_id,firstLineID=line_id,rows=0,candidateRows=0,
                             carriageReturnRows=0,carriageReturns=0,normalizationControls=0,scalarControls=0,
                             multiplicities={q:[] for q in QUERIES})
                coverage=hashlib.sha256()
            raw=decoder.decode(compressed)
            if "\n" in raw:
                failure=dict(status="INCOMPLETE_NO_SCALAR",reason="LF changes original producer document boundaries",
                             lineID=line_id,rowOrdinal=rows,rawSHA256=hashlib.sha256(raw.encode()).hexdigest(),
                             completePartitions=len(parts),**sources())
                save_new(out/f"failure-at-row-{rows}.json",failure)
                raise AssertionError(json.dumps(failure))
            normalized=original.normalize(raw)
            if rows<1000 or "\r" in raw:
                assert " ".join(normalized.split()) == original.display_text(raw)
                current["normalizationControls"]+=1
            if "\r" in raw:
                current["carriageReturnRows"]+=1;current["carriageReturns"]+=raw.count("\r")
            maybe=normalized.translate(original.PREFILTER_TRANSLATION).lower()
            if any(query in maybe for query in QUERIES):
                candidates+=1;current["candidateRows"]+=1
                counts=original.unquoted_counts(normalized)
                if candidates<=1000 or line_id%1009==0 or "\r" in raw:
                    assert counts==scalar(normalized),f"scalar mismatch at {line_id}"
                    current["scalarControls"]+=1
                for query,count in counts.items():
                    if count:current["multiplicities"][query].append([line_id,count])
            coverage.update(f"{line_id}\n".encode())
            rows+=1;current["rows"]+=1;last_id=line_id
            if current["rows"]==SIZE:
                current.update(complete=True,partialNotPublishable=True,lastLineID=last_id,rowIDCoverageSHA256=coverage.hexdigest(),sourceIdentity=metadata)
                save_new(out/f"partition-{len(parts):04}.json",current);parts.append(current);current=None
                progress=dict(rowsScanned=rows,expectedRows=7925185,seconds=round(time.monotonic()-start,3),
                              completePartitions=len(parts),partialNotPublishable=True)
                (out/"PROGRESS.json").write_text(json.dumps(progress)+"\n")
                output_budget()
                print(json.dumps(progress),flush=True)
                assert time.monotonic()-start<args.deadline_seconds,"bounded deadline; completed partitions retained, no complete scalar"
        if current is not None:
            current.update(complete=True,partialNotPublishable=True,lastLineID=last_id,rowIDCoverageSHA256=coverage.hexdigest(),sourceIdentity=metadata)
            save_new(out/f"partition-{len(parts):04}.json",current);parts.append(current)
        assert rows == con.execute("SELECT COUNT(*) FROM line").fetchone()[0] == 7925185
        assert con.execute("SELECT COUNT(DISTINCT bookId) FROM line").fetchone()[0] == 8259
        # Re-read just primary keys to prove every original SQL row appears once
        # and in order across the completed checkpoint partitions.
        keys=iter(con.execute("SELECT id FROM line ORDER BY id"))
        for part in parts:
            actual=hashlib.sha256();ids=[]
            for _ in range(part["rows"]):
                key=next(keys)[0];actual.update(f"{key}\n".encode())
                if not ids:ids.append(key)
                final=key
            assert ids[0]==part["firstLineID"] and final==part["lastLineID"]
            assert actual.hexdigest()==part["rowIDCoverageSHA256"]
        assert next(keys,None) is None
    finally:
        decoder.close();con.close()
    assert sha(original.DATABASE)==original.DATABASE_SHA
    counts={}
    for query in QUERIES:
        multiplicities=[row for part in parts for row in part["multiplicities"][query]]
        assert all(a[0]<b[0] for a,b in zip(multiplicities,multiplicities[1:]))
        digest=hashlib.sha256()
        for line_id,count in multiplicities:digest.update(f"{line_id}:{count}\n".encode())
        counts[query]=dict(occurrences=sum(row[1] for row in multiplicities),matchingLiveDocuments=len(multiplicities),
                           firstMatchingLineIDs=[row[0] for row in multiplicities[:25]],matchingLineMultiplicitySHA256=digest.hexdigest())
    result=dict(status="COMPLETE_INDEPENDENT_SQL_ORACLE_NOT_ENGINE_QUALIFICATION",database=str(original.DATABASE),
                databaseSHA256BeforeAndAfter=original.DATABASE_SHA,rowsScanned=rows,originalBooks=8259,
                candidateRowsTokenized=candidates,seconds=round(time.monotonic()-start,3),counts=counts,
                completedAt=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                independentScannerControls=validation["independentScannerControls"],regexGrammarControls=validation["regexGrammarControls"],
                newCRControls=validation["newCRControls"],retainedLFRejectionControls=validation["retainedLFRejectionControls"],
                actualNormalizationCrossChecks=sum(p["normalizationControls"] for p in parts),
                actualSQLScalarParityControls=sum(p["scalarControls"] for p in parts),
                actualCarriageReturnRows=sum(p["carriageReturnRows"] for p in parts),
                actualCarriageReturns=sum(p["carriageReturns"] for p in parts),
                retainedDictionaryByteParityControls=decoder.reference_checks,validationSHA256=sha(VALIDATION),
                reusedOriginalValidationSHA256=validation["reusedValidationSHA256"],
                reusedRegexGrammarControls=validation["reusedRegexGrammarControls"],
                reusedOriginalMiniSQLRows=validation["reusedOriginalMiniSQLRows"],
                freshPlatformControls=validation["freshControls"],
                freshDecoderPreflightControls=validation["decoderPreflightControls"],
                producerCommit=validation["producerCommit"],producerSourceSHA256=validation["producerSourceSHA256"],
                partitionCount=len(parts),partitionSHA256={p.name:sha(p) for p in sorted(out.glob("partition-*.json"))},
                allOriginalRowIDsVerifiedExactlyOnce=True,sqliteVersion=sqlite3.sqlite_version,
                zstdDLLSHA256=sha(original.DLL),readOnlySQLiteMmapBytes=mmap_bytes,
                engineLoaded=False,indexRead=False,databaseDownloaded=False,partial=False,**sources())
    output_budget()
    save_new(out/"RESULT.json",result)
    print(json.dumps(result,ensure_ascii=False),flush=True)


if __name__ == "__main__":
    main()
