from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,stat,subprocess,sys,time,traceback,types
ROOT=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
BASE=Path("/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01")
OUT=BASE/"warm-source-preparation09"
SPEC=Path(sys.argv[1]);SPEC_SHA=sys.argv[2]
assert hashlib.sha256(SPEC.read_bytes()).hexdigest()==SPEC_SHA
spec=json.loads(SPEC.read_bytes())
REVIEW=Path(spec["reviewPath"]);REVIEW_SHA=spec["reviewSHA256"];SOURCE=spec["sourceSHA"]
OLD="cfd745723ca6ed532b6c7b39e01c34c922bb42e1"
BRANCH="otz/resume-native-"+SOURCE[:8]+"-e4c21e0a"
SOURCE_PHASE_GROWTH=256*1024**2
assert spec["sourcePhaseGrowthBytes"]==SOURCE_PHASE_GROWTH and spec["originalInputCount"]==115
assert len(SOURCE)==40 and all(c in "0123456789abcdef" for c in SOURCE)
TRACKED=["Maktabah.xcodeproj/project.pbxproj","Source/PrivacyInfo.xcprivacy"]
GENERATED=TRACKED+[".xcode.env",".xcode.env.local","GoogleService-Info.plist","Maktabah.xcworkspace/contents.xcworkspacedata","Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved","Podfile.lock","app.json","babel.config.js","metro.config.js","node_modules","package.json"]
OUTPUTS=["Scripts/CI/final-integration-source.inputs.json","Scripts/CI/hq-stage2-focused-apple.inputs.json","Scripts/CI/hq-stage2-otzaria-test-additions.json","Scripts/CI/reader-full-v32-ui-observation.inputs.json","Scripts/CI/reader-full-v40-ui-observation.inputs.json","Tests/HQ/system-integration/release/phase-source/r5-prepared.json"]
MANIFEST="Scripts/CI/final-integration-source.inputs.json"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(p):
 with p.open("rb") as f:return hashlib.file_digest(f,"sha256").hexdigest()
def save(n,x):(OUT/n).write_text(json.dumps(x,sort_keys=True,indent=2)+"\n")
def git(*a):return subprocess.check_output(["git","-c","gc.auto=0",*a],cwd=ROOT,env={**os.environ,"GIT_ATTR_NOSYSTEM":"1"},timeout=120)
def original_command(argv,label,env=None):
 with (OUT/label).open("xb") as log:
  p=subprocess.Popen(argv,cwd=ROOT,env=env or {**os.environ,"GIT_ATTR_NOSYSTEM":"1","PYTHONDONTWRITEBYTECODE":"1"},stdout=log,stderr=subprocess.STDOUT)
  record["child_pid"]=p.pid;storage.atomic(lease,record);result=p.wait()
 record["child_pid"]=None;storage.atomic(lease,record)
 assert result==0,label+" failed"
