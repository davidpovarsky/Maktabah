"""Exact ciphertext durability for the existing, explicitly bound SFTP vault.

The original transport qualifier, encryption, tar streams and native restoration
are unchanged. No I/O occurs on import. A native object's identity is captured
after upload, then held constant across the original plaintext readback/restore.
Only that exact ciphertext file and its anchored parents are fsynced.
"""
import base64
import copy
import hashlib
import json
import pathlib
import re
import shlex
import time
import uuid

import gc_archive_transport as transport
from stream_control import free_bytes, now, run, save_json, stream

HOOK_SCHEMA = "otzaria.native-cipher-durability-policy/1"
PROOF_ROOT = transport.PROOF_ROOT
SYNTHETIC_CIPHER = "euhi4jd9tna2cn610ro9tdp4hc/085lu2hsrvaqbb7mnn12hco15jupmlmnu3tua50vj3ss5mu19am0/5oljlehbikg5jetpof5dk2vb7dfji8u0elo2g7g27bmuugb5pjssr20god3di9bjbueam7qco4pf6/mcmtg2hh2masj8oq9nk6bp2ckg"
ORIGINAL_SYNTHETIC_RECEIPT_SHA = "609d8887c75a6ea2e28e907c470b008d45f3dd043dd7a81bf3e77aca60e3bca9"
QUALIFICATION_SECONDS = 150
QUALIFICATION_NAMES = ["CIPHER_MAP","CIPHER_UNMAP","CIPHER_OBSERVE",
                       "SYNTHETIC_DURABILITY_READBACK","CIPHER_FSYNC"]
_active = None

