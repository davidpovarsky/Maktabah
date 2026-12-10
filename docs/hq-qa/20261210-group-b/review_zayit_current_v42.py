#!/usr/bin/env python3
"""Independent retained current-v42 query/source oracle; never invokes the engine."""
import ast, collections, ctypes, datetime, hashlib, json, pathlib, re, sqlite3, subprocess, sys, unicodedata
ROOT=pathlib.Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
REPO=ROOT/"search-actions"
QA=ROOT/"qa/docs/hq-qa/20261210-group-b"
RAW=ROOT/"native-build/zayit-v42"
REF="fd612841a44b792b2a6b6c94429143d9c8f1f181"
def require(v,label):
    if not v:raise RuntimeError(label)
def sha(b):return hashlib.sha256(b).hexdigest()
def identity(p):
    b=p.read_bytes();return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
def stream_identity(p):
    digest=hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda:f.read(1024*1024),b""):digest.update(chunk)
    return {"path":str(p),"bytes":p.stat().st_size,"sha256":digest.hexdigest()}
def git(p):
    return subprocess.check_output(["git","-C",str(REPO),"show",REF+":"+p],timeout=20)
def stat(p):
    s=p.stat();return {"bytes":s.st_size,"inode":s.st_ino,"device":s.st_dev,"mtime_ns":s.st_mtime_ns,"ctime_ns":s.st_ctime_ns}
def read_json(p):return json.loads(p.read_text())
def source_ids(payload):return [(h["stable_book_key"],h["line_id"]) for h in payload.get("hits",[])]
inputs=read_json(RAW/"SOURCE_INPUTS.json");build=read_json(RAW/"BUILD.json")
index=read_json(RAW/"INDEX-BUILD.json");query=read_json(RAW/"query-01/RESULT.json")
require(identity(RAW/"INDEX-BUILD.json")["sha256"]=="916fda78760a1869b0d89c17e7fd05bf7a6d5479a13adf10954b54304dd027e4","Producer receipt changed")
require(identity(RAW/"query-01/RESULT.json")["sha256"]=="430ac90109e892cebc300cdc6857ac9e025ec93bebd0a42e5da998115e70bafe","Query receipt changed")
require(index["exit_code"]==0 and index["stop_reason"] is None,"Original producer terminal")
require(index["builder_receipt"]==build and build["source_input_sha256"]==identity(RAW/"SOURCE_INPUTS.json")["sha256"],"Producer compiler input closure")
sources=[]
for rec in inputs["inputs"]:
    b=git(rec["path"])
    require(len(b)==rec["bytes"] and sha(b)==rec["sha256"],"Frozen current native source differs "+rec["path"])
    sources.append(rec)
require(len(sources)==19,"Original native input count")
lib=read_json(RAW/"STATICLIB-BUILD.json");consumer=read_json(RAW/"FFI-CONSUMER-BUILD.json")
require(lib["exit_code"]==0 and consumer["exit_code"]==0,"Actual library/consumer build exits")
binaries=[]
for rec in build["binaries"]+lib["files"]:
    actual=stream_identity(pathlib.Path(rec["path"]))
    require(actual["bytes"]==rec["bytes"] and actual["sha256"]==rec["sha256"],"Original compiled binary differs")
    binaries.append(actual)
