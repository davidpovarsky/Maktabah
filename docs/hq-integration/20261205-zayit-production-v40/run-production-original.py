import pathlib,subprocess,json,hashlib,time,sqlite3,os,signal,traceback
root=pathlib.Path(__file__).resolve().parent
paths=json.loads((root/"PATHS.json").read_text())
admission=json.loads((root/"ADMISSION.json").read_text())
managed=pathlib.Path(admission["sourceManagedRoot"])
canonical="/Users/m1/validation/otz-final01-corpus-v40-20261203"
profile='(version 1) (allow default) (deny network*) (deny file-write* (subpath "'+str(managed)+'") (subpath "'+canonical+'"))'
command=["/usr/bin/sandbox-exec","-p",profile,str(root/"zayit-service-native"),paths["seforim_db"],paths["lexical_db"],paths["index_dir"],"corpus",str(root/"service.json")]
result={"status":"RUNNING","started":time.time(),"command":command,"scope":"original native Swift repository/C ABI/Rust on full productionv40; not application UI","networkDenied":True,"sourceCorpusWritesDenied":True,"nativeRebuilt":False,"sourceQualificationSHA256":hashlib.sha256((root/"SOURCE-QUALIFICATION.json").read_bytes()).hexdigest(),"sourceSQLiteIdentitiesVerified":0,"sourceSQLiteReferencesVerified":0}
(root/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
try:
 with (root/"runtime.log").open("w") as log:
  child=subprocess.Popen(command,cwd=root,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  result["nativePID"]=child.pid
  (root/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
  try:code=child.wait(timeout=300)
  except subprocess.TimeoutExpired:
   os.killpg(child.pid,signal.SIGTERM)
   try:child.wait(timeout=10)
   except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait()
   result["ownedProcessGroupStopped"]=True;raise
 result["runtimeExitCode"]=code
 report=json.loads((root/"service.json").read_text()) if (root/"service.json").exists() else {}
 result["checks"]=report.get("checks",{})
 result["reportedPassed"]=report.get("passed",False)
 result["pageTotals"]=[{"offset":p["offset"],"hits":len(p["page"]["hits"]),"total":p["page"]["total_hits"]} for p in report.get("pages",[])]
 identities=[]
 with sqlite3.connect(pathlib.Path(paths["seforim_db"]).resolve().as_uri()+"?mode=ro",uri=True) as db:
  db.execute("PRAGMA query_only=ON")
  columns={r[1] for r in db.execute("PRAGMA table_info(book)")}
  lineColumns={r[1] for r in db.execute("PRAGMA table_info(line)")}
  referenceProjection="COALESCE(l.heRef,'')" if "heRef" in lineColumns else "''"
  projection="COALESCE(NULLIF(b.filePath,''),'book:'||b.id)" if "filePath" in columns else "'book:'||b.id"
  for page in report.get("pages",[]):
   for hit in page["page"]["hits"]:
    row=db.execute("SELECT l.bookId,l.lineIndex,"+projection+","+referenceProjection+" FROM line l JOIN book b ON b.id=l.bookId WHERE l.id=?",(hit["line_id"],)).fetchone()
    expected=(hit["book_id"],hit["line_index"],hit["stable_book_key"],hit["reference"])
    if row!=expected:raise AssertionError("Native locator/reference differs from original SQLite row "+str(hit["line_id"]))
    identities.append(hit["line_id"])
 result["sourceSQLiteIdentitiesVerified"]=len(identities)
 result["sourceSQLiteReferencesVerified"]=len(identities)
 result["uniqueSourceIDs"]=len(set(identities))
 def identity(p):
  s=p.stat();return {"bytes":s.st_size,"inode":s.st_ino,"mtimeNS":s.st_mtime_ns,"nlink":s.st_nlink}
 after={str(p.relative_to(managed)):identity(p) for p in managed.rglob("*") if p.is_file()}
 result["sourceManagedMetadataUnchanged"]=after==admission["sourceMetadataBefore"]
 result["ownedIndexNewFiles"]=[str(p.relative_to(pathlib.Path(paths["index_dir"]))) for p in pathlib.Path(paths["index_dir"]).rglob("*") if p.is_file() and str(p.relative_to(pathlib.Path(paths["index_dir"]))) not in {str(pathlib.Path(n).relative_to("Otzaria/Zayit/zayit-search-index")) for n in admission["sourceMetadataBefore"] if n.startswith("Otzaria/Zayit/zayit-search-index/")}]
 result["status"]="PASS" if code==0 and report.get("passed") is True and len(identities)==150 and len(set(identities))==150 and result["sourceManagedMetadataUnchanged"] else "FAILED"
except Exception as error:
 result["status"]="FAILED";result["error"]=str(error);result["traceback"]=traceback.format_exc()
finally:
 result["seconds"]=time.time()-result["started"];result["finished"]=time.time()
 s=os.statvfs(root);result["freeBytes"]=s.f_bavail*s.f_frsize
 (root/"RESULT.json").write_text(json.dumps(result,indent=2,ensure_ascii=False)+"\n")
 print(json.dumps(result,ensure_ascii=False),flush=True)
