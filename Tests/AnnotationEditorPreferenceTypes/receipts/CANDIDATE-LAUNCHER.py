import pathlib,subprocess,json,datetime,os,re,shutil,resource
root=pathlib.Path("/Users/m1/validation/otz-completion-editor-preference-types-29cba681")
def capture():
    vm=subprocess.check_output(["vm_stat"],text=True)
    page=int(re.search(r"page size of (\d+) bytes",vm).group(1))
    counts={name:int(re.search(r"Pages "+name+r":\s+(\d+)",vm).group(1)) for name in ["free","inactive","speculative"]}
    mp=subprocess.run(["memory_pressure","-Q"],capture_output=True,text=True)
    pct=re.search(r"percentage: ([0-9]+)%",mp.stdout)
    def sysint(name):
        p=subprocess.run(["sysctl","-n",name],capture_output=True,text=True)
        return int(p.stdout.strip()) if p.returncode==0 else None
    rows=[]
    for line in subprocess.check_output(["ps","-axo","uid=,pid=,ppid=,pcpu=,rss=,comm="],text=True).splitlines():
        a=line.strip().split(None,5)
        if len(a)==6:
            try:rows.append({"uid":int(a[0]),"pid":int(a[1]),"ppid":int(a[2]),"cpu":float(a[3]),"rss_kb":int(a[4]),"comm":a[5]})
            except ValueError:pass
    native=[p for p in rows if pathlib.Path(p["comm"]).name in ["swift","swiftc","swift-frontend","swift-test","xcodebuild","xctest","clang","preference-type-controls"]]
    uid_count=sum(x["uid"]==os.getuid() for x in rows)
    limits=list(resource.getrlimit(resource.RLIMIT_NPROC))
    return {"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"host":os.uname().nodename,"cpu_count":os.cpu_count(),
            "cpu_sum":sum(x["cpu"] for x in rows),"rss_sum_kb":sum(x["rss_kb"] for x in rows),
            "free_disk_bytes":shutil.disk_usage(root if root.exists() else root.parent).free,
            "memory_pressure_exit":mp.returncode,"memory_free_percent":int(pct.group(1)) if pct else None,
            "pressure_level":sysint("kern.memorystatus_vm_pressure_level"),
            "available_free_inactive_speculative_bytes":page*sum(counts.values()),"vm_stat":vm,
            "process_count":len(rows),"own_uid_process_count":uid_count,"maxproc":sysint("kern.maxproc"),
            "maxprocperuid":sysint("kern.maxprocperuid"),"rlimit_nproc":limits,"native_processes":native,
            "component_memory_budget_estimate":1024**3,"budget_is_not_measured_peak":True}
def admitted(fit):
    limits=[fit["maxprocperuid"],fit["rlimit_nproc"][0]]
    uid_limits=[x for x in limits if x is not None and x>0]
    return (fit["free_disk_bytes"]>8*1024**3 and fit["pressure_level"]==1
            and fit["available_free_inactive_speculative_bytes"]>1280*1024**2
            and fit["cpu_sum"]<100*max(1,fit["cpu_count"]-2)
            and (fit["maxproc"] is None or fit["process_count"]+32<fit["maxproc"])
            and all(fit["own_uid_process_count"]+32<limit for limit in uid_limits))

phase="candidate01"
fit=capture()
with (root/(phase+"-FIT.json")).open("x") as f:json.dump(fit,f,indent=2)
if not admitted(fit):
    receipt={"state":"NOT_STARTED","phase":phase,"fit":fit}
    with (root/(phase+"-NOT_STARTED.json")).open("x") as f:json.dump(receipt,f,indent=2)
    print(json.dumps(receipt));raise SystemExit(3)
command=["nice","-n","10","python3",str(root/"repo/Tests/AnnotationEditorPreferenceTypes/run.py"),
         "--source-root",str(root/"repo"),"--output-root",str(root/phase),
         "--phase",phase,"--base-commit","0a17860d7d27819bc0787024baf5d40d08a01c93"]
with (root/(phase+"-wrapper.stdout")).open("x") as out,(root/(phase+"-wrapper.stderr")).open("x") as err:
    p=subprocess.Popen(command,stdout=out,stderr=err)
    with (root/(phase+"-START.json")).open("x") as f:json.dump({"pid":p.pid,"command":command,"at":datetime.datetime.now(datetime.timezone.utc).isoformat()},f,indent=2)
    code=p.wait(timeout=180)
try:
    after=capture()
except Exception as error:
    after={"capture_error":repr(error),"native_processes":None,"at":datetime.datetime.now(datetime.timezone.utc).isoformat()}
with (root/(phase+"-AFTER.json")).open("x") as f:json.dump(after,f,indent=2)
receipt={"state":"TERMINAL","phase":phase,"wrapper_exit":code,
         "wrapper_stdout":(root/(phase+"-wrapper.stdout")).read_text(),
         "wrapper_stderr":(root/(phase+"-wrapper.stderr")).read_text(),"pid":p.pid,
         "at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
         "after_native_processes":after["native_processes"],
         "after_capture_error":after.get("capture_error")}
with (root/(phase+"-WRAPPER.json")).open("x") as f:json.dump(receipt,f,indent=2)
print(json.dumps(receipt))
raise SystemExit(code)
