# Credential wrapper authorized by Ariel after actual TOC terminal; body follows unchanged.
import os as avner_os, pwd as avner_pwd, grp as avner_grp, pathlib as avner_pathlib, hashlib as avner_hashlib, json as avner_json
avner_account=avner_pwd.getpwuid(999)
avner_group=avner_grp.getgrnam('chatgpt-agent')
assert avner_group.gr_gid==1003 and avner_account.pw_name in avner_group.gr_mem
assert avner_pathlib.Path('/mnt/development/projects').stat().st_gid==1003
avner_inherited_home=avner_os.environ.get('HOME')
if avner_os.geteuid()==0:
    avner_os.setgroups([])
    avner_os.setgid(avner_group.gr_gid)
    avner_os.setuid(999)
assert avner_os.getuid()==avner_os.geteuid()==999
assert avner_os.getgid()==avner_os.getegid()==1003 and avner_os.getgroups()==[]
assert avner_os.environ.get('HOME')==avner_inherited_home
print('WRAPPER_IDENTITY '+avner_json.dumps({'uid':avner_os.getuid(),'gid':avner_os.getgid(),'groups':avner_os.getgroups(),'existing_membership_verified':True,'home_unchanged':True,'wrapper_sha256':avner_hashlib.sha256(avner_pathlib.Path(__file__).read_bytes()).hexdigest(),'verifier_body_sha256':'8c44d1a86e4dac28310fb2d47b90dd13d08e3b35b4efc1c05d9ff21f329e1863'}),flush=True)
"""One-shot readback after the operator's actual terminal; no fixture rerun.

Only the new INDEPENDENT_CLOSURE.json in the exact owned namespace is written.
No process is signalled, no cache or binary is removed, no foreign arguments
are inspected, and no preference or shared toolchain is changed.
"""
import os, sys, json, pathlib, hashlib, datetime, itertools, socket, pwd, shutil, grp

expected = json.loads(sys.argv[1])
root = pathlib.Path(expected["root"])
assert str(root) == "/mnt/development/projects/otz-avner-toc-4cea3c98-linux01"
assert expected["owner_agent_id"] == "agent-51c41cf4128643779f6475bb5c7feb83"
assert expected["operator_agent_id"] == "agent-e05932c2d32d4525bb21bfab0958aed7"
account = pwd.getpwuid(999)
execution_group = grp.getgrnam("chatgpt-agent")
assert execution_group.gr_gid == 1003 and account.pw_name in execution_group.gr_mem
assert root.parent.stat().st_gid == execution_group.gr_gid
assert os.getuid() == os.geteuid() == 999
assert os.getgid() == os.getegid() == execution_group.gr_gid
assert socket.gethostname() == "development-server"
own_cap = 128 * 2**20
receipt_reserve = 2**20
page_bytes = os.sysconf("SC_PAGE_SIZE")
verifier_script_allocated = pathlib.Path(__file__).stat().st_blocks * 512

def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def process_rows():
    rows = []
    seen = set()
    for directory in pathlib.Path("/proc").iterdir():
        if not directory.name.isdecimal():
            continue
        pid = int(directory.name)
        try:
            data = (directory / "stat").read_text()
        except (FileNotFoundError, ProcessLookupError):
            continue
        opening = data.find("(")
        closing = data.rfind(")")
        if opening < 0 or closing < opening:
            raise RuntimeError("Malformed live /proc stat identity")
        fields = data[closing + 1:].split()
        if int(data[:opening].strip()) != pid or len(fields) < 22:
            raise RuntimeError("Malformed live /proc stat fields")
        ppid, pgid, birth, rss_pages = map(int, [fields[1], fields[2], fields[19], fields[21]])
        if min(pid, ppid, pgid, birth, rss_pages) < 0 or pid in seen:
            raise RuntimeError("Invalid live /proc numeric identity")
        seen.add(pid)
        rows.append({"pid": pid, "ppid": ppid, "pgid": pgid,
                     "start_ticks": birth, "started": "ticks:" + str(birth),
                     "rss_bytes": rss_pages * page_bytes,
                     "comm": data[opening + 1:closing]})
    if os.getpid() not in seen:
        raise RuntimeError("Live /proc snapshot omitted verifier")
    return rows

def sha(data):
    return hashlib.sha256(data).hexdigest()

def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()

def refuse(reason, observations=None):
    print(json.dumps({"status": "REFUSED_INDEPENDENT_CLOSURE_NOT_WRITTEN",
                      "reason": reason, "utc": utc(), "root": str(root),
                      "process_observations": observations,
                      "fixture_runs_started_by_verifier": 0,
                      "receipt_written": False}, ensure_ascii=False))
    raise SystemExit(1)