REMOTE_PROGRAM = "import base64,hashlib,json,os,pwd,re,signal,socket,stat,sys\nVAULT=\"/mnt/development/archives/Maktabah-Otzaria-system-integration-20261130\"\nMARKER_SHA=\"75be5c2d75c33fb9f0cfe54f6cf7d67e29ff5a059438271f165c7b6f1b00e08c\"\nSYNTHETIC_REMOTE=\"dev_archive_crypt:evidence/Maktabah-Otzaria/synthetic-fallback-roundtrip3-20261130/probe.bin\"\nSYNTHETIC_CIPHER=\"euhi4jd9tna2cn610ro9tdp4hc/085lu2hsrvaqbb7mnn12hco15jupmlmnu3tua50vj3ss5mu19am0/5oljlehbikg5jetpof5dk2vb7dfji8u0elo2g7g27bmuugb5pjssr20god3di9bjbueam7qco4pf6/mcmtg2hh2masj8oq9nk6bp2ckg\"\nSYNTHETIC_CIPHER_SHA=\"1fe1af6fbd922983e2c1a15b0b90ba89538e1f76b580d8c75620f3d869b3ea8c\"\nKEYS=(\"st_dev\",\"st_ino\",\"st_mode\",\"st_uid\",\"st_gid\",\"st_size\",\"st_mtime_ns\",\"st_ctime_ns\",\"st_nlink\")\nSTABLE_KEYS=(\"st_dev\",\"st_ino\",\"st_mode\",\"st_uid\",\"st_gid\")\ndef need(ok,message):\n if not ok:raise RuntimeError(message)\ndef identity(info,stable=False):\n return {k:getattr(info,k) for k in (STABLE_KEYS if stable else KEYS)}\ndef components(value):\n need(isinstance(value,str) and 0<len(value)<=4096 and not value.startswith(\"/\"),\"Cipher path is not bounded and relative\")\n values=value.split(\"/\")\n need(1<=len(values)<=16 and all(v not in (\"\",\".\",\"..\") and len(v)<=255 and re.fullmatch(r\"[A-Za-z0-9._-]+\",v) for v in values),\"Cipher path component is unsafe\")\n return values\ndef encrypted_size(count):\n need(type(count) is int and 0<count<2**63,\"Plaintext archive size is invalid\")\n return 32+count+16*((count+65535)//65536)\ndef request_check(value):\n need(isinstance(value,dict) and set(value)=={\"version\",\"operation\",\"remote\",\"archive\",\"cipherRelativePath\",\"synthetic\",\"expectedSnapshot\"},\"Cipher request schema differs\")\n need(value[\"version\"]==1 and value[\"operation\"] in (\"observe\",\"fsync\") and type(value[\"synthetic\"]) is bool,\"Cipher request operation differs\")\n archive=value[\"archive\"]\n need(isinstance(archive,dict) and set(archive)=={\"bytes\",\"sha256\"} and isinstance(archive[\"sha256\"],str) and re.fullmatch(r\"[a-f0-9]{64}\",archive[\"sha256\"]),\"Plaintext archive binding is invalid\")\n encrypted_size(archive[\"bytes\"]);components(value[\"cipherRelativePath\"])\n if value[\"synthetic\"]:\n  need(value[\"remote\"]==SYNTHETIC_REMOTE and value[\"cipherRelativePath\"]==SYNTHETIC_CIPHER and archive=={\"bytes\":2208,\"sha256\":\"7b0305c05670dfe7c817c76364bb059b67c220dc0a80a3fbb2bc37f36317330f\"},\"Existing synthetic object binding differs\")\n else:\n  need(isinstance(value[\"remote\"],str) and re.fullmatch(r\"dev_archive_crypt:archives/Maktabah-Otzaria/closed-products/legacy-products-(?:0[1-9]|1[0-5])/[a-f0-9]{64}/[a-f0-9]{32}/(?:products|directory-metadata)\\.tar\\.gz\",value[\"remote\"]),\"Native archive is outside the reviewed scopes\")\n need((value[\"operation\"]==\"observe\" and value[\"expectedSnapshot\"] is None) or (value[\"operation\"]==\"fsync\" and isinstance(value[\"expectedSnapshot\"],dict)),\"Cipher identity checkpoint is missing\")\n return value\ndef open_child(parent,name,directory):\n before=os.stat(name,dir_fd=parent,follow_symlinks=False)\n need((stat.S_ISDIR(before.st_mode) if directory else stat.S_ISREG(before.st_mode)) and not stat.S_ISLNK(before.st_mode),\"Cipher path type is unexpected\")\n flags=os.O_RDONLY|os.O_NOFOLLOW|(os.O_DIRECTORY if directory else 0)\n descriptor=os.open(name,flags,dir_fd=parent)\n try:\n  need(identity(os.fstat(descriptor))==identity(before),\"Cipher path changed while opening\")\n  need(identity(os.stat(name,dir_fd=parent,follow_symlinks=False))==identity(before),\"Cipher name changed while opening\")\n  return descriptor,before\n except BaseException:\n  os.close(descriptor);raise\ndef execute(request):\n need(socket.gethostname()==\"development-server\" and os.getuid()==1001 and pwd.getpwuid(os.getuid()).pw_name==\"d_povarsky\",\"Existing archive host or account differs\")\n descriptors=[];links=[];vault_fd=None;crypt_fd=None;marker_fd=None;file_fd=None\n result={\"schema\":\"otzaria.exact-cipher-durability/1\",\"status\":\"FAILED\",\"pid\":os.getpid(),\"childProcessesStarted\":0,\"fileHandlesClosed\":False,\"remote\":request[\"remote\"],\"archive\":request[\"archive\"],\"cipherRelativePath\":request[\"cipherRelativePath\"],\"operation\":request[\"operation\"]}\n failure=None\n try:\n  root=os.open(\"/\",os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW);descriptors.append(root)\n  chain=VAULT.strip(\"/\").split(\"/\")+[\"crypt\"]+components(request[\"cipherRelativePath\"])[:-1]\n  parent=root;path=\"\";observed=[];vault_start=None\n  for name in chain:\n   path+=\"/\"+name\n   child,info=open_child(parent,name,True);descriptors.append(child)\n   owned=path==VAULT or path.startswith(VAULT+\"/\")\n   if owned:need(info.st_uid==1001 and info.st_gid==1003 and info.st_dev==2049,\"Cipher directory owner or volume differs\")\n   item={\"path\":path,\"identity\":identity(info,stable=not owned)}\n   observed.append(item);links.append((parent,name,child,owned,item[\"identity\"]))\n   if path==VAULT:vault_fd=child;vault_start=len(observed)-1\n   if path==VAULT+\"/crypt\":\n    crypt_fd=child\n    need(info.st_ino==1643670 and stat.S_IMODE(info.st_mode)==0o2700,\"Original crypt directory was replaced\")\n   parent=child\n  need(vault_fd is not None and crypt_fd is not None,\"Exact vault anchor is unavailable\")\n  marker_fd,marker=open_child(vault_fd,\"BACKEND.json\",False);descriptors.append(marker_fd)\n  need(marker.st_dev==2049 and marker.st_ino==1643671 and marker.st_uid==1001 and marker.st_gid==1003 and marker.st_nlink==1 and marker.st_size==351 and stat.S_IMODE(marker.st_mode)==0o600,\"Original vault marker was replaced\")\n  marker_bytes=os.read(marker_fd,352)\n  need(len(marker_bytes)==351 and hashlib.sha256(marker_bytes).hexdigest()==MARKER_SHA,\"Original vault marker content differs\")\n  filename=components(request[\"cipherRelativePath\"])[-1]\n  file_fd,info=open_child(parent,filename,False);descriptors.append(file_fd)\n  need(info.st_dev==2049 and info.st_uid==1001 and info.st_gid==1003 and info.st_nlink==1 and info.st_size==encrypted_size(request[\"archive\"][\"bytes\"]),\"Cipher file owner, volume, links or size differs\")\n  need(os.read(file_fd,8)==b\"RCLONE\\x00\\x00\",\"Original crypt file header differs\")\n  if request[\"synthetic\"]:\n   need(info.st_ino==4720262 and info.st_size==2256,\"Existing synthetic ciphertext was replaced\")\n   os.lseek(file_fd,0,os.SEEK_SET);small=os.read(file_fd,2257)\n   need(len(small)==2256 and hashlib.sha256(small).hexdigest()==SYNTHETIC_CIPHER_SHA,\"Existing synthetic ciphertext bytes differ\")\n  snapshot={\"directories\":observed,\"markerIdentity\":identity(marker),\"cipherIdentity\":identity(info),\"cipherRelativePath\":request[\"cipherRelativePath\"],\"markerSHA256\":MARKER_SHA}\n  if request[\"expectedSnapshot\"] is not None:\n   need(snapshot==request[\"expectedSnapshot\"],\"Cipher object or parent identity changed after plaintext observation\")\n  def recheck():\n   for p,n,fd,owned,expected in links:\n    need(identity(os.fstat(fd),stable=not owned)==expected and identity(os.stat(n,dir_fd=p,follow_symlinks=False),stable=not owned)==expected,\"Cipher directory identity changed\")\n   need(identity(os.fstat(marker_fd))==snapshot[\"markerIdentity\"] and identity(os.stat(\"BACKEND.json\",dir_fd=vault_fd,follow_symlinks=False))==snapshot[\"markerIdentity\"],\"Vault marker identity changed\")\n   need(identity(os.fstat(file_fd))==snapshot[\"cipherIdentity\"] and identity(os.stat(filename,dir_fd=parent,follow_symlinks=False))==snapshot[\"cipherIdentity\"],\"Cipher file identity changed\")\n  recheck()\n  synced=[]\n  if request[\"operation\"]==\"fsync\":\n   os.fsync(file_fd);synced.append(\"cipher-file\")\n   for item,link in reversed(list(zip(observed,links))[vault_start:]):\n    os.fsync(link[2]);synced.append(item[\"path\"])\n   recheck()\n  result.update(status=\"OBSERVED\" if request[\"operation\"]==\"observe\" else \"EXACT_FILE_AND_PARENTS_FSYNCED\",snapshot=snapshot,fsynced=synced,host=\"development-server\",ownerUID=1001,vault=VAULT)\n except BaseException as error:\n  failure=error;result[\"error\"]={\"type\":type(error).__name__,\"message\":\"Exact ciphertext identity or durability operation refused; retained source remains authoritative\"}\n finally:\n  close_failed=False\n  for fd in reversed(descriptors):\n   try:os.close(fd)\n   except OSError:close_failed=True\n  result[\"fileHandlesClosed\"]=not close_failed\n  if close_failed:\n   result[\"status\"]=\"FAILED\";failure=failure or RuntimeError(\"Owned descriptor close failed\")\n  result[\"operationReturned\"]=True\n return result,failure\ndef timeout(signum,frame):\n raise TimeoutError(\"Bounded remote ciphertext operation expired\")\ndef main():\n signal.signal(signal.SIGALRM,timeout);signal.alarm(20)\n failure=None;entered=False\n try:\n  need(len(sys.argv)==2 and len(sys.argv[1])<=32768,\"Cipher request exceeds bound\")\n  raw=base64.b64decode(sys.argv[1],validate=True);need(len(raw)<=24576,\"Decoded cipher request exceeds bound\")\n  request=request_check(json.loads(raw));entered=True;result,failure=execute(request)\n except BaseException as error:\n  failure=error;result={\"schema\":\"otzaria.exact-cipher-durability/1\",\"status\":\"FAILED\",\"pid\":os.getpid(),\"childProcessesStarted\":0,\"fileHandlesClosed\":not entered,\"operationReturned\":True,\"error\":{\"type\":type(error).__name__,\"message\":\"Bounded ciphertext request refused\"}}\n finally:signal.alarm(0)\n print(json.dumps(result,sort_keys=True,separators=(\",\",\":\")),flush=True)\n if failure is not None:raise SystemExit(1)\nif __name__==\"__main__\":main()\n"


