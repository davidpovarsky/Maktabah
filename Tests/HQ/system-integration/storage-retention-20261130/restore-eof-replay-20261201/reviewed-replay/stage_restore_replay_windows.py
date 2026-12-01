"""Stage reviewed durability source or qualify only the existing synthetic ciphertext."""
import base64, configparser, ctypes, datetime, hashlib, json, os, pathlib, stat, subprocess, sys, time
from ctypes import wintypes

if len(sys.argv) > 1 and sys.argv[1] == "--owned-worker":
    raw = sys.stdin.buffer.read(65537)
    if len(raw) > 65536:
        raise RuntimeError("Worker request exceeds bound")
    request = json.loads(raw)
    environment = dict(os.environ)
    environment.update(request["publicEnvironment"])
    # The parent opens exclusive durable log files before launch. The original
    # command writes to those handles directly, even if this worker is killed.
    result = subprocess.run(request["args"], input=base64.b64decode(request["stdin"]),
                            stdout=sys.stdout.buffer, stderr=sys.stderr.buffer, env=environment)
    raise SystemExit(result.returncode)

import shlex,zlib
MODE=sys.argv[1] if len(sys.argv)>1 else ""
if MODE!="stage":raise RuntimeError("Only exact scope01 source staging is allowed")
PYTHON=pathlib.Path(r"C:\Users\DAVID\AppData\Local\Programs\Python\Python312\python.exe")
INPUT = pathlib.Path(r"C:\ProgramData\SentinelX\uploads\system-native-gc-durability-review-20261201\scope01\v4-restore-replay")
ROOT = pathlib.Path(r"C:\Users\DAVID\Code\Maktabah-system-integration-evidence-20261130\native-gc-scope01-restore-replay-stage4")
PINS = {'replay_existing_products.py': 'e62b3ea0513231a4d15a7f315ebcf524304ca560f84cfa505eaab38ebc3284f3', 'restore_stream.py': '4b64937994bfc66960961d0fa1cb3a57288de509cd68f6f8be444d5a81e9f6e2', 'REPLAY_PLAN.json': 'faff834a7f60df569993e0560ba52f6094ac2fbdf7211aede5b587751c6bb081'}
SSH=["ssh","-T","-o","BatchMode=yes","-o","ConnectTimeout=12","-o","StrictHostKeyChecking=yes","-o","UpdateHostKeys=no","-o","ControlMaster=no","-o","ControlPath=none","scaleway-mac"]
START=time.monotonic();DEADLINE=START+(90 if MODE=="stage" else 330)
RESULT={"schema":"otzaria.windows-native-transport-owner/1","status":"PRECHECK","mode":MODE,
"startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"projectArtifactsOffloaded":0,"retiredSources":0,
"nativeAcceptance":False,"settledCommands":[],"remoteAllocationWindowHandbackAllowed":False}
OWNED_ROOT=False

def need(condition, message):
    if not condition:
        raise RuntimeError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def encoded(data):
    return (json.dumps(data, sort_keys=True, separators=(",", ":")) + "\n").encode()

def physical(path, exists=True):
    for part in [path, *path.parents]:
        if not os.path.lexists(part):
            need(part == path and not exists, "Missing physical ancestor: " + str(part))
            continue
        info = part.lstat()
        need(not info.st_file_attributes & 0x400, "Reparse point is outside probe scope: " + str(part))
    return path

def save(name, raw):
    target = ROOT / name
    with target.open("xb") as stream:
        stream.write(raw)
        stream.flush()
        os.fsync(stream.fileno())


class BasicLimits(ctypes.Structure):
    _fields_ = [("per_process", ctypes.c_longlong), ("per_job", ctypes.c_longlong),
                ("flags", wintypes.DWORD), ("min_working", ctypes.c_size_t),
                ("max_working", ctypes.c_size_t), ("process_limit", wintypes.DWORD),
                ("affinity", ctypes.c_size_t), ("priority", wintypes.DWORD),
                ("scheduling", wintypes.DWORD)]

class IOCounters(ctypes.Structure):
    _fields_ = [(name, ctypes.c_ulonglong) for name in
                ["read_operations", "write_operations", "other_operations", "read_bytes", "write_bytes", "other_bytes"]]

class ExtendedLimits(ctypes.Structure):
    _fields_ = [("basic", BasicLimits), ("io", IOCounters),
                ("process_memory", ctypes.c_size_t), ("job_memory", ctypes.c_size_t),
                ("peak_process_memory", ctypes.c_size_t), ("peak_job_memory", ctypes.c_size_t)]

class Accounting(ctypes.Structure):
    _fields_ = [(name, ctypes.c_longlong) for name in
                ["user", "kernel", "period_user", "period_kernel"]] + [
                ("faults", wintypes.DWORD), ("total", wintypes.DWORD),
                ("active", wintypes.DWORD), ("terminated", wintypes.DWORD)]

kernel = ctypes.WinDLL("kernel32", use_last_error=True)
kernel.CreateJobObjectW.argtypes = [ctypes.c_void_p, wintypes.LPCWSTR]
kernel.CreateJobObjectW.restype = wintypes.HANDLE
kernel.SetInformationJobObject.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD]
kernel.SetInformationJobObject.restype = wintypes.BOOL
kernel.AssignProcessToJobObject.argtypes = [wintypes.HANDLE, wintypes.HANDLE]
kernel.AssignProcessToJobObject.restype = wintypes.BOOL
kernel.QueryInformationJobObject.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD, ctypes.c_void_p]
kernel.QueryInformationJobObject.restype = wintypes.BOOL
kernel.TerminateJobObject.argtypes = [wintypes.HANDLE, wintypes.UINT]
kernel.TerminateJobObject.restype = wintypes.BOOL
kernel.CloseHandle.argtypes = [wintypes.HANDLE]
kernel.CloseHandle.restype = wintypes.BOOL

def active_processes(job):
    value = Accounting()
    if not kernel.QueryInformationJobObject(job, 1, ctypes.byref(value), ctypes.sizeof(value), None):
        raise ctypes.WinError(ctypes.get_last_error())
    return value.active

def log_receipt(path):
    """Hash a settled owned log without printing potentially private contents."""
    value = physical(path).stat()
    need(value.st_size <= 2*1024**2, "Diagnostic log exceeded its 2 MiB review bound")
    raw = path.read_bytes()
    need(len(raw) == value.st_size, "Settled diagnostic log size changed")
    return {"path":str(path), "bytes":len(raw), "sha256":sha(raw)}


def run(name, args, *, stdin=b"", environment=None, seconds=60):
    need(time.monotonic() + 15 < DEADLINE, "Diagnostic budget exhausted; settlement time retained")
    request = encoded({"args":[str(a) for a in args], "stdin":base64.b64encode(stdin).decode(),
                       "publicEnvironment":environment or {}})
    need(len(request) <= 65536, "Worker request exceeds bound")
    started = time.monotonic()
    RESULT["allocationWindowHandbackAllowed"] = False
    child = None
    assigned = False
    failure = None
    output = error_output = None
    output_path, error_path = ROOT / (name + ".stdout.log"), ROOT / (name + ".stderr.log")
    save(name + ".START.json", encoded({"name":name,"args":[str(a) for a in args],
                                      "publicEnvironment":environment or {},
                                      "stdinSHA256":sha(stdin),
                                      "startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),
                                      "durableStdoutPath":str(output_path),
                                      "durableStderrPath":str(error_path)}))
    job = kernel.CreateJobObjectW(None, None)
    if not job:
        save(name + ".TERMINAL.json", encoded({"name":name,"error":"CreateJobObject failed",
                                               "lastError":ctypes.get_last_error(),
                                               "workerCreated":False,"activeProcessesAfter":0}))
        raise RuntimeError("Could not create an owned Windows job")
    try:
        limits = ExtendedLimits()
        limits.basic.flags = 0x2000
        if not kernel.SetInformationJobObject(job, 9, ctypes.byref(limits), ctypes.sizeof(limits)):
            raise ctypes.WinError(ctypes.get_last_error())
        output = output_path.open("xb", buffering=0)
        error_output = error_path.open("xb", buffering=0)
        os.fsync(output.fileno())
        os.fsync(error_output.fileno())
        child = subprocess.Popen([str(PYTHON), str(pathlib.Path(__file__).resolve()), "--owned-worker"],
                                 stdin=subprocess.PIPE, stdout=output, stderr=error_output,
                                 creationflags=subprocess.CREATE_NEW_PROCESS_GROUP)
        save(name + ".PID.json", encoded({"name":name,"workerPID":child.pid,"stdinNotReleased":True}))
        # No command starts until this blocked worker belongs to our JobObject.
        if not kernel.AssignProcessToJobObject(job, wintypes.HANDLE(child._handle)):
            error = ctypes.get_last_error()
            child.kill()
            child.wait(timeout=10)
            raise ctypes.WinError(error)
        assigned = True
        timeout = min(seconds, DEADLINE - time.monotonic() - 15)
        try:
            child.communicate(request, timeout=timeout)
        except subprocess.TimeoutExpired:
            need(bool(kernel.TerminateJobObject(job,124)), "Owned Windows job termination failed")
            child.communicate(timeout=10)
            raise RuntimeError(name + ": owned command deadline expired; direct logs retained")
        need(active_processes(job) == 0, name + ": worker left descendants")
        os.fsync(output.fileno())
        os.fsync(error_output.fileno())
        row = {"name":name,"workerPID":child.pid,"exitCode":child.returncode,
               "activeProcessesAfter":0,"elapsedSeconds":round(time.monotonic()-started,3),
               "stdout":log_receipt(output_path),"stderr":log_receipt(error_path)}
        RESULT["settledCommands"].append(row)
        save(name + ".command.json", encoded({"args":[str(a) for a in args],
                                              "publicEnvironment":environment or {},**row}))
        need(child.returncode == 0, name + ": command exit " + str(child.returncode))
        return output_path.read_bytes()
    except BaseException as error:
        failure = {"type":type(error).__name__,"message":str(error)}
        raise
    finally:
        terminal = {"name":name,"workerPID":child.pid if child is not None else None,
                    "workerExitCode":child.poll() if child is not None else None,
                    "failure":failure,"assignedToJob":assigned,
                    "elapsedSeconds":round(time.monotonic()-started,3)}
        try:
            if child is not None and not assigned and child.poll() is None:
                child.kill()
                child.wait(timeout=10)
            if child is not None and (child.poll() is None or active_processes(job)):
                terminal["terminationRequested"] = True
                need(bool(kernel.TerminateJobObject(job,125)), "Owned Windows job termination failed")
                child.wait(timeout=10)
                until = time.monotonic() + 5
                while active_processes(job) and time.monotonic() < until:
                    time.sleep(.05)
            terminal["activeProcessesAfter"] = active_processes(job)
            terminal["workerExitCode"] = child.poll() if child is not None else None
            need(terminal["activeProcessesAfter"] == 0, "Owned job remains active; retain diagnostic ownership")
        except BaseException as error:
            terminal["settlementError"] = {"type":type(error).__name__,"message":str(error)}
            raise
        finally:
            # Direct command logs survive all timeout/error paths. Synchronize and
            # record them after owned descendants have settled, then close handles.
            for label, stream, path in (("stdout",output,output_path),
                                        ("stderr",error_output,error_path)):
                if stream is not None:
                    try:
                        os.fsync(stream.fileno())
                        terminal[label] = log_receipt(path)
                    except BaseException as error:
                        terminal[label + "CustodyError"] = {
                            "type":type(error).__name__,"message":str(error)}
                    finally:
                        stream.close()
            terminal["jobHandleClosed"] = bool(kernel.CloseHandle(job))
            save(name + ".TERMINAL.json", encoded(terminal))
            RESULT["allocationWindowHandbackAllowed"] = (
                terminal.get("activeProcessesAfter") == 0 and terminal["jobHandleClosed"])
            need(not any(key.endswith("CustodyError") for key in terminal),
                 "Direct diagnostic logs were retained but their custody check failed")

STAGER = 'import datetime,fcntl,hashlib,json,os,pathlib,subprocess,sys,zlib\nSTATE=pathlib.Path("/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130/legacy-products-01-controller-20261130")\nORIGINAL=STATE/"code-gc-durable-895164a2"\nCODE=STATE/"code-restore-replay-e62b3ea0"\nexpected={\'restore_stream.py\':\'4b64937994bfc66960961d0fa1cb3a57288de509cd68f6f8be444d5a81e9f6e2\',\'replay_existing_products.py\':\'e62b3ea0513231a4d15a7f315ebcf524304ca560f84cfa505eaab38ebc3284f3\',\'REPLAY_PLAN.json\':\'faff834a7f60df569993e0560ba52f6094ac2fbdf7211aede5b587751c6bb081\'}\nprior={\'controller.py\':\'895164a2f577af636d36a290a717e912f5da9bb965139ecd8c7a42b90bb5fcd0\',\'gc_archive_transport.py\':\'4f8b1a8e275681424c2fde00a57a7b8287aa2f19622f934c7568b3ea1015c586\',\'gc_cipher_durability.py\':\'cc07744de64dc2d97b39485e63316c96ab6297fe22f84d701a97c9199f4c237b\',\'native_metadata.py\':\'4560cb655f892cae8327f60f6e5e01f7f32ec340b7c3f79d00fa305d7a68f3d4\',\'stream_control.py\':\'3b809d6a568fb513fbe20f056b98eda79a0f39a66522a970c851d009a0b3ace5\',\'SOURCE_BINDING.json\':\'64489dd8d74ea7b3d611e4214e9b48fffb7da48e36d4d7b0daa03f78da19a5c4\',\'adopt_existing_capsule.py\':\'ca215f1493ecb62beb0838ed7f10ade82378878d9e41d98757b134febbd9a6a6\',\'adopt_existing_capsule_v3.py\':\'c5d42e0c8d6dadd64444d6a04cefac871bdfd8c2fcdd13b73d4866e2e58bf8d2\'}\nsha=lambda raw:hashlib.sha256(raw).hexdigest()\ndef physical(p):\n assert p.resolve(strict=True)==p and all(not x.is_symlink() for x in [p,*p.parents])\ndef free():\n p=subprocess.run(["/bin/df","-k","/System/Volumes/Data"],capture_output=True,text=True,check=True,timeout=10)\n return int(p.stdout.splitlines()[-1].split()[3])*1024\nheld=[];result={"schema":"otzaria.native-transport-source-stage/1","status":"STARTED","at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"payloadTransfers":0,"originalSourceChanged":False,"allocationWindowHandbackAllowed":False}\nfailure=None\ntry:\n assert os.getuid()==501\n physical(STATE);physical(ORIGINAL)\n raw=sys.stdin.buffer.read(65537);assert len(raw)<=65536\n decoder=zlib.decompressobj();payload=decoder.decompress(raw,196609)\n assert len(payload)<=196608 and decoder.eof and not decoder.unconsumed_tail and not decoder.unused_data\n packet=json.loads(payload);assert set(packet)==set(expected) and all(isinstance(x,str) for x in packet.values())\n values={name:value.encode("utf-8") for name,value in packet.items()}\n assert sum(map(len,values.values()))<=128*1024\n assert {name:sha(value) for name,value in values.items()}==expected\n assert ORIGINAL.stat().st_uid==501 and {p.name for p in ORIGINAL.iterdir()}==set(prior)\n for name,digest in prior.items():\n  p=ORIGINAL/name;physical(p);assert p.is_file() and p.stat().st_uid==501 and sha(p.read_bytes())==digest\n plan=json.loads(values["REPLAY_PLAN.json"])\n preserved={}\n for key in ("originalPlan","failedAttempt"):\n  p=pathlib.Path(plan[key]["path"]);physical(p);assert p.stat().st_size<=400000\n  assert sha(p.read_bytes())==plan[key]["sha256"];preserved[key]=plan[key]\n binding=json.loads((ORIGINAL/"SOURCE_BINDING.json").read_bytes())\n for key in ("originalPreparedPlan","existingCompatibilityProof","existingDurabilityProof"):\n  p=pathlib.Path(binding[key]["path"]);physical(p)\n  assert sha(p.read_bytes())==binding[key]["sha256"];preserved[key]=binding[key]\n for path in [pathlib.Path("/Users/m1/.local/state/mac-storage/maintenance.lock"),pathlib.Path("/Users/m1/caches/.scaleway-cache-maintenance.lock")]:\n  physical(path);f=path.open("r+");held.append(f);fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)\n result["freeBeforeBytes"]=free()\n assert result["freeBeforeBytes"]>=2*1024**3+32*1024**2+256*1024\n assert not os.path.lexists(CODE)\n source=pathlib.Path(binding["source"]);physical(source);assert source.is_dir()\n CODE.mkdir(mode=0o700)\n for name,value in values.items():\n  with (CODE/name).open("xb") as f:\n   f.write(value);f.flush();os.fsync(f.fileno())\n  assert sha((CODE/name).read_bytes())==expected[name]\n for p in (CODE,STATE):\n  fd=os.open(p,os.O_RDONLY)\n  try:os.fsync(fd)\n  finally:os.close(fd)\n assert all(sha((ORIGINAL/name).read_bytes())==digest for name,digest in prior.items())\n result.update(status="EXACT_NATIVE_TRANSPORT_SOURCE_STAGED",codeDirectory=str(CODE),files=expected,preservedInputs=preserved,stagedBytes=sum(map(len,values.values())),freeAfterBytes=free())\nexcept BaseException as error:\n failure=error;result.update(status="SOURCE_STAGE_REFUSED_OR_PARTIAL_RETAINED",error={"type":type(error).__name__,"message":str(error)})\nfinally:\n for f in reversed(held):f.close()\n result.update(finishedAt=datetime.datetime.now(datetime.timezone.utc).isoformat(),allocationWindowHandbackAllowed=True)\n print(json.dumps(result,sort_keys=True),flush=True)\nif failure is not None:raise failure\n'
QUALIFIER = "import base64,hashlib,json,os,pathlib,runpy,sys\nCODE=pathlib.Path(\"/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130/legacy-products-05-controller-20261130/code-gc-durable-cc07744d\")\nOUT=CODE.parent.parent/\"gc-native-transport-20261130/durability-cc07744d\"\nexpected={\"gc_cipher_durability.py\":\"cc07744de64dc2d97b39485e63316c96ab6297fe22f84d701a97c9199f4c237b\",\"controller.py\":\"53a1188dd69d7f84bb5964fd1e555249d143953888af81e690efda0987122dea\",\"gc_archive_transport.py\":\"4f8b1a8e275681424c2fde00a57a7b8287aa2f19622f934c7568b3ea1015c586\",\"native_metadata.py\":\"4560cb655f892cae8327f60f6e5e01f7f32ec340b7c3f79d00fa305d7a68f3d4\",\"stream_control.py\":\"3b809d6a568fb513fbe20f056b98eda79a0f39a66522a970c851d009a0b3ace5\"}\nassert os.getuid()==501 and CODE.resolve(strict=True)==CODE and all(not p.is_symlink() for p in [CODE,*CODE.parents])\nassert not os.path.lexists(OUT),\"No automatic qualification restart\"\nfor name,digest in expected.items():\n p=CODE/name;assert not p.is_symlink() and hashlib.sha256(p.read_bytes()).hexdigest()==digest\nsys.dont_write_bytecode=True;sys.path.insert(0,str(CODE))\nsys.argv=[str(CODE/\"controller.py\"),\"qualify-durability\",\"--output\",str(OUT),\"--proof\",\"/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130/gc-native-transport-20261130/readback-4f8b1a8e/RESULT.json\",\"--proof-sha256\",\"a64cd5c6b0dafcfa37220ffeffa43da54af5af668f3615806031f8b5aa22423a\"]\nfailure=None\ntry:runpy.run_path(str(CODE/\"controller.py\"),run_name=\"__main__\")\nexcept BaseException as error:failure=error\nreceipt=OUT/\"RESULT.json\"\nif receipt.exists():\n assert not receipt.is_symlink() and receipt.stat().st_size<=65536\n raw=receipt.read_bytes()\n print(json.dumps({\"kind\":\"EXACT_MAC_QUALIFICATION_RESULT\",\"path\":str(receipt),\"bytes\":len(raw),\"sha256\":hashlib.sha256(raw).hexdigest(),\"contentBase64\":base64.b64encode(raw).decode()},sort_keys=True),flush=True)\nelif not (OUT/\"RUNNING.json\").exists():\n print(json.dumps({\"kind\":\"PRE_QUALIFICATION_REFUSAL\",\"allocationWindowHandbackAllowed\":True,\"remoteWorkerStarted\":False},sort_keys=True),flush=True)\nif failure is not None:raise failure\n"

def remote_receipt(name):
    path=ROOT/(name+".stdout.log")
    if not path.exists():return
    raw=path.read_bytes();need(len(raw)<=2*1024**2,"Remote proof output exceeds bound")
    for line in reversed(raw.splitlines()):
        try:value=json.loads(line)
        except (ValueError,UnicodeDecodeError):continue
        if MODE=="stage" and value.get("schema")=="otzaria.native-transport-source-stage/1":
            RESULT["macSourceStage"]=value
            RESULT["remoteAllocationWindowHandbackAllowed"]=value.get("allocationWindowHandbackAllowed") is True
            save("MAC_SOURCE_STAGE.json",encoded(value));return
        if value.get("kind")=="PRE_QUALIFICATION_REFUSAL":
            RESULT["macPrequalification"]=value
            RESULT["remoteAllocationWindowHandbackAllowed"]=value.get("allocationWindowHandbackAllowed") is True
            return
        if value.get("kind")=="EXACT_MAC_QUALIFICATION_RESULT":
            content=base64.b64decode(value["contentBase64"],validate=True)
            need(len(content)==value["bytes"] and len(content)<=65536 and sha(content)==value["sha256"],"Exact Mac receipt custody differs")
            actual=json.loads(content)
            save("MAC_RESULT.exact.json",content)
            RESULT["macResult"]={"path":value["path"],"sha256":value["sha256"],"status":actual["status"]}
            RESULT["remoteAllocationWindowHandbackAllowed"]=actual.get("allocationWindowHandbackAllowed") is True
            if actual["status"]=="MAC_CIPHER_DURABILITY_SYNTHETIC_PASS":
                need(actual["readback"]=={"bytes":2208,"sha256":"7b0305c05670dfe7c817c76364bb059b67c220dc0a80a3fbb2bc37f36317330f"} and
                     actual["moduleSHA256"]==PINS["gc_cipher_durability.py"],"Actual Mac proof source/bytes differ")
            return

name="01-stage-source" if MODE=="stage" else "01-mac-qualification"
failure=None
try:
    need(os.name=="nt" and pathlib.Path(sys.executable).resolve()==PYTHON.resolve(),"Wrong Windows owner")
    need(not os.path.lexists(physical(ROOT,False)),"Fresh evidence directory required; no automatic restart")
    contents={name:physical(INPUT/name).read_bytes() for name in PINS}
    need({name:sha(raw) for name,raw in contents.items()}==PINS,"Reviewed source/plan differs")
    ROOT.mkdir(mode=0o700);OWNED_ROOT=True
    if MODE=="stage":
        packet=zlib.compress(encoded({name:raw.decode("utf-8") for name,raw in contents.items()}),9)
        need(len(packet)<=32768,"Small reviewed source packet exceeds bound")
        run(name,[*SSH,"/usr/bin/python3 -B -c "+shlex.quote(STAGER)],stdin=packet,seconds=60)
    else:
        run(name,[*SSH,"/usr/bin/python3 -B -c "+shlex.quote(QUALIFIER)],seconds=300)
    remote_receipt(name)
    need(RESULT["remoteAllocationWindowHandbackAllowed"],"Mac owner did not prove settled handback")
    if MODE=="stage":need(RESULT["macSourceStage"]["status"]=="EXACT_NATIVE_TRANSPORT_SOURCE_STAGED","Source staging did not pass")
    else:need(RESULT["macResult"]["status"]=="MAC_CIPHER_DURABILITY_SYNTHETIC_PASS","Mac ciphertext durability did not pass")
    RESULT["status"]="NATIVE_SOURCE_STAGE_PASS" if MODE=="stage" else "MAC_CIPHERTEXT_DURABILITY_PASS"
except BaseException as error:
    failure=error;RESULT.update(status="REFUSED_OR_PARTIAL_RETAINED",error={"type":type(error).__name__,"message":str(error)})
finally:
    if OWNED_ROOT:
        if "macSourceStage" not in RESULT and "macResult" not in RESULT and "macPrequalification" not in RESULT:
            try:remote_receipt(name)
            except BaseException as error:RESULT["receiptCustodyError"]={"type":type(error).__name__,"message":str(error)}
        RESULT["allocationWindowHandbackAllowed"]=bool(RESULT.get("allocationWindowHandbackAllowed") and RESULT["remoteAllocationWindowHandbackAllowed"])
        RESULT.update(finishedAt=datetime.datetime.now(datetime.timezone.utc).isoformat(),elapsedSeconds=round(time.monotonic()-START,3))
        raw=encoded(RESULT);save("RESULT.json",raw)
        print(json.dumps({"status":RESULT["status"],"result":str(ROOT/"RESULT.json"),"sha256":sha(raw),"allocationWindowHandbackAllowed":RESULT["allocationWindowHandbackAllowed"],"nativeAcceptance":False},sort_keys=True),flush=True)
if failure is not None:raise failure
