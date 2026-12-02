import pathlib,subprocess,json,hashlib,datetime,time,os,fcntl,shutil,traceback,signal
root=pathlib.Path("/Users/m1/builds/pro02-torah-20261202");repo=root/"MaktabahProducer";scratch=root/".build-maktabah-producer";prefix="original-producer-native-r1";out=root/prefix
expected="74bf3a11499bcc64037c62278aac3e4e065cef94"
files=[{"path":"Source/Otzaria/Storage/ITorahSharedContainer.swift","bytes":85058,"sha256":"3afd1c1059c242aa487563662b5dd33a25bc45d2cc332aa5f3cbbbad2ca59237"},{"path":"Source/Otzaria/DataProfiles/OtzariaDataProfile.swift","bytes":3950,"sha256":"3ac83a1f548b6ffb5a9a3a42f50cd25780c3162c077a5731ded94154e50f0348"},{"path":"Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift","bytes":2720,"sha256":"b2dcb938d724eb01619e95d14a915f55de069da4b09ac007c15da92ecdd6d84d"},{"path":"Source/Otzaria/DataProfiles/OtzariaArtifactStorage.swift","bytes":1897,"sha256":"115fe42f62dab2da50b649307a260a0f93fd34187d8fabdc2b6531c57a22ce53"},{"path":"Vendor/OtzariaDataProfileTests/AppConfigShim.swift","bytes":265,"sha256":"65799df704dfec77c52ade8fd69df531750161ec7ec6bc5eb489b3c8a0d8c506"},{"path":"Tests/HQ/otz-pro02-library-20261201/migration-publication/MigrationPublicationControls.swift","bytes":14803,"sha256":"6fd3ad61ee784e0d1182c495890740b860aab0fc7ab59bb6a6da14475ccb62ad"},{"path":"Tests/HQ/otz-pro02-producer-20261202/ZayitPublicationControls.swift","bytes":12903,"sha256":"20383c5575e7a56ac6c775ae9e901ec1c4f475c4cf81a1eb5a5c3d3409ac0732"}]
cases=["installer_bridge_publishes_exact_pair","installer_record_requires_original_installer_authority","interrupted_installer_restores_exact_previous_pair"]
record={"source_sha":expected,"source_tree":"f4c4e3cbbd703ede511b42c43e3b680f2b0c6223","started":datetime.datetime.now(datetime.timezone.utc).isoformat(),"expected_cases":cases,"phases":[],"scope":"Three NEW constructed original Zayit publication-journal controls on native Apple Swift. Whole original storage source and original profile/fixture support; original fixture helper loses only @main in compiler input. No actual crash, real corpus/index engine, simultaneous readers, full distribution/App, device, or DB+index joint-generation proof."}
code=1;lock=None;active=repo/".storage-active";owned=False;before=None
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(b):return hashlib.sha256(b).hexdigest()
def g(*a):
 r=subprocess.run(["git","-C",str(repo),*a],capture_output=True,text=True,timeout=30);assert r.returncode==0,r.stderr;return r.stdout.strip()
def processes():return [s[:500] for s in subprocess.check_output(["ps","-axo","pid,ppid,etime,comm"],text=True).splitlines() if any(x in s for x in ["xcodebuild","swift-frontend","swift-test","swift-build","clang","rustc","cargo"])]
def size():return int(subprocess.check_output(["du","-sk",str(scratch)],text=True).split()[0])*1024 if scratch.exists() else 0
def snapshot():return {f["path"]:sha((repo/f["path"]).read_bytes()) for f in files}
def stop(p):
 if p.poll() is None:
  assert os.getpgid(p.pid)==p.pid;os.killpg(p.pid,signal.SIGTERM)
  try:return p.wait(timeout=20)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);return p.wait(timeout=20)
 return p.returncode
