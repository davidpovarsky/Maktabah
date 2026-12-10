#!/usr/bin/env python3
"""Independent immutable-SQL/Zstd oracle for retained current-v42 Study observations.
No native recompilation, component replay, app launch, or original suite execution.
"""
from pathlib import Path
from collections import Counter, defaultdict
from datetime import datetime, timezone
import ctypes
import hashlib
import json
import re
import sqlite3
import subprocess
import sys
import time

REPO = Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a/reader")
REF = "990ffdbc876e5d811296e1da946aff0b0379fa95"
ROOT = REPO / "docs/hq-integration/20261210-study-v42"
NATIVE = ROOT / "native04"
CORE = Path("/mnt/development/projects/git-mirrors/TorahInspectorKit.git")
CORE_REF = "fc4b0aca347e6ad9f9172231b3f06d0fba184fea"
DB = Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a/datasets/v42-20261206004418/seforim-schema7.db")
DB_SHA = "a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9"
LIB = Path("/usr/lib/x86_64-linux-gnu/libzstd.so.1")

def sha(data): return hashlib.sha256(data).hexdigest()
def witness(path):
    b = path.read_bytes()
    return {"path": str(path), "bytes": len(b), "sha256": sha(b)}
def identity(path):
    s = path.stat()
    assert path.is_file() and not path.is_symlink()
    return {"bytes":s.st_size,"inode":s.st_ino,"device":s.st_dev,"mtimeNs":s.st_mtime_ns,"ctimeNs":s.st_ctime_ns}
def git(ref, path, repo=REPO):
    return subprocess.check_output(["git", "-C", str(repo), "show", ref + ":" + path], timeout=15)
def write(path, value):
    with path.open("x") as f:
        json.dump(value, f, ensure_ascii=False, sort_keys=True, indent=2)
        f.write("\n")
def loc(book, line): return f"otzaria|book:{book}|line:{line}"
def parse_locator(value):
    m = re.fullmatch(r"otzaria\|book:(\d+)\|line:(\d+)", value)
    assert m, "Unexpected provider-qualified locator"
    return tuple(map(int, m.groups()))
def chunks(values, size=200):
    for offset in range(0, len(values), size): yield values[offset:offset+size]

