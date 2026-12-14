"""Finite admission using the coordinator's current, explicit resource join."""
import base64,datetime,hashlib,json,os,re,shutil,socket,subprocess,sys,time
from pathlib import Path

AGENT = "agent-cfb3fbf4cb3d4e55a600079c057abe9e"
ROOT = Path("/Users/m1/builds/otz-yael-share-v4-d6a5d86b-20261214-attempt01-mac1")
COMPILERS = {"swiftc","swift-frontend","swift-driver","xcodebuild","clang","clang++"}

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def output(command):
    return subprocess.check_output(command,text=True,timeout=3)

def process_rows(text):
    rows=[];seen=set()
    for line in text.splitlines():
        if not line.strip():continue
        fields=line.strip().split(None,9)
        if len(fields)!=10:raise RuntimeError("malformed_process_snapshot")
        pid,ppid,pgid,rss=map(int,fields[:4])
        if min(pid,ppid,pgid,rss)<0 or pid in seen:raise RuntimeError("malformed_process_identity")
        seen.add(pid)
        rows.append({"pid":pid,"ppid":ppid,"pgid":pgid,"rss":rss*1024,
                     "birth":" ".join(fields[4:9]),"comm":fields[9]})
    if os.getpid() not in seen:raise RuntimeError("process_snapshot_omitted_entry_controller")
    return rows

def requirements(join):
    assert join["reference"] and join["coordinator"]=="agent-5825c837e44b4244a90dcd86eebe1b4a"
    forecasts=join["forecasts"]
    owners=[f["owner"] for f in forecasts]
    assert len(set(owners))==len(owners)
    for f in forecasts:
        assert f["source_ref"]
        assert type(f["ram_bytes"]) is int and f["ram_bytes"]>=0
        assert type(f["disk_bytes"]) is int and f["disk_bytes"]>=0
    by_owner={f["owner"]:f for f in forecasts}
    assert by_owner["OS"]["ram_bytes"]>=int(2.5*2**30) and by_owner["OS"]["disk_bytes"]>=7*2**30
    assert by_owner[AGENT]["ram_bytes"]>=512*2**20 and by_owner[AGENT]["disk_bytes"]>=128*2**20
    for root in join["compiler_roots"]:
        assert root["owner"] in by_owner and by_owner[root["owner"]]["ram_bytes"]>0
        assert root["source_ref"] and type(root["pid"]) is int and root["birth"]
    return sum(f["ram_bytes"] for f in forecasts),sum(f["disk_bytes"] for f in forecasts)

def unknown_compilers(rows,join,own_pids=()):
    # Each accepted root is tied to a recorded operator budget and exact PID
    # birth. Only its observed transitive descendants inherit that attribution.
    known=set(own_pids)
    for root in join["compiler_roots"]:
        if any(r["pid"]==root["pid"] and r["birth"]==root["birth"] for r in rows):
            known.add(root["pid"])
    changed=True
    while changed:
        children={r["pid"] for r in rows if r["ppid"] in known}
        changed=bool(children-known);known.update(children)
    return [r for r in rows if Path(r["comm"]).name in COMPILERS and r["pid"] not in known]

def capacity(join):
    required_ram,required_disk=requirements(join)
    pressure=int(output(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"]))
    memory=output(["/usr/bin/memory_pressure"])
    percent=int(re.search(r"System-wide memory free percentage:\s*(\d+)%",memory).group(1))
    total=int(output(["/usr/sbin/sysctl","-n","hw.memsize"]))
    disk=shutil.disk_usage("/System/Volumes/Data").free
    measured={"utc":now(),"pressure":pressure,"memory_free_percent":percent,
        "available_memory_estimate_bytes":total*percent//100,"required_memory_bytes":required_ram,
        "disk_free_bytes":disk,"required_disk_bytes":required_disk}
    if pressure!=1 or measured["available_memory_estimate_bytes"]<required_ram or disk<required_disk:
        raise RuntimeError("capacity_gate_failed:"+json.dumps(measured))
    return measured

def main():
    started=time.time()
    payload=json.loads(sys.argv[1]);join=payload["resource_join"]
    assert os.getuid()==501 and socket.gethostname()=="109bcd84-6a7a-475f-9c53-0cf427912d04"
    assert not ROOT.exists(),"A unique attempt directory is required"
    assert payload["agent_id"]==AGENT and payload["conversation_id"]=="conv-d6a5d86b81754bb3adec6ba9b7762ceb"
    assert payload["operator_agent_id"] == "agent-5825c837e44b4244a90dcd86eebe1b4a"
    assert time.time()<join["entry_before_epoch"],"Coordinator entry window expired"
    measured=capacity(join)
    processes=output(["/bin/ps","-axo","pid=,ppid=,pgid=,rss=,lstart=,comm="])
    rows=process_rows(processes);unknown=unknown_compilers(rows,join)
    print(json.dumps({"event":"FRESH_GATE","capacity":measured,"unknown_compilers":unknown,
        "observed_compilers":[r for r in rows if Path(r["comm"]).name in COMPILERS]}),flush=True)
    if unknown:raise RuntimeError("unknown compiler requires an actual new owner join")
    swiftc=Path("/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc")
    sdk=Path("/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX27.0.sdk")
    assert swiftc.is_file() and os.access(swiftc,os.X_OK) and sdk.is_dir()
    version=output([str(swiftc),"--version"]);assert "Apple Swift version 6.4" in version
    allowed={'acceptance/Driver.swift', 'acceptance/FixtureBackendPorts.swift', 'acceptance/FixturePorts.swift', 'acceptance/FixtureReader.swift', 'acceptance/PINS.json', 'acceptance/SOURCE-MANIFEST.json', 'acceptance/entry.py', 'acceptance/generated/BaselineShareConsumer.swift', 'acceptance/generated/CandidateShareConsumer.swift', 'acceptance/generated/OriginalComponentObservation.swift', 'acceptance/generated/OriginalLifetime.swift', 'acceptance/generated/OriginalNativeObservation.swift', 'acceptance/generated/OriginalReaderSelectionSetters.swift', 'acceptance/generated/OriginalViewModelState.swift', 'acceptance/generated/OriginalViewWitnessBody.swift', 'acceptance/independent_closure.py', 'acceptance/mac_guard.py', 'acceptance/original/AnnotationLocalEditorModels.swift', 'acceptance/original/BooksData.swift', 'acceptance/original/LibraryBackendModelFragments.swift', 'acceptance/original/MaktabahNativeComponentBinding.swift', 'acceptance/original/NativeComponentSourceObservation.swift', 'acceptance/original/OriginalCaptureBody.swift', 'acceptance/original/OriginalRenderModels.swift', 'acceptance/original/OriginalRenderPreparation.swift', 'acceptance/original/OtzariaReaderSourceAnchor.swift', 'acceptance/original/OtzariaReaderStudySnapshot.swift', 'acceptance/original/Reader+Citation.swift', 'acceptance/original/ReaderContentLoadCoordinator.swift', 'acceptance/original/ReaderInitialContentRequest.swift', 'acceptance/original/ViewModelProtocols.swift', 'acceptance/phase_driver.py', 'acceptance/prepare_inputs.py', 'acceptance/process_custody.py', 'acceptance/run_checks.py', 'acceptance/verify_preimages.py', 'baseline/Source/UI/iOS/Managers/iOSNavigationManager.swift', 'baseline/Source/UI/iOS/Wrappers/iOSIbarotTextView.swift', 'candidate/Source/Otzaria/Reading/OtzariaReaderStudyViewWitness.swift', 'candidate/Source/UI/iOS/Managers/iOSNavigationManager.swift', 'candidate/Source/UI/iOS/Wrappers/iOSIbarotTextView.swift'}
    assert set(payload["files"])==allowed
    decoded={}
    for name,item in payload["files"].items():
        raw=base64.b64decode(item["base64"],validate=True)
        assert hashlib.sha256(raw).hexdigest()==item["sha256"];decoded[name]=raw
    assert sum(map(len,decoded.values()))<1_048_576
    assert hashlib.sha256(Path(__file__).read_bytes()).hexdigest()==hashlib.sha256(decoded["acceptance/entry.py"]).hexdigest()
    ROOT.mkdir(parents=False,exist_ok=False)
    for name,raw in decoded.items():
        path=ROOT/name;path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(raw)
    (ROOT/"tmp").mkdir();(ROOT/"pre-entry-processes.txt").write_text(processes)
    admission={"agent_id":AGENT,"operator_agent_id":payload["operator_agent_id"],
        "conversation_id":payload["conversation_id"],"resource_join":join,
        "entry_utc":now(),"deadline_epoch":started+120,"capacity":measured,
        "swiftc":str(swiftc),"sdk":str(sdk),"swift_version":version.strip(),"language_mode":"Swift 5",
        "input_sha256":{name:hashlib.sha256(raw).hexdigest() for name,raw in decoded.items()},
        "controller_identity":next(row for row in rows if row["pid"]==os.getpid()),
        "entry_transport_allocated_bytes":Path(__file__).stat().st_blocks*512,
        "limits":{"rss_bytes":512*2**20,"new_bytes":128*2**20,"whole_seconds":120,"terminal_reserve_seconds":15,"parse_seconds":10,"compile_seconds":45,"run_seconds":10}}
    (ROOT/"ADMISSION.json").write_text(json.dumps(admission,indent=2)+"\n")
    os.execv(sys.executable,[sys.executable,str(ROOT/"acceptance/mac_guard.py"),str(ROOT)])

if __name__=="__main__": main()
