from pathlib import Path
import json,sqlite3,subprocess,hashlib,datetime
b=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a');w=b/'search-actions';q=b/'qa/docs/hq-qa/20261210-group-b';ref='fd612841a44b792b2a6b6c94429143d9c8f1f181';g=['git','-c','gc.auto=0','-c','maintenance.auto=false']
def show(p):return subprocess.check_output(g+['show',ref+':'+p],cwd=w)
def sha(z):return hashlib.sha256(z).hexdigest()
def entry(p):
 z=show(p);return {'path':p,'bytes':len(z),'sha256':sha(z)}
prefix='docs/hq-search/20261210-v42-source-binding/'
o=json.loads(show(prefix+'DATA_READONLY_ORIGINAL.json'));f=json.loads(show(prefix+'DATA_READONLY_FOLLOWUP.json'))
checks={x['name']:x for x in o['checks']+f['checks']}
assert checks['count_book']['rows']==[[8300]]
assert checks['count_line']['rows']==checks['count_line_content']['rows']==[[8002738]]
assert checks['line_identity_gaps']['rows']==checks['line_content_identity_gaps']['rows']==[[0]]
dbpath=b/'datasets/v42-20261206004418/seforim-schema7.db'
def stat():
 s=dbpath.stat();return {'device':s.st_dev,'inode':s.st_ino,'size':s.st_size,'mtime_ns':s.st_mtime_ns,'ctime_ns':s.st_ctime_ns}
before=stat();db=sqlite3.connect(dbpath.as_uri()+'?mode=ro&immutable=1',uri=True)
rows=db.execute("SELECT name,sql FROM sqlite_master WHERE type='table' AND name IN ('line','line_content') ORDER BY name").fetchall();db.close();after=stat();assert before==after and len(rows)==2
for name,sql in rows:
 assert 'PRIMARY KEY' in sql.upper() and 'id' in sql
p=b/'native-build/zayit-v42/INDEX-BUILD.json';raw=p.read_bytes();index=json.loads(raw);assert index['exit_code']==0 and index['index_metadata']['books_indexed']==8300 and index['index_metadata']['lines_indexed']==7996943
builder=show('Vendor/ZayitSearchPort/Rust/src/bin/zayit_index_builder.rs').decode();decoder=show('Vendor/ZayitSearchPort/Rust/src/line_decoder.rs').decode()
assert 'rows.collect::<rusqlite::Result<Vec<_>>>()' in builder
assert 'let (line_id, line_index, raw_content) = row?;' in builder
assert 'if chunks.is_empty() {\n                continue;\n            }' in builder
assert 'lines_indexed += 1;' in builder
assert 'JOIN line_content lc ON lc.id=l.id WHERE l.bookId=?1 ORDER BY l.lineIndex' in decoder
start=builder.index('        for row in rows {');end=builder.index('        eprintln!(',builder.index('            lines_indexed += 1;',start))
assert builder[start:end].count('continue;')==1
manifest=show(prefix+'v42-seforim-schema7.db.zst.manifest.json');mj=json.loads(manifest)
obj={'schema':1,'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'reviewer':'independent QA /root/performance_native_qa','source':ref,'status':'SUPPORTED_COUNT_INFERENCE_NOT_ROW_IDENTITY_ENUMERATION','source_files':[entry('Vendor/ZayitSearchPort/Rust/src/bin/zayit_index_builder.rs'),entry('Vendor/ZayitSearchPort/Rust/src/line_decoder.rs')],'producer_receipt':{'bytes':len(raw),'sha256':sha(raw)},'original_data_receipts':[entry(prefix+'DATA_READONLY_ORIGINAL.json'),entry(prefix+'DATA_READONLY_FOLLOWUP.json')],'retained_original_status':o['status'],'retained_followup_status':f['status'],'original_relevant_completed_checks':[checks[k] for k in ['count_book','count_line','count_line_content','line_identity_gaps','line_content_identity_gaps']],'independent_schema_observation':{'database_before':before,'database_after':after,'sqlite_master_rows':rows,'source_mutated':False,'full_table_scans':0},'inference':{'source_lines':8002738,'indexed_lines':7996943,'cleaned_empty_lines':8002738-7996943,'reasoning':['Actual book table count and original successful producer book count are both8300; load_books uses every original row with errors propagated.','Actual line IDs and content IDs are unique primary keys; equal table counts plus zero content-to-line orphans establish a one-to-one content join. Zero line-to-book orphans means every line belongs to one processed book.','The exact original source loop propagates row, decoder and writer errors. Only the empty-chunk branch omits incrementing lines_indexed. Successful terminal output excludes an earlier unreported decode/row/write abort.','Original split_plain_text_chunks returns an empty vector exactly for an empty cleaned string. Therefore the count difference5795 follows as cleaned-empty source rows.'],'qualification':'This is a control-flow inference joined to original actual counts and source bytes. It does not enumerate which5795 rows, prove intended cleaning semantics for every row, count presentation-form source tokens or replace owner bounded coverage-counter results.'},'new_product_runs':0,'new_index_builds':0,'new_decode_counter_runs':0,'metadata_semantics_question':{'status':'REFERRED_TO_SEARCH_OWNER_BEFORE_PACKAGE_FREEZE','field':'database_compressed_asset_sha256','recorded_value':index['index_metadata']['database_compressed_asset_sha256'],'manifest_bytes_sha256':sha(manifest),'actual_compressed_archive_sha256':mj['sha256'],'actual_database_sha256':index['source']['database_sha256'],'scope':'The recorded field equals the manifest bytes digest, whereas the manifest archive sha256 differs. Consumer contract meaning must be resolved by owner before packaging; this observation does not rewrite original metadata or require content-index replay.'}}
assert obj['inference']['cleaned_empty_lines']==5795
p=q/'ZAYIT-V42-COVERAGE-INFERENCE.json';assert not p.exists();p.write_text(json.dumps(obj,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
print(json.dumps({'path':str(p),'bytes':p.stat().st_size,'sha256':sha(p.read_bytes()),'schema_rows':rows,'inferred_cleaned_empty_lines':5795},ensure_ascii=False))
