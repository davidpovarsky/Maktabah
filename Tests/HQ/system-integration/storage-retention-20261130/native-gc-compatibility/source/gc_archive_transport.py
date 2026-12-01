"""Explicit existing-host encrypted transport for the original native Products owner.

No archive payload or source retirement occurs on import. The qualifier performs
only a full readback of the already-proven synthetic object. Native archives keep
the original tar, stream, metadata, restoration, lock and retirement owners.
"""
import configparser
import copy
import hashlib
import json
import os
import pathlib
import shlex
import stat
import time
import uuid

from stream_control import free_bytes, now, run, save_json, stream

MAC_OWNER_ROOT = pathlib.Path("/Users/m1")
RCLONE = MAC_OWNER_ROOT / ".local/bin/rclone"
RCLONE_SHA = "da7c43d491e41966f4af7f5f4ac34f7dac2c8866e3675393ef0316ebc57ccd42"
STREAM_SHA = "3b809d6a568fb513fbe20f056b98eda79a0f39a66522a970c851d009a0b3ace5"
SSH_CONFIG = MAC_OWNER_ROOT / ".ssh/config"
SSH_CONFIG_SHA = "cedde70dea9c5c62551c8bace030a25f69dc882ba57437e66f9ccfe68690a9e0"
KNOWN_HOSTS = MAC_OWNER_ROOT / ".ssh/known_hosts"
STORAGE_ROOT = MAC_OWNER_ROOT / "builds/otzaria-system-integration-20261130/verification/storage-20261130"
PROOF_ROOT = STORAGE_ROOT / "gc-native-transport-20261130"
VAULT = "/mnt/development/archives/Maktabah-Otzaria-system-integration-20261130"
MARKER_SHA = "75be5c2d75c33fb9f0cfe54f6cf7d67e29ff5a059438271f165c7b6f1b00e08c"
SYNTHETIC_REMOTE = "dev_archive_crypt:evidence/Maktabah-Otzaria/synthetic-fallback-roundtrip3-20261130/probe.bin"
SYNTHETIC_SHA = "7b0305c05670dfe7c817c76364bb059b67c220dc0a80a3fbb2bc37f36317330f"
SSH = ["/usr/bin/ssh", "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=12",
       "-o", "StrictHostKeyChecking=yes", "-o", "UpdateHostKeys=no",
       "-o", "ControlMaster=no", "-o", "ControlPath=none", "development-server"]
PUBLIC_ENV = {
    "RCLONE_CRYPT_REMOTE": ":sftp:" + VAULT + "/crypt",
    "RCLONE_CONFIG_DEV_ARCHIVE_CRYPT_REMOTE": ":sftp:" + VAULT + "/crypt",
    "RCLONE_SFTP_SSH": shlex.join(SSH),
    "RCLONE_SFTP_HOST": "100.90.102.126",
    "RCLONE_SFTP_USER": "d_povarsky",
    "RCLONE_SFTP_DISABLE_HASHCHECK": "true",
}
_active = None
QUALIFICATION_SECONDS = 150
QUALIFICATION_MAXIMUM_BYTES = 32 * 1024**2
QUALIFICATION_ADMISSION_BYTES = 2 * 1024**3 + QUALIFICATION_MAXIMUM_BYTES


def digest(path):
    value = hashlib.sha256()
    with pathlib.Path(path).open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            value.update(block)
    return value.hexdigest()


def physical(path):
    path = pathlib.Path(path)
    if path.resolve(strict=True) != path or any(p.is_symlink() for p in [path, *path.parents]):
        raise RuntimeError("Transport input is not an exact physical path")
    return path


