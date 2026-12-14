#!/usr/bin/env python3
"""Finite, source-pinned AppKit component comparison; never a full app build.

The live JOIN.json is reviewed separately before dispatch. Its foreign forecast
must cover the full 300-second envelope; an earlier short-window estimate is
not silently reused. This runner retains OS, old-OTZ, unknown and provider
reserves, and refuses newly unjoined compiler/archive processes.
"""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import subprocess
import sys
import time

MIB = 1024**2
GIB = 1024**3
RAM_CAP = 640*MIB
NEW_CAP = 256*MIB
TOTAL_SECONDS = 300
WORK_SECONDS = 270
OS_RAM = 2560*MIB
OS_NEW = 7*GIB
OLD_OTZ_NEW = 6*GIB
UNKNOWN_RAM = 512*MIB
UNKNOWN_NEW = 8*MIB
PROVIDER_RAM = 128*MIB
PROVIDER_NEW = 4*MIB
RECEIPT_RESERVE = 16*MIB
OWNER = "agent-65bbc5d07ae5449bb53d47a1fcb97f7a"
PARENT = "conv-7f1757a35c5a4a8eb58c62eff20d30ae"
INTERESTING = {"swiftc", "swift-frontend", "clang", "clang++", "xcodebuild", "rclone", "tar", "zstd"}


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True, type=Path)
    parser.add_argument("--manifest-sha256", required=True)
    parser.add_argument("--join-sha256", required=True)
    args = parser.parse_args()
    root = args.root.resolve()
    assert root.parent == Path("/Users/m1/builds")
    assert re.fullmatch(r"otz-maya-v5-saved-results-7f1757a3-attempt[0-9]{2}", root.name)
    assert not (root/"RESULT.json").exists(), "preserve all earlier attempts"
    assert platform.system() == "Darwin" and os.getuid() == 501
    inputs = root/"inputs"
    manifest_raw = (inputs/"MANIFEST.json").read_bytes()
    assert sha(manifest_raw) == args.manifest_sha256
    manifest = json.loads(manifest_raw)
    join_raw = (root/"JOIN.json").read_bytes()
    assert sha(join_raw) == args.join_sha256
    join = json.loads(join_raw)
    bootstrap = json.loads((root/"BOOTSTRAP.json").read_bytes())
    assert join["host"] == platform.node() == bootstrap["host"]
    assert join["covered_seconds"] >= TOTAL_SECONDS
    start_epoch = bootstrap["started_at_unix"]
    assert 0 <= time.time()-start_epoch <= 30, "fresh, bounded bootstrap only"
    assert join["observed_at_unix"] <= start_epoch <= join["observed_at_unix"]+120
    assert join["valid_until_unix"] >= start_epoch+TOTAL_SECONDS
    started = time.monotonic() - (time.time()-start_epoch)
    work_deadline = started+WORK_SECONDS
    hard_deadline = started+TOTAL_SECONDS
    cleanup_deadline = hard_deadline-8
    closure_deadline = hard_deadline-2
    # The archive/upload bytes remain owned even when they live outside root.
    # A dispatch must enumerate those exact private files, including empty []
    # when transport was inline. Never infer a transport return from absence.
    transport_root = Path("/Users/m1/sentinelx/uploads/otz-maya-v5-saved-results-7f1757a3")
    transport_paths = [Path(name) for name in bootstrap["transport_paths"]]
    for path in transport_paths:
        assert path.is_absolute() and path.resolve() == path
        assert path.is_relative_to(transport_root)
        assert path.is_file() and not path.is_symlink()
    for directory in ("logs", "ModuleCache", "tmp"):
        (root/directory).mkdir(exist_ok=True)
    env = dict(os.environ)
    env.update({"TMPDIR":str(root/"tmp")+"/",
                "CLANG_MODULE_CACHE_PATH":str(root/"ModuleCache"),
                "SWIFT_MODULECACHE_PATH":str(root/"ModuleCache")})
    result = {"owner":OWNER, "parent_conversation":PARENT, "started_at":utc(),
              "bootstrap":bootstrap, "host":platform.node(), "architecture":platform.machine(),
              "manifest_sha256":args.manifest_sha256, "join_sha256":args.join_sha256,
              "scope":"whole original ResultsViewManager and search/tree/model helpers; explicit memory/resource/UI-request ports",
              "limits":{"RAM":RAM_CAP,"NEW":NEW_CAP,"total_seconds":TOTAL_SECONDS,
                        "work_seconds":WORK_SECONDS,"compile_seconds_each":90,"runtime_seconds_each":20,
                        "OS_RAM":OS_RAM,"OS_NEW":OS_NEW,"old_OTZ_NEW":OLD_OTZ_NEW,
                        "UNKNOWN_RAM":UNKNOWN_RAM,"UNKNOWN_NEW":UNKNOWN_NEW,
                        "PROVIDER_RAM":PROVIDER_RAM,"PROVIDER_NEW":PROVIDER_NEW,
                        "receipt_reserve_within_NEW":RECEIPT_RESERVE},
              "join":join, "phases":[], "samples":[], "children":[], "comparisons":{}, "cleanup":[],
              "native_UI":"NOT_RUN", "database":"NOT_RUN", "full_application":"NOT_RUN"}
    owned = {}
    children = []
    group_origins = {}

    def remaining(deadline, maximum=3):
        value = deadline-time.monotonic()
        if value <= 0:
            raise TimeoutError("absolute controller deadline")
        return min(maximum,value)

    def probe(argv, deadline):
        return subprocess.check_output(argv,text=True,timeout=remaining(deadline)).strip()

    def process_rows(deadline):
        rows = []
        for line in probe(["/bin/ps","-axo","pid=,ppid=,pgid=,rss=,lstart=,comm="],deadline).splitlines():
            fields = line.split(None,9)
            if len(fields) != 10:
                raise RuntimeError("incomplete process observation")
            rows.append({"pid":int(fields[0]),"ppid":int(fields[1]),"pgid":int(fields[2]),
                         "rss":int(fields[3])*1024,"birth":" ".join(fields[4:9]),"comm":fields[9]})
        return rows

    def snapshot(deadline):
        rows = process_rows(deadline)
        vm = probe(["/usr/bin/vm_stat"],deadline)
        page = int(re.search(r"page size of (\d+) bytes",vm).group(1))
        available = sum(int(re.search(r"Pages "+name+r":\s+(\d+)",vm).group(1))
                        for name in ("free","inactive","speculative"))*page
        free = int(probe(["/bin/df","-k","/System/Volumes/Data"],deadline).splitlines()[-1].split()[3])*1024
        pressure = int(probe(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"],deadline))
        return rows,{"at":utc(),"available_RAM":available,"free_disk":free,"pressure":pressure}

    def footprint(deadline):
        total = 0
        seen = set()
        # lstat includes directories and symlinks themselves. Shared hardlink
        # inodes are counted once; no foreign subtree is traversed.
        def add(path):
            nonlocal total
            remaining(deadline)
            try:
                stat = path.lstat()
            except FileNotFoundError:
                return
            identity = (stat.st_dev,stat.st_ino)
            if identity not in seen:
                seen.add(identity)
                total += stat.st_blocks*512
        add(root)
        for path in root.rglob("*"):
            add(path)
        for path in transport_paths:
            add(path)
            for directory in path.parents:
                add(directory)
                if directory == transport_root:
                    break
        return {"allocated":total,"receipt_reserve":RECEIPT_RESERVE,"charged":total+RECEIPT_RESERVE}

    def observe_owned(rows):
        # Retain PID+birth identities after reparenting. A current match is
        # required; a reused PID never inherits ownership.
        ids = {row["pid"] for row in rows if owned.get(row["pid"]) == row["birth"]}
        live_groups = {row["pgid"] for row in rows if row["pid"] in ids}
        for child in children:
            # returncode None is an unreaped Popen handle. No poll()/wait()
            # occurs here: even an exited, unreaped child keeps its PID and
            # positively binds the session/group created by start_new_session.
            if child.returncode is None:
                try:
                    if os.getpgid(child.pid) == child.pid:
                        live_groups.add(child.pid)
                        ids.add(child.pid)
                except ProcessLookupError:
                    pass
        ids.update(row["pid"] for row in rows if row["pgid"] in live_groups
                   and row["pgid"] in group_origins)
        changed = True
        while changed:
            previous = len(ids)
            ids.update(row["pid"] for row in rows if row["ppid"] in ids)
            changed = len(ids) != previous
        matched = [row for row in rows if row["pid"] in ids]
        for row in matched:
            owned[row["pid"]] = row["birth"]
        return matched

    def joined_process(row, rows):
        # Only a live PID/birth anchor qualifies a frozen foreign forecast.
        # Compilers may create a new process group; follow their observed PPID
        # ancestry in this same snapshot, never a matching group by itself.
        if not any(p["pid"] == row["pid"] and p["birth"] == row["birth"] for p in rows):
            return False
        for forecast in join["foreign_forecasts"]:
            for identity in forecast["identities"]:
                if not any(p["pid"] == identity["pid"] and p["birth"] == identity["birth"] for p in rows):
                    continue
                descendants = {identity["pid"]}
                while True:
                    children = {p["pid"] for p in rows if p["ppid"] in descendants}
                    if children.issubset(descendants):
                        break
                    descendants.update(children)
                if row["pid"] in descendants:
                    return True
        return False

    def admission(deadline=None):
        deadline = min(work_deadline,deadline) if deadline is not None else work_deadline
        rows,sample = snapshot(deadline)
        own = observe_owned(rows)
        own += [row for row in rows if row["pid"] == os.getpid()]
        own_ids = {row["pid"] for row in own}
        sample["own_RSS"] = sum(row["rss"] for row in own)
        sample["footprint"] = footprint(deadline)
        sample["own_NEW"] = sample["footprint"]["charged"]
        sample["unjoined_processes"] = [row for row in rows if row["pid"] not in own_ids
            and Path(row["comm"]).name in INTERESTING and not joined_process(row,rows)]
        result["samples"].append(sample)
        peer_ram = sum(item["RAM"] for item in join["foreign_forecasts"])
        peer_new = sum(item["NEW"] for item in join["foreign_forecasts"])
        if time.monotonic()-started > WORK_SECONDS:
            raise RuntimeError("finite work deadline; cleanup budget retained")
        if sample["own_RSS"] > RAM_CAP or sample["own_NEW"] > NEW_CAP:
            raise RuntimeError("owned RAM/NEW cap")
        if sample["available_RAM"] < OS_RAM+UNKNOWN_RAM+PROVIDER_RAM+peer_ram+(RAM_CAP-sample["own_RSS"]):
            raise RuntimeError("remaining RAM does not cofit")
        if sample["free_disk"] < OS_NEW+OLD_OTZ_NEW+UNKNOWN_NEW+PROVIDER_NEW+peer_new+(NEW_CAP-sample["own_NEW"]):
            raise RuntimeError("remaining disk does not cofit")
        if sample["pressure"] != 1:
            raise RuntimeError("memory pressure")
        if sample["unjoined_processes"]:
            raise RuntimeError("new compiler/archive process lacks source-backed join")
        return rows,sample

    def cleanup_owned(deadline):
        # Called after every phase and centrally on every terminal path, even
        # if a launcher already exited normally. Never stop at leader exit.
        for sig in (signal.SIGTERM,signal.SIGKILL):
            remaining(deadline)
            record = {"at":utc(),"signal":sig.name,"pid_signals":[],"group_signals":[]}
            try:
                rows = process_rows(deadline)
                matching = observe_owned(rows)
            except BaseException as error:
                record["observation_error"] = repr(error)
                matching = []
            if not matching and "observation_error" not in record and all(child.returncode is not None for child in children):
                record["remaining_owned"] = []
                result["cleanup"].append(record)
                return
            # A still-unreaped Popen handle plus its newly created session is
            # a positive fallback when the initial birth probe failed. It is
            # never used for a reaped launcher or an arbitrary remembered PID.
            signaled_groups = set()
            for child in children:
                remaining(deadline)
                if child.returncode is None:
                    try:
                        if os.getpgid(child.pid) == child.pid:
                            os.killpg(child.pid,sig)
                            signaled_groups.add(child.pid)
                            record["group_signals"].append({"pgid":child.pid,"proof":"unreaped_owned_Popen_and_own_session"})
                    except ProcessLookupError:
                        pass
            for row in reversed(matching):
                remaining(deadline)
                if row["pgid"] in signaled_groups:
                    continue
                try:
                    os.kill(row["pid"],sig)
                    record["pid_signals"].append({"pid":row["pid"],"birth":row["birth"]})
                except ProcessLookupError:
                    pass
            result["cleanup"].append(record)
            wait_until = min(deadline,time.monotonic()+2)
            for child in children:
                if child.returncode is None:
                    try:
                        child.wait(timeout=remaining(wait_until,2))
                    except subprocess.TimeoutExpired:
                        pass
                    except TimeoutError:
                        break
            rows = process_rows(deadline)
            survivors = observe_owned(rows)
            record["remaining_owned"] = survivors
            if not survivors and all(child.returncode is not None for child in children):
                return
        raise RuntimeError("owned descendants have not returned within cleanup deadline")

    def verify_inputs(deadline):
        observed = {}
        for relative,expected in manifest["inputs"].items():
            remaining(deadline)
            path = inputs/relative
            if not path.resolve().is_relative_to(inputs.resolve()) or path.is_symlink():
                raise RuntimeError("input path escaped frozen packet")
            raw = path.read_bytes()
            observed[relative] = {"bytes":len(raw),"sha256":sha(raw)}
            if len(raw) != expected["bytes"] or sha(raw) != expected["sha256"]:
                raise RuntimeError("frozen input differs: "+relative)
        if sha((inputs/"MANIFEST.json").read_bytes()) != args.manifest_sha256:
            raise RuntimeError("manifest changed")
        return observed

    def phase(label,argv,limit):
        admission()
        record = {"name":label,"argv":argv,"started_at":utc()}
        result["phases"].append(record)
        stdout_path = root/"logs"/(label+".stdout")
        stderr_path = root/"logs"/(label+".stderr")
        with stdout_path.open("wb") as stdout,stderr_path.open("wb") as stderr:
            tick = time.monotonic()
            phase_deadline = min(work_deadline,tick+limit)
            child = subprocess.Popen(argv,cwd=root,env=env,stdout=stdout,stderr=stderr,start_new_session=True)
            children.append(child)
            group_origins[child.pid] = {"created_by":"Popen_start_new_session","phase":label}
            birth = None
            child_record = {"pid":child.pid,"pgid":child.pid,"birth":None}
            result["children"].append(child_record)
            record["pid"] = child.pid
            try:
                identity = subprocess.run(["/bin/ps","-p",str(child.pid),"-o","lstart="],
                                          capture_output=True,text=True,timeout=remaining(phase_deadline))
                birth = identity.stdout.strip() if identity.returncode == 0 else None
                if birth:
                    owned[child.pid] = birth
                child_record["birth"] = birth
                # Capture the session while its Popen handle is unreaped,
                # including an immediate-exit leader with surviving children.
                observe_owned(process_rows(phase_deadline))
                while child.poll() is None:
                    remaining(phase_deadline)
                    admission(phase_deadline)
                    try:
                        child.wait(timeout=remaining(phase_deadline,0.25))
                    except subprocess.TimeoutExpired:
                        pass
                record["exit"] = child.wait()
            except BaseException:
                cleanup_owned(cleanup_deadline)
                record["exit"] = child.returncode
                raise
            finally:
                record["duration"] = time.monotonic()-tick
                record["stdout_sha256"] = sha(stdout_path.read_bytes())
                record["stderr_sha256"] = sha(stderr_path.read_bytes())
        rows = process_rows(work_deadline)
        record["remaining_owned"] = observe_owned(rows)
        if record["remaining_owned"]:
            cleanup_owned(cleanup_deadline)
            raise RuntimeError("owned process group has not returned")
        return record["exit"],stdout_path.read_text()

    try:
        result["source_pins_before"] = verify_inputs(work_deadline)
        for forecast in join["foreign_forecasts"]:
            assert forecast["covered_seconds"] >= TOTAL_SECONDS and forecast["basis"]
            assert isinstance(forecast["RAM"],int) and forecast["RAM"] >= 0
            assert isinstance(forecast["NEW"],int) and forecast["NEW"] >= 0
            for pin in forecast["source_pins"]:
                assert sha(Path(pin["path"]).read_bytes()) == pin["sha256"], "foreign source changed"
        result["admission"] = admission()[1]
        code,text = phase("toolchain",["/usr/bin/xcrun","--find","swiftc"],5)
        assert code == 0
        swiftc = text.strip()
        code,text = phase("sdk",["/usr/bin/xcrun","--sdk","macosx","--show-sdk-path"],5)
        assert code == 0
        sdk = text.strip()
        code,text = phase("swift-version",[swiftc,"--version"],5)
        assert code == 0
        result["toolchain"] = {"swiftc":swiftc,"sdk":sdk,"version":text.strip()}
        common = [str(inputs/name) for name in manifest["inputs"] if name.startswith("common/")]
        shared = common+[str(inputs/"generated/Ports.swift"),str(inputs/"generated/Controls.swift")]
        oracle = json.loads((inputs/"ORACLE.json").read_bytes())
        for variant in ("baseline","candidate"):
            bundle = root/(variant+".app")
            executable = bundle/"Contents/MacOS/controls"
            executable.parent.mkdir(parents=True)
            shutil.copyfile(inputs/"Info.plist",bundle/"Contents/Info.plist")
            command = ["/usr/bin/time","-l",swiftc,"-j","1","-parse-as-library","-swift-version","6",
                       "-strict-concurrency=complete","-module-name","Maktabah","-sdk",sdk,
                       "-target",platform.machine()+"-apple-macos15.0","-module-cache-path",str(root/"ModuleCache"),
                       str(inputs/variant/"ResultsViewManager.swift"),*shared,"-o",str(executable)]
            code,_ = phase(variant+"-compile",command,90)
            if code != 0:
                raise RuntimeError(variant+" compile failed; no product verdict")
            code,text = phase(variant+"-runtime",["/usr/bin/time","-l",str(executable)],20)
            report = json.loads(text)
            cases = report["cases"]
            qualifications = report["qualification"]
            assert [case["name"] for case in cases] == oracle["cases"]
            assert [case["name"] for case in qualifications] == oracle["qualification"]
            assert all(type(case["passed"]) is bool for case in cases+qualifications)
            assert all(case["passed"] == (case["actual"] == case["expected"]) for case in cases)
            if not all(case["passed"] for case in qualifications):
                raise RuntimeError(variant+" component qualification failed")
            failures = [case["name"] for case in cases if not case["passed"]]
            expected_failures = oracle["baseline_failures"] if variant == "baseline" else []
            result["comparisons"][variant] = {"exit":code,"passed":len(cases)-len(failures),
                "failed":len(failures),"failures":failures,"qualifications_passed":len(qualifications),
                "binary_sha256":sha(executable.read_bytes()),"report":report}
            if failures != expected_failures or code != (1 if expected_failures else 0):
                raise RuntimeError(variant+" differs from frozen literal oracle")
        result["source_pins_after"] = verify_inputs(work_deadline)
        assert result["source_pins_after"] == result["source_pins_before"]
        result["status"] = "COMPARISON_MATCHED_PENDING_CLOSURE"
    except BaseException as error:
        result["status"] = "REFUSED_OR_FAILED"
        result["error"] = repr(error)
    finally:
        # A comparison never becomes PASS until cleanup, both separate
        # process observations, pins, disk cap and total deadline all succeed.
        final_errors = []
        closure_complete = False
        try:
            cleanup_owned(cleanup_deadline)
        except BaseException as error:
            final_errors.append("cleanup: "+repr(error))
        try:
            observations = []
            groups = {child["pgid"] for child in result["children"]}
            for index in range(2):
                rows = process_rows(closure_deadline)
                survivors = observe_owned(rows)
                ambiguous = [row for row in rows if row["pgid"] in groups and row not in survivors]
                observations.append({"at":utc(),"remaining_owned":survivors,"ambiguous_old_groups":ambiguous})
                if index == 0:
                    time.sleep(remaining(closure_deadline,0.2))
            result["closure"] = observations
            result["owned_observed_identities"] = owned
            result["own_NEW_final"] = footprint(closure_deadline)
            if result["own_NEW_final"]["charged"] > NEW_CAP:
                final_errors.append("final owned NEW cap")
            if any(row["remaining_owned"] or row["ambiguous_old_groups"] for row in observations):
                final_errors.append("owned or ambiguous processes remain")
            if any(child.returncode is None for child in children):
                final_errors.append("unreaped owned launcher")
            closure_complete = all(not row["remaining_owned"] and not row["ambiguous_old_groups"] for row in observations) and all(child.returncode is not None for child in children)
            result["source_pins_final"] = verify_inputs(closure_deadline)
            if result["source_pins_final"] != result.get("source_pins_before"):
                final_errors.append("final source pins differ")
            if any(record["pid_signals"] or record["group_signals"] for record in result["cleanup"]):
                final_errors.append("forced owned-process cleanup was required")
        except BaseException as error:
            final_errors.append("closure: "+repr(error))
        result["duration_before_receipt"] = time.monotonic()-started
        result["before_receipt_at"] = utc()
        if time.monotonic() >= closure_deadline:
            final_errors.append("receipt deadline reserve exhausted")
        result["final_errors"] = final_errors
        if final_errors:
            result["status"] = "REFUSED_OR_FAILED"
        elif result["status"] == "COMPARISON_MATCHED_PENDING_CLOSURE":
            result["status"] = "RED_GREEN"
        result["future_RAM"] = result["future_NEW"] = 0 if closure_complete else None
        target = root/"RESULT.json"
        # Serialize the complete receipt once and mechanically keep it within
        # the reserve already charged to NEW. Leave room for a small failure
        # diagnostic; an oversized record is never written to bypass the cap.
        payload = (json.dumps(result,indent=2,sort_keys=True)+"\n").encode()
        receipt_errors = []
        actual_usage = None

        def replace_with_failure(raw):
            nonlocal payload
            try:
                if target.write_bytes(raw) != len(raw):
                    raise RuntimeError("short failure receipt write")
                payload = raw
            except BaseException as write_error:
                receipt_errors.append("failure receipt write: "+repr(write_error)[:512])
                # Invalidate only our unqualified receipt. All other original
                # inputs and phase logs remain untouched.
                try:
                    target.unlink(missing_ok=True)
                except BaseException as unlink_error:
                    receipt_errors.append("receipt invalidation failed: "+repr(unlink_error)[:512])

        try:
            remaining(closure_deadline)
            if len(payload) > RECEIPT_RESERVE-4096:
                raise RuntimeError("encoded receipt exceeds reserved bytes")
            if target.write_bytes(payload) != len(payload):
                raise RuntimeError("short receipt write")
            remaining(hard_deadline)
            actual = target.read_bytes()
            if len(actual) != len(payload) or sha(actual) != sha(payload):
                raise RuntimeError("receipt readback differs")
            actual_usage = footprint(hard_deadline)
            if actual_usage["charged"] > NEW_CAP:
                raise RuntimeError("post-write allocated NEW cap")
            remaining(hard_deadline)
        except BaseException as error:
            receipt_errors.append(repr(error)[:1024])
            result["status"] = "REFUSED_OR_FAILED"
            # Never leave a green artifact after failed receipt finalization.
            # The small terminal record points to the already retained phase
            # logs/manifest. No oversized full payload is written elsewhere.
            failure = {"status":"REFUSED_OR_FAILED","receipt_errors":receipt_errors,
                       "full_receipt_bytes":len(payload),"full_receipt_sha256":sha(payload),
                       "manifest_sha256":args.manifest_sha256,"join_sha256":args.join_sha256,
                       "closure_counts":[{"remaining_owned":len(item["remaining_owned"]),
                            "ambiguous_old_groups":len(item["ambiguous_old_groups"])} for item in result.get("closure",[])],
                       "future_RAM":result.get("future_RAM"),"future_NEW":result.get("future_NEW"),
                       "original_error":str(result.get("error"))[:512]}
            failure_payload = (json.dumps(failure,indent=2,sort_keys=True)+"\n").encode()
            if len(failure_payload) > 4096:
                failure_payload = (json.dumps({"status":"REFUSED_OR_FAILED",
                    "receipt_errors":["failure diagnostic exceeded bounded record"],
                    "manifest_sha256":args.manifest_sha256},sort_keys=True)+"\n").encode()
            replace_with_failure(failure_payload)
        # These terminal values are measured after receipt I/O and post-write
        # accounting. They are emitted in the provider's actual command
        # receipt, rather than mislabeled as totals inside an earlier file.
        actual_duration = time.monotonic()-started
        actual_end = utc()
        if actual_duration > TOTAL_SECONDS:
            result["status"] = "REFUSED_OR_FAILED"
            if not receipt_errors:
                receipt_errors.append("actual total deadline after receipt I/O")
                failure_payload = (json.dumps({"status":"REFUSED_OR_FAILED","receipt_errors":receipt_errors,
                    "manifest_sha256":args.manifest_sha256,"duration":actual_duration},sort_keys=True)+"\n").encode()
                replace_with_failure(failure_payload)
                actual_duration = time.monotonic()-started
                actual_end = utc()
        print(json.dumps({"result":str(target),"sha256":sha(payload) if target.exists() else None,"status":result["status"],
                          "duration":actual_duration,"ended_at":actual_end,"error":result.get("error"),
                          "receipt_errors":receipt_errors,"receipt_bytes":len(payload),"post_write_usage":actual_usage,
                          "comparisons":{name:{key:value[key] for key in ("passed","failed","exit")}
                                         for name,value in result["comparisons"].items()},
                          "closure":result.get("closure")}))
    return 0 if result["status"] == "RED_GREEN" and result.get("future_RAM") == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
