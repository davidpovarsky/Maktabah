"""One small synthetic original-helper SFTP roundtrip; no real project offload or retirement."""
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

ROOT = pathlib.Path(r"C:\Users\DAVID\Code\Maktabah-system-integration-evidence-20261130\root-archive-fallback-roundtrip3")
HELPER = pathlib.Path(r"C:\Users\DAVID\.local\bin\archive-object.py")
RCLONE = pathlib.Path(r"C:\Users\DAVID\.local\bin\rclone.exe")
CONFIG = pathlib.Path(r"C:\Users\DAVID\AppData\Roaming\rclone\rclone.conf")
CONFIG_BASELINE = pathlib.Path(r"C:\Users\DAVID\AppData\Roaming\rclone\rclone.conf.bak.pre-hf-20261130")
PYTHON = pathlib.Path(r"C:\Users\DAVID\AppData\Local\Programs\Python\Python312\python.exe")
PINS = {HELPER: "967673363d1514d399983a982d16f3594c43da33bb1d420557d54f59d76a0462",
        RCLONE: "acd80683e23151e93bbe0d6ffa74d26e542ec510332f630beecb9944f8d1a623",
        CONFIG: "746dbefd0f2ec565147ed3753d92cf0caba98554f7551bf2adddd95a57eff842",
        CONFIG_BASELINE: "ac0a4adf6eacd47ab486caa736a5cf4ae36dd0a7fda6fcd49c01a32949e816a5"}
VAULT = "/mnt/development/archives/Maktabah-Otzaria-system-integration-20261130"
BACKEND = ":sftp:" + VAULT + "/crypt"
SSH = ["ssh", "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=12",
       "-o", "StrictHostKeyChecking=yes", "development-server"]
OVERRIDES = {
    "RCLONE_CRYPT_REMOTE": BACKEND,
    "RCLONE_CONFIG_DEV_ARCHIVE_CRYPT_REMOTE": BACKEND,
    "RCLONE_SFTP_SSH": "ssh -T -o BatchMode=yes -o ConnectTimeout=12 -o StrictHostKeyChecking=yes development-server",
    "RCLONE_SFTP_HOST": "100.90.102.126",
    "RCLONE_SFTP_USER": "d_povarsky",
    "RCLONE_MAX_DURATION": "45s",
    "RCLONE_TIMEOUT": "15s",
    "RCLONE_CONTIMEOUT": "12s",
    "RCLONE_LOG_LEVEL": "DEBUG",
    "RCLONE_SFTP_DISABLE_HASHCHECK": "true",
}
START = time.monotonic()
DEADLINE = START + 240
RESULT = {"schema": "otzaria.original-helper-sftp-synthetic-roundtrip/1", "status": "PRECHECK",
          "projectArtifactsOffloaded": 0, "retiredSources": 0, "persistentCredentialChanges": 0,
          "newCloudResources": 0, "nativeAcceptance": False, "archiveBackendQualified": False,
          "remoteWritesRequested": 0, "settledCommands": []}
OWNED_ROOT = False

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

def original_archive_semantics():
    """Compare only original archive owners, without returning credential values."""
    def parse(path):
        raw = physical(path).read_bytes()
        need(sha(raw) == PINS[path], "Config input changed during semantic read")
        config = configparser.ConfigParser(interpolation=None)
        config.read_string(raw.decode("utf-8-sig"))
        return config
    def section(config, name, exclude=()):
        need(config.has_section(name), "An original archive section is absent")
        return {key:value for key,value in config.items(name) if key not in exclude}
    current, baseline = parse(CONFIG), parse(CONFIG_BASELINE)
    crypt = section(current, "dev_archive_crypt")
    drive = section(current, "dev_archive_drive", ("token",))
    need(crypt == section(baseline, "dev_archive_crypt"),
         "Original crypt configuration differs from the retained original backup")
    need(drive == section(baseline, "dev_archive_drive", ("token",)),
         "Original backend configuration differs from the retained original backup")
    need(crypt.get("type") == "crypt" and
         crypt.get("remote") == "dev_archive_drive:Development Archive" and
         drive.get("type") == "drive", "Original public archive owners differ")
    crypt_hash = sha(json.dumps(crypt,sort_keys=True,separators=(",",":")).encode())
    drive_hash = sha(json.dumps(drive,sort_keys=True,separators=(",",":")).encode())
    need(crypt_hash == "3bc79d29c26d851f0603be7f66ea9f459cc90408bebafed353d8ac3540335be0" and
         drive_hash == "fc3832b1f1684b787613edc7192a4b5f28a3fefe3e3894be9cde545b33f129ef",
         "Original archive semantics differ from the actual reviewed comparison")
    return {"originalCryptExactlyMatchesRetainedBackup":True,
            "originalBackendExcludingTokenExactlyMatchesRetainedBackup":True,
            "cryptSectionOpaqueSHA256":crypt_hash,
            "backendNonTokenOpaqueSHA256":drive_hash,
            "currentFullConfigSHA256":PINS[CONFIG],
            "retainedBackupSHA256":PINS[CONFIG_BASELINE]}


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