def need(condition, message):
    if not condition:
        raise RuntimeError(message)


def archive_binding(remote, archive, synthetic=False):
    need(isinstance(archive, dict) and set(archive) == {"bytes","sha256"}
         and type(archive["bytes"]) is int and 0 < archive["bytes"] < 2**63
         and isinstance(archive["sha256"], str)
         and re.fullmatch(r"[a-f0-9]{64}", archive["sha256"]), "Invalid original plaintext archive binding")
    if synthetic:
        need(remote == transport.SYNTHETIC_REMOTE
             and archive == {"bytes":2208,"sha256":transport.SYNTHETIC_SHA},
             "Only the existing proven synthetic object may qualify this hook")
    else:
        need(isinstance(remote, str) and re.fullmatch(
            r"dev_archive_crypt:archives/Maktabah-Otzaria/closed-products/legacy-products-(?:0[1-9]|1[0-5])/[a-f0-9]{64}/[a-f0-9]{32}/(?:products|directory-metadata)\.tar\.gz",
            remote), "Native ciphertext is outside the exact reviewed Products scopes")
    return remote.split(":", 1)[1]


def cipher_path(value):
    need(isinstance(value, str) and 0 < len(value) <= 4096 and not value.startswith("/"),
         "Cipher path is not bounded and relative")
    parts = value.split("/")
    need(1 <= len(parts) <= 16 and all(part not in ("",".","..") and len(part) <= 255
         and re.fullmatch(r"[A-Za-z0-9._-]+", part) for part in parts),
         "Cipher path contains an unsafe component")
    return value