actual_consumer=stream_identity(RAW/"current-zayit-ffi-consumer")
require(actual_consumer["sha256"]==consumer["binary_sha256"]==query["provenance"]["consumer"]["sha256"],"Executed native consumer")
require(consumer["library_sha256"]==lib["files"][0]["sha256"],"Consumer original static library")
consumer_source=git("Tests/HQ/search/CurrentZayitFFIQueryConsumer.c")
require(sha(consumer_source)==consumer["source_sha256"],"C ABI consumer source")
runner=git("Tests/HQ/search/run_current_zayit_ffi_queries.py")
require(sha(runner)==query["provenance"]["runner"]["sha256"],"Executed query runner")
require(all(s in consumer_source.decode() for s in ["mzayit_engine_create(paths)","mzayit_engine_search(handle, line)","mzayit_engine_destroy(handle)","mzayit_string_free(result)"]),"Original native calls")
metadata=read_json(RAW/"index/zayit-index-metadata.json")
require(metadata==index["index_metadata"]==query["index_metadata"],"Original index/query metadata")
index_records=[]
for rec in index["files"]:
    p=RAW/"index"/rec["path"]
    require(p.is_file() and not p.is_symlink() and p.stat().st_size==rec["bytes"],"Closed index file set/size differs")
    checked=False
    if rec["bytes"]<=65536:
        require(stream_identity(p)["sha256"]==rec["sha256"],"Small metadata digest")
        checked=True
    index_records.append({"path":rec["path"],"bytes":rec["bytes"],"producer_sha256":rec["sha256"],
        "qa_hash_recomputed":checked})
require(sum(r["bytes"] for r in index_records)==index["index_bytes"],"Complete index size sum")
require(metadata["chunks_created"]+metadata["title_documents"]==metadata["index_documents"],"Original count arithmetic")
frames_path=RAW/"query-01/frames.json";frames=read_json(frames_path);by_name={f["name"]:f for f in frames}
require(identity(frames_path)["sha256"]==query["frames_sha256"],"Raw frame digest")
require(query["passed"]==30 and query["failed"]==0 and query["error"] is None and query["consumer_exit"]==0,"Actual original30 results")
require((RAW/"query-01/engine.stderr.log").read_bytes()==b"","Actual native stderr")
require(len(frames)==20 and len(by_name)==20,"Original frame set")
pages=[by_name["page_"+str(i)]["payload"] for i in [0,50,100]]
require([len(p["hits"]) for p in pages]==[50,50,50],"Original pagination lengths")
require(len({x for p in pages for x in source_ids(p)})==150,"Original unique source IDs beyond50")
require(len({p["total_hits"] for p in pages})==1 and pages[0]["total_hits"]==112988,"Original total across pages")
for name in ["warm_identical_query","nikkud_query","unicode_decomposed_query","same_query_after_reopen"]:
    require(source_ids(by_name[name]["payload"])==source_ids(pages[0]),"Retained source IDs changed "+name)