def identity(p):
 s=p.lstat()
 return {"device":s.st_dev,"inode":s.st_ino,"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"gid":s.st_gid,"bytes":s.st_size,"mtime_ns":s.st_mtime_ns,"symlink":os.readlink(p) if p.is_symlink() else None,"sha256":None if p.is_symlink() else digest(p)}
OUT.mkdir(exist_ok=False)
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(ROOT),project="Maktabah / Otzaria",profile="otz-original-warm-source-preparation09-e4c21e0a",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a")
lease=None;rc=1;record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"preparing","started":now(),"estimate_incremental_bytes":SOURCE_PHASE_GROWTH,"phase":"original-source-only-preparation","source":SOURCE,"future_compiler_forecast_bytes":10*1024**3,"native_build_admitted":False,"runtime_accepted":False}
try:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 peers=storage.leases();free=shutil.disk_usage(ROOT).free
 required=SOURCE_PHASE_GROWTH+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
 ps=subprocess.check_output(["/bin/ps","-axo","pid,ppid,command"]).decode()
 process_hits=[line for line in ps.splitlines()[1:] if str(ROOT) in line and str(os.getpid())!=line.split(None,1)[0]]
 save("ADMISSION.json",{"at":now(),"free_bytes":free,"required_bytes":required,"peers":peers,"current_source_only_bytes":SOURCE_PHASE_GROWTH,"os_margin_bytes":4*1024**3,"future_compiler_forecast_bytes":10*1024**3,"future_compiler_admitted":False,"process_references":process_hits,"original_contract":"Source-only custody/fetch/metadata uses measured256MiB +4GiB OS +actual peers. Original resolver5GiB and warm compiler10GiB are separate future phases and are not admitted here."})
 assert free>=required and not process_hits and not any(x.get("workspace")==str(ROOT) for x in peers)
 assert git("rev-parse","HEAD").decode().strip()==OLD
 closed=json.loads((BASE.parent/"runtime-execution/hq-debug-app-e4c21e0a-09/SUPERVISOR-RESULT.json").read_bytes())
 assert closed["state"]=="finished" and closed["child_still_alive"] is False and closed["exit_code"]==1
 assert digest(REVIEW)==REVIEW_SHA and json.loads(REVIEW.read_bytes())["application_source_sha"]==SOURCE
 assert set(git("status","--porcelain=v1","--untracked-files=all").decode().splitlines())=={" M "+p for p in TRACKED}|{"?? "+p for p in GENERATED if p not in TRACKED}|{" M Vendor/HanlinSDK"}
 lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists()
 record["state"]="running";storage.atomic(lease,record);save("START.json",record)
 old=ROOT/"build/hq-stage2";pods=ROOT/"Pods";dd=ROOT/"build/DerivedData"
 pkg=ROOT/"build/SourcePackages/checkouts/TorahInspectorKit"
 assert all(p.is_dir() and not p.is_symlink() and p.resolve()==p for p in [old,pods,dd,pkg])
 assert (old.stat().st_ino,pods.stat().st_ino,dd.stat().st_ino,pkg.stat().st_ino)==(32222332,32347665,29752340,32517561)
 assert digest(dd/".storage-keep")=="377cbe6a4f780c9ae480962c27048702aa2576c9f3bd31866fe4a056cb087e43"
 assert digest(ROOT/".storage-pin")=="c7961a346bec7ac9fe9694d7c49f3823b69c873ec3898bdc10760daf10522526"
 old_raw=(old/"result.json").read_bytes();report=json.loads(old_raw)
 assert hashlib.sha256(old_raw).hexdigest()=="820e3f35cfa25e71b4a0da58833e43ee9b4b8cf4f3ec8b76a7736d4b8ac0bc3f" and report["status"]=="FAILED" and report["checkout_sha"]==OLD
 for p,label in [(old,"HQ"),(pods,"Pods"),(pkg,"Resolved-TorahInspectorKit")]:
  q=subprocess.run(["/usr/sbin/lsof","-nP","+D",str(p)],capture_output=True,text=True,timeout=40)
  save(label+"-OPEN-HANDLES.json",{"exit_code":q.returncode,"stdout":q.stdout,"stderr":q.stderr})
  assert q.returncode==1 and not q.stdout and not q.stderr
 config=json.loads((ROOT/"Scripts/CI/hq-stage2-focused-apple.inputs.json").read_bytes())
 sys.path.insert(0,str(ROOT/"Scripts/CI"))
 gate=runpy.run_path(str(ROOT/"Scripts/CI/final_integration_source.py"));gate["prepared_native_host_source"]=(config,report)
 authenticated=runpy.run_path(str(ROOT/"Scripts/CI/reviewed_composed_notebook_vendor.py"))["application_host_status"](ROOT,gate)
 assert authenticated==" M Vendor/HanlinSDK\0"
 save("ORIGINAL-GENERATED-INPUT-AUTHENTICATION.json",{"status":"ORIGINAL_CURRENT_GENERATED_INPUTS_AUTHENTICATED_ONLY","source":OLD,"original_result_sha256":digest(old/"result.json"),"original_host_status":authenticated,"failed_app_result_preserved":True,"native_or_UI_acceptance":False})
 def package_git(*args):
  return subprocess.check_output(["git","-c","gc.auto=0",*args],cwd=pkg,timeout=30)
 assert package_git("rev-parse","HEAD").decode().strip()=="fc4b0aca347e6ad9f9172231b3f06d0fba184fea"
 assert package_git("status","--porcelain=v1","--untracked-files=all")==b""
 def package_inventory(directory):
  values=[]
  for path in sorted(directory.rglob("*")):
   st=path.lstat()
   row={"path":path.relative_to(directory).as_posix(),"device":st.st_dev,"inode":st.st_ino,"mode":stat.S_IMODE(st.st_mode),"uid":st.st_uid,"gid":st.st_gid,"bytes":st.st_size,"mtime_ns":st.st_mtime_ns}
   if path.is_symlink():row["symlink"]=os.readlink(path)
   elif path.is_file():row["sha256"]=digest(path)
   else:assert path.is_dir(),"Unexpected original package node"
   values.append(row)
  return values
 package_rows=package_inventory(pkg)
 save("RESOLVED-PACKAGE-CUSTODY.json",{"source":OLD,"revision":"fc4b0aca347e6ad9f9172231b3f06d0fba184fea","root_inode":pkg.stat().st_ino,"inventory":package_rows,"action":"Preserve complete clean resolver-owned checkout by same-filesystem rename; next original extractor/resolver generates fresh canonical seed and pin with all original equality checks unchanged."})
 rows=[{"path":name,"tracked":name in TRACKED,**identity(ROOT/name)} for name in GENERATED]
 physical={"resolved_package_inode":pkg.stat().st_ino,"derived_keep_sha256":digest(dd/".storage-keep"),"derived_data_path":str(dd),"derived_data_inode":dd.stat().st_ino,"pods_inode":pods.stat().st_ino,"hq_inode":old.stat().st_ino,"source_pin_sha256":digest(ROOT/".storage-pin"),"acceptance":"None. Original failed cache retained for Xcode's normal validity checks only."}
 save("CUSTODY-PLAN.json",{"source":OLD,"package_custody":"resolved-TorahInspectorKit-fc4b0aca","generated_outputs":rows,"old_hq_target":str(OUT/"failed-original-hq-e4-09"),"old_pods_target":str(OUT/"failed-original-Pods-e4-09"),"old_result_sha256":digest(old/"result.json"),"physical":physical,"no_source_discarded":True})
 for row in rows:
  p=ROOT/row["path"];q=OUT/"generated-inputs"/row["path"];q.parent.mkdir(parents=True,exist_ok=True);p.rename(q)
  assert identity(q)=={k:v for k,v in row.items() if k not in ["path","tracked"]}
 pkg.rename(OUT/"resolved-TorahInspectorKit-fc4b0aca")
 assert (OUT/"resolved-TorahInspectorKit-fc4b0aca").stat().st_ino==physical["resolved_package_inode"]
 assert package_inventory(OUT/"resolved-TorahInspectorKit-fc4b0aca")==package_rows
 pods.rename(OUT/"failed-original-Pods-e4-09");old.rename(OUT/"failed-original-hq-e4-09")
 original_command(["git","restore","--source="+OLD,"--worktree","--",*TRACKED],"restore-original-canonical-inputs.log")
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 assert dd.stat().st_ino==physical["derived_data_inode"] and (OUT/"failed-original-Pods-e4-09").stat().st_ino==physical["pods_inode"] and (OUT/"failed-original-hq-e4-09").stat().st_ino==physical["hq_inode"]
 assert digest(OUT/"failed-original-hq-e4-09/result.json")==hashlib.sha256(old_raw).hexdigest() and digest(ROOT/".storage-pin")==physical["source_pin_sha256"]
 assert digest(dd/".storage-keep")==physical["derived_keep_sha256"]
 save("CUSTODY-READY.json",{"status":"FAILED_ORIGINAL_OUTPUTS_PRESERVED_WITH_SAME_INODES","generated_files":len(rows),"old_result_sha256":hashlib.sha256(old_raw).hexdigest(),"physical":physical,"new_source_not_yet_prepared":True})
 original_command(["git","fetch","--no-tags","origin",SOURCE],"fetch-final-frozen-source.log")
 assert git("rev-parse",SOURCE+"^{commit}").decode().strip()==SOURCE
 assert git("rev-parse",OLD+":Vendor/HanlinSDK")==git("rev-parse",SOURCE+":Vendor/HanlinSDK")
 original_command(["git","switch","-c",BRANCH,SOURCE],"switch-final-frozen-source.log")
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 assert digest(ROOT/MANIFEST)==json.loads(REVIEW.read_bytes())["previous_manifest_sha256"]
 # Deliver the one authentic ignored original evidence payload; do not edit any case or manifest.
 delivery=Path("/Users/m1/builds/otz-study-original-provider-derivation-e4c21e0a/compressed-input-delivery01")
 delivery_receipts={"CUSTODY.json":"dd54018aa3f7028d02ff8c81c591f93388c72a590d9853f97983cc0ce21f27ea","ADMISSION.json":"f71b86f2c3f6df54a66067b8a3f9644927043370144d013dde409aa6350be986","LEASE-CLOSED.json":"4adf578e557f8b44481b1487cc56f1d37ef465e42bae7f14016c3e2838850ec5"}
 evidence_out=OUT/"original-provider-evidence-delivery";evidence_out.mkdir()
 for name,expected in delivery_receipts.items():
  assert digest(delivery/name)==expected
  (evidence_out/name).write_bytes((delivery/name).read_bytes())
 custody=json.loads((delivery/"CUSTODY.json").read_bytes())
 closed_delivery=json.loads((delivery/"LEASE-CLOSED.json").read_bytes())
 assert closed_delivery["state"]=="finished" and closed_delivery["exit_code"]==0 and closed_delivery["child_pid"] is None and closed_delivery["estimate_incremental_bytes"]==0
 assert custody["actualDerivationSource"]=="8e7f12845a3880c773a8245988d43c6ad681f9c8" and custody["actualDerivationResultSHA256"]=="5dfe6ac9ceebefe3d5972c1eae4f514600c4446380572ff87a69b1cb5bd513bb"
 relative="Tests/HQ/study-layout/original-provider-pack-46ff/source-inputs/otzaria-official-miniTest10.db.zst"
 partial_relative="Tests/HQ/study-layout/original-provider-pack-46ff/source-inputs/partial-original-provider-cases-extended-native.json"
 assert custody["intendedConsumerRelativePath"]==relative
 partial=ROOT/partial_relative;destination=ROOT/relative;origin=delivery/"otzaria-official-miniTest10.db.zst"
 assert partial.is_file() and not partial.is_symlink() and partial.resolve()==partial and digest(partial)=="16dd91e196e44a39420978b580c0e375ec14a51acc6966c1ced385aad4f0824d"
 assert not destination.exists() and not destination.is_symlink() and destination.parent.resolve()==destination.parent
 assert origin.is_file() and not origin.is_symlink() and origin.resolve()==origin and origin.stat().st_size==7774478
 assert digest(origin)=="e9e6dedd2ceaadbe46234612c359e5bd8add00c348be8eaeba85cf029fa5c4d3"
 expected_stat=custody["delivered"]["stat"];observed_stat=origin.stat()
 assert observed_stat.st_dev==expected_stat["dev"] and observed_stat.st_ino==expected_stat["inode"] and observed_stat.st_mtime_ns==expected_stat["mtime_ns"] and observed_stat.st_mode==expected_stat["mode"]
 original_partial=json.loads(partial.read_bytes())
 evidence_rows=[item for case in original_partial["cases"] for item in case["evidence"] if item["relativePath"]==origin.name]
 assert evidence_rows and all(item=={"relativePath":origin.name,"bytes":7774478,"sha256":"e9e6dedd2ceaadbe46234612c359e5bd8add00c348be8eaeba85cf029fa5c4d3"} for item in evidence_rows)
 ignored=subprocess.run(["git","check-ignore","-v","--",relative],cwd=ROOT,capture_output=True,text=True)
 assert ignored.returncode==0 and "*.db.zst" in ignored.stdout and not ignored.stderr
 attributes=git("check-attr","text","--",relative).decode()
 assert attributes==relative+": text: unset\n"
 with origin.open("rb") as input_file,destination.open("xb") as output_file:shutil.copyfileobj(input_file,output_file,1024*1024)
 assert destination.stat().st_size==7774478 and digest(destination)==digest(origin) and not destination.is_symlink()
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 save("ORIGINAL-PROVIDER-EVIDENCE-INSTALLED.json",{"source":SOURCE,"path":relative,"bytes":7774478,"sha256":digest(destination),"source_receipts":delivery_receipts,"original_partial_sha256":digest(partial),"ignore_observation":ignored.stdout,"attributes":attributes,"created_exclusively":True,"source_status_unchanged":True,"no_case_manifest_or_producer_edit":True,"native_or_UI_acceptance":False})
 original_command([sys.executable,"-B","Scripts/CI/study-layout-source-oracle.py","audit-original-pack","--root",str(ROOT),"--partial",str(partial)],"original-provider-input-readiness.log")

 assert digest(ROOT/"Scripts/CI/reviewed_selected15_vendor.py")==spec["declarationSHA256"]
 assert digest(ROOT/"Scripts/CI/prepare-system-phase-source.py")=="a3c915da3018aff281fb30c1cd3df3737f0ffdcdd0ba49de326c681af340c821"
 sys.path.insert(0,str(ROOT/"Scripts/CI"))
 original_gate=runpy.run_path(str(ROOT/"Scripts/CI/final_integration_source.py"))
 original_preparer=runpy.run_path(str(ROOT/"Scripts/CI/prepare-system-phase-source.py"))
 review=json.loads(REVIEW.read_bytes())
 transition=original_gate["application_vendor_transition"](ROOT,SOURCE,review["reviewed_vendor_source"])
 assert transition is not None
 provenance=list(original_preparer["VENDOR_PROVENANCE"])
 provenance += [name for name in transition["profile_input_paths"] if name not in provenance]
 save("ORIGINAL-PROVENANCE-PREFLIGHT.json",{"source":SOURCE,"review_sha256":REVIEW_SHA,"original_preparer_sha256":digest(ROOT/"Scripts/CI/prepare-system-phase-source.py"),"declared_module_sha256":digest(ROOT/"Scripts/CI/reviewed_selected15_vendor.py"),"reviewed_count":len(review["profile_input_additions"]),"original_count":len(provenance),"equal":review["profile_input_additions"]==provenance,"original_inputs":provenance})
 assert review["profile_input_additions"]==provenance and len(provenance)==115
 record.update(phase="original-final-source-preparer",source=SOURCE);storage.atomic(lease,record)
 original_command([sys.executable,"-B","Scripts/CI/prepare-system-phase-source.py","--root",str(ROOT),"--review",str(REVIEW),"--review-sha256",REVIEW_SHA],"original-source-preparer.log")
 assert set(git("status","--porcelain=v1","--untracked-files=all").decode().splitlines())=={" M "+p for p in OUTPUTS}|{" M Vendor/HanlinSDK"}
 save("PREPARER-OUTPUTS.json",{"source":SOURCE,"review_sha256":REVIEW_SHA,"files":{p:{"bytes":(ROOT/p).stat().st_size,"sha256":digest(ROOT/p)} for p in OUTPUTS},"native_build_accepted":False})
 original_command(["git","add","--sparse","--",*OUTPUTS],"stage-prepared-source-metadata.log")
 original_command(["git","commit","-m","Bind final "+SOURCE[:8]+" continuation to original full application source gates [skip ci]"],"commit-prepared-source-metadata.log")
 head=git("rev-parse","HEAD").decode().strip()
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 record.update(phase="original-full-source-verifier",checkout_sha=head,manifest_sha256=digest(ROOT/MANIFEST));storage.atomic(lease,record)
 verify_code="from pathlib import Path;import json,runpy,sys;root=Path("+repr(str(ROOT))+");sys.path.insert(0,str(root/'Scripts/CI'));v=runpy.run_path(str(root/'Scripts/CI/final_integration_source.py'))['verify'](root,"+repr(MANIFEST)+","+repr(digest(ROOT/MANIFEST))+");Path("+repr(str(OUT/"original-full-source-result.json"))+").write_text(json.dumps(v,sort_keys=True,indent=2)+'\\n')"
 original_command([sys.executable,"-B","-c",verify_code],"original-full-source-verifier.log")
 assert git("rev-parse","HEAD").decode().strip()==head and git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 original_command(["git","push","origin","HEAD:refs/heads/"+BRANCH],"publish-prepared-source.log")
 remote=git("ls-remote","origin","refs/heads/"+BRANCH).decode().split()[0];assert remote==head
 record.update(status="ORIGINAL_FINAL_SOURCE_PREPARER_AND_FULL_VERIFIER_PASS",prepared_checkout_sha=head,remote_verified=head,source_result_sha256=digest(OUT/"original-full-source-result.json"),source_status=" M Vendor/HanlinSDK\n",custody_complete=True,native_build_admitted=False)
 rc=0
except BaseException as e:
 traceback.print_exc();record.update(status="FAILED",error=type(e).__name__+": "+str(e));save("FAILURE.json",{"at":now(),"error":record["error"],"custody_preserved":True})
finally:
 record.update(state="finished",finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0,free_after=shutil.disk_usage(ROOT).free)
 if lease:storage.atomic(lease,record)
 save("RESULT.json",record);lock.close();print(json.dumps(record),flush=True)
raise SystemExit(rc)