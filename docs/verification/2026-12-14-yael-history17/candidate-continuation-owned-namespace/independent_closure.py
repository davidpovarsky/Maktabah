"""One-shot post-exit evidence verification; never starts or repeats a fixture.

Run only after the operator reports the actual attempt's terminal output. Pass
the frozen CLOSURE_EXPECTED.json as a JSON argument. No process is terminated,
no preference is deleted, and no foreign argument list is read or emitted.
"""
import os, sys, json, time, pathlib, hashlib, subprocess, datetime, itertools, stat, socket

expected = json.loads(sys.argv[1])
root = pathlib.Path(expected["root"])
assert str(root) == "/Users/m1/builds/otz-yael-history-v4-d6a5d86b-20261214-mac1-candidate-cont02"
assert expected["owner_agent_id"] == "agent-cfb3fbf4cb3d4e55a600079c057abe9e"
assert os.getuid() == 501 and os.getgid() == 20
assert socket.gethostname() == "109bcd84-6a7a-475f-9c53-0cf427912d04"
own_cap = 128 * 2**20
prefix = "org.otzaria.avner.history-migration."
preferences_root = pathlib.Path("/Users/m1/Library/Preferences")

def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def ps_snapshot():
    probe = subprocess.Popen(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    try: output, error = probe.communicate(timeout=2)
    except BaseException:
        try: probe.kill()
        except ProcessLookupError: pass
        try: probe.communicate(timeout=1)
        except subprocess.TimeoutExpired as exc: raise RuntimeError("own_closure_probe_unreaped:"+str(probe.pid)) from exc
        raise
    if probe.returncode != 0: raise RuntimeError("closure_ps_nonzero:"+str(probe.returncode)+":"+error[:500])
    rows=[]; seen=set()
    for line in output.splitlines():
        if not line.strip(): continue
        fields=line.strip().split(None,9)
        if len(fields)!=10: raise RuntimeError("closure_ps_malformed_fields")
        pid,ppid,pgid,rss=map(int,fields[:4])
        if min(pid,ppid,pgid,rss)<0 or pid in seen: raise RuntimeError("closure_ps_malformed_identity")
        seen.add(pid)
        rows.append({"pid":pid,"ppid":ppid,"pgid":pgid,"rss_bytes":rss*1024,"started":" ".join(fields[4:9]),"comm":fields[9]})
    if os.getpid() not in seen: raise RuntimeError("closure_ps_missing_verifier")
    return rows

def sha(data): return hashlib.sha256(data).hexdigest()
def blob(data): return hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()
def refuse(reason, observations=None):
    print(json.dumps({"status":"REFUSED_INDEPENDENT_CLOSURE_NOT_WRITTEN",
                      "reason":reason,"utc":utc(),"root":str(root),
                      "process_observations":observations,
                      "fixture_runs_started_by_verifier":0,
                      "receipt_written":False},ensure_ascii=False))
    raise SystemExit(1)
def file_sha(path):
    digest=hashlib.sha256()
    with path.open("rb") as stream:
        while True:
            chunk=stream.read(64*1024)
            if not chunk:break
            digest.update(chunk)
    return digest.hexdigest()

def own_allocation():
    seen=set(); workspace_bytes=0; preference_bytes=0; preference_rows=[]
    for path in itertools.chain([root],root.rglob("*")):
        info=path.lstat(); identity=(info.st_dev,info.st_ino)
        if identity not in seen: workspace_bytes+=info.st_blocks*512; seen.add(identity)
    for directory in [preferences_root,preferences_root/"ByHost"]:
        if not directory.is_dir():continue
        for path in directory.glob(prefix+"*"):
            info=path.lstat()
            if not stat.S_ISREG(info.st_mode): raise RuntimeError("closure_private_preferences_unexpected_type")
            identity=(info.st_dev,info.st_ino)
            allocated=info.st_blocks*512
            if identity not in seen:preference_bytes+=allocated;seen.add(identity)
            preference_rows.append({"path":str(path),"bytes":info.st_size,"allocated_bytes":allocated,"sha256":file_sha(path)})
    return {"workspace_allocated_bytes":workspace_bytes,"private_preferences_allocated_bytes":preference_bytes,"actual_allocated_bytes":workspace_bytes+preference_bytes,"private_preferences":preference_rows}

admission_bytes=(root/"ADMISSION.json").read_bytes()
result_bytes=(root/"RESULT.json").read_bytes()
admission=json.loads(admission_bytes); result=json.loads(result_bytes)
terminal_fields={"completed_utc","completed_within_whole_budget","component_execution_status",
                 "terminal_errors","closure_observation_1","closure_observation_2",
                 "known_owned_pid_start","owned_phase_groups","source_input_sha256","runner_pid"}
if not terminal_fields.issubset(result):
    refuse("Operator RESULT has no complete terminal record")
try: completed=datetime.datetime.fromisoformat(result["completed_utc"])
except (TypeError,ValueError):
    refuse("Operator completed_utc is invalid")
if completed.tzinfo is None or completed>datetime.datetime.now(datetime.timezone.utc):
    refuse("Operator completed_utc is not a past timezone-bound terminal stamp")
if type(result["completed_within_whole_budget"]) is not bool or not isinstance(result["terminal_errors"],list):
    refuse("Operator terminal field types are incomplete")
if result["status"] in {"PREFLIGHT","ENTERED"} or result["component_execution_status"] in {"PREFLIGHT","ENTERED"}:
    refuse("Operator has not reached terminal status")
assert admission["agent_id"]==expected["owner_agent_id"]
assert admission["operator_agent_id"]==expected["operator_agent_id"]
assert admission["root"]==str(root)
assert admission["controller_sha256"]==expected["controller_sha256"]
assert sha((root/"run_mac_component.py").read_bytes())==expected["controller_sha256"]
reviewed_preferences = admission['reviewed_prior_preferences']
assert len(reviewed_preferences) == 15
assert len(admission['private_preferences_before']) == 15
assert set(admission['private_preferences_before']) == {row['path'] for row in reviewed_preferences}
assert admission['prior_preferences_ownership_review']['closure_sha256'] == 'cd9d9dbd7b713a3b26021b2dfacc0d761b284e82f8ee0fae4adba7dfaa5e2fc1'
assert admission['prior_preferences_ownership_review']['result_sha256'] == 'aa1bb2538f879520253e4dd236f8cd23e9f05dda211105a60a25ab4ce560ea19'
for row in reviewed_preferences:
    path = pathlib.Path(row['path'])
    info = path.lstat()
    assert path.is_file() and not path.is_symlink() and info.st_uid == row['uid'] == 501
    assert info.st_dev == row['device'] and info.st_ino == row['inode']
    raw = path.read_bytes()
    assert len(raw) == row['bytes'] == 42
    assert hashlib.sha256(raw).hexdigest() == row['sha256'] == '9261ecceda608ef174256e5fdc774c1e6e3dcf533409c1bc393d490d01c713f1'
assert admission["preferences_prefix"]==prefix and admission["preferences_root"]==str(preferences_root)
assert set(admission["source_files"])==set(expected["expected_files"])

input_rows=[]
for name,pin in expected["expected_files"].items():
    assert admission["source_files"][name]==pin["input_key"]
    data=(root/name).read_bytes()
    current_sha=sha(data); current_blob=blob(data)
    admitted=admission["inputs"][pin["input_key"]]
    terminal=result.get("source_input_sha256",{}).get(name)
    input_rows.append({"path":name,"bytes":len(data),"expected_sha256":pin["sha256"],"admission_sha256":admitted["sha256"],"terminal_sha256":terminal,"observed_sha256":current_sha,"expected_git_blob":pin["git_blob_sha"],"observed_git_blob":current_blob,"exact":current_sha==pin["sha256"]==admitted["sha256"]==terminal and current_blob==pin["git_blob_sha"]==admitted["git_blob_sha"]})

binary_pin = expected["compiled_candidate"]
binary_path = root/"candidate-migration"
assert not binary_path.is_symlink() and binary_path.is_file()
binary_readback = {"path":str(binary_path),"bytes":binary_path.stat().st_size,"sha256":file_sha(binary_path)}
assert binary_readback["sha256"] == binary_pin["sha256"] == admission["continuation_provenance"]["files"]["candidate-migration"]["sha256"]
assert binary_readback["bytes"] == binary_pin["bytes"]
assert result["retained_candidate_binary_sha256"] == binary_pin["sha256"]
assert result["prior_result_sha256"] == expected["prior_result_sha256"]
runner=int(result["runner_pid"])
known={int(pid):birth for pid,birth in result["known_owned_pid_start"].items()}
groups=set(map(int,result["owned_phase_groups"]))
assert runner>1 and all(pid>1 for pid in known) and all(group>1 for group in groups)
def observation():
    rows=ps_snapshot()
    # A reused controller PID or PG conservatively refuses absence. No foreign
    # process is adopted or killed. PID/birth comparisons cover known children.
    remaining=[r for r in rows if r["pid"]==runner or known.get(r["pid"])==r["started"] or r["pgid"] in groups]
    return {"utc":utc(),"controller_pid_absent":all(r["pid"]!=runner for r in rows),"all_known_pid_birth_absent":all(known.get(r["pid"])!=r["started"] for r in rows),"all_known_phase_groups_absent":all(r["pgid"] not in groups for r in rows),"remaining":remaining}

first=observation()
if not first["controller_pid_absent"]:
    refuse("Original controller PID is still present; preserve immutable receipt path",[first])
allocation=own_allocation()
observations=[first,observation()]
assert (root/"ADMISSION.json").read_bytes()==admission_bytes
assert (root/"RESULT.json").read_bytes()==result_bytes
closed=all(not item["remaining"] for item in observations)
if not closed:
    refuse("A controller, recorded PID/birth or phase group is still present; preserve immutable receipt path",observations)
inputs_exact=all(item["exact"] for item in input_rows)
scope_with_allowance=allocation["actual_allocated_bytes"]+2*2**20
receipt={
    "owner_agent_id":expected["owner_agent_id"],"operator_agent_id":expected["operator_agent_id"],
    "compiled_binary_readback":binary_readback,"prior_result_sha256":expected["prior_result_sha256"],
    "reviewed_prior_preferences_unchanged":reviewed_preferences,
    "verifier_agent_id":expected["owner_agent_id"],"root":str(root),
    "independent_verification_utc":utc(),"controller_sha256":expected["controller_sha256"],
    "admission_sha256":sha(admission_bytes),"result_sha256":sha(result_bytes),
    "actual_status":result["status"],"component_execution_status":result.get("component_execution_status"),
    "variants":result.get("variants"),"source_input_readback":input_rows,"all_ten_inputs_exact":inputs_exact,
    "controller_pid":runner,"known_pid_birth_count":len(known),"known_phase_group_count":len(groups),
    "process_observations":observations,"allocation_before_receipt":allocation,
    "allocation_allowances_retained_bytes":2*2**20,"budgeted_new_before_receipt_bytes":scope_with_allowance,
    "physical_process_closure_proven":closed,
    "own_future_ram_bytes":0 if closed else None,"own_future_new_bytes":0 if closed else None,
    "foreign_resources_released":False,"fixture_runs_started_by_verifier":0,
    "qualification":"Independent process/input/evidence closure only, not physical-device or native UI acceptance. Controller PID checked absent conservatively without a saved birth stamp; observed child identities include births. Synthetic private Foundation preferences are only read and retained, never synchronized or removed here. Resource admission is not inferred from functional tests.",
}
encoded=(json.dumps(receipt,indent=2)+"\n").encode()
unit=max(4096,os.statvfs(root).f_frsize)
needed=((len(encoded)+unit-1)//unit)*unit+unit
assert needed<=2**20 and scope_with_allowance<=own_cap, "Owned evidence reserve exhausted; return without writing"
receipt_path=root/"INDEPENDENT_CLOSURE.json"
assert not receipt_path.exists(), "Never overwrite a prior independent closure"
receipt_path.write_bytes(encoded)
assert receipt_path.read_bytes()==encoded

raw_names=["ADMISSION.json","RESULT.json","run_mac_component.py","INDEPENDENT_CLOSURE.json"]
for phase in result["phases"]:
    name=phase["name"]
    assert name in {v+"-"+k for v in ["baseline","candidate"] for k in ["compile","producer-run","restart-run"]}
    raw_names.extend([name+".stdout.log",name+".stderr.log"])
files={};copied_bytes=0
for name in raw_names:
    path=root/name;size=path.stat().st_size
    record={"bytes":size,"sha256":file_sha(path)}
    if copied_bytes+size<=2**20:
        data=path.read_bytes();assert len(data)==size and sha(data)==record["sha256"]
        record["content"]=data.decode();copied_bytes+=size
    else:
        record["content_omitted"]="Raw retained at exact owned path; exceeds this one-shot1MiB transfer cap, separate bounded copy required"
    files[name]=record
assert (root/"ADMISSION.json").read_bytes()==admission_bytes and (root/"RESULT.json").read_bytes()==result_bytes
print(json.dumps({"closure":receipt,"closure_sha256":sha(encoded),"files":files,"raw_file_count":len(files),"raw_bytes":sum(v["bytes"] for v in files.values()),"raw_content_bytes_transferred":copied_bytes,"all_raw_content_transferred":all("content" in v for v in files.values())},ensure_ascii=False))