require(by_name["nikkud_query"]["request"]["query"]==by_name["unicode_decomposed_query"]["request"]["query"],"Initial normalization finding changed")
unicode_result=read_json(RAW/"unicode-01/RESULT.json");unicode_frames=read_json(RAW/"unicode-01/frames.json")
require(identity(RAW/"unicode-01/RESULT.json")["sha256"]=="fab8b38b33fc1e0736848d6d7a9902995e0721a462179b7c3b4207b33fb4fd85","Focused Unicode original result")
require(identity(RAW/"unicode-01/frames.json")["sha256"]==unicode_result["frames_sha256"],"Unicode raw frame binding")
require(unicode_result["consumer_sha256"]==actual_consumer["sha256"] and unicode_result["consumer_exit"]==0,"Same original consumer")
unicode_runner=REPO/"Tests/HQ/search/run_current_zayit_unicode.py"
require(stream_identity(unicode_runner)["sha256"]==unicode_result["runner_sha256"],"Focused Unicode original runner")
require((RAW/"unicode-01/stderr.log").read_bytes()==b"","Focused native stderr")
uf={f["name"]:f for f in unicode_frames};names=["canonical_combining_order","noncanonical_combining_order","canonical_presentation_form"]
queries=[uf[n]["request"]["query"] for n in names]
require(len(set(q.encode() for q in queries))==3 and len({unicodedata.normalize("NFD",q) for q in queries})==1,"Independent Unicode identity oracle")
require([uf[n]["payload"]["total_hits"] for n in names]==[112988,112988,1],"Actual canonical-form defect observation")
require(source_ids(uf[names[0]]["payload"])==source_ids(uf[names[1]]["payload"]),"Canonical mark-order control")
require(source_ids(uf[names[0]]["payload"])!=source_ids(uf[names[2]]["payload"]),"Presentation-form failure retained")
locators=read_json(RAW/"query-01/SQL_LOCATORS.json")
all_original_hits=[h for f in frames for h in f["payload"].get("hits",[])]
ids_original={h["line_id"] for h in all_original_hits}
require(len(ids_original)==query["unique_sql_locators"]==len(locators)==287,"Original unique locator universe")
require(ids_original=={int(k) for k in locators},"Original locator coverage")
presentation_hits=uf["canonical_presentation_form"]["payload"]["hits"]
all_ids=ids_original|{h["line_id"] for h in presentation_hits}
db=pathlib.Path(index["source"]["database_path"]);before=stat(db)
require(before==query["provenance"]["database_before"]==query["provenance"]["database_after"],"Actual corpus stat bound to original query")
sidecars_before={suffix:db.with_name(db.name+suffix).exists() for suffix in ["-wal","-shm","-journal"]}
connection=sqlite3.connect("file:"+str(db)+"?mode=ro&immutable=1",uri=True)
connection.execute("PRAGMA query_only=ON")
columns={r[1] for r in connection.execute("PRAGMA table_info(book)")}
path_sql="b.filePath" if "filePath" in columns else "NULL"
placeholders=",".join("?" for _ in all_ids)
sql="SELECT l.id,l.bookId,l.lineIndex,COALESCE(l.heRef,''),b.title,"+path_sql+",b.isBaseBook,b.categoryId FROM line l JOIN book b ON b.id=l.bookId WHERE l.id IN ("+placeholders+")"
records={r[0]:r for r in connection.execute(sql,sorted(all_ids))}
require(set(records)==all_ids,"Independent SQL source records")
for h in all_original_hits+presentation_hits:
    row=records[h["line_id"]];expected=row[5] or "book:"+str(row[1])
    require(h["book_id"]==row[1] and h["line_index"]==row[2] and h["book_title"]==row[4] and h["stable_book_key"]==expected and h["is_base_book"]==bool(row[6]),"Native hit does not match original SQL identity")
    if row[3]:require(h["reference"]==row[3],"Native exact reference mismatch")
for line_id,entry in locators.items():
    row=records[int(line_id)]
    require(entry["sql_identity_match"] and entry["book_id"]==row[1] and entry["line_index"]==row[2]
        and entry["stable_book_key"]==(row[5] or "book:"+str(row[1])),"Original locator witness differs")
for name in ["book_filter","line_filter","multiple_book_filter","base_book_filter","category_tree_filter"]:
    frame=by_name[name];request=frame["request"]["filters"]
    for hit in frame["payload"]["hits"]:
        row=records[hit["line_id"]]
        if request["book_id"] is not None:require(row[1]==request["book_id"],"Single book filter")
        if request["book_ids"]:require(row[1] in request["book_ids"],"Multiple book filter")
        if request["line_ids"]:require(row[0] in request["line_ids"],"Exact line filter")
        if request["base_book_only"]:require(bool(row[6]),"Base book filter")
    if request["category_id"] is not None:
        descendants={r[0] for r in connection.execute("WITH RECURSIVE subtree(id) AS (SELECT id FROM category WHERE id=? UNION SELECT c.id FROM category c JOIN subtree p ON c.parentId=p.id) SELECT id FROM subtree",(request["category_id"],))}
        require(all(records[h["line_id"]][7] in descendants for h in frame["payload"]["hits"]),"Actual category descendants")