def bounded_read(path, maximum=1024 * 1024):
    path = physical(path)
    before = path.lstat()
    keys = ("st_dev", "st_ino", "st_mode", "st_uid", "st_gid", "st_size", "st_mtime_ns", "st_ctime_ns")
    identity = lambda s: tuple(getattr(s, key) for key in keys)
    if not stat.S_ISREG(before.st_mode) or before.st_uid != 501 or before.st_size > maximum:
        raise RuntimeError("Transport input owner/type/size differs")
    with path.open("rb") as handle:
        if identity(os.fstat(handle.fileno())) != identity(before):
            raise RuntimeError("Transport input changed before read")
        raw = handle.read(maximum + 1)
        if len(raw) != before.st_size or identity(os.fstat(handle.fileno())) != identity(before):
            raise RuntimeError("Transport input changed during read")
    if identity(path.lstat()) != identity(before):
        raise RuntimeError("Transport input name changed during read")
    return raw


def original_tools():
    if os.getuid() != 501 or digest(physical(RCLONE)) != RCLONE_SHA:
        raise RuntimeError("Original Mac account or rclone differs")
    if digest(physical(pathlib.Path(__file__).resolve().parent / "stream_control.py")) != STREAM_SHA:
        raise RuntimeError("Original bounded stream owner differs")
    ssh_raw = bounded_read(SSH_CONFIG, 65536)
    if hashlib.sha256(ssh_raw).hexdigest() != SSH_CONFIG_SHA:
        raise RuntimeError("Reviewed original SSH configuration differs")
    return bounded_read(KNOWN_HOSTS)


def local_inputs(config_path):
    known_raw = original_tools()
    config_path = pathlib.Path(config_path)
    if MAC_OWNER_ROOT not in config_path.parents:
        raise RuntimeError("Existing archive configuration is outside the original account")
    raw = bounded_read(config_path)
    parsed = configparser.ConfigParser(interpolation=None)
    try:
        parsed.read_string(raw.decode("utf-8-sig"))
        crypt = dict(parsed.items("dev_archive_crypt"))
    except (configparser.Error, UnicodeDecodeError):
        # Parser diagnostics can contain original credential-bearing lines.
        raise RuntimeError("Original archive configuration is malformed or incomplete") from None
    if crypt.get("type") != "crypt" or crypt.get("remote") != "dev_archive_drive:Development Archive":
        raise RuntimeError("The original persistent crypt owner was replaced")
    return {
        "rcloneSHA256": RCLONE_SHA, "streamOwnerSHA256": STREAM_SHA,
        "configPath": str(config_path), "fullConfigSHA256": hashlib.sha256(raw).hexdigest(),
        "cryptSectionOpaqueSHA256": hashlib.sha256(
            json.dumps(crypt, sort_keys=True, separators=(",", ":")).encode()).hexdigest(),
        "sshConfigSHA256": SSH_CONFIG_SHA,
        "knownHostsSHA256": hashlib.sha256(known_raw).hexdigest(),
    }


def same_owners(before, after):
    # An unrelated OAuth token may refresh; the exact original crypt section,
    # pinned SSH inputs and actual rclone/stream owners must remain identical.
    return all(before[key] == after[key] for key in before if key != "fullConfigSHA256")


def install_environment():
    if any(k.startswith("RCLONE_") or k in ("SSH_ASKPASS", "SSH_ASKPASS_REQUIRE") for k in os.environ):
        raise RuntimeError("Unexpected inherited archive/auth override")
    os.environ.update(PUBLIC_ENV)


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
assert m.st_dev==2049 and m.st_ino==1643671 and c.st_dev==2049 and c.st_ino==1643670,"Original initialized vault was replaced"
print(json.dumps({"host":"development-server","ownerUID":1001,"vault":str(vault),
                  "markerSHA256":hashlib.sha256(raw).hexdigest(),
                  "markerIdentity":identity(m),"cryptIdentity":identity(c),
                  "readOnly":True},sort_keys=True))