def read_record(path, maximum=65536):
    return json.loads(transport.bounded_read(path, maximum))


def exact_ref(path):
    return {"path":str(path), "sha256":transport.digest(path)}


def remote_call(output, name, request, seconds=25):
    transport.current_binding()
    payload = base64.b64encode(json.dumps(request, sort_keys=True,
                                         separators=(",",":")).encode()).decode("ascii")
    need(len(payload) <= 32768, "Cipher checkpoint request exceeds its bounded envelope")
    command = "python3 -I -B -c " + shlex.quote(REMOTE_PROGRAM) + " " + shlex.quote(payload)
    run(output, name, [*transport.SSH, command], seconds=seconds)
    value = read_record(pathlib.Path(output) / (name + ".stdout"))
    expected = "OBSERVED" if request["operation"] == "observe" else "EXACT_FILE_AND_PARENTS_FSYNCED"
    need(isinstance(value, dict) and value.get("schema") == "otzaria.exact-cipher-durability/1"
         and value.get("status") == expected and value.get("host") == "development-server"
         and value.get("ownerUID") == 1001 and value.get("vault") == transport.VAULT
         and value.get("remote") == request["remote"] and value.get("archive") == request["archive"]
         and value.get("cipherRelativePath") == request["cipherRelativePath"]
         and value.get("operation") == request["operation"]
         and value.get("operationReturned") is True and value.get("fileHandlesClosed") is True
         and value.get("childProcessesStarted") == 0, "Exact remote ciphertext operation did not qualify")
    return value