decoder_path=QA/"review_v42_study_observation.py";decoder_text=decoder_path.read_text();tree=ast.parse(decoder_text)
node=next(n for n in tree.body if isinstance(n,ast.ClassDef) and n.name=="RawDictionaryDecoder")
decoder_code=ast.get_source_segment(decoder_text,node)
namespace={"ctypes":ctypes,"LIB":pathlib.Path("/usr/lib/x86_64-linux-gnu/libzstd.so.1"),"Counter":collections.Counter,"sha":sha}
exec(compile(decoder_code,str(decoder_path),"exec"),namespace)
decoder=namespace["RawDictionaryDecoder"]([r[0] for r in connection.execute("SELECT dict FROM zstd_dict")])
semantic_ids={h["line_id"] for n in ["quoted_exact_phrase","advanced_proximity"] for h in by_name[n]["payload"]["hits"]}|{h["line_id"] for h in presentation_hits}
content_sql="SELECT id,content FROM line_content WHERE id IN ("+",".join("?" for _ in semantic_ids)+")"
decoded={};text_witnesses=[]
for line_id,value in connection.execute(content_sql,sorted(semantic_ids)):
    text,proof=decoder.text(value)
    decoded[line_id]=text
    text_witnesses.append({"line_id":line_id,"book_id":records[line_id][1],"utf8_bytes":len(text.encode()),"utf8_sha256":sha(text.encode()),**proof})
require(set(decoded)==semantic_ids,"All retained semantic-hit text decoded")
def clean(text):
    for a,b in [("<br>"," "),("<br/>"," "),("<br />"," "),("</p>"," "),("</h1>"," "),("</h2>"," ")]:
        text=text.replace(a,b)
    text=re.sub(r"(?is)<[^>]+>"," ",text)
    for a,b in [("&nbsp;"," "),("&quot;",'"'),("&#39;","'"),("&lt;","<"),("&gt;",">"),("&amp;","&")]:
        text=text.replace(a,b)
    return " ".join(text.split())
def normalized(text):
    out=[]
    finals=dict(zip("ךםןףץ","כמנפצ"))
    for ch in clean(text):
        n=ord(ch)
        if 0x0591<=n<=0x05AF or 0x05B0<=n<=0x05BD or n in [0x05C1,0x05C2,0x05C7,0x05F3,0x05F4]:continue
        out.append(" " if n==0x05BE else finals.get(ch,ch))
    return "".join(out).strip()
def tokens(text):
    return re.findall(r"[^\W_]+",normalized(text).lower(),flags=re.UNICODE)
phrase_witnesses=[]
for hit in by_name["quoted_exact_phrase"]["payload"]["hits"]:
    ts=tokens(decoded[hit["line_id"]]);positions=[i for i in range(len(ts)-1) if ts[i:i+2]==["בראשית","ברא"]]
    require(bool(positions),"Exact quoted phrase absent in independently decoded source tokens")
    phrase_witnesses.append({"line_id":hit["line_id"],"adjacent_token_positions":positions,"token_count":len(ts)})
flex_witnesses=[]
for hit in by_name["advanced_proximity"]["payload"]["hits"]:
    ts=tokens(decoded[hit["line_id"]]);a=[i for i,t in enumerate(ts) if t=="בראשית"];b=[i for i,t in enumerate(ts) if t=="ברא"]
    flex_witnesses.append({"line_id":hit["line_id"],"contains_both_literal_base_tokens":bool(a and b),
        "minimum_literal_token_separation":min((abs(x-y) for x in a for y in b),default=None),"token_count":len(ts)})
