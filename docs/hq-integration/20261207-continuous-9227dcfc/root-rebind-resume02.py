#!/usr/bin/env python3
"""Resume the exact restored rebind01 source-audit failure using original gates.

This is an operational controller, not a product CI admission replacement.
Nothing runs on import. Invocation requires the root agent's exact reviewed
SPEC and its digest. Native compilation and runtime are never admitted here.
"""
from pathlib import Path
from contextlib import contextmanager
import ctypes
import datetime
import fcntl
import hashlib
import json
import os
import re
import runpy
import shutil
import signal
import stat
import subprocess
import sys
import time
import traceback
import types

ROOT = Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
BASE = Path("/Users/m1/builds/otz-integration-release-82e3b3e5/continuous-9227dcfc-source-preparation")
OLD = "2bf288ebceb5a6e4e8c2e6818de964462d2ea18e"
RESUME_SOURCE = "c8142aea70ef9fe69a4230d97fb7cd7c2c9f8f58"
RESUME_BRANCH = "otz/continuous-native-c8142aea-9227dcfc"
ORIGINAL_CONTROLLER_SHA = "83123af3222f074953915e878599987cb63049cc4362b6ce626e3d44539fd667"
PREPARER_SHA = "a3c915da3018aff281fb30c1cd3df3737f0ffdcdd0ba49de326c681af340c821"
PREVIOUS_MANIFEST_SHA = "77a8c7ae9302e9dfecbd48e9d3df485082ec753fc56c84b9f088ea7ae74766d3"
SOURCE_PHASE_GROWTH = 256 * 1024 ** 2
OS_MARGIN = 4 * 1024 ** 3
TRACKED = ["Maktabah.xcodeproj/project.pbxproj", "Source/PrivacyInfo.xcprivacy"]
GENERATED = TRACKED + [
    ".xcode.env", ".xcode.env.local", "GoogleService-Info.plist",
    "Maktabah.xcworkspace/contents.xcworkspacedata",
    "Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved",
    "Podfile.lock", "app.json", "babel.config.js", "metro.config.js",
    "node_modules", "package.json",
]
OUTPUTS = [
    "Scripts/CI/final-integration-source.inputs.json",
    "Scripts/CI/hq-stage2-focused-apple.inputs.json",
    "Scripts/CI/hq-stage2-otzaria-test-additions.json",
    "Scripts/CI/reader-full-v32-ui-observation.inputs.json",
    "Scripts/CI/reader-full-v40-ui-observation.inputs.json",
    "Tests/HQ/system-integration/release/phase-source/r5-prepared.json",
]
RETAINED_DIRS = ["Vendor/HanlinSDK", "Pods", "build/hq-stage2",
                 "build/SourcePackages", "build/DerivedData"]
RETAINED_PINS = [".storage-pin", "build/DerivedData/.storage-keep"]
MANIFEST, CONFIG = OUTPUTS[:2]
GATE = "Scripts/CI/final_integration_source.py"
PREPARER = "Scripts/CI/prepare-system-phase-source.py"
DECLARATION = "Scripts/CI/reviewed_selected15_vendor.py"
RETRY_HELPER = "Scripts/CI/prepared_compile_retry.py"
PAYLOAD = "Tests/HQ/study-layout/original-provider-pack-46ff/source-inputs/otzaria-official-miniTest10.db.zst"
PAYLOAD_SHA = "e9e6dedd2ceaadbe46234612c359e5bd8add00c348be8eaeba85cf029fa5c4d3"
PAYLOAD_BYTES = 7774478
PARTIAL = "Tests/HQ/study-layout/original-provider-pack-46ff/source-inputs/partial-original-provider-cases-extended-native.json"
PARTIAL_SHA = "16dd91e196e44a39420978b580c0e375ec14a51acc6966c1ced385aad4f0824d"
ENV = dict(os.environ, GIT_ATTR_NOSYSTEM="1", GIT_TERMINAL_PROMPT="0",
           PYTHONDONTWRITEBYTECODE="1")
# Preserve warm09's ordinary promisor hydration for the exact frozen source.
# The original retry helper still sets its own read/auth environment unchanged.
ENV.pop("GIT_NO_LAZY_FETCH", None)


def require(value, message):
    if not value:
        raise RuntimeError(message)


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def present(path):
    return os.path.lexists(path)


def rename_exclusive(source_parent, source_name, target_parent, target_name):
    """Actual Darwin SDK renameatx_np, RENAME_EXCL: never replace a leaf.

    sys/stdio.h SHA a8078ae1cba1a46a66d0de6fe7f13bbc969cdb7e78fc2d4b9a5c5cdaaf16126b:
    line 37 RENAME_EXCL=0x4; line 53 declares the five-argument API.
    Callers pass already verified physical directory descriptors and basenames.
    """
    for name in (source_name, target_name):
        require(isinstance(name, str) and name not in ("", ".", "..")
                and Path(name).name == name and "\x00" not in name, "Invalid custody leaf name")
    library = ctypes.CDLL("/usr/lib/libSystem.B.dylib", use_errno=True)
    rename = library.renameatx_np
    rename.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint)
    rename.restype = ctypes.c_int
    if rename(source_parent, os.fsencode(source_name), target_parent, os.fsencode(target_name), 0x4) != 0:
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error), source_name + " -> " + target_name)


def descriptor_identity(parent, name):
    """Identity read through an anchored parent, never through a leaf alias."""
    info = os.stat(name, dir_fd=parent, follow_symlinks=False)
    def fields(value):
        return (value.st_dev, value.st_ino, value.st_mode, value.st_uid, value.st_gid,
                value.st_size, value.st_mtime_ns)
    require(stat.S_ISREG(info.st_mode) or stat.S_ISLNK(info.st_mode) or stat.S_ISDIR(info.st_mode),
            "Unsupported custody node")
    link = os.readlink(name, dir_fd=parent) if stat.S_ISLNK(info.st_mode) else None
    checksum = None
    if stat.S_ISREG(info.st_mode):
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=parent)
        with os.fdopen(fd, "rb") as stream:
            require(fields(os.fstat(stream.fileno())) == fields(info), "Custody file changed before read")
            checksum = hashlib.file_digest(stream, "sha256").hexdigest()
            require(fields(os.fstat(stream.fileno())) == fields(info), "Custody file changed during read")
    require(fields(os.stat(name, dir_fd=parent, follow_symlinks=False)) == fields(info),
            "Custody leaf was replaced during identity read")
    return {"device": info.st_dev, "inode": info.st_ino, "mode": stat.S_IMODE(info.st_mode),
            "uid": info.st_uid, "gid": info.st_gid, "bytes": info.st_size,
            "mtime_ns": info.st_mtime_ns, "symlink": link, "sha256": checksum}