# Independent implementation of the explicitly declared plain-text contract.
# This does not call/import production Swift or its mapper.
TRIM = "\t\n\v\f\r\u0085 \u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000"
ENTITIES = [("&nbsp;", " "), ("&quot;", '"'), ("&apos;", "'"), ("&#39;", "'"),
            ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")]
def plain(value):
    value = re.sub(r"<br[\t\n\f\r ]*/?>|</(?:p|h[1-4])[\t\n\f\r ]*>", "\n", value, flags=re.IGNORECASE)
    value = re.sub(r"<[^>]+>", "", value)
    for source, destination in ENTITIES: value = value.replace(source, destination)
    return re.sub(r"\n{3,}", "\n\n", value).strip(TRIM)

class RawDictionaryDecoder:
    """Uses raw-dictionary Zstd API, independently of production prepared DDicts."""
    def __init__(self, dictionaries):
        self.lib = ctypes.CDLL(str(LIB))
        def declare(name, result, *args):
            function = getattr(self.lib, name)
            function.restype, function.argtypes = result, list(args)
            return function
        ptr, size = ctypes.c_void_p, ctypes.c_size_t
        self.create = declare("ZSTD_createDCtx", ptr)
        self.free = declare("ZSTD_freeDCtx", size, ptr)
        self.frame_size = declare("ZSTD_getFrameContentSize", ctypes.c_ulonglong, ptr, size)
        self.frame_dict = declare("ZSTD_getDictID_fromFrame", ctypes.c_uint, ptr, size)
        self.raw_dict = declare("ZSTD_getDictID_fromDict", ctypes.c_uint, ptr, size)
        self.decode = declare("ZSTD_decompress_usingDict", size, ptr, ptr, size, ptr, size, ptr, size)
        self.is_error = declare("ZSTD_isError", ctypes.c_uint, size)
        self.error = declare("ZSTD_getErrorName", ctypes.c_char_p, size)
        self.context = self.create()
        assert self.context, "No independent Zstd context"
        self.dictionaries = {}
        self.records = []
        for blob in dictionaries:
            assert isinstance(blob, bytes) and blob
            buf = ctypes.create_string_buffer(blob, len(blob))
            key = self.raw_dict(buf, len(blob))
            assert key not in self.dictionaries, "Duplicate dictionary ID requires explicit review"
            self.dictionaries[key] = (blob, buf)
            self.records.append({"dictionaryID": key, "bytes": len(blob), "sha256": sha(blob)})
        self.counts = Counter()
    def text(self, value):
        if value is None:
            self.counts["null"] += 1
            return "", {"sqliteStorage":"null","dictionaryID":None}
        if isinstance(value, str):
            self.counts["text"] += 1
            return value, {"sqliteStorage":"text","dictionaryID":None}
        assert isinstance(value, bytes), "Unexpected SQLite content type"
        source = ctypes.create_string_buffer(value, max(1, len(value)))
        length = self.frame_size(source, len(value))
        assert length < (1 << 64) - 2 and length <= 16*1024*1024, "Invalid/unbounded Zstd frame size"
        key = self.frame_dict(source, len(value))
        assert key in self.dictionaries, "Unidentified actual dictionary"
        blob, dictionary = self.dictionaries[key]
        output = ctypes.create_string_buffer(max(1, length))
        actual = self.decode(self.context, output, length, source, len(value), dictionary, len(blob))
        assert not self.is_error(actual), self.error(actual).decode()
        assert actual == length, "Independent Zstd output length differs"
        result = output.raw[:actual].decode("utf-8", "strict")
        self.counts["dictionaryCompressedBlob"] += 1
        return result, {"sqliteStorage":"blob","dictionaryID":key,"dictionarySHA256":sha(blob),
                        "compressedBytes":len(value),"compressedSHA256":sha(value)}
    def close(self):
        if self.context:
            result = self.free(self.context)
            self.context = None
            assert not self.is_error(result)

def main(out):
    out.mkdir(parents=True, exist_ok=False)
    record = {"schema":"otz.qa.independent-v42-study-oracle.v1",
              "reviewer":"agent-c203ce69a5dc437dab70a5435352a8a2",
              "conversation_id":"conv-04cf8e1ad1bb45cc977bc57b0b50cbca",
              "started":datetime.now(timezone.utc).isoformat(),"status":"RUNNING",
              "new_native_compiles":0,"new_product_component_runs":0,
              "new_readonly_oracle_runs":1,"full_database_rehashes":0,"targets":[]}
    connection = None
    decoder = None
    text_witnesses = []
    graph_witnesses = []
    try:
        native_bytes = (NATIVE/"RESULT.json").read_bytes()
        native = json.loads(native_bytes)
        assert native["head"] == REF and native["status"] == "PASS_CURRENT_ORIGINAL_COMPONENT_V42"
        assert native["core"]["revision"] == CORE_REF
        record["native_result"] = witness(NATIVE/"RESULT.json")
        record["native_observation"] = witness(NATIVE/"OBSERVATION.json")
        assert json.loads((NATIVE/"OBSERVATION.json").read_bytes()) == native["observation"]
        assert json.loads((NATIVE/"component.stdout").read_bytes()) == native["observation"]
        assert all(not (NATIVE/name).read_bytes() for name in ["compile-component.stdout","compile-component.stderr","component.stderr"])
        assert all(c["exit"] == 0 and not c["remainingOwnProcessGroup"] and not c.get("timedOut") for c in native["commands"])
        assert native["binary"] == witness(Path(native["binary"]["path"]))
        assert native["coreBinary"] == witness(Path(native["coreBinary"]["path"]))
        assert len(native["production"]) == 22
        assert sum(path.startswith("Source/") for path in native["production"]) == 21
        for path, entry in native["production"].items():
            b = (NATIVE/"inputs"/Path(path).name).read_bytes()
            assert b == git(REF, path)
            assert len(b) == entry["bytes"] and sha(b) == entry["sha256"]
        assert len(native["core"]["sources"]) == 14
        for path, entry in native["core"]["sources"].items():
            b = (NATIVE/"inputs/TorahInspectorCore"/Path(path).name).read_bytes()
            assert b == git(CORE_REF, path, CORE)
            assert len(b) == entry["bytes"] and sha(b) == entry["sha256"]
        for key, relative in [("driver","Tests/HQ/study-production-v42/run_current_component.py"),
                              ("fixture","Tests/HQ/study-production-v42/StudyV42CurrentChecks.swift")]:
            b = Path(native[key]["path"]).read_bytes()
            assert b == git(REF, relative)
            assert len(b) == native[key]["bytes"] and sha(b) == native[key]["sha256"]
        pins = json.loads(git(REF, "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"))
        assert next(x for x in pins["pins"] if x["identity"] == "torahinspectorkit")["state"]["revision"] == CORE_REF
        record["source_join"] = {"source":REF,"core":CORE_REF,"complete_product_files":21,
                                 "explicit_unused_compile_boundary":"Tests/HQ/sqlite/UnusedZstdBoundary.swift",
                                 "current_Core_complete_files":14,"all_staged_sources_and_driver_exact":True}
        attempts = []
        for name in ["native01","native02","native03"]:
            directory = ROOT/name
            prior = json.loads((directory/"RESULT.json").read_bytes())
            assert prior["status"] == "FAIL"
            assert prior["production"] == native["production"]
            assert prior["core"] == native["core"]
            attempts.append({"attempt":name,"receipt":witness(directory/"RESULT.json"),
                             "head":prior["head"],"error":prior.get("error"),
                             "commands":[{k:c.get(k) for k in ["label","exit","seconds","remainingOwnProcessGroup"]} for c in prior["commands"]]})
        prior_path = Path(native["reusedCore"]["priorReceipt"]["path"])
        assert witness(prior_path) == native["reusedCore"]["priorReceipt"]
        original_core = json.loads(prior_path.read_bytes())
        assert original_core["core"] == native["core"]
        assert original_core["swiftCompiler"]["sha256"] == native["swiftCompiler"]["sha256"]
        assert any(c["label"]=="compile-core" and c["exit"]==0 and not c["remainingOwnProcessGroup"] for c in original_core["commands"])
        for name, entry in native["reusedCore"]["files"].items():
            b = (NATIVE/name).read_bytes()
            assert b == (prior_path.parent/name).read_bytes()
            assert len(b) == entry["bytes"] and sha(b) == entry["sha256"]
        record["prior_fixture_failures_preserved"] = attempts
        record["Core_compile_reused_exactly"] = True

        before = identity(DB)
        assert before == native["database"]["after"] == native["database"]["before"]
        assert native["database"]["sha256FromVerifiedAcquisition"] == DB_SHA
        catalog_bytes = Path(native["catalog"]["path"]).read_bytes()
        assert witness(Path(native["catalog"]["path"])) == native["catalog"]
        catalog = json.loads(catalog_bytes)
        assert catalog["databaseSHA256"] == DB_SHA and catalog["after"] == before
        assert catalog_bytes == (ROOT/"independent-sql01/RESULT.json").read_bytes()
        assert [t["completeRelationshipCount"] for t in catalog["targets"]] == [100,503,2039]
        record["catalog"] = native["catalog"]
        record["database"] = {"path":str(DB),"sha256_reused_from_original_acquisition":DB_SHA,"before":before}
        sidecars = [Path(str(DB)+suffix) for suffix in ["-wal","-shm","-journal"]]
        assert not any(p.exists() for p in sidecars)
        connection = sqlite3.connect(DB.as_uri()+"?mode=ro&immutable=1",uri=True)
        connection.execute("PRAGMA query_only=ON")
        connection.execute("PRAGMA cache_size=-8192")
        assert connection.execute("PRAGMA query_only").fetchone()[0] == 1
        deadline = time.monotonic()+60
        connection.set_progress_handler(lambda:int(time.monotonic()>=deadline),10000)
        dictionary_summary = connection.execute("SELECT count(*), COALESCE(sum(length(dict)),0), COALESCE(max(length(dict)),0) FROM zstd_dict").fetchone()
        assert dictionary_summary[0] > 0 and dictionary_summary[1] <= 128*1024*1024
        decoder = RawDictionaryDecoder([row[0] for row in connection.execute("SELECT dict FROM zstd_dict")])
        record["independent_decoder"] = {"api":"ZSTD_decompress_usingDict (raw dictionaries; production uses prepared DDict)",
                                           "library":witness(LIB.resolve()),"dictionaries":decoder.records,
                                           "dictionary_total_bytes":dictionary_summary[1],
                                           "strict_utf8":True,"maximum_frame_bytes":16*1024*1024}
        assert record["independent_decoder"]["library"]["sha256"] == native["zstd"]["sha256"]
        all_text_cache = {}
        text_query_count = 0
        def get_texts(needed):
            nonlocal text_query_count
            by_book = defaultdict(set)
            for book, index in needed:
                if (book,index) not in all_text_cache: by_book[book].add(index)
            for book, indices in sorted(by_book.items()):
                for group in chunks(sorted(indices)):
                    sql = "SELECT l.id,l.bookId,l.lineIndex,lc.content FROM line l JOIN line_content lc ON lc.id=l.id WHERE l.bookId=? AND l.lineIndex IN ("+",".join("?" for _ in group)+")"
                    values = list(connection.execute(sql,[book]+group));text_query_count+=1
                    assert len(values)==len(group), "A requested source/target line is missing or duplicated"
                    for line_id, actual_book, index, raw in values:
                        key=(actual_book,index)
                        assert key not in all_text_cache
                        text, detail = decoder.text(raw)
                        text_record = {"lineID":line_id,"bookID":actual_book,"lineIndex":index,
                                       "locator":loc(actual_book,index),"rawUTF8Bytes":len(text.encode()),
                                       "rawUTF8SHA256":sha(text.encode()),"plainUTF8SHA256":sha(plain(text).encode()),**detail}
                        all_text_cache[key]=(text,text_record)
                        text_witnesses.append(text_record)

        for target in catalog["targets"]:
            book = target["bookID"]
            path = NATIVE/f"book-{book}.json"
            observed_bytes = path.read_bytes()
            observed = json.loads(observed_bytes)
            assert observed["bookID"]==book and observed["unitID"]==target["unitID"]
            assert observed["sourceLineIndices"]==target["sourceLineIndices"]
            actual_rows=Counter(tuple(x) for x in observed["anchoredRows"])
            expected_rows=Counter(tuple(x) for x in target["anchoredRows"])
            assert actual_rows==expected_rows, "Exact anchored-row multiplicity differs"
            assert all(count==1 for count in expected_rows.values()), "Oracle anchor occurrence unexpectedly duplicated"
            expected_members=set(tuple(x) for x in target["completeMembership"])
            assert len(expected_members)==len(target["completeMembership"])==target["completeRelationshipCount"]
            expected_anchors=defaultdict(set)
            for link_id,target_book,target_line,anchor in expected_rows:
                expected_anchors[(link_id,target_book,target_line)].add(anchor)
            link_ids=sorted({x[0] for x in expected_members})
            link_info={}
            covered=defaultdict(set)
            for group in chunks(link_ids):
                marks=",".join("?" for _ in group)
                sql="SELECT k.id,k.sourceBookId,k.sourceLineId,s.lineIndex,k.targetBookId,k.targetLineId,t.lineIndex FROM link k JOIN line s ON s.id=k.sourceLineId JOIN line t ON t.id=k.targetLineId WHERE k.id IN ("+marks+")"
                for row in connection.execute(sql,group):
                    assert row[0] not in link_info;link_info[row[0]]=row[1:]
                sql="SELECT c.linkId,c.side,l.bookId,l.lineIndex FROM link_coverage c JOIN line l ON l.id=c.lineId WHERE c.linkId IN ("+marks+")"
                for link_id,side,target_book,index in connection.execute(sql,group):
                    covered[(link_id,side,target_book)].add(index)
            assert set(link_info)==set(link_ids)
            assert len(observed["links"])==target["completeRelationshipCount"]
            native_members=[]
            expected_targets=set()
            actual_graph_ids=set()
            for link in observed["links"]:
                m=re.fullmatch(r"otzaria\|(\d+)\|([01])\|(\d+)\|(\d+)",link["id"])
                assert m, "Unexpected original relationship identity"
                link_id,side,target_book,target_line=map(int,m.groups())
                member=(link_id,target_book,target_line)
                assert member in expected_members and link["id"] not in actual_graph_ids
                actual_graph_ids.add(link["id"]);native_members.append(member)
                source_book,source_id,source_index,destination_book,destination_id,destination_index=link_info[link_id]
                if side==0:
                    assert source_book==book and destination_book==target_book and destination_id==target_line
                    primary_index=destination_index
                else:
                    assert destination_book==book and source_book==target_book and source_id==target_line
                    primary_index=source_index
                anchors=[loc(book,index) for index in target["sourceLineIndices"] if index in expected_anchors[member]]
                targets=sorted(covered[(link_id,1-side,target_book)] | {primary_index})
                target_locators=[loc(target_book,index) for index in targets]
                assert link["sourceLocators"]==anchors, "Graph source anchors disagree with independently observed SQL"
                assert link["targetLocators"]==target_locators, "Graph target span disagrees with direct link/coverage records"
                assert link["groupID"]==f"otzaria|book:{target_book}", "Graph group is not original target work"
                assert [x["locator"] for x in link["texts"]]==target_locators
                expected_targets.update((target_book,index) for index in targets)
                graph_witnesses.append({"bookID":book,"id":link["id"],"sourceLocators":anchors,"targetLocators":target_locators})
            assert Counter(native_members)==Counter(tuple(x) for x in target["completeMembership"])
            raw_records={parse_locator(x["locator"]):x["text"] for x in observed["rawTargets"]}
            assert len(raw_records)==len(observed["rawTargets"])
            assert set(raw_records)==expected_targets, "Missing or unrelated hydrated target"
            source_keys={(book,index) for index in target["sourceLineIndices"]}
            get_texts(expected_targets | source_keys)
            for key,actual in raw_records.items():
                expected=all_text_cache[key][0]
                assert actual.encode()==expected.encode(), "Raw hydration differs from independent dictionary decompression at "+loc(*key)
            source_plain="\n".join(plain(all_text_cache[(book,index)][0]) for index in target["sourceLineIndices"])
            assert source_plain.encode()==observed["sourceText"].encode(), "Whole original source unit text differs from SQL/Zstd oracle"
            normalized_occurrences=0
            for link in observed["links"]:
                for segment in link["texts"]:
                    key=parse_locator(segment["locator"])
                    expected=plain(all_text_cache[key][0])
                    assert segment["text"].encode()==expected.encode(), "Mapped target text differs from independent normalization at "+segment["locator"]
                    normalized_occurrences+=1
            mentions=[]
            for entry in observed["metadataTrace"]:
                sql=entry["sql"]
                if re.search(r"\bline_content\b",sql,re.IGNORECASE):
                    assert re.fullmatch(r"\s*PRAGMA\s+table_xinfo\(\s*['\"]line_content['\"]\s*\)\s*;?\s*",sql,re.IGNORECASE), "Metadata accessed commentary content instead of schema only"
                    mentions.append({"sql":sql,"count":entry["count"],"classification":"schema introspection only"})
            window_queries=sum(entry["count"] for entry in observed["metadataTrace"] if re.search(r"\bWITH\s+win\s*\(\s*id\s*\)",entry["sql"],re.IGNORECASE))
            assert window_queries==observed["metadataWindowQueries"]==1
            assert observed["maximumActiveLoaders"]<=3 and observed["graphLoads"]==2
            record["targets"].append({"bookID":book,"unitID":target["unitID"],"observation":witness(path),
                                      "complete_relationships":len(observed["links"]),"anchored_occurrences":sum(actual_rows.values()),
                                      "exact_anchored_multiplicity":True,"all_graph_IDs_sources_targets_and_group_membership_exact":True,
                                      "unique_hydrated_targets":len(expected_targets),
                                      "complete_raw_hydration_UTF8_equals_independent_SQL_Zstd":True,
                                      "normalized_target_occurrences":normalized_occurrences,"all_normalized_target_UTF8_exact":True,
                                      "complete_source_lines":len(target["sourceLineIndices"]),"complete_source_UTF8_exact":True,
                                      "source_plain_bytes":len(source_plain.encode()),"source_plain_sha256":sha(source_plain.encode()),
                                      "metadata_window_queries":window_queries,"metadata_content_reads":0,
                                      "line_content_schema_only_mentions":mentions,"maximum_active_loaders_observed":observed["maximumActiveLoaders"]})
        record["independent_decoder"]["actual_decode_counts"]=dict(decoder.counts)
        record["independent_text_selects"]=text_query_count
        record["unique_source_and_target_lines_checked"]=len(all_text_cache)
        decoder.close();decoder=None
        connection.close();connection=None
        after=identity(DB)
        assert after==before and not any(p.exists() for p in sidecars)
        record["database"].update({"after":after,"unchanged":True,"sidecars_created":False})
        record["status"]="PASS_INDEPENDENT_CURRENT_V42_TEXT_GRAPH_AND_MULTIPLICITY"
        record["limits"]=[
            "Actual retained Linux component plus independent immutable-corpus text/relationship oracle; no product component replay or native compile.",
            "Generation remains explicit constant1; original iOS singleton/lease and provider cancellation/transition paths are outside this component.",
            "Only the three complete current natural units are qualified; no whole-corpus rendered text or all four visual layouts claim.",
            "Warm cache controls cover the measured selected completed value and invalidation, not universal retention of every target.",
            "Timing is an observation, not an Apple/device performance SLA; full UI, VoiceOver, selection, multiple OS windows and physical acceptance remain open.",
            "Raw dicts and linked byte identities are independently verified; metadata labels not emitted by the fixture, such as per-link heRef/type/license, are not inferred.",
        ]
    except Exception as error:
        record["status"]="FAIL_INDEPENDENT_ORACLE"
        record["error"]={"type":type(error).__name__,"message":str(error)}
    finally:
        if decoder:decoder.close()
        if connection:connection.close()
        record["finished"]=datetime.now(timezone.utc).isoformat()
        record["oracle_script"]=witness(Path(__file__))
        write(out/"TEXT-WITNESSES.json",text_witnesses)
        write(out/"GRAPH-WITNESSES.json",graph_witnesses)
        record["complete_text_witnesses"]=witness(out/"TEXT-WITNESSES.json")
        record["complete_graph_witnesses"]=witness(out/"GRAPH-WITNESSES.json")
        write(out/"RESULT.json",record)
    print(json.dumps({"status":record["status"],"result":witness(out/"RESULT.json"),
                      "targets":[{k:v for k,v in t.items() if k in ["bookID","complete_relationships","anchored_occurrences","unique_hydrated_targets","normalized_target_occurrences","complete_source_lines","metadata_content_reads"]} for t in record["targets"]],
                      "error":record.get("error")},ensure_ascii=False))
    return 0 if record["status"].startswith("PASS") else 1

if __name__=="__main__":raise SystemExit(main(Path(sys.argv[1])))