def observe(output, remote, archive, synthetic=False, allowance=lambda seconds: seconds):
    output = pathlib.Path(output)
    relative = archive_binding(remote, archive, synthetic)
    policy = None if synthetic else current_binding()
    binding = transport.current_binding()
    run(output, "CIPHER_MAP", [str(transport.RCLONE), "backend", "encode",
        "dev_archive_crypt:", relative, "--json"], seconds=allowance(20))
    encoded = read_record(output / "CIPHER_MAP.stdout", 8192)
    need(isinstance(encoded, list) and len(encoded) == 1, "Original crypt mapping did not return exactly one path")
    mapped = cipher_path(encoded[0])
    run(output, "CIPHER_UNMAP", [str(transport.RCLONE), "backend", "decode",
        "dev_archive_crypt:", mapped, "--json"], seconds=allowance(20))
    decoded = read_record(output / "CIPHER_UNMAP.stdout", 8192)
    need(decoded == [relative], "Original crypt mapping did not round-trip the exact logical object")
    if synthetic:
        need(mapped == SYNTHETIC_CIPHER, "Mac crypt mapping differs from actual Windows ciphertext custody")
    request = {"version":1, "operation":"observe", "remote":remote, "archive":archive,
               "cipherRelativePath":mapped, "synthetic":synthetic, "expectedSnapshot":None}
    actual = remote_call(output, "CIPHER_OBSERVE", request, allowance(25))
    need(transport.current_binding() == binding, "Original transport binding changed during cipher observation")
    checkpoint = {"schema":"otzaria.cipher-before-plaintext-validation/1", "remote":remote,
        "archive":archive, "cipherRelativePath":mapped, "snapshot":actual["snapshot"],
        "transport":binding, "ciphertextDurabilityPolicy":policy,
        "mapping":exact_ref(output / "CIPHER_MAP.stdout"),
        "reverseMapping":exact_ref(output / "CIPHER_UNMAP.stdout"),
        "remoteObservation":exact_ref(output / "CIPHER_OBSERVE.stdout"),
        "moduleSHA256":transport.digest(__file__), "synthetic":synthetic}
    sha = save_json(output / "CIPHER_OBSERVATION.json", checkpoint)
    return {"path":str(output / "CIPHER_OBSERVATION.json"), "sha256":sha}


def plaintext_proofs(output, remote, archive, synthetic):
    names = ["SYNTHETIC_DURABILITY_READBACK"] if synthetic else ["UPLOAD","READBACK","RESTORE"]
    result = []
    for name in names:
        path = pathlib.Path(output) / (name + ".json")
        value = read_record(path)
        need(value.get("state") == "PASS" and value.get("eof") is True
             and value.get("bytes") == archive["bytes"] and value.get("sha256") == archive["sha256"]
             and value.get("exitCodes") and all(code == 0 for code in value["exitCodes"]),
             "Original complete plaintext stream has not passed")
        if name == "UPLOAD":
            need(value.get("consumer", [])[:3] == [str(transport.RCLONE),"rcat",remote],
                 "Original upload is not bound to this exact immutable object")
        else:
            need(value.get("producer") == [str(transport.RCLONE),"cat",remote],
                 "Original plaintext read is not bound to this exact immutable object")
        result.append({**exact_ref(path), "name":name})
    return names, result