VAULT_OBSERVATION = r'''
import os,pathlib,json,hashlib,socket,stat,itertools,pwd
vault=pathlib.Path("/mnt/development/archives/Maktabah-Otzaria-system-integration-20261130")
assert socket.gethostname()=="development-server" and os.getuid()==1001 and pwd.getpwuid(os.getuid()).pw_name=="d_povarsky"
for p in [vault,*vault.parents]:
 assert not p.is_symlink()
assert vault.resolve(strict=True)==vault and vault.is_dir()
with os.scandir(vault) as entries:names=sorted(x.name for x in itertools.islice(entries,3))
assert names==["BACKEND.json","crypt"],"Existing exact vault membership differs"
def identity(s):return {k:getattr(s,k) for k in ("st_dev","st_ino","st_mode","st_uid","st_gid","st_size","st_mtime_ns","st_ctime_ns","st_nlink")}
marker=vault/"BACKEND.json";crypt=vault/"crypt"
m=marker.lstat();c=crypt.lstat()
assert stat.S_ISREG(m.st_mode) and m.st_uid==1001 and m.st_gid==1003 and m.st_nlink==1 and stat.S_IMODE(m.st_mode)==0o600 and m.st_size==351
assert stat.S_ISDIR(c.st_mode) and c.st_uid==1001 and c.st_gid==1003 and stat.S_IMODE(c.st_mode)==0o2700
with marker.open("rb") as f:
 assert identity(os.fstat(f.fileno()))==identity(m)
 raw=f.read(352)
 assert len(raw)==351 and identity(os.fstat(f.fileno()))==identity(m)
assert identity(marker.lstat())==identity(m) and hashlib.sha256(raw).hexdigest()=="75be5c2d75c33fb9f0cfe54f6cf7d67e29ff5a059438271f165c7b6f1b00e08c"
with os.scandir(crypt) as entries:assert next(entries,None) is None,"Cipher directory is no longer empty; no retry permitted"
print(json.dumps({"host":"development-server","ownerUID":1001,"vault":str(vault),
                  "markerSHA256":hashlib.sha256(raw).hexdigest(),
                  "markerIdentity":identity(m),"cryptIdentity":identity(c),
                  "cryptEntries":0,"readOnly":True},sort_keys=True))
'''.encode()


CIPHER_OBSERVATION = r'''
import os,pathlib,json,hashlib,socket,stat,pwd
vault=pathlib.Path("/mnt/development/archives/Maktabah-Otzaria-system-integration-20261130")
root=vault/"crypt"
assert socket.gethostname()=="development-server" and os.getuid()==1001 and pwd.getpwuid(os.getuid()).pw_name=="d_povarsky"
for p in [root,*root.parents]:assert not p.is_symlink()
assert root.resolve(strict=True)==root and root.is_dir()
def identity(s):return {k:getattr(s,k) for k in ("st_dev","st_ino","st_mode","st_uid","st_gid","st_size","st_mtime_ns","st_ctime_ns","st_nlink")}
marker=vault/"BACKEND.json";before=marker.lstat()
assert stat.S_ISREG(before.st_mode) and before.st_size==351 and before.st_uid==1001 and before.st_gid==1003 and before.st_nlink==1 and stat.S_IMODE(before.st_mode)==0o600
with marker.open("rb") as f:
 assert identity(os.fstat(f.fileno()))==identity(before)
 raw=f.read(352)
 assert len(raw)==351 and identity(os.fstat(f.fileno()))==identity(before)
assert identity(marker.lstat())==identity(before) and hashlib.sha256(raw).hexdigest()=="75be5c2d75c33fb9f0cfe54f6cf7d67e29ff5a059438271f165c7b6f1b00e08c"
rows=[];count=0;directory_rows=[]
def traversal_error(error):raise error
for folder,dirs,files in os.walk(root,followlinks=False,onerror=traversal_error):
 count+=1;assert count<=16 and len(dirs)+len(files)<=16,"Synthetic cipher traversal exceeds bound"
 directory=pathlib.Path(folder);ds=directory.lstat()
 assert stat.S_ISDIR(ds.st_mode) and ds.st_uid==1001
 for name in dirs+files:assert not (directory/name).is_symlink()
 for name in files:
  p=directory/name;before_file=p.lstat()
  assert stat.S_ISREG(before_file.st_mode) and before_file.st_nlink==1 and before_file.st_uid==1001
  assert not rows and before_file.st_size<65536 and p.name!="probe.bin"
  with p.open("rb") as f:
   assert identity(os.fstat(f.fileno()))==identity(before_file)
   value=f.read(65537)
   assert len(value)==before_file.st_size and identity(os.fstat(f.fileno()))==identity(before_file)
   os.fsync(f.fileno())
  assert identity(p.lstat())==identity(before_file)
  rows.append({"cipherRelativePath":p.relative_to(root).as_posix(),"bytes":len(value),
               "sha256":hashlib.sha256(value).hexdigest(),"prefixHex":value[:8].hex(),
               "identity":identity(before_file)})
 fd=os.open(folder,os.O_RDONLY|os.O_DIRECTORY)
 try:os.fsync(fd)
 finally:os.close(fd)
 directory_rows.append({"relative":directory.relative_to(root).as_posix(),"identity":identity(ds)})
assert len(rows)==1,"Expected exactly one synthetic encrypted object"
assert identity(marker.lstat())==identity(before)
fd=os.open(vault,os.O_RDONLY|os.O_DIRECTORY)
try:os.fsync(fd)
finally:os.close(fd)
print(json.dumps({"scope":"Single synthetic ciphertext-only private vault observation",
                  "host":"development-server","ownerUID":1001,
                  "markerSHA256":hashlib.sha256(raw).hexdigest(),"markerIdentity":identity(before),
                  "cryptIdentity":identity(root.lstat()),"files":rows,"directories":directory_rows,
                  "nativeFileMetadataAcceptance":False},sort_keys=True))
'''.encode()


try:
    need(os.name == "nt" and pathlib.Path(sys.executable).resolve() == PYTHON.resolve(),
         "Wrong Windows Python owner")
    need(not [k for k in os.environ if k.startswith("RCLONE_") or k in ("SSH_ASKPASS","SSH_ASKPASS_REQUIRE")],
         "Unexpected inherited transfer override")
    for path, digest in PINS.items():
        need(sha(physical(path).read_bytes()) == digest,
             "Existing helper/binary/config identity changed: " + str(path))
    RESULT["originalArchiveSemanticsBefore"] = original_archive_semantics()
    physical(ROOT, False)
    need(not os.path.lexists(ROOT), "Fresh roundtrip evidence required; no automatic restart")
    import shutil
    need(shutil.disk_usage(ROOT.parent).free >= 2*1024**3 + 16*1024**2,
         "Windows proof reserve cannot fit")
    ROOT.mkdir(mode=0o700)
    OWNED_ROOT = True
    source = ROOT / "probe.bin"
    payload = b"Otzaria authorized existing-host encrypted fallback synthetic probe.\n" * 32
    save("probe.bin", payload)
    digest = sha(payload)
    source_identity = tuple(getattr(source.lstat(),key) for key in
                            ("st_dev","st_ino","st_size","st_mtime_ns","st_ctime_ns"))
    save("SOURCE.json", encoded({"path":str(source),"bytes":len(payload),"sha256":digest,
                                "synthetic":True,"identity":source_identity}))
    subpath = "Maktabah-Otzaria/synthetic-fallback-roundtrip3-20261130"
    remote = "evidence/" + subpath + "/probe.bin"
    save("PUBLIC_BACKEND_BINDING.json", encoded({"host":"development-server","sshUser":"d_povarsky",
                                               "vault":VAULT,"publicOverrides":OVERRIDES,
                                               "originalHelperSHA256":PINS[HELPER],
                                               "originalRcloneSHA256":PINS[RCLONE],
                                               "configSHA256Before":PINS[CONFIG],
                                               "newUniquePlaintextObjectKey":remote,
                                               "readOnlyPrerequisiteResultSHA256":
                                               "23303c7445effb4db1ec1dda0835ba8ccf848c34a7ccd92af2ef436c2cae2b09"}))
    before = json.loads(run("01-existing-vault-read", [*SSH,"python3","-"],
                            stdin=VAULT_OBSERVATION, seconds=20))
    RESULT["vaultBefore"] = before
    RESULT["remoteWritesRequested"] = 1
    put = json.loads(run("02-original-helper-put",
                        [PYTHON,HELPER,"put","--category","evidence","--subpath",subpath,"--source",source],
                        environment=OVERRIDES, seconds=105))
    need(put["status"] == "VERIFIED_OFFLOAD_OK" and put["source"] == str(source) and
         put["remote"] == "dev_archive_crypt:" + remote and put["bytes"] == len(payload) and
         put["sha256"] == digest and put["local_deleted"] is False,
         "Original immutable PUT/full readback proof differs")
    RESULT["originalHelperPut"] = put
    restored = ROOT / "restored-probe.bin"
    get = json.loads(run("03-original-helper-get",
                        [PYTHON,HELPER,"get","--remote",remote,"--sha256",digest,"--dest",restored],
                        environment=OVERRIDES, seconds=65))
    need(get["status"] == "VERIFIED_RESTORE_OK" and get["remote"] == "dev_archive_crypt:" + remote and
         get["destination"] == str(restored) and get["bytes"] == len(payload) and
         get["sha256"] == digest and
         physical(restored).read_bytes() == physical(source).read_bytes() == payload and
         tuple(getattr(source.lstat(),key) for key in
               ("st_dev","st_ino","st_size","st_mtime_ns","st_ctime_ns")) == source_identity,
         "Independent original GET/source identity/full bytes differ")
    RESULT["originalHelperGet"] = get
    cipher = json.loads(run("04-cipher-custody", [*SSH,"python3","-"],
                            stdin=CIPHER_OBSERVATION, seconds=25))
    need(cipher["markerIdentity"] == before["markerIdentity"] and
         cipher["markerSHA256"] == before["markerSHA256"],
         "The original vault marker changed")
    need(all(cipher["cryptIdentity"][key] == before["cryptIdentity"][key] for key in
             ("st_dev","st_ino","st_mode","st_uid","st_gid")),
         "The original private crypt root was replaced")
    need(len(cipher["files"]) == 1 and cipher["files"][0]["bytes"] > len(payload) and
         cipher["files"][0]["sha256"] != digest and
         cipher["files"][0]["prefixHex"] == "52434c4f4e450000",
         "The original crypt output is not the single expected encrypted object")
    RESULT.update(status="SYNTHETIC_ORIGINAL_HELPER_ROUNDTRIP_PASS",
                  sourceBytesUploaded=len(payload),sourceSHA256=digest,
                  ciphertextCustody=cipher,syntheticRoundtripQualified=True,
                  archiveBackendQualified=False,realMacRestoreAcceptance=False,
                  realProjectOffloadQualified=False,originalAndRestoredSourcesRetained=True)
except BaseException as error:
    RESULT.update(status="SYNTHETIC_ROUNDTRIP_REFUSED_OR_PARTIAL_RETAINED",
                  error={"type":type(error).__name__,"message":str(error)})
    raise
finally:
    RESULT.update(finishedAt=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                  elapsedSeconds=round(time.monotonic()-START,3))
    pin_failure = None
    if OWNED_ROOT:
        try:
            pin_checks = {str(path):sha(physical(path).read_bytes()) == digest for path,digest in PINS.items()}
            RESULT["originalPinsUnchangedAfter"] = pin_checks
            need(all(pin_checks.values()), "An original pinned input changed during roundtrip")
            RESULT["originalArchiveSemanticsAfter"] = original_archive_semantics()
            need(RESULT["originalArchiveSemanticsAfter"] == RESULT["originalArchiveSemanticsBefore"],
                 "Original archive semantics changed during roundtrip")
        except BaseException as error:
            pin_failure = error
            RESULT.update(status="SYNTHETIC_ROUNDTRIP_FAILED_ORIGINAL_PIN_CHANGED",
                          finalPinError={"type":type(error).__name__,"message":str(error)})
        save("RESULT.json", encoded(RESULT))
    print(json.dumps({"result":RESULT,"resultSHA256":sha(encoded(RESULT))},sort_keys=True),flush=True)
    if pin_failure is not None:
        raise pin_failure