decoder_counts=dict(decoder.counts);dictionary_records=decoder.records;decoder.close();connection.close()
require(stat(db)==before,"Independent query mutated corpus")
sidecars_after={suffix:db.with_name(db.name+suffix).exists() for suffix in sidecars_before}
require(sidecars_before==sidecars_after,"Independent source inspection created sidecars")
observer=json.loads(sys.argv[1]);require(observer["id"]=="job_1d40f77cef3e" and observer["status"]=="succeeded" and observer["exit_code"]==0,"Original producer job")
report={
    "schema":1,"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "status":"VERIFIED_CURRENT_NATIVE_OBSERVATIONS_WITH_CONFIRMED_UNICODE_DEFECT",
    "reviewed_source":REF,"original_producer_source":inputs["base_ref"],
    "source_inputs":identity(RAW/"SOURCE_INPUTS.json"),"all19_current_native_inputs_exact":sources,
    "original_producer_job":observer,"producer_receipt":identity(RAW/"INDEX-BUILD.json"),
    "producer_summary":{"books":metadata["books_indexed"],"lines_indexed":metadata["lines_indexed"],"documents":metadata["index_documents"],
        "title_documents":metadata["title_documents"],"chunks_created":metadata["chunks_created"],"duration_seconds":index["duration_seconds"]},
    "original_binaries_verified":binaries+[actual_consumer],
    "index_file_custody":{"file_count":len(index_records),"bytes":index["index_bytes"],"files":index_records,
        "large_segment_hashes_recomputed":False,"large_hash_provenance":"Original closed producer receipt; QA checked set/size and small metadata only"},
    "original_query":{"result":identity(RAW/"query-01/RESULT.json"),"frames":identity(frames_path),
        "actual_checks":30,"actual_failed_checks":0,"raw_frames":20,"pagination_unique_first150":True,
        "total_hits":112988,"native_stderr_bytes":0,"original_SQL_locators":287},
    "independent_sql":{"current_original_locators_verified":287,"presentation_probe_extra_locators":len(all_ids-ids_original),
        "all_returned_frames_match_actual_SQL_source":True,"filters_checked":["single_book","multiple_books","line","base_book","category_descendants"],
        "database_before":before,"database_after":stat(db),"sidecars_before":sidecars_before,"sidecars_after":sidecars_after,
        "full_database_sha256_repeated":False},
    "independent_text":{"decoder_source":identity(decoder_path),"decoder_class_sha256":sha(decoder_code.encode()),
        "dictionary_records":dictionary_records,"decoder_counts":decoder_counts,"unique_lines":len(text_witnesses),"witnesses":text_witnesses,
        "exact_phrase_hits":len(phrase_witnesses),"all50_phrase_hits_have_adjacent_original_tokens":True,
        "phrase_witnesses":phrase_witnesses,"flexible_mode_observations":flex_witnesses,
        "flexible_scope":"Original public Exact/Flexible mode (near0/5), not a numeric word-distance contract; base-token positions are observations only"},
    "unicode":{"initial_NFD_and_nikkud_requests_identical":True,
        "initial_check_scope":"Repeated original query; not distinct Unicode-form coverage",
        "focused_result":identity(RAW/"unicode-01/RESULT.json"),"focused_frames":identity(RAW/"unicode-01/frames.json"),
        "focused_runner":identity(unicode_runner),"unequal_UTF8_forms_have_identical_NFD":True,
        "observed_totals":[112988,112988,1],"mark_order_control":"PASS",
        "canonical_presentation_form":"CONFIRMED_FAIL_U_FB31","original_failure_preserved":True},
    "product_runs_by_this_review":0,"new_index_builds":0,
    "remaining_limits":["Current Unicode canonical-presentation defect needs source-owned repair and affected qualification",
        "5795 source lines excluded from indexed line count still require original decoder/cleanup reconciliation",
        "Packaging, authenticated current manifests, native installed-package admission and Apple app/UI acceptance remain separate",
        "Raw producer receipts identify command/binaries/locked sources; no retrospective compiler-executable hash is asserted",
        "No physical-device, UI, semantic source navigation, concurrency or long-soak acceptance inferred",
        "This source oracle reads retained outputs only; no engine query or duplicate product suite was executed"]}
out=(json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
p=QA/"ZAYIT-V42-INDEPENDENT-REVIEW.json";p.write_bytes(out)
print(json.dumps({"path":str(p),"bytes":len(out),"sha256":sha(out),"status":report["status"],
    "actual_source_locators":287,"decoded_semantic_lines":len(text_witnesses),"phrase_hits_verified":len(phrase_witnesses),
    "flex_literal_both_count":sum(x["contains_both_literal_base_tokens"] for x in flex_witnesses),
    "unicode_totals":[112988,112988,1]}))