def finalize(output, observation, remote, archive, synthetic=False, allowance=lambda seconds: seconds):
    output = pathlib.Path(output)
    archive_binding(remote, archive, synthetic)
    path = output / "CIPHER_OBSERVATION.json"
    need(observation == exact_ref(path), "The exact pre-readback cipher checkpoint changed")
    before = read_record(path)
    need(before.get("remote") == remote and before.get("archive") == archive
         and before.get("synthetic") is synthetic and before.get("moduleSHA256") == transport.digest(__file__)
         and before.get("transport") == transport.current_binding(),
         "Cipher checkpoint belongs to another object, owner or module")
    need(before.get("ciphertextDurabilityPolicy") == (None if synthetic else current_binding()),
         "Cipher policy changed after upload")
    names, plaintext = plaintext_proofs(output, remote, archive, synthetic)
    request = {"version":1, "operation":"fsync", "remote":remote, "archive":archive,
               "cipherRelativePath":before["cipherRelativePath"], "synthetic":synthetic,
               "expectedSnapshot":before["snapshot"]}
    actual = remote_call(output, "CIPHER_FSYNC", request, allowance(25))
    need(actual.get("snapshot") == before["snapshot"] and actual.get("fsynced")
         and actual["fsynced"][0] == "cipher-file"
         and actual["fsynced"][-1] == transport.VAULT,
         "Exact ciphertext file and anchored parents were not durably synchronized")
    all_names = ["CIPHER_MAP","CIPHER_UNMAP","CIPHER_OBSERVE",*names,"CIPHER_FSYNC"]
    settled = transport.group_settlement(output, all_names)
    need(settled["allocationWindowHandbackAllowed"] and len(settled["records"]) == len(all_names)
         and all(record["state"] == "PASS" for record in settled["records"]),
         "Original cipher/plaintext command groups have not all settled")
    need(transport.current_binding() == before["transport"], "Transport changed before durable cipher publication")
    receipt = {"schema":"otzaria.cipher-after-full-plaintext-validation/1", "at":now(),
        "status":"EXACT_CIPHER_DURABLE_AFTER_PLAINTEXT_PASS", "remote":remote, "archive":archive,
        "cipherRelativePath":before["cipherRelativePath"], "cipherSnapshot":actual["snapshot"],
        "observation":observation, "remoteFsync":exact_ref(output / "CIPHER_FSYNC.stdout"),
        "plaintextValidation":plaintext, "transport":before["transport"],
        "ciphertextDurabilityPolicy":before["ciphertextDurabilityPolicy"],
        "settlement":settled, "moduleSHA256":transport.digest(__file__),
        "synthetic":synthetic, "retiredSources":0, "nativeOrSigningAcceptance":False}
    sha = save_json(output / "CIPHER_DURABILITY.json", receipt)
    return {"path":str(output / "CIPHER_DURABILITY.json"), "sha256":sha,
            "cipherRelativePath":before["cipherRelativePath"],
            "cipherIdentity":actual["snapshot"]["cipherIdentity"]}


def settlement_observation(output, names):
    output = pathlib.Path(output)
    local = transport.group_settlement(output, names)
    remote_closed = True
    remote_commands = []
    for name in ("CIPHER_OBSERVE", "CIPHER_FSYNC"):
        command = output / (name + ".json")
        if not command.exists():
            continue
        launched = read_record(command).get("pid") is not None
        closed = not launched
        observation = {"name":name, "launched":launched, "remoteWorkReturned":closed}
        if launched:
            try:
                response = output / (name + ".stdout")
                value = read_record(response) if response.exists() else {}
                closed = (isinstance(value, dict)
                          and value.get("schema") == "otzaria.exact-cipher-durability/1"
                          and type(value.get("pid")) is int and value["pid"] > 1
                          and value.get("operationReturned") is True
                          and value.get("fileHandlesClosed") is True
                          and value.get("childProcessesStarted") == 0)
                observation.update(remoteWorkReturned=closed,
                                   response=exact_ref(response) if response.exists() else None)
            except (OSError, ValueError, RuntimeError) as error:
                closed = False
                observation.update(remoteWorkReturned=False, observationErrorType=type(error).__name__)
        remote_closed = remote_closed and closed
        remote_commands.append(observation)
    return {**local, "remoteCommands":remote_commands,
            "remoteDescriptorWorkReturned":remote_closed,
            "allocationWindowHandbackAllowed":local["allocationWindowHandbackAllowed"] and remote_closed}