def physical_ancestors(path):
    """Reject every ancestor alias; an approved generated leaf may be a link."""
    require(path.is_absolute() and path == Path(os.path.normpath(path)), "Noncanonical absolute path")
    for parent in reversed(path.parents):
        info = parent.lstat()
        require(stat.S_ISDIR(info.st_mode) and not stat.S_ISLNK(info.st_mode),
                "Aliased or missing ancestor: " + str(parent))
    return path


def physical_file(path):
    path = physical_ancestors(Path(path))
    require(stat.S_ISREG(path.lstat().st_mode), "Expected physical regular file: " + str(path))
    return path


def identity(path):
    """The warm09 lstat contract, also retaining approved symlink leaves."""
    path = physical_ancestors(Path(path))
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) or stat.S_ISLNK(info.st_mode) or stat.S_ISDIR(info.st_mode),
            "Unsupported physical node: " + str(path))
    return {"device": info.st_dev, "inode": info.st_ino, "mode": stat.S_IMODE(info.st_mode),
            "uid": info.st_uid, "gid": info.st_gid, "bytes": info.st_size,
            "mtime_ns": info.st_mtime_ns,
            "symlink": os.readlink(path) if stat.S_ISLNK(info.st_mode) else None,
            "sha256": digest(path) if stat.S_ISREG(info.st_mode) else None}


def git(*args):
    return subprocess.check_output(["git", "-c", "gc.auto=0", *args], cwd=ROOT, env=ENV, timeout=120)


def status():
    return git("status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none")


def group_members(group):
    raw = subprocess.check_output(["/bin/ps", "-axo", "pid=,pgid=,stat="], text=True, timeout=10)
    return [int(parts[0]) for line in raw.splitlines() if len(parts := line.split()) == 3
            and int(parts[1]) == group and not parts[2].startswith("Z")]


class Rebind:
    def __init__(self, spec_path, spec_sha):
        self.spec_path = physical_file(Path(spec_path))
        require(re.fullmatch(r"[a-f0-9]{64}", spec_sha or ""), "Invalid SPEC digest")
        require(digest(self.spec_path) == spec_sha, "Reviewed SPEC changed")
        self.spec_sha = spec_sha
        self.spec = json.loads(self.spec_path.read_bytes())
        spec = self.spec
        require(spec["schema"] == "otzaria.continuous-source-rebind-review/1", "Wrong SPEC schema")
        require(Path(__file__).absolute() == BASE / "rebind-controller02.py", "Use the reviewed one-time controller path")
        require(digest(physical_file(Path(__file__).absolute())) == spec["controllerSHA256"],
                "Controller differs from the reviewed candidate")
        require(spec["sourcePhaseGrowthBytes"] == SOURCE_PHASE_GROWTH, "Source capacity estimate changed")
        require(spec["previousManifestSHA256"] == PREVIOUS_MANIFEST_SHA, "Wrong preceding product manifest")
        self.source = spec["sourceSHA"]
        require(re.fullmatch(r"[a-f0-9]{40}", self.source or "") and self.source != OLD, "Unfrozen source")
        self.branch = spec["branch"]
        require(self.branch == "otz/continuous-native-" + self.source[:8] + "-9227dcfc", "Unexpected new branch")
        require(re.fullmatch(r"rebind[0-9]{2}", spec["runName"] or ""), "Use a distinct bounded rebind directory")
        require(set(spec["generatedInputs"]) == set(GENERATED), "Review all thirteen original generated leaves")
        require(set(spec["retainedPaths"]) == set(RETAINED_DIRS + RETAINED_PINS), "Review all original retained roots and pins")
        for key in ("reviewSHA256", "retryHelperSHA256", "captureSHA256", "supervisorSHA256",
                    "hqResultSHA256", "finalGateSHA256", "declarationSHA256"):
            require(re.fullmatch(r"[a-f0-9]{64}", spec[key] or ""), "Invalid reviewed digest: " + key)
        self.review_path = physical_file(Path(spec["reviewPath"]))
        require(digest(self.review_path) == spec["reviewSHA256"], "Separate original source review changed")
        self.review = json.loads(self.review_path.read_bytes())
        require(self.review["schema"] == "otzaria.system-phase-source-review/1"
                and self.review["phase"] == "R5"
                and self.review["application_source_sha"] == self.source
                and self.review["previous_manifest_sha256"] == PREVIOUS_MANIFEST_SHA,
                "Original source review is not this frozen R5 transition")
        self.helper = physical_file(Path(spec["retryHelperPath"]))
        require(digest(self.helper) == spec["retryHelperSHA256"], "Reviewed retry helper changed")
        self.out = BASE / spec["runName"]
        self.custody = self.out / "generated-inputs"
        self.parents = {}
        self.rows = []
        self.sequence = 0
        self.child = None
        self.child_group = None
        self.lease = None
        self.lock = None
        self.storage = None
        self.out_created = False
        self.held_interrupt = False
        self.record = {"owner": "/root", "conversation_id": "conv-9227dcfc3ed74da0baa2c7a3511287d1",
                       "pid": os.getpid(), "child_pid": None, "child_process_group": None,
                       "started": now(), "state": "preparing", "phase": "original-source-only-rebind",
                       "source": self.source, "captured_checkout": OLD, "spec_sha256": spec_sha,
                       "controller_sha256": spec["controllerSHA256"],
                       "estimate_incremental_bytes": SOURCE_PHASE_GROWTH,
                       "native_build_admitted": False, "runtime_accepted": False,
                       "archive_accepted": False, "distribution_accepted": False}

    def guard(self, path, *, remember=False):
        path = physical_ancestors(Path(path))
        require(path.is_relative_to(ROOT) or path.is_relative_to(self.out), "Path escaped reviewed operation roots")
        for parent in path.parents:
            info = parent.lstat()
            key = str(parent)
            current = (info.st_dev, info.st_ino, stat.S_IMODE(info.st_mode), info.st_uid, info.st_gid)
            if key in self.parents:
                require(self.parents[key] == current, "Original parent identity changed: " + key)
            elif remember:
                self.parents[key] = current
            else:
                require(False, "Unreviewed operation parent: " + key)
        return path

    def save(self, name, value):
        require(re.fullmatch(r"[A-Za-z0-9_.-]+", name), "Unsafe receipt name")
        path = self.guard(self.out / name)
        # Append-only receipts never replace an existing or foreign file.
        with self.parent_descriptor(path) as parent:
            fd = os.open(path.name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                         0o600, dir_fd=parent)
        with os.fdopen(fd, "w") as stream:
            json.dump(value, stream, sort_keys=True, indent=2)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        return path

    @contextmanager
    def parent_descriptor(self, path):
        path = self.guard(path)
        fd = os.open("/", os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            current = Path("/")
            for component in path.parent.parts[1:]:
                next_fd = os.open(component, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
                os.close(fd)
                fd = next_fd
                current = current / component
                info = os.fstat(fd)
                observed = (info.st_dev, info.st_ino, stat.S_IMODE(info.st_mode), info.st_uid, info.st_gid)
                require(self.parents.get(str(current)) == observed,
                        "Physical parent changed while opening custody descriptor: " + str(current))
            yield fd
        finally:
            os.close(fd)

    def node_identity(self, path):
        with self.parent_descriptor(path) as parent:
            return descriptor_identity(parent, path.name)

    def node_present(self, path):
        with self.parent_descriptor(path) as parent:
            try:
                os.stat(path.name, dir_fd=parent, follow_symlinks=False)
                return True
            except FileNotFoundError:
                return False

    def move_exclusive(self, source, target, expected=None):
        with self.parent_descriptor(source) as source_parent, self.parent_descriptor(target) as target_parent:
            if expected is not None:
                require(descriptor_identity(source_parent, source.name) == expected,
                        "Custody source changed before exclusive move")
            require(os.fstat(source_parent).st_dev == os.fstat(target_parent).st_dev,
                    "Custody move crossed filesystems")
            rename_exclusive(source_parent, source.name, target_parent, target.name)
            return descriptor_identity(target_parent, target.name)

    def canonical_file(self, path, raw, mode):
        with self.parent_descriptor(path) as parent:
            fd = os.open(path.name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                         mode, dir_fd=parent)
            with os.fdopen(fd, "wb") as stream:
                stream.write(raw)
                stream.flush()
                os.fchmod(stream.fileno(), mode)
                os.fsync(stream.fileno())
                created = os.fstat(stream.fileno())
                actual = descriptor_identity(parent, path.name)
                require((actual["device"], actual["inode"]) == (created.st_dev, created.st_ino)
                        and actual["sha256"] == hashlib.sha256(raw).hexdigest(),
                        "Canonical temporary was replaced before recording")
            return actual

    def save_custody(self, phase):
        self.sequence += 1
        self.save("CUSTODY-%05d.json" % self.sequence,
                  {"at": now(), "phase": phase, "source": self.source, "original_source": OLD,
                   "rows": self.rows, "native_build_admitted": False})

    def update_lease(self):
        if self.lease is not None:
            self.storage.atomic(self.lease, self.record)

    def stop_child(self):
        if self.child_group is None:
            return []
        group = self.child_group
        actions = []
        for signum, seconds in ((signal.SIGINT, 20), (signal.SIGTERM, 10), (signal.SIGKILL, 5)):
            if not group_members(group):
                break
            try:
                os.killpg(group, signum)
            except ProcessLookupError:
                break
            actions.append({"at": now(), "process_group": group, "signal": int(signum)})
            deadline = time.monotonic() + seconds
            while group_members(group) and time.monotonic() < deadline:
                if self.child is not None:
                    self.child.poll()
                time.sleep(0.2)
        remaining = group_members(group)
        if self.child is not None:
            self.child.poll()
        self.record.setdefault("child_termination", []).extend(actions)
        self.record["remaining_owned_child_pids"] = remaining
        if not remaining:
            self.child = None
            self.child_group = None
            self.record.update(child_pid=None, child_process_group=None)
        self.update_lease()
        return remaining

    def command(self, argv, label, timeout=180):
        log_path = self.guard(self.out / label)
        require(self.child_group is None, "An original phase is still active")
        with self.parent_descriptor(log_path) as parent:
            log_fd = os.open(log_path.name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                             0o600, dir_fd=parent)
        with os.fdopen(log_fd, "wb") as log:
            previous_handler = signal.getsignal(signal.SIGINT)
            pending = []
            def defer_parent_interrupt(signum, frame):
                pending.append(signum)
            # A temporary parent handler avoids the orphan window without
            # passing a blocked SIGINT mask into the new exec child.
            signal.signal(signal.SIGINT, defer_parent_interrupt)
            try:
                self.child = subprocess.Popen(argv, cwd=ROOT, env=ENV, stdout=log,
                                              stderr=subprocess.STDOUT, start_new_session=True)
                self.child_group = self.child.pid
                self.record.update(child_pid=self.child.pid, child_process_group=self.child_group,
                                   phase=label, child_started=now())
                self.update_lease()
            finally:
                signal.signal(signal.SIGINT, previous_handler)
                if pending:
                    signal.raise_signal(signal.SIGINT)
            try:
                result = self.child.wait(timeout=timeout)
                require(not group_members(self.child_group), "Original command left live descendants: " + label)
                self.record.setdefault("commands", []).append({"log": label, "exit_code": result})
                self.child = None
                self.child_group = None
                self.record.update(child_pid=None, child_process_group=None)
                self.update_lease()
                require(result == 0, "Original command failed: " + label)
            except BaseException:
                # The main finally owns bounded group termination before it
                # restores files, so no live child can write through custody.
                raise

    def wait_for_owned_group(self, prior_mask):
        """Keep the actual original lock/lease while a writer is live or unknown.

        This exceptional hold is an owned controller process, not a new lease
        service. Cancellation stays requested; it cannot release a workspace
        still writable by its child. Normal cleanup never enters this loop.
        """
        previous_handler = signal.getsignal(signal.SIGINT)
        def retain_cancellation(signum, frame):
            self.held_interrupt = True
        signal.signal(signal.SIGINT, retain_cancellation)
        signal.pthread_sigmask(signal.SIG_SETMASK, prior_mask)
        previous_observation = None
        try:
            while True:
                try:
                    remaining = group_members(self.child_group) if self.child_group is not None else []
                    observation = {"liveness": "known", "pids": remaining}
                except Exception as error:
                    remaining = None
                    observation = {"liveness": "unknown", "error": type(error).__name__ + ": " + str(error)}
                if remaining == []:
                    if self.child is not None:
                        self.child.poll()
                    self.child = None
                    self.child_group = None
                    self.record.update(child_pid=None, child_process_group=None)
                    return
                self.record.update(state="running", status="OWNED_WRITER_CLEANUP_HELD",
                                   phase="original-workspace-lock-retained-until-writer-stopped",
                                   estimate_incremental_bytes=SOURCE_PHASE_GROWTH,
                                   owned_child_observation=observation)
                if remaining:
                    self.record["child_pid"] = remaining[0]
                # Original manager recognizes running + this live controller
                # PID. Keep the workspace lock too; accounting alone is not a
                # substitute for its original exclusion mechanism.
                try:
                    self.update_lease()
                    if observation != previous_observation:
                        self.save_custody("WORKSPACE_LOCK_AND_RUNNING_LEASE_RETAINED_FOR_OWNED_WRITER")
                        print(json.dumps({"status": "OWNED_WRITER_CLEANUP_HELD", **observation}), flush=True)
                        previous_observation = observation
                except Exception as report_error:
                    # A reporting failure cannot release the actual lock or
                    # let this live controller abandon an uncertain writer.
                    try:
                        print(json.dumps({"status": "OWNED_WRITER_CLEANUP_HELD",
                                          "report_error": str(report_error)}), flush=True)
                    except Exception:
                        pass
                time.sleep(2)
        finally:
            signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGINT})
            signal.signal(signal.SIGINT, previous_handler)

    def verify_retained_paths(self):
        for name, expected in self.spec["retainedPaths"].items():
            path = self.guard(ROOT / name)
            if name in RETAINED_DIRS:
                require(stat.S_ISDIR(path.lstat().st_mode), "Retained directory replaced: " + name)
            else:
                physical_file(path)
            require(identity(path) == expected, "Retained root or pin changed: " + name)
        require(identity(self.guard(ROOT / PAYLOAD)) == self.spec["installedPayloadIdentity"],
                "Installed original miniTest payload changed")

    def admit(self):
        for directory in (ROOT, BASE):
            physical_ancestors(directory)
            require(stat.S_ISDIR(directory.lstat().st_mode), "Operation root is not physical")
        require(not present(self.out), "This source attempt already exists; never overwrite it")
        require(ROOT.stat().st_dev == BASE.stat().st_dev, "Generated custody must remain on the original filesystem")
        sys.path.insert(0, "/Users/m1/.local/share/mac-storage")
        import mac_storage
        self.storage = mac_storage
        self.storage.init()
        plan = self.storage.plan(types.SimpleNamespace(
            workspace=str(ROOT), project="Maktabah / Otzaria",
            profile="otz-original-source-rebind-9227dcfc-" + self.spec["runName"], dependency_file=[]))
        self.lock = (self.storage.STATE / "locks" / plan["workspace_lock_key"]).open("a")
        fcntl.flock(self.lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        peers = self.storage.leases()
        free = shutil.disk_usage(ROOT).free
        required = SOURCE_PHASE_GROWTH + OS_MARGIN + sum(
            max(0, int(peer.get("estimate_incremental_bytes", 0))) for peer in peers)
        ps = subprocess.check_output(["/bin/ps", "-axo", "pid,ppid,command"], text=True, timeout=15)
        process_hits = [line for line in ps.splitlines()[1:]
                        if str(ROOT) in line and int(line.split(None, 1)[0]) != os.getpid()]
        require(free >= required, "Original source capacity gate is held")
        require(not process_hits and not any(peer.get("workspace") == str(ROOT) for peer in peers),
                "Original consumer still has another owner or process")
        self.out.mkdir()
        self.out_created = True
        self.custody.mkdir()
        self.guard(self.out / "ADMISSION.json", remember=True)
        self.guard(self.custody / "00", remember=True)
        for name in GENERATED + OUTPUTS + RETAINED_DIRS + RETAINED_PINS + [PAYLOAD, PARTIAL]:
            self.guard(ROOT / name, remember=True)
        self.save("ADMISSION.json", {"at": now(), "free_bytes": free, "required_bytes": required,
                  "peers": peers, "source_phase_bytes": SOURCE_PHASE_GROWTH,
                  "os_margin_bytes": OS_MARGIN, "process_references": process_hits,
                  "native_build_admitted": False})
        self.record = {**plan, **self.record}
        self.record.update(estimate_incremental_bytes=SOURCE_PHASE_GROWTH, state="running")
        proposed_lease = self.storage.STATE / "leases" / (plan["job_key"] + ".json")
        require(not present(proposed_lease), "Original source lease already exists")
        self.lease = proposed_lease
        self.update_lease()
        self.save("START.json", self.record)

    def authenticate_original(self):
        require(git("rev-parse", "HEAD").decode().strip() == RESUME_SOURCE,
                "Consumer differs from the authenticated restored predecessor")
        require(git("branch", "--show-current").decode().strip() == RESUME_BRANCH,
                "Restored predecessor branch changed")
        expected_status = {" M " + name for name in TRACKED} | {
            "?? " + name for name in GENERATED if name not in TRACKED} | {" M Vendor/HanlinSDK"}
        require(set(status().decode().splitlines()) == expected_status, "Unexpected resumed consumer changes")
        require(not git("diff", "--cached", "--name-only", "-z", "HEAD"), "Unowned staged changes")

        def predecessor(name, expected_sha):
            path = physical_file(BASE / name)
            require(digest(path) == expected_sha, "Predecessor evidence changed: " + name)
            return json.loads(path.read_bytes())

        prior_spec = predecessor("SPEC-rebind01.json",
            "59a5eb444f5fb2de2fe498be3d6c3b67cc92024835eee692a3a2db8f5546b808")
        prior_result = predecessor("rebind01/RESULT.json",
            "535c60a8bc7466962a0ce1e576dd2da9c8f7168cb9846f819f2263b848d96a7e")
        prior_custody = predecessor("rebind01/CUSTODY-RESULT.json",
            "4a4a70a1222d50d6369635a4eb40da394545b06567e52377e15a1b7860f81992")
        prior_auth_path = physical_file(BASE / "rebind01/ORIGINAL-AUTHENTICATION.json")
        require(digest(prior_auth_path) ==
                "b5b00ab81b0375b1802c5f9c71064d64201a29e7263050979a1f33ec5e676078",
                "Original pre-transition authentication changed")
        require(digest(physical_file(BASE / "rebind01/original-provider-input-readiness.log")) ==
                "a04495be585a3de238d8ec7ecced77637b80bab12001e49a662f01c717428b8b",
                "Actual original provider-object rejection changed")
        require(prior_spec["sourceSHA"] == RESUME_SOURCE
                and prior_spec["controllerSHA256"] == ORIGINAL_CONTROLLER_SHA
                and prior_result["controller_sha256"] == ORIGINAL_CONTROLLER_SHA
                and prior_result["spec_sha256"] ==
                    "59a5eb444f5fb2de2fe498be3d6c3b67cc92024835eee692a3a2db8f5546b808"
                and prior_result["captured_checkout"] == OLD
                and prior_result["source"] == prior_result["final_checkout_sha"] == RESUME_SOURCE
                and prior_result["final_branch"] == RESUME_BRANCH
                and prior_result["state"] == "finished" and prior_result["exit_code"] == 1
                and prior_result["status"] == "FAILED"
                and prior_result["error"] ==
                    "RuntimeError: Original command failed: original-provider-input-readiness.log"
                and prior_result["child_pid"] is None and prior_result["child_process_group"] is None
                and prior_result["remaining_owned_child_pids"] == []
                and prior_result["estimate_incremental_bytes"] == 0
                and prior_result["all_thirteen_original_outputs_restored"] is True
                and prior_result["retained_roots_pins_and_payload_unchanged"] is True
                and prior_result["native_build_admitted"] is False,
                "Predecessor is not the exact terminal source-audit failure")
        require(prior_result["commands"] == [
                    {"exit_code": 0, "log": "original-capture-authentication.log"},
                    {"exit_code": 0, "log": "fetch-final-frozen-source.log"},
                    {"exit_code": 0, "log": "switch-final-frozen-source.log"},
                    {"exit_code": 1, "log": "original-provider-input-readiness.log"}],
                "Predecessor progressed beyond its authenticated source boundary")
        require(prior_custody["all_thirteen_original_outputs_restored"] is True
                and prior_custody["errors"] == []
                and len(prior_custody["rows"]) == len(GENERATED)
                and {row["path"] for row in prior_custody["rows"]} == set(GENERATED),
                "Predecessor physical restoration was incomplete")
        for key in ("generatedInputs", "retainedPaths", "installedPayloadIdentity"):
            require(self.spec[key] == prior_spec[key], "Resume changed original physical review: " + key)
        for row in prior_custody["rows"]:
            require(row["restored"] is True
                    and row["original"] == self.spec["generatedInputs"][row["path"]],
                    "Predecessor original identity differs")
        for name in GENERATED:
            path = self.guard(ROOT / name)
            require(stat.S_ISREG(path.lstat().st_mode) or stat.S_ISLNK(path.lstat().st_mode),
                    "Generated leaf is neither an original file nor link: " + name)
            require(identity(path) == self.spec["generatedInputs"][name],
                    "Reviewed generated identity changed: " + name)
        self.verify_retained_paths()
        require(digest(self.guard(ROOT / PAYLOAD)) == PAYLOAD_SHA
                and (ROOT / PAYLOAD).stat().st_size == PAYLOAD_BYTES, "Installed original payload changed")
        require(digest(physical_file(self.guard(ROOT / PARTIAL))) == PARTIAL_SHA, "Original partial changed")
        for name in OUTPUTS:
            raw = physical_file(self.guard(ROOT / name)).read_bytes()
            require(raw == git("show", RESUME_SOURCE + ":" + name)
                    and {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()} ==
                        prior_result["actual_metadata_files_retained"][name],
                    "Resumed metadata is not the exact unprepared product source: " + name)
        require(digest(ROOT / MANIFEST) == PREVIOUS_MANIFEST_SHA,
                "Resume must retain the original preceding integration manifest")

        result = ROOT / "build/hq-stage2/result.json"
        require(digest(physical_file(result)) == self.spec["hqResultSHA256"], "HQ11 failed receipt changed")
        supervisor_path = physical_file(Path(self.spec["supervisorPath"]))
        require(digest(supervisor_path) == self.spec["supervisorSHA256"], "HQ11 supervisor changed")
        supervisor = json.loads(supervisor_path.read_bytes())
        require(supervisor["state"] == "finished" and supervisor["exit_code"] == 1
                and supervisor["child_still_alive"] is False and supervisor.get("child_pid") is None,
                "HQ11 is not terminal")
        # Reauthenticate the immutable original preparation at the actual current
        # source. The captured checkout remains OLD; the current config is not
        # relabelled as the previously prepared configuration.
        code = """from pathlib import Path
import hashlib,json,runpy,sys
root,helper,capture,capture_sha,helper_sha,out,old,result_sha,previous_auth,previous_auth_sha,resume=sys.argv[1:]
root=Path(root);helper=Path(helper)
assert hashlib.sha256(helper.read_bytes()).hexdigest()==helper_sha
assert hashlib.sha256(Path(previous_auth).read_bytes()).hexdigest()==previous_auth_sha
previous=json.loads(Path(previous_auth).read_bytes())
retry=runpy.run_path(str(helper))
r,value,prior,warm,prepared,sdk=retry["retained_capture"](root,capture,capture_sha)
assert r==root and value["captured_checkout_sha"]==old and value["prior_build"]["sha256"]==result_sha
retry["verify_retained_inventory"](root,value,warm)
sdk["require_unchanged"](root,prior["original_editor_distribution"])
assert previous["captured_checkout"]==old and previous["capture_sha256"]==capture_sha
assert previous["helper_sha256"]==helper_sha and previous["prior_result_sha256"]==result_sha
assert previous["canonical_project"]==value["canonical_project"]
assert previous["original_generated_configuration"]==prior["generated_configuration"]
assert hashlib.sha256(helper.read_bytes()).hexdigest()==helper_sha
receipt={"status":"ORIGINAL_PREPARATION_REAUTHENTICATED_AFTER_RESTORED_SOURCE_AUDIT_FAILURE",
"captured_checkout":old,"resumed_checkout":resume,"capture_sha256":capture_sha,"helper_sha256":helper_sha,
"prior_result_sha256":result_sha,"previous_authentication_sha256":previous_auth_sha,
"canonical_project":value["canonical_project"],"original_generated_configuration":prior["generated_configuration"],
"current_configuration_claimed_prepared":False,"native_build_admitted":False}
with Path(out).open("x") as f:json.dump(receipt,f,sort_keys=True,indent=2);f.write("\\n")
"""
        auth_path = self.guard(self.out / "ORIGINAL-AUTHENTICATION.json")
        capture_relative = self.spec["capturePath"]
        require(capture_relative == prior_spec["capturePath"]
                and self.spec["captureSHA256"] == prior_spec["captureSHA256"]
                and self.spec["retryHelperSHA256"] == prior_spec["retryHelperSHA256"],
                "Resume replaced the final immutable helper/capture")
        capture_path = physical_file(ROOT / capture_relative)
        require(digest(capture_path) == self.spec["captureSHA256"], "Final helper-bound capture changed")
        self.command([sys.executable, "-B", "-c", code, str(ROOT), str(self.helper),
                      capture_relative, self.spec["captureSHA256"], self.spec["retryHelperSHA256"],
                      str(auth_path), OLD, self.spec["hqResultSHA256"], str(prior_auth_path),
                      "b5b00ab81b0375b1802c5f9c71064d64201a29e7263050979a1f33ec5e676078",
                      RESUME_SOURCE], "original-capture-reauthentication.log", timeout=600)
        self.auth = json.loads(physical_file(auth_path).read_bytes())
        self.record.update(original_authentication_sha256=digest(auth_path),
                           resume_from_source=RESUME_SOURCE, resume_from_branch=RESUME_BRANCH,
                           predecessor_result_sha256=
                               "535c60a8bc7466962a0ce1e576dd2da9c8f7168cb9846f819f2263b848d96a7e",
                           predecessor_original_outputs_restored=True)

    def fetch_frozen_source(self):
        self.command(["git", "-c", "gc.auto=0", "fetch", "--no-tags", "origin", self.source],
                     "fetch-final-frozen-source.log")
        require(git("rev-parse", self.source + "^{commit}").decode().strip() == self.source, "Fetched source differs")
        require(not git("ls-remote", "origin", "refs/heads/" + self.branch),
                "Reviewed destination branch already exists remotely")
        require(git("rev-parse", OLD + ":Vendor/HanlinSDK")
                == git("rev-parse", self.source + ":Vendor/HanlinSDK"), "Original SDK gitlink changed")
        require(hashlib.sha256(git("show", self.source + ":" + MANIFEST)).hexdigest()
                == PREVIOUS_MANIFEST_SHA, "Frozen product has a different preceding manifest")
        for name, expected in ((GATE, self.spec["finalGateSHA256"]),
                               (PREPARER, PREPARER_SHA), (DECLARATION, self.spec["declarationSHA256"]),
                               (RETRY_HELPER, self.spec["retryHelperSHA256"])):
            require(hashlib.sha256(git("show", self.source + ":" + name)).hexdigest() == expected,
                    "Reviewed frozen source producer changed: " + name)
        self.canonical = {}
        privacy = [row for row in self.auth["original_generated_configuration"] if row["path"] == TRACKED[1]]
        require(len(privacy) == 1, "Original Privacy canonical receipt is ambiguous")
        expected = {TRACKED[0]: self.auth["canonical_project"]["sha256"], TRACKED[1]: privacy[0]["original_sha256"]}
        for name in TRACKED:
            raw = git("show", OLD + ":" + name)
            old_entry = git("ls-tree", OLD, "--", name).decode().split()
            new_entry = git("ls-tree", self.source, "--", name).decode().split()
            require(len(old_entry) == 4 and old_entry[0] in ("100644", "100755") and old_entry[1] == "blob"
                    and old_entry == new_entry, "Canonical tracked input object or mode changed: " + name)
            require(hashlib.sha256(raw).hexdigest() == expected[name]
                    and git("show", self.source + ":" + name) == raw, "Canonical tracked bytes changed: " + name)
            self.canonical[name] = (raw, int(old_entry[0], 8) & 0o777)
        require(git("rev-parse", "HEAD").decode().strip() == RESUME_SOURCE, "Fetch moved the resumed consumer")
        git("merge-base", "--is-ancestor", RESUME_SOURCE, self.source)
        for name in ("Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests"):
            require(git("rev-parse", RESUME_SOURCE + ":" + name) == git("rev-parse", self.source + ":" + name),
                    "Original derivation evidence continuation changed frozen product objects: " + name)

    def hold_generated(self):
        self.verify_retained_paths()
        for index, name in enumerate(GENERATED):
            self.rows.append({"path": name, "held": "%02d" % index,
                              "original": self.spec["generatedInputs"][name], "restored": False})
        self.save_custody("ALL_ORIGINAL_IDENTITIES_REVIEWED_BEFORE_FIRST_RENAME")
        for row in self.rows:
            path = self.guard(ROOT / row["path"])
            held = self.guard(self.custody / row["held"])
            require(self.node_identity(path) == row["original"] and not self.node_present(held), "Original custody source or destination changed")
            require(path.lstat().st_dev == self.custody.stat().st_dev, "Custody rename would cross filesystems")
            row["held_observed"] = self.move_exclusive(path, held, row["original"])
            row["held_complete"] = True
            self.save_custody("ORIGINAL_LEAF_HELD")
            require(row["held_observed"] == row["original"], "Custody did not preserve the original inode")
            if row["path"] in self.canonical:
                raw, mode = self.canonical[row["path"]]
                temporary = self.guard(self.custody / (row["held"] + ".canonical"))
                row["canonical_identity"] = self.canonical_file(temporary, raw, mode)
                self.save_custody("EXACT_CANONICAL_PLACEHOLDER_RECORDED_BEFORE_PUBLICATION")
                self.guard(path)
                actual = self.move_exclusive(temporary, path, row["canonical_identity"])
                require(actual == row["canonical_identity"], "Canonical placeholder publication changed")
        require(status() == b" M Vendor/HanlinSDK\n", "Original source did not become clean under authenticated custody")
        self.save_custody("ALL_THIRTEEN_ORIGINAL_LEAVES_HELD")

    def verify_canonical_custody(self):
        for row in self.rows:
            path = self.guard(ROOT / row["path"])
            require(self.node_identity(self.guard(self.custody / row["held"])) == row["original"], "Held original changed")
            if "canonical_identity" in row:
                require(self.node_identity(path) == row["canonical_identity"], "Canonical placeholder was replaced or changed")
            else:
                require(not self.node_present(path), "A generated output appeared while held")

    def prepare_source(self):
        self.command(["git", "-c", "gc.auto=0", "switch", "--no-recurse-submodules", "-c", self.branch, self.source],
                     "switch-final-frozen-source.log")
        require(git("rev-parse", "HEAD").decode().strip() == self.source, "Wrong source after switch")
        require(status() == b" M Vendor/HanlinSDK\n", "Unreviewed changes after source switch")
        self.verify_canonical_custody()
        self.verify_retained_paths()
        require(digest(ROOT / MANIFEST) == PREVIOUS_MANIFEST_SHA, "Product preceding manifest changed")
        require(digest(self.review_path) == self.spec["reviewSHA256"], "Source review changed before preparation")
        # The 7.77 MB original evidence is already installed. Verify it only;
        # no delivery copies, package extraction, resolver, Pods, or SDK build.
        partial = json.loads((ROOT / PARTIAL).read_bytes())
        expected = {"relativePath": Path(PAYLOAD).name, "bytes": PAYLOAD_BYTES, "sha256": PAYLOAD_SHA}
        rows = [row for case in partial["cases"] for row in case["evidence"]
                if row["relativePath"] == Path(PAYLOAD).name]
        require(rows and all(row == expected for row in rows), "Original partial does not bind installed miniTest bytes")
        ignored = subprocess.run(["git", "check-ignore", "-v", "--", PAYLOAD], cwd=ROOT,
                                 env=ENV, capture_output=True, text=True, timeout=30)
        require(ignored.returncode == 0 and "*.db.zst" in ignored.stdout and not ignored.stderr,
                "Original payload ignore contract changed")
        require(git("check-attr", "text", "--", PAYLOAD).decode() == PAYLOAD + ": text: unset\n",
                "Original payload Git attributes changed")
        self.save("ORIGINAL-PROVIDER-EVIDENCE-RETAINED.json", {
            "path": PAYLOAD, "identity": identity(ROOT / PAYLOAD), "partial_sha256": digest(ROOT / PARTIAL),
            "copy_performed": False, "source_status_unchanged": True, "native_or_UI_acceptance": False})
        self.command([sys.executable, "-B", "Scripts/CI/study-layout-source-oracle.py", "audit-original-pack",
                      "--root", str(ROOT), "--partial", str(ROOT / PARTIAL)], "original-provider-input-readiness.log")
        for name, expected_sha in ((GATE, self.spec["finalGateSHA256"]), (PREPARER, PREPARER_SHA),
                                   (DECLARATION, self.spec["declarationSHA256"]),
                                   (RETRY_HELPER, self.spec["retryHelperSHA256"])):
            require(digest(physical_file(ROOT / name)) == expected_sha
                    and (ROOT / name).read_bytes() == git("show", "HEAD:" + name), "Original producer changed: " + name)
        provenance_code = '''from pathlib import Path
import hashlib,json,runpy,sys
root,source,review_path,review_sha,out=sys.argv[1:];root=Path(root)
assert hashlib.sha256(Path(review_path).read_bytes()).hexdigest()==review_sha
review=json.loads(Path(review_path).read_bytes())
sys.path.insert(0,str(root/"Scripts/CI"))
gate=runpy.run_path(str(root/"Scripts/CI/final_integration_source.py"))
preparer=runpy.run_path(str(root/"Scripts/CI/prepare-system-phase-source.py"))
transition=gate["application_vendor_transition"](root,source,review["reviewed_vendor_source"])
assert transition is not None
provenance=list(preparer["VENDOR_PROVENANCE"])
provenance.extend(name for name in transition["profile_input_paths"] if name not in provenance)
assert review["profile_input_additions"]==provenance
with Path(out).open("x") as f:json.dump({"source":source,"review_sha256":review_sha,
"original_ordered_inputs":provenance,"derived_input_count":len(provenance),"exact_ordered_match":True},f,indent=2);f.write("\\n")
'''
        provenance_path = self.guard(self.out / "ORIGINAL-PROVENANCE-PREFLIGHT.json")
        self.command([sys.executable, "-B", "-c", provenance_code, str(ROOT), self.source,
                      str(self.review_path), self.spec["reviewSHA256"], str(provenance_path)], "original-provenance-preflight.log")
        require(json.loads(physical_file(provenance_path).read_bytes())["original_ordered_inputs"]
                == self.review["profile_input_additions"], "Original ordered provenance changed")
        self.command([sys.executable, "-B", PREPARER, "--root", str(ROOT),
                      "--review", str(self.review_path), "--review-sha256", self.spec["reviewSHA256"]],
                     "original-source-preparer.log", timeout=600)
        require(set(status().decode().splitlines()) == {" M " + name for name in OUTPUTS}
                | {" M Vendor/HanlinSDK"}, "Original preparer did not change exactly its six metadata files")
        self.verify_canonical_custody()
        prepared = {name: {"bytes": (ROOT / name).stat().st_size, "sha256": digest(physical_file(ROOT / name))}
                    for name in OUTPUTS}
        self.save("PREPARER-OUTPUTS.json", {"source": self.source, "files": prepared,
                  "review_sha256": self.spec["reviewSHA256"], "native_build_accepted": False})
        self.command(["git", "-c", "gc.auto=0", "add", "--sparse", "--", *OUTPUTS], "stage-prepared-source-metadata.log")
        require(set(git("diff", "--cached", "--name-only", "HEAD").decode().splitlines()) == set(OUTPUTS),
                "Staged metadata exceeds original six outputs")
        self.command(["git", "-c", "gc.auto=0", "commit", "-m",
                      "Bind final " + self.source[:8] + " continuation to original full source gates [skip ci]"],
                     "commit-prepared-source-metadata.log")
        head = git("rev-parse", "HEAD").decode().strip()
        self.record["prepared_checkout_sha"] = head
        require(git("rev-parse", "HEAD^").decode().strip() == self.source
                and set(git("diff", "--name-only", self.source, head).decode().splitlines()) == set(OUTPUTS),
                "Metadata commit ancestry or scope changed")
        for name, item in prepared.items():
            require(hashlib.sha256(git("show", head + ":" + name)).hexdigest() == item["sha256"],
                    "Committed preparation bytes changed")
        require(status() == b" M Vendor/HanlinSDK\n", "Unreviewed changes before full original verifier")
        result_path = self.guard(self.out / "original-full-source-result.json")
        verify_code = '''from pathlib import Path
import json,runpy,sys
root,manifest,manifest_sha,out=sys.argv[1:];root=Path(root)
sys.path.insert(0,str(root/"Scripts/CI"))
value=runpy.run_path(str(root/"Scripts/CI/final_integration_source.py"))["verify"](root,manifest,manifest_sha)
with Path(out).open("x") as f:json.dump(value,f,sort_keys=True,indent=2);f.write("\\n")
'''
        self.command([sys.executable, "-B", "-c", verify_code, str(ROOT), MANIFEST,
                      digest(ROOT / MANIFEST), str(result_path)], "original-full-source-verifier.log", timeout=900)
        require(git("rev-parse", "HEAD").decode().strip() == head and status() == b" M Vendor/HanlinSDK\n",
                "Source changed during full original verification")
        self.verify_canonical_custody()
        self.verify_retained_paths()
        # The empty expected remote value permits creation only; it cannot
        # replace any concurrently published branch, even by fast-forward.
        self.command(["git", "-c", "gc.auto=0", "push",
                      "--force-with-lease=refs/heads/" + self.branch + ":", "origin", "HEAD:refs/heads/" + self.branch],
                     "publish-prepared-source.log")
        remote = git("ls-remote", "origin", "refs/heads/" + self.branch).decode().split()
        require(len(remote) == 2 and remote[0] == head and remote[1] == "refs/heads/" + self.branch,
                "Prepared metadata remote identity differs")
        self.record.update(remote_verified=head, original_full_source_verifier_passed=True,
                           source_result_sha256=digest(physical_file(result_path)),
                           manifest_sha256=digest(ROOT / MANIFEST),
                           status="ORIGINAL_SOURCE_PREPARER_AND_FULL_VERIFIER_PASSED_CUSTODY_PENDING")

    def restore_generated(self, child_stopped):
        """Restore every possible leaf; keep originals and foreign replacements."""
        errors = []
        for row in reversed(self.rows):
            try:
                require(child_stopped, "Owned child is still live; original remains held")
                path = self.guard(ROOT / row["path"])
                held = self.guard(self.custody / row["held"])
                if not self.node_present(held):
                    require(not row.get("held_complete") and self.node_identity(path) == row["original"],
                            "Original leaf lost its physical custody identity")
                    row["restored"] = True
                else:
                    require(self.node_identity(held) == row["original"], "Held original was changed")
                    if self.node_present(path):
                        require("canonical_identity" in row, "Foreign generated destination retained")
                        retired = self.guard(self.custody / (row["held"] + ".retired-canonical"))
                        # Capture whichever physical destination actually exists
                        # at the atomic move, without overwriting a custody slot.
                        # Checking its identity *after* capture closes the
                        # foreign-same-byte substitution window.
                        try:
                            captured = self.move_exclusive(path, retired)
                        except FileNotFoundError:
                            require(not self.node_present(path), "Destination moved during canonical custody")
                        else:
                            row["destination_custody"] = retired.name
                            row["captured_destination_identity"] = captured
                            self.save_custody("ACTUAL_CANONICAL_DESTINATION_CAPTURED")
                            if captured != row["canonical_identity"]:
                                try:
                                    returned = self.move_exclusive(retired, path, captured)
                                    require(returned == captured, "Foreign destination changed while returning it")
                                    row["foreign_destination_returned"] = True
                                except Exception as return_error:
                                    row["foreign_destination_return_error"] = str(return_error)
                                raise RuntimeError("Foreign canonical replacement preserved; original remains held")
                    actual = self.move_exclusive(held, path, row["original"])
                    require(actual == row["original"], "Original did not restore exactly")
                    row["restored"] = True
                self.save_custody("ORIGINAL_LEAF_RESTORED")
            except Exception as error:
                errors.append({"path": row["path"], "error": type(error).__name__ + ": " + str(error)})
        return errors

    def run(self):
        rc = 1
        error = None
        try:
            self.admit()
            self.authenticate_original()
            self.fetch_frozen_source()
            self.hold_generated()
            self.prepare_source()
            rc = 0
        except BaseException as caught:
            error = type(caught).__name__ + ": " + str(caught)
            traceback.print_exc()
            self.record.update(status="FAILED", error=error)
            if isinstance(caught, KeyboardInterrupt):
                rc = 130
        finally:
            # The original supervisor cancels with SIGINT. Defer it only for
            # bounded own-child termination, thirteen restores, and receipts.
            # If a writer cannot yet be proven stopped, the explicit hold below
            # keeps this same controller's lock/lease until it can be proven.
            prior_mask = signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGINT})
            try:
                try:
                    remaining = self.stop_child()
                except Exception as termination_error:
                    # An uncertain child cannot be reported as stopped or
                    # allowed to race restoration; retain its lease reserve.
                    remaining = None if self.child_group is not None else []
                    rc = 1
                    self.record["child_termination_error"] = type(termination_error).__name__ + ": " + str(termination_error)
                if remaining != []:
                    self.wait_for_owned_group(prior_mask)
                    remaining = []
                restoration_errors = self.restore_generated(not remaining)
                if restoration_errors:
                    rc = 1
                    self.record.update(status="ORIGINALS_RETAINED_RESTORATION_BLOCKED",
                                       restoration_errors=restoration_errors)
                restored = len(self.rows) == len(GENERATED) and all(row["restored"] for row in self.rows)
                self.record["all_thirteen_original_outputs_restored"] = restored
                if self.out_created:
                    try:
                        self.verify_retained_paths()
                        self.record["retained_roots_pins_and_payload_unchanged"] = True
                    except Exception as check_error:
                        rc = 1
                        self.record.update(status="RETAINED_PATH_VERIFICATION_FAILED",
                                           retained_path_error=type(check_error).__name__ + ": " + str(check_error))
                    try:
                        def final_git(*args):
                            return subprocess.check_output(["git", "-c", "gc.auto=0", *args],
                                                           cwd=ROOT, env=ENV, timeout=20).decode()
                        self.record["final_checkout_sha"] = final_git("rev-parse", "HEAD").strip()
                        self.record["final_branch"] = final_git("branch", "--show-current").strip()
                        self.record["final_unfiltered_status"] = final_git(
                            "status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none")
                        self.record["actual_metadata_files_retained"] = {
                            name: {"bytes": self.guard(ROOT / name).stat().st_size,
                                   "sha256": digest(physical_file(self.guard(ROOT / name)))} for name in OUTPUTS}
                    except Exception as snapshot_error:
                        rc = 1
                        self.record["final_source_snapshot_error"] = type(snapshot_error).__name__ + ": " + str(snapshot_error)
                pending_interrupt = self.held_interrupt or signal.SIGINT in signal.sigpending()
                if pending_interrupt:
                    rc = 130
                    self.record["pending_SIGINT_after_custody"] = True
                if rc == 0:
                    require(restored, "Success requires all thirteen physical originals restored")
                    self.record["status"] = "ORIGINAL_SOURCE_REBOUND_FULL_VERIFIER_PASS_ALL_GENERATED_ORIGINALS_RESTORED"
                self.record.update(state="finished", finished=now(), exit_code=rc,
                                   estimate_incremental_bytes=0,
                                   remaining_owned_child_pids=remaining,
                                   free_after=shutil.disk_usage(ROOT).free)
                self.update_lease()
                if self.out_created:
                    self.save("CUSTODY-RESULT.json", {"at": now(), "rows": self.rows,
                              "all_thirteen_original_outputs_restored": restored,
                              "errors": restoration_errors, "originals_never_deleted": True})
                    self.save("RESULT.json", self.record)
                print(json.dumps(self.record, sort_keys=True), flush=True)
            finally:
                if self.lock is not None:
                    self.lock.close()
                signal.pthread_sigmask(signal.SIG_SETMASK, prior_mask)
                if self.held_interrupt:
                    signal.raise_signal(signal.SIGINT)
        return rc


if __name__ == "__main__":
    require(len(sys.argv) == 3, "Usage: rebind-controller02.py REVIEWED-SPEC.json SPEC-SHA256")
    raise SystemExit(Rebind(sys.argv[1], sys.argv[2]).run())
