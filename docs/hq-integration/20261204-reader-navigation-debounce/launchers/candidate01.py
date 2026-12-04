import pathlib,subprocess,json,os,time,shutil,re,hashlib
root=pathlib.Path("/Users/m1/validation/otz-completion-reader-navigation-debounce-29cba681");phase="candidate01"
source=root/("source-"+phase);out=root/phase
assert source.is_dir() and not out.exists()
names={"swiftc","swift-frontend","swift-build","swift-test","xcodebuild","clang","clang++","xctest"}
def observation():
 raw=subprocess.check_output(["ps","-ww","-axo","pid=,ppid=,pcpu=,rss=,comm="],text=True)
 cmds={}
 for line in subprocess.check_output(["ps","-ww","-axo","pid=,command="],text=True).splitlines():
  a=line.strip().split(None,1)
  if len(a)==2:cmds[int(a[0])]=a[1]
 rows=[]
 for line in raw.splitlines():
  a=line.split(None,4)
  if len(a)==5 and pathlib.Path(a[4]).name in names:
   rows.append({"pid":int(a[0]),"ppid":int(a[1]),"cpu":float(a[2]),"rss_kib":int(a[3]),"comm":a[4],"command":cmds.get(int(a[0]),"")})
 vm=subprocess.check_output(["vm_stat"],text=True);page=int(re.search(r"page size of (\d+)",vm).group(1))
 values={k:int(v) for k,v in re.findall(r"^(Pages [^:]+):\s+(\d+)",vm,re.M)}
 available=sum(values.get(k,0) for k in ["Pages free","Pages inactive","Pages speculative","Pages purgeable"])*page
 pressure=int(subprocess.check_output(["sysctl","-n","kern.memorystatus_vm_pressure_level"],text=True).strip())
 return {"at":time.time(),"host":os.uname().nodename,"disk":shutil.disk_usage(root)._asdict(),"vm":vm,"available_estimate_bytes":available,"pressure_level":pressure,"swap":subprocess.check_output(["sysctl","vm.swapusage"],text=True),"native_rows":rows,"native_rss_bytes":sum(x["rss_kib"] for x in rows)*1024,"native_cpu":sum(x["cpu"] for x in rows),"own_native":[x for x in rows if str(root) in x["command"]]}
fit=observation();fit["admission_policy"]="Own namespace/no overlap; expected incremental <750MiB RSS and <1GiB cache; one original class, nib, two fixture files, no idle/load/free-percent threshold, protected jobs unchanged."
fit["resource_fit"]=fit["disk"]["free"]>3*1024**3 and not fit["own_native"] and not(fit["pressure_level"]>=4 and fit["available_estimate_bytes"]<1024**3)
(root/(phase+"-FIT.json")).write_text(json.dumps(fit,indent=2)+"\n")
if not fit["resource_fit"]:
 print(json.dumps({"status":"NOT_STARTED","fit":str(root/(phase+"-FIT.json"))}));raise SystemExit(0)
swift="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
command=["/usr/bin/nice","-n","10","python3",str(source/"Tests/HQ/reader/ReaderNavigationDebounceControls.py"),"--repo",str(source),"--out",str(out),"--swiftc",swift]
started=time.time()
p=subprocess.run(command,capture_output=True,text=True)
(root/(phase+"-WRAPPER.stdout")).write_text(p.stdout);(root/(phase+"-WRAPPER.stderr")).write_text(p.stderr)
receipt={"command":command,"started_at":started,"finished_at":time.time(),"exit":p.returncode,"source":str(source)}
try:
 after=observation();(root/(phase+"-AFTER.json")).write_text(json.dumps(after,indent=2)+"\n");receipt["own_native_after"]=after["own_native"]
except Exception as e:receipt["after_observation_error"]=repr(e)
if (out/"RESULT.json").exists():
 raw=(out/"RESULT.json").read_bytes();r=json.loads(raw)
 receipt.update({"result_sha256":hashlib.sha256(raw).hexdigest(),"resource_exit":r["resource_exit"],"compile_exit":r["compile_exit"],"runtime_exit":r["runtime_exit"],"passed":r["passed"],"failed":r["failed"],"setup_errors":r["setup_errors"],"failures":[x for x in r["checks"] if not x["passed"]]})
 if r["compile_exit"]!=0:receipt["compile_stderr"]=(out/"compile.stderr").read_text()

(root/(phase+"-WRAPPER.json")).write_text(json.dumps(receipt,indent=2)+"\n")
print(json.dumps(receipt))