def execution_settlement(attempt):
    # A successful local SSH wait cannot establish completion of remote fsync.
    # Any launched cipher helper without its exact terminal stdout remains unknown.
    attempt = transport.physical(attempt)
    names = ["transport-remote-identity", "UPLOAD", "READBACK", "RESTORE",
             "CIPHER_MAP", "CIPHER_UNMAP", "CIPHER_OBSERVE", "CIPHER_FSYNC"]
    names += ["absence-" + str(offset) for offset in range(7)]
    objects = []
    for name in ("directory-metadata", "products"):
        output = attempt / name
        if output.exists():
            transport.physical(output)
            objects.append({"name":name, **settlement_observation(output, names)})
    return {"schema":"otzaria.native-archive-execution-settlement/1", "objects":objects,
            "allocationWindowHandbackAllowed":all(item["allocationWindowHandbackAllowed"] for item in objects),
            "localSSHExitAloneProvesRemoteCompletion":False}


def qualify(output):
    output = pathlib.Path(output)
    need(output.parent == PROOF_ROOT and output.name.startswith("durability-"),
         "A fresh bounded durability proof path is required")
    transport.physical(PROOF_ROOT)
    need(not output.exists() and not output.is_symlink()
         and free_bytes() >= transport.QUALIFICATION_ADMISSION_BYTES,
         "Fresh durability path or original 32MiB plus 2GiB admission is unavailable")
    output.mkdir(mode=0o700)
    started = time.monotonic()
    end = started + QUALIFICATION_SECONDS
    def allowance(requested):
        available = end - time.monotonic() - 25
        need(available >= 1, "Durability deadline preserves original process settlement time")
        return min(requested, available)
    result = {"schema":"otzaria.mac-original-cipher-durability-qualification/1","status":"RUNNING",
              "startedAt":now(),"uploadedBytes":0,"retiredSources":0,"nativeOrSigningAcceptance":False,
              "allocationWindowHandbackAllowed":False,"transport":transport.current_binding()}
    save_json(output / "RUNNING.json", result)
    error = None
    try:
        archive = {"bytes":2208,"sha256":transport.SYNTHETIC_SHA}
        observation = observe(output, transport.SYNTHETIC_REMOTE, archive, True, allowance)
        readback = stream(output, "SYNTHETIC_DURABILITY_READBACK",
                          [str(transport.RCLONE),"cat",transport.SYNTHETIC_REMOTE], seconds=allowance(20))
        need(readback == archive, "Existing synthetic plaintext readback differs")
        result["ciphertextDurability"] = finalize(output, observation, transport.SYNTHETIC_REMOTE,
                                                 archive, True, allowance)
        need(time.monotonic() <= end, "Durability qualification exceeded its total operation bound")
        result.update(status="MAC_CIPHER_DURABILITY_SYNTHETIC_PASS", readback=readback,
                      originalSyntheticReceiptSHA256=ORIGINAL_SYNTHETIC_RECEIPT_SHA,
                      moduleSHA256=transport.digest(__file__))
    except BaseException as failure:
        error = failure
        result.update(status="MAC_CIPHER_DURABILITY_FAILED",
                      error={"type":type(failure).__name__,"message":str(failure)})
    finally:
        try:
            settled = settlement_observation(output, QUALIFICATION_NAMES)
            result["settlement"] = settled
            result["remoteDescriptorWorkReturned"] = settled["remoteDescriptorWorkReturned"]
            result["allocationWindowHandbackAllowed"] = settled["allocationWindowHandbackAllowed"]
            result["ownedEvidenceBytesBeforeFinalReceipt"] = transport.proof_bytes(output)
            need(result["allocationWindowHandbackAllowed"], "Local or exact remote owned work lacks settled proof")
            if error is None:
                need(len(settled["records"]) == len(QUALIFICATION_NAMES)
                     and all(record["state"] == "PASS" for record in settled["records"]),
                     "Complete cipher qualification command chain did not pass")
        except BaseException as failure:
            result["completionObservationError"] = {"type":type(failure).__name__,"message":str(failure)}
            result["status"] = "MAC_CIPHER_DURABILITY_FAILED"
            result["allocationWindowHandbackAllowed"] = False
            error = error or failure
        result.update(finishedAt=now(), elapsedSeconds=round(time.monotonic()-started,3), freeBytes=free_bytes())
        sha = save_json(output / "RESULT.json", result)
        print(json.dumps({"result":str(output / "RESULT.json"),"sha256":sha,"status":result["status"],
                          "allocationWindowHandbackAllowed":result["allocationWindowHandbackAllowed"],
                          "nativeAcceptance":False}), flush=True)
    if error is not None:
        raise error