'''


def remote_identity(output, seconds=25):
    run(output, "transport-remote-identity",
        [*SSH, "python3 -c " + shlex.quote(VAULT_OBSERVATION)], seconds=seconds)
    raw = (pathlib.Path(output) / "transport-remote-identity.stdout").read_bytes()
    if len(raw) > 8192:
        raise RuntimeError("Unexpected remote identity response size")
    actual = json.loads(raw)
    if (actual.get("host") != "development-server" or actual.get("ownerUID") != 1001
            or actual.get("markerSHA256") != MARKER_SHA or actual.get("vault") != VAULT
            or actual.get("readOnly") is not True):
        raise RuntimeError("The existing encrypted vault identity differs")
    return actual


def group_settlement(output, names):
    groups = set()
    records = []
    for name in names:
        path = pathlib.Path(output) / (name + ".json")
        if not path.exists():
            continue
        value = json.loads(bounded_read(path, 65536))
        owned = value.get("ownedPIDs", [])
        if value.get("pid") is not None:
            owned = [*owned, value["pid"]]
        if not isinstance(owned, list) or any(type(pid) is not int or pid <= 1 for pid in owned):
            raise RuntimeError("Original command ownership record is malformed")
        groups.update(owned)
        records.append({"name": name, "state": value["state"],
                        "sha256": digest(path), "ownedGroups": owned})
    remaining = []
    for group in sorted(groups):
        try:
            os.killpg(group, 0)
            remaining.append(group)
        except ProcessLookupError:
            pass
    return {"records": records, "ownedGroups": sorted(groups), "remainingGroups": remaining,
            "signalsSentByTransport": 0, "allocationWindowHandbackAllowed": not remaining}


def proof_bytes(output):
    total = 0
    children = list(pathlib.Path(output).iterdir())
    if len(children) > 128:
        raise RuntimeError("Qualification output count exceeds its bound")
    for path in children:
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode) or info.st_uid != 501:
            raise RuntimeError("Qualification output has an unexpected owner/type")
        total += info.st_size
    if total > QUALIFICATION_MAXIMUM_BYTES:
        raise RuntimeError("Qualification evidence exceeds its 32MiB bound")
    return total


def qualify(output):
    # The caller owns the original per-scope and two maintenance locks. This
    # performs the exact original native rclone-cat stream, retaining no payload.
    original_tools()  # Pin the executable BEFORE its first invocation.
    output = pathlib.Path(output)
    if output.parent != PROOF_ROOT or not output.name.startswith("readback-"):
        raise RuntimeError("A new bounded transport proof directory is required")
    physical(PROOF_ROOT)
    if os.path.lexists(output) or free_bytes() < QUALIFICATION_ADMISSION_BYTES:
        raise RuntimeError("Fresh proof path or 32MiB/2GiB admission is unavailable")
    output.mkdir(mode=0o700)
    started = time.monotonic()
    until = started + QUALIFICATION_SECONDS
    def allowance(requested):
        available = until - time.monotonic() - 25
        if available < 1:
            raise TimeoutError("Qualification deadline preserves original settlement time")
        return min(requested, available)
    names = ["original-config-location", "transport-remote-identity", "SYNTHETIC_READBACK"]
    result = {"schema": "otzaria.mac-existing-crypt-readback/1", "status": "RUNNING",
              "startedAt": now(), "remoteWrites": 0, "retiredSources": 0,
              "nativeMetadataAcceptance": False, "maximumOperationSeconds": QUALIFICATION_SECONDS,
              "allocationWindowHandbackAllowed": False}
    save_json(output / "RUNNING.json", result)
    failure = None
    try:
        install_environment()
        run(output, "original-config-location", [str(RCLONE), "config", "file"],
            seconds=allowance(15), floor=2 * 1024**3)
        raw = (output / "original-config-location.stdout").read_bytes()
        if len(raw) > 4096:
            raise RuntimeError("Unexpected original config-location response")
        paths = [line.strip() for line in raw.decode().splitlines() if line.strip().startswith("/")]
        if len(paths) != 1:
            raise RuntimeError("Original rclone did not identify exactly one config path")
        before = local_inputs(paths[0])
        result["localInputsBefore"] = before
        result["remoteIdentity"] = remote_identity(output, seconds=allowance(25))
        readback = stream(output, "SYNTHETIC_READBACK", [str(RCLONE), "cat", SYNTHETIC_REMOTE],
                          seconds=allowance(45))
        if readback != {"bytes": 2208, "sha256": SYNTHETIC_SHA}:
            raise RuntimeError("Original Mac crypt did not read the exact proved synthetic bytes")
        after = local_inputs(paths[0])
        if not same_owners(before, after):
            raise RuntimeError("Original transport owner changed during readback")
        if time.monotonic() > until:
            raise TimeoutError("Qualification exceeded its complete operation deadline")
        result.update(status="MAC_ORIGINAL_CRYPT_SYNTHETIC_READBACK_PASS", localInputsAfter=after,
                      readback=readback, publicEnvironment=PUBLIC_ENV,
                      syntheticRemote=SYNTHETIC_REMOTE,
                      windowsSyntheticResultSHA256="609d8887c75a6ea2e28e907c470b008d45f3dd043dd7a81bf3e77aca60e3bca9",
                      qualifierSHA256=digest(__file__))
    except BaseException as error:
        failure = error
        result.update(status="MAC_TRANSPORT_READBACK_FAILED",
                      error={"type": type(error).__name__, "message": str(error)})
    finally:
        try:
            settled = group_settlement(output, names)
            result["settlement"] = settled
            result["allocationWindowHandbackAllowed"] = settled["allocationWindowHandbackAllowed"]
            result["ownedEvidenceBytesBeforeFinalReceipt"] = proof_bytes(output)
            if not settled["allocationWindowHandbackAllowed"]:
                raise RuntimeError("An original owned process group remains; no handback")
            if failure is None and (len(settled["records"]) != 3
                    or any(record["state"] != "PASS" for record in settled["records"])):
                raise RuntimeError("The complete original readback command chain did not pass")
        except BaseException as error:
            result["completionObservationError"] = {"type": type(error).__name__, "message": str(error)}
            result["status"] = "MAC_TRANSPORT_READBACK_FAILED"
            failure = failure or error
        result.update(finishedAt=now(), elapsedSeconds=round(time.monotonic() - started, 3),
                      freeBytes=free_bytes())
        value = save_json(output / "RESULT.json", result)
        print(json.dumps({"result": str(output / "RESULT.json"), "sha256": value,
                          "status": result["status"], "nativeAcceptance": False,
                          "allocationWindowHandbackAllowed": result["allocationWindowHandbackAllowed"]}), flush=True)
    if failure is not None:
        raise failure


def install(proof_path, expected_sha, original_rclone):
    global _active
    proof_path = pathlib.Path(proof_path)
    if proof_path.name != "RESULT.json" or proof_path.parent.parent != PROOF_ROOT:
        raise RuntimeError("Exact native readback proof location is required")
    raw = bounded_read(proof_path, 65536)
    if hashlib.sha256(raw).hexdigest() != expected_sha:
        raise RuntimeError("Reviewed native readback receipt differs")
    proof = json.loads(raw)
    if (proof.get("status") != "MAC_ORIGINAL_CRYPT_SYNTHETIC_READBACK_PASS"
            or proof.get("readback") != {"bytes": 2208, "sha256": SYNTHETIC_SHA}
            or proof.get("publicEnvironment") != PUBLIC_ENV
            or proof.get("syntheticRemote") != SYNTHETIC_REMOTE
            or proof.get("qualifierSHA256") != digest(__file__)
            or proof.get("allocationWindowHandbackAllowed") is not True
            or pathlib.Path(original_rclone) != RCLONE):
        raise RuntimeError("Native transport proof does not bind this exact owner")
    actual = local_inputs(proof["localInputsAfter"]["configPath"])
    if not same_owners(proof["localInputsAfter"], actual):
        raise RuntimeError("Original transport inputs changed since qualification")
    install_environment()
    _active = {
        "schema": "otzaria.original-products-explicit-transport/1",
        "backend": "Original rclone crypt over existing Google Cloud SFTP",
        "vault": VAULT, "markerSHA256": MARKER_SHA,
        "publicEnvironment": copy.deepcopy(PUBLIC_ENV),
        "nativeReadbackProof": {"path": str(proof_path), "sha256": expected_sha},
        "qualifiedOwners": copy.deepcopy(proof["localInputsAfter"]),
        "restoreInstruction": "Set this exact process environment before original rclone cat/get. The unchanged persistent dev_archive_crypt default is Drive, not this object store.",
        "nativeOrSigningAcceptance": False,
    }


def current_binding():
    if _active is None:
        raise RuntimeError("The explicit transport has not been qualified and installed")
    actual = local_inputs(_active["qualifiedOwners"]["configPath"])
    if not same_owners(_active["qualifiedOwners"], actual):
        raise RuntimeError("A qualified original transport owner changed")
    if any(os.environ.get(key) != value for key, value in PUBLIC_ENV.items()):
        raise RuntimeError("The explicit public transport environment changed")
    if any(key.startswith("RCLONE_") and key not in PUBLIC_ENV for key in os.environ):
        raise RuntimeError("An unreviewed transfer override appeared")
    return copy.deepcopy(_active)


def check_index(value):
    binding = current_binding()
    if value.get("transport") is not None and value["transport"] != binding:
        raise RuntimeError("Existing recovery state belongs to another transport")
    if (value.get("capsule") or value.get("batches")) and value.get("transport") != binding:
        raise RuntimeError("Existing archived objects have no matching explicit transport")


def validate_derived_plan(plan, state, code_hashes):
    reference = plan.get("preparedSourcePlan")
    if not isinstance(reference, dict) or set(reference) != {"path", "sha256"}:
        raise RuntimeError("An exact immutable original prepared-plan reference is required")
    path = pathlib.Path(reference["path"])
    if not str(path).startswith(str(state) + "/plan-") or path.name != "PLAN.json":
        raise RuntimeError("Original plan is outside its existing source owner")
    raw = bounded_read(path, 65536)
    if hashlib.sha256(raw).hexdigest() != reference["sha256"]:
        raise RuntimeError("Original prepared-plan receipt differs")
    original = json.loads(raw)
    for name in ("native_metadata.py", "stream_control.py"):
        if original["controllerHashes"][name] != code_hashes[name]:
            raise RuntimeError("An original native recovery owner was modified")
    expected = copy.deepcopy(original)
    expected.update(controllerHashes=code_hashes, preparedSourcePlan=reference, transport=current_binding())
    if plan != expected:
        raise RuntimeError("Derived transport plan changed original source, metadata, bounds or provenance")


def derive_plan(original_path, expected_sha, state, code_hashes):
    # Only metadata is written; exact prepared source/native manifests are
    # referenced unchanged. No native source scan, upload or deletion occurs.
    original_path = pathlib.Path(original_path)
    state = physical(state)
    if original_path.name != "PLAN.json" or original_path.parent.parent != state:
        raise RuntimeError("Exact original prepared plan owner is required")
    raw = bounded_read(original_path, 65536)
    if hashlib.sha256(raw).hexdigest() != expected_sha:
        raise RuntimeError("Reviewed original prepared plan hash differs")
    original = json.loads(raw)
    derived = copy.deepcopy(original)
    derived.update(controllerHashes=code_hashes,
                   preparedSourcePlan={"path": str(original_path), "sha256": expected_sha},
                   transport=current_binding())
    validate_derived_plan(derived, state, code_hashes)
    destination = state / ("plan-gc-" + uuid.uuid4().hex)
    destination.mkdir(mode=0o700)
    sha = save_json(destination / "PLAN.json", derived)
    print(json.dumps({"plan": str(destination / "PLAN.json"), "sha256": sha,
                      "preparedSourcePlan": derived["preparedSourcePlan"],
                      "sourceManifestUnchanged": True, "uploaded": False, "deleted": False}), flush=True)
    return destination / "PLAN.json", sha