def file_sha(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        while True:
            chunk = stream.read(64 * 1024)
            if not chunk:
                break
            digest.update(chunk)
    return digest.hexdigest()

def own_allocation():
    seen = set()
    total = 0
    for path in itertools.chain([root], root.rglob("*")):
        info = path.lstat()
        identity = (info.st_dev, info.st_ino)
        if identity not in seen:
            total += info.st_blocks * 512
            seen.add(identity)
    return {"workspace_allocated_bytes": total,
            "charged_original_transport_script_allocated_bytes": admission["charged_transport_script_allocated_bytes"],
            "verifier_transport_script_allocated_bytes": verifier_script_allocated,
            "budgeted_before_receipt_bytes": total + admission["charged_transport_script_allocated_bytes"] + verifier_script_allocated + receipt_reserve}

admission_bytes = (root / "ADMISSION.json").read_bytes()
result_bytes = (root / "RESULT.json").read_bytes()
admission = json.loads(admission_bytes)
result = json.loads(result_bytes)
terminal_fields = {"completed_utc", "completed_within_whole_budget", "component_execution_status",
                   "terminal_errors", "closure_observation_1", "closure_observation_2",
                   "known_owned_pid_start", "owned_phase_groups", "source_input_sha256",
                   "runner_pid", "runner_start_ticks"}
if not terminal_fields.issubset(result):
    refuse("Operator RESULT has no complete terminal record")
try:
    completed = datetime.datetime.fromisoformat(result["completed_utc"])
except (TypeError, ValueError):
    refuse("Operator completed_utc is invalid")
if completed.tzinfo is None or completed > datetime.datetime.now(datetime.timezone.utc):
    refuse("Operator completed_utc is not a past timezone-bound terminal stamp")
if type(result["completed_within_whole_budget"]) is not bool or not isinstance(result["terminal_errors"], list):
    refuse("Operator terminal field types are incomplete")
if result["status"] in {"PREFLIGHT", "ENTERED"} or result["component_execution_status"] in {"PREFLIGHT", "ENTERED"}:
    refuse("Operator has not reached terminal status")
assert admission["agent_id"] == expected["owner_agent_id"]
assert admission["operator_agent_id"] == expected["operator_agent_id"]
assert admission["operator_run_id"] == expected["operator_run_id"]
assert admission["owner_run_id"] == expected["owner_run_id"]
assert admission["root"] == str(root)
assert admission["controller_sha256"] == expected["controller_sha256"]
assert sha((root / "run_linux_component.py").read_bytes()) == expected["controller_sha256"]
assert admission["platform"] == result["platform"] == "Linux"
assert admission["compiler_uid"] == 999 and admission["compiler_gid"] == execution_group.gr_gid
assert admission["existing_group_authority"]["name"] == execution_group.gr_name
assert admission["existing_group_authority"]["gid"] == execution_group.gr_gid
assert admission["existing_group_authority"]["account"] == account.pw_name
assert admission["existing_group_authority"]["account_is_existing_member"] is True
assert admission["aggregate_rss_budget"] == 2**30 and admission["new_bytes_budget"] == own_cap
assert set(admission["source_files"]) == set(expected["expected_files"])
assert len(expected["expected_files"]) == 9
assert admission["case_count"] == 7 and admission["assertions"] == 30

runner = int(result["runner_pid"])
runner_birth = int(result["runner_start_ticks"])
assert admission["controller_identity"]["pid"] == runner
assert admission["controller_identity"]["start_ticks"] == runner_birth
known = {int(pid): birth for pid, birth in result["known_owned_pid_start"].items()}
groups = set(map(int, result["owned_phase_groups"]))
assert runner > 1 and runner_birth > 0
assert all(pid > 1 for pid in known) and all(group > 1 for group in groups)

def observation():
    rows = process_rows()
    # PID/group reuse conservatively blocks release. No foreign process is
    # adopted: the verifier only records observations and never sends signals.
    remaining = [row for row in rows if row["pid"] == runner
                 or known.get(row["pid"]) == row["started"]
                 or row["pgid"] in groups]
    return {"utc": utc(),
            "controller_pid_absent": all(row["pid"] != runner for row in rows),
            "controller_pid_birth_absent": all(not (row["pid"] == runner and row["start_ticks"] == runner_birth) for row in rows),
            "all_known_pid_birth_absent": all(known.get(row["pid"]) != row["started"] for row in rows),
            "all_known_phase_groups_absent": all(row["pgid"] not in groups for row in rows),
            "remaining": remaining}

first = observation()
if not first["controller_pid_absent"]:
    refuse("Original controller PID is still present; preserve immutable receipt path", [first])
input_rows = []
for name, pin in expected["expected_files"].items():
    assert admission["source_files"][name] == pin["input_key"]
    data = (root / name).read_bytes()
    current_sha = sha(data)
    current_blob = blob(data)
    admitted = admission["inputs"][pin["input_key"]]
    terminal = result.get("source_input_sha256", {}).get(name)
    input_rows.append({"path": name, "bytes": len(data),
                       "expected_sha256": pin["sha256"], "admission_sha256": admitted["sha256"],
                       "terminal_sha256": terminal, "observed_sha256": current_sha,
                       "expected_git_blob": pin["git_blob_sha"], "observed_git_blob": current_blob,
                       "exact": current_sha == pin["sha256"] == admitted["sha256"] == terminal
                       and current_blob == pin["git_blob_sha"] == admitted["git_blob_sha"]})
allocation = own_allocation()
second = observation()
assert (root / "ADMISSION.json").read_bytes() == admission_bytes
assert (root / "RESULT.json").read_bytes() == result_bytes
observations = [first, second]
closed = all(not item["remaining"] for item in observations)
if not closed:
    refuse("A controller, recorded PID/birth or phase group is still present; preserve immutable receipt path", observations)
inputs_exact = all(item["exact"] for item in input_rows)
receipt = {
    "owner_agent_id": expected["owner_agent_id"], "owner_run_id": expected["owner_run_id"],
    "operator_agent_id": expected["operator_agent_id"], "operator_run_id": expected["operator_run_id"],
    "verifier_agent_id": expected["owner_agent_id"], "root": str(root), "platform": "Linux",
    "independent_verification_utc": utc(), "controller_sha256": expected["controller_sha256"],
    "admission_sha256": sha(admission_bytes), "result_sha256": sha(result_bytes),
    "actual_status": result["status"], "component_execution_status": result.get("component_execution_status"),
    "variants": result.get("variants"), "source_input_readback": input_rows,
    "all_nine_inputs_exact": inputs_exact, "controller_pid": runner, "controller_start_ticks": runner_birth,
    "known_pid_birth_count": len(known), "known_phase_group_count": len(groups),
    "process_observations": observations, "allocation_before_receipt": allocation,
    "physical_process_closure_proven": closed,
    "own_future_ram_bytes": 0 if closed else None, "own_future_new_bytes": 0 if closed else None,
    "foreign_resources_released": False, "fixture_runs_started_by_verifier": 0,
    "qualification": "Independent process/input/evidence closure only; no Apple, app, native UI, physical-device or TestFlight acceptance. Original controller transport blocks stay conservatively charged even if the transport has removed its script. This readback does not retrospectively establish resource admission. No shared toolchain files are written or rehashed."
}
encoded = (json.dumps(receipt, indent=2) + "\n").encode()
unit = max(4096, os.statvfs(root).f_frsize)
needed = ((len(encoded) + unit - 1) // unit) * unit + unit
assert needed <= receipt_reserve and allocation["budgeted_before_receipt_bytes"] <= own_cap, "Owned evidence reserve exhausted; return without writing"
assert shutil.disk_usage(root).free >= needed, "No physical headroom for independent receipt"
receipt_path = root / "INDEPENDENT_CLOSURE.json"
assert not receipt_path.exists(), "Never overwrite a prior independent closure"
receipt_path.write_bytes(encoded)
assert receipt_path.read_bytes() == encoded

raw_names = ["ADMISSION.json", "RESULT.json", "run_linux_component.py", "INDEPENDENT_CLOSURE.json"]
for phase in result["phases"]:
    name = phase["name"]
    assert name in {variant + "-" + kind for variant in ["baseline", "candidate"] for kind in ["compile", "run"]}
    raw_names.extend([name + ".stdout.log", name + ".stderr.log"])
files = {}
copied_bytes = 0
for name in raw_names:
    path = root / name
    size = path.stat().st_size
    record = {"bytes": size, "sha256": file_sha(path)}
    if copied_bytes + size <= 2**20:
        data = path.read_bytes()
        assert len(data) == size and sha(data) == record["sha256"]
        record["content"] = data.decode()
        copied_bytes += size
    else:
        record["content_omitted"] = "Raw retained at exact owned path; exceeds this one-shot 1MiB transfer cap, separate bounded copy required"
    files[name] = record
assert (root / "ADMISSION.json").read_bytes() == admission_bytes
assert (root / "RESULT.json").read_bytes() == result_bytes
print(json.dumps({"closure": receipt, "closure_sha256": sha(encoded), "files": files,
                  "raw_file_count": len(files), "raw_bytes": sum(value["bytes"] for value in files.values()),
                  "raw_content_bytes_transferred": copied_bytes,
                  "all_raw_content_transferred": all("content" in value for value in files.values())}, ensure_ascii=False))