def install(proof_path, expected_sha):
    global _active
    path = pathlib.Path(proof_path)
    need(path.name == "RESULT.json" and path.parent.parent == PROOF_ROOT
         and path.parent.name.startswith("durability-"), "Exact durability proof owner is required")
    raw = transport.bounded_read(path, 65536)
    need(hashlib.sha256(raw).hexdigest() == expected_sha, "Reviewed durability proof hash differs")
    proof = json.loads(raw)
    need(proof.get("status") == "MAC_CIPHER_DURABILITY_SYNTHETIC_PASS"
         and proof.get("readback") == {"bytes":2208,"sha256":transport.SYNTHETIC_SHA}
         and proof.get("moduleSHA256") == transport.digest(__file__)
         and proof.get("transport") == transport.current_binding()
         and proof.get("allocationWindowHandbackAllowed") is True
         and proof.get("originalSyntheticReceiptSHA256") == ORIGINAL_SYNTHETIC_RECEIPT_SHA,
         "Actual durability proof does not qualify this original transport and hook")
    _active = {"schema":HOOK_SCHEMA,"moduleSHA256":transport.digest(__file__),
               "syntheticProof":{"path":str(path),"sha256":expected_sha},
               "fileAndParentsFsyncRequired":True,"beforeAndAfterCipherIdentityRequired":True,
               "mappingOwner":"Original pinned rclone backend encode/decode --json",
               "originalPlaintextReadbackAndNativeRestoreRequired":True,
               "nativeOrSigningAcceptance":False}


def current_binding():
    need(_active is not None, "Exact ciphertext durability has not been qualified")
    transport.current_binding()
    need(_active["moduleSHA256"] == transport.digest(__file__)
         and transport.digest(_active["syntheticProof"]["path"]) == _active["syntheticProof"]["sha256"],
         "Qualified durability module or proof changed")
    return copy.deepcopy(_active)


def check_index(value):
    binding = current_binding()
    need(value.get("ciphertextDurabilityPolicy") in (None,binding),
         "Existing index belongs to another ciphertext durability policy")
    if value.get("capsule") or value.get("batches"):
        need(value.get("ciphertextDurabilityPolicy") == binding,
             "Existing archived objects lack the qualified ciphertext durability policy")


def validate_plan(plan, state, code_hashes):
    expected = current_binding()
    need(plan.get("ciphertextDurabilityPolicy") == expected, "Derived plan lacks this exact qualified durability hook")
    base = copy.deepcopy(plan)
    base.pop("ciphertextDurabilityPolicy")
    transport.validate_derived_plan(base, state, code_hashes)


def derive_plan(original_path, expected_sha, state, code_hashes):
    original_path = pathlib.Path(original_path)
    state = transport.physical(state)
    need(original_path.name == "PLAN.json" and original_path.parent.parent == state,
         "Exact original prepared plan owner is required")
    raw = transport.bounded_read(original_path, 65536)
    need(hashlib.sha256(raw).hexdigest() == expected_sha, "Original prepared plan hash differs")
    derived = copy.deepcopy(json.loads(raw))
    derived.update(controllerHashes=code_hashes,
                   preparedSourcePlan={"path":str(original_path),"sha256":expected_sha},
                   transport=transport.current_binding(),ciphertextDurabilityPolicy=current_binding())
    validate_plan(derived, state, code_hashes)
    destination = state / ("plan-gc-durable-" + uuid.uuid4().hex)
    destination.mkdir(mode=0o700)
    sha = save_json(destination / "PLAN.json", derived)
    print(json.dumps({"plan":str(destination / "PLAN.json"),"sha256":sha,
                      "preparedSourcePlan":derived["preparedSourcePlan"],
                      "sourceManifestUnchanged":True,"uploaded":False,"deleted":False}), flush=True)
    return destination / "PLAN.json", sha