try:
 assert os.geteuid()!=0,"Original controls require ordinary native user"
 assert g("rev-parse","HEAD")==expected and g("rev-parse","HEAD^{tree}")==record["source_tree"]
 assert not g("diff","--name-only","HEAD")
 before=snapshot();assert before=={f["path"]:f["sha256"] for f in files}
 for f in files:assert (repo/f["path"]).stat().st_size==f["bytes"]
 record["source_inputs"]=7;record["source_files"]=files
 (root/(prefix+"-input.json")).write_text(json.dumps(before,indent=2)+"\n")
 out.mkdir(exist_ok=False)
 helper_source=repo/"Tests/HQ/otz-pro02-library-20261201/migration-publication/MigrationPublicationControls.swift"
 raw=helper_source.read_bytes();assert raw.count(b"@main\n")==1
 helper=out/"MigrationPublicationFixture.swift";helper.write_bytes(raw.replace(b"@main\n",b"",1))
 assert len(helper.read_bytes())==14797 and sha(helper.read_bytes())=="2ee6d83fdf9b604b43428c480ba1df12321fac43fe7aab75377ffe638dc2f3de"
 record["helper_transform"]={"source":str(helper_source),"original_sha256":sha(raw),"compiler_input":str(helper),"compiler_input_sha256":sha(helper.read_bytes()),"only_change":"Remove original helper's single @main annotation; keep entire original fixture implementation and do not call its main."}
 compiler=subprocess.check_output(["xcrun","--find","swiftc"],text=True).strip()
 sdk=subprocess.check_output(["xcrun","--sdk","macosx","--show-sdk-path"],text=True).strip()
 assert pathlib.Path(sdk,"usr/include/sqlite3.h").is_file()
 record["swift_version"]=subprocess.check_output([compiler,"--version"],text=True).strip();record["sdk"]=sdk
 plan=json.loads(subprocess.check_output(["mac-storage","plan","--workspace",str(repo),"--project","OriginalZayitPublication","--profile","swiftc-pro02"],text=True));record["plan"]=plan
 lock=pathlib.Path("/Users/m1/.local/state/mac-storage/locks",plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 need=1024**3;margin=2*1024**3;base_size=size();free=shutil.disk_usage(root).free
 record.update({"free_bytes":free,"incremental_estimate_bytes":need,"margin_bytes":margin,"scratch_bytes_before":base_size,"other_native_processes":processes(),"memory_pressure":subprocess.check_output(["memory_pressure"],text=True)[-1600:]})
 assert free>=need+margin and not record["other_native_processes"],"Resource/native owner admission failed"
 with active.open("x") as f:f.write("PRO02 sole original producer3; "+utc()+"\n")
 owned=True;scratch.mkdir(exist_ok=True)
 binary=out/"zayit-publication-controls"
 actual_sources=[str(repo/f["path"]) for f in files if f["path"]!=str(helper_source.relative_to(repo))]
 actual_sources.insert(-1,str(helper))
 command=[compiler,"-swift-version","6","-sdk",sdk,"-parse-as-library","-j","1","-strict-concurrency=complete","-target","arm64-apple-macos26.0","-module-cache-path",str(scratch/"module-cache"),"-o",str(binary),*actual_sources,"-lsqlite3"]
 record["compile_command"]=command
 (root/(prefix+"-launch.json")).write_text(json.dumps(record,indent=2)+"\n")
 log=root/(prefix+"-compile.log");started=utc();clock=time.monotonic()
 with log.open("wb") as f:
  p=subprocess.Popen(command,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
  while True:
   try:code=p.wait(timeout=5);break
   except subprocess.TimeoutExpired:
    if shutil.disk_usage(root).free<margin or size()-base_size>need or time.monotonic()-clock>600:
     record["own_process_stopped_for_bound"]=True;code=stop(p);break
 record["phases"].append({"phase":"compile-original-producer3","started":started,"seconds":time.monotonic()-clock,"exit":code,"log":str(log),"log_sha256":sha(log.read_bytes())})
 if code==0:
  fixture=out/"fixtures";assert not fixture.exists()
  env=os.environ.copy();env["OTZARIA_DATA_PROFILE"]="production"
  command=[str(binary),str(fixture)];log=root/(prefix+"-controls.log");started=utc();clock=time.monotonic()
  with log.open("wb") as f:
   p=subprocess.Popen(command,env=env,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
   try:code=p.wait(timeout=60)
   except subprocess.TimeoutExpired:record["own_controls_stopped_for_timeout"]=True;code=stop(p)
  records=[]
  for line in log.read_text(errors="replace").splitlines():
   if line.startswith("{"):
    try:records.append(json.loads(line))
    except json.JSONDecodeError:pass
  actual=[r["case"] for r in records if r.get("status")=="PASS" and "case" in r]
  record["phases"].append({"phase":"three-new-constructed-controls","command":command,"started":started,"seconds":time.monotonic()-clock,"exit":code,"log":str(log),"log_sha256":sha(log.read_bytes()),"actual_passed":actual,"records":records,"binary_sha256":sha(binary.read_bytes())})
  if code==0:
   assert sorted(actual)==sorted(cases)
   summaries=[r for r in records if "passed" in r];assert len(summaries)==1 and summaries[0]["passed"]==3 and summaries[0]["failed"]==0 and summaries[0]["skipped"]==0
 record["scratch_bytes_after"]=size()
except BaseException as error:
 record["runner_error"]=repr(error);record["traceback"]=traceback.format_exc()
 if code==0:code=97
finally:
 if before is not None:
  try:
   after=snapshot();record["source_inputs_unchanged"]=before==after;record["changed_inputs"]=[p for p in set(before)|set(after) if before.get(p)!=after.get(p)]
   if before!=after:code=96
  except BaseException as error:record["snapshot_error"]=repr(error);code=96
 if owned:active.unlink(missing_ok=True)
 if lock:lock.close()
 record.update({"completed":utc(),"exit":code,"free_bytes_after":shutil.disk_usage(root).free,"own_marker_removed":not active.exists()})
 (root/(prefix+"-result.json")).write_text(json.dumps(record,indent=2)+"\n");print(json.dumps(record),flush=True)
raise SystemExit(code)
