#!/usr/bin/env python3
"""Finite custody around the unchanged five original ManagerObservation cases.

PREPARED ONLY. A fresh explicit Ariel grant and resource join are mandatory.
The real private Git transport, source validation, original runner, and closure
share one 600-second / 1-GiB RSS / 512-MiB NEW envelope. No foreign checkout,
cache, lease, process, compiler gate, assertion, or product source is changed.
"""
import datetime
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import stat
import subprocess
import sys
import time

AGENT = "agent-6027374d897d47c5aa75e0999c9d0177"
RUN = "chat-de7e89c35f414928b66b2dee8887caaf"
CONVERSATION = "conv-7f1757a35c5a4a8eb58c62eff20d30ae"
OPERATOR_AGENT = "agent-6027374d897d47c5aa75e0999c9d0177"
OPERATOR_RUN = "chat-de7e89c35f414928b66b2dee8887caaf"
ROOT_NAME = "otz-ariel-v5-actions-diagnostic-7f1757a3-attempt01"
REVISION = "4d0d4305913813133af8b64cdf1ed5768a57fc5d"
CURRENT_REFERENCE = "0ed410dc59bab1499a376f963c4ed5f94e92c408"
REMOTE = "https://github.com/davidpovarsky/Maktabah.git"
ZIP_REVISION = "22787ffb59de99e5dc1fbfe80b19c97a904ad48d"
ZIP_TREE = "a0d183ff207d67bec63856c91e4788d03df9a8c2"
ZIP_DONOR = Path("/Users/m1/caches/managed/sources/b394a9edf68c6e507be59fea/checkouts/ZIPFoundation")
STORAGE = Path("/Users/m1/.local/share/mac-storage/mac_storage.py")
STATE = Path("/Users/m1/.local/state/mac-storage")
STORAGE_SHA = "612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9"
SELECTORS = ["snapshot-package"]
FORBIDDEN = {"xcodebuild", "swiftc", "swift-frontend", "clang", "clang++"}
GIB = 1024 ** 3
RSS_LIMIT = GIB
NEW_LIMIT = 512 * 1024 ** 2
# Reserve space INSIDE the same ceiling for the <=8-MiB terminal receipt,
# <=2-MiB independent closure, final samples and filesystem allocation rounding.
TERMINAL_RESERVE = 12 * 1024 ** 2
WHOLE_SECONDS = 120
CLEANUP_SECONDS = 20
SEED_HASHES = {
    "CURRENT-18-INPUTS.json": "df72c0777d33170a9634b3049e7cb9d82a51ac076b21007ddc2b61ab612cc9fb",
    "ZIP-OBJECT-MANIFEST.json": "f6d868872ff61b55aee01122c392333d4e84b38c64b943c34d05153d5d82ea81",
    "run_controls_rebound.py": "15ac6fe9de9f44ee9a6b2976cce438102859fb72dffb756418fff793b5216805",
}


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def read_small(path, maximum=2 * 1024 ** 2):
    """No unbounded metadata reads, including before the grant is accepted."""
    with Path(path).open("rb") as stream:
        raw = stream.read(maximum + 1)
    if len(raw) > maximum:
        raise ValueError("metadata exceeds bound: " + str(path))
    return raw


class Custodian:
    def __init__(self, root):
        requested = Path(root).absolute()
        self.root = requested.resolve(strict=True)
        if self.root != requested or self.root.name != ROOT_NAME or self.root.parent != Path("/Users/m1/builds"):
            raise ValueError("new exact private attempt root required")
        if sys.platform != "darwin" or os.getuid() != 501 or self.root.stat().st_uid != 501:
            raise ValueError("original Mac2 user required")
        self.grant = json.loads(read_small(self.root / "OWNER-ADMISSION.json", 65536))
        grant = self.grant
        if (grant.get("coordination_approved") is not True or not grant.get("coordination_receipt")
                or grant.get("agent_id") != AGENT or grant.get("run_id") != RUN
                or grant.get("operator_agent_id") != OPERATOR_AGENT or grant.get("operator_run_id") != OPERATOR_RUN
                or grant.get("conversation_id") != CONVERSATION or grant.get("root") != str(self.root)):
            raise ValueError("fresh exact owner grant required")
        if (grant.get("budget_rss_bytes") != RSS_LIMIT or grant.get("budget_new_bytes") != NEW_LIMIT
                or grant.get("whole_seconds") != WHOLE_SECONDS or grant.get("selectors") != SELECTORS):
            raise ValueError("reviewed finite scope differs")
        # Upload/staging has already begun at entry_epoch, and is NOT granted a
        # separate window. Grant expiry is an upper bound, never a queue claim.
        now = time.time()
        if not grant["entry_epoch"] <= now <= grant["entry_not_after_epoch"]:
            raise ValueError("owner entry window is not live")
        if not 0 < grant["deadline_epoch"] - grant["entry_epoch"] <= WHOLE_SECONDS:
            raise ValueError("whole deadline differs")
        self.deadline = time.monotonic() + max(0, grant["deadline_epoch"] - now)
        self.cleanup = False
        self.remaining()
        self.os_ram = int(grant["outer_os_ram_bytes"])
        self.os_disk = int(grant["outer_os_disk_bytes"])
        # The original INNER 4-GiB disk and 1-GiB reclaimable-RAM predicates
        # remain in run_controls.py. These are Ariel's additional current outer
        # OS margins; no historical floor is reinterpreted or reduced here.
        if self.os_ram < int(2.5 * GIB) or self.os_disk < 7 * GIB:
            raise ValueError("outer OS reserve cannot be lowered")
        self.foreign = grant["foreign_forecasts"]
        if not self.foreign or any(not x.get("receipt") or not x.get("label")
                                   or int(x["ram_bytes"]) < 0 or int(x["disk_bytes"]) < 0
                                   for x in self.foreign):
            raise ValueError("actual peer/unknown/legacy join with receipts required")
        if not any(x["label"] == "oldOTZ" and int(x["disk_bytes"]) >= 6 * GIB for x in self.foreign):
            raise ValueError("original oldOTZ disk hold has not been returned")
        if not any(x["label"] == "UNKNOWN" and int(x["ram_bytes"]) >= GIB // 2
                   and int(x["disk_bytes"]) >= 8 * 1024 ** 2 for x in self.foreign):
            raise ValueError("unreturned UNKNOWN scope must remain explicit")
        self.foreign_ram = sum(int(x["ram_bytes"]) for x in self.foreign)
        self.foreign_disk = sum(int(x["disk_bytes"]) for x in self.foreign)
        if not re.fullmatch(r"[0-9a-f]{64}", grant.get("controller_sha256", "")):
            raise ValueError("root-reviewed controller hash is required")
        if hashlib.sha256(read_small(__file__)).hexdigest() != grant["controller_sha256"]:
            raise ValueError("controller differs from reviewed source")
        self.seen = {}
        self.groups = {}
        self.all_groups = set()
        self.reaped_probes = {}
        self.probe_rss = 0
        self.active = None
        self.children = []
        self.extra_paths = []
        self.lease_path = None
        self.storage_plan = None
        self.last_sample = 0.0
        self.last_capacity = 0.0
        self.in_sample = False
        self.source = self.root / "source"
        self.evidence = self.root / "original-evidence"
        if self.source.exists() or self.evidence.exists() or (self.root / "OUTER-RESULT.json").exists():
            raise ValueError("immutable attempt already contains work")
        self.lock = (self.root / "OUTER-LOCK").open("x")
        fcntl.flock(self.lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        self.result = {
            "schema": "otzaria.current-manager.original-observer/1",
            "owner": AGENT, "run": RUN, "conversation": CONVERSATION,
            "operator_agent_id": OPERATOR_AGENT, "operator_run_id": OPERATOR_RUN,
            "operator_conversation_id": CONVERSATION,
            "source_revision": REVISION, "current_reference": CURRENT_REFERENCE,
            "controller_pid": os.getpid(), "controller_entry_utc": utc(),
            "admission_entry_epoch": grant["entry_epoch"], "deadline_epoch": grant["deadline_epoch"],
            "status": "ENTERED_CUSTODY", "selectors": SELECTORS, "phases": [],
            "samples": 0, "observed_peak_aggregate_rss_bytes": 0, "maximum_new_allocated_bytes": 0,
            "budget_rss_bytes": RSS_LIMIT, "budget_new_bytes": NEW_LIMIT,
            "terminal_headroom_inside_new_budget_bytes": TERMINAL_RESERVE,
            "scope": "five original Darwin installer observer cases; no oracle edits",
            "app_build": "NOT_RUN", "native": "NOT_RUN", "physical": "NOT_RUN", "testflight": "NOT_RUN",
            "resource_enforcement": "sampled recursive descendants plus continuously witnessed PG membership and PID/birth identities",
            "entry_accounting": "full own + full current foreign + OS",
            "runtime_accounting": "own remaining=max(0,budget-currently-counted own); full foreign + OS remain",
        }
        (self.root / "tmp").mkdir()
        (self.root / "empty-hooks").mkdir()
        (self.root / "outer-logs").mkdir()
        self.env = {**os.environ, "TMPDIR": str(self.root / "tmp") + "/", "PYTHONDONTWRITEBYTECODE": "1",
                    "GIT_TERMINAL_PROMPT": "0", "GIT_OPTIONAL_LOCKS": "0", "GIT_LFS_SKIP_SMUDGE": "1"}
        signal.signal(signal.SIGALRM, self.alarm)
        signal.signal(signal.SIGTERM, self.alarm)
        signal.signal(signal.SIGINT, self.alarm)
        signal.setitimer(signal.ITIMER_REAL, self.remaining(whole=True))

    def alarm(self, signum, frame):
        raise TimeoutError("finite custody interrupted or whole deadline reached")

    def remaining(self, whole=False):
        value = self.deadline - time.monotonic() - (0 if whole or self.cleanup else CLEANUP_SECONDS)
        if value <= 0:
            raise TimeoutError("whole deadline including source/hash/IO/closure")
        return value

    def rows(self):
        """The finite ps probe is reaped; its sampled RSS still counts."""
        self.remaining(whole=self.cleanup)
        process = subprocess.Popen(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="],
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        try:
            stdout, stderr = process.communicate(timeout=min(2, self.remaining(whole=self.cleanup)))
        except BaseException:
            process.kill()
            process.communicate(timeout=min(1, self.remaining(whole=True)))
            raise
        if process.returncode:
            raise RuntimeError("process observation failed: " + stderr[:300])
        rows = []
        for line in stdout.splitlines():
            fields = line.split(None, 9)
            if len(fields) != 10:
                raise RuntimeError("unparseable original ps row")
            rows.append({"pid": int(fields[0]), "ppid": int(fields[1]), "pgid": int(fields[2]),
                         "rss": int(fields[3]) * 1024, "birth": " ".join(fields[4:9]), "comm": fields[9]})
        probe = next((row for row in rows if row["pid"] == process.pid), None)
        if probe:
            self.reaped_probes[(probe["pid"], probe["birth"])] = probe
        self.probe_rss = probe["rss"] if probe else 0
        return [row for row in rows if row["pid"] != process.pid]

    def owned(self, rows, include_controller=True):
        # Retain orphan descendants by witnessed group membership. Once an old
        # group has no member, discard it; a reused numeric PG is not authority.
        by_pid = {row["pid"]: row for row in rows}
        for pgid, birth in list(self.groups.items()):
            leader = by_pid.get(pgid)
            if (leader and birth and leader["birth"] != birth) or not any(row["pgid"] == pgid for row in rows):
                del self.groups[pgid]
        selected = {os.getpid()}
        selected.update(row["pid"] for row in rows if (row["pid"], row["birth"]) in self.seen)
        while True:
            added = {row["pid"] for row in rows if row["ppid"] in selected or row["pgid"] in self.groups}
            if added <= selected:
                break
            selected.update(added)
        matches = [row for row in rows if row["pid"] in selected]
        for row in matches:
            self.seen.setdefault((row["pid"], row["birth"]), dict(row))
            if row["pid"] != os.getpid() and row["pid"] == row["pgid"]:
                if self.groups.get(row["pgid"]) is None:
                    self.groups[row["pgid"]] = row["birth"]
                self.all_groups.add(row["pgid"])
        return matches if include_controller else [row for row in matches if row["pid"] != os.getpid()]

    def allocated(self):
        total, inodes = 0, set()
        paths = [self.root]
        for directory, subdirs, files in os.walk(self.root, followlinks=False):
            self.remaining(whole=self.cleanup)
            paths.extend(Path(directory) / name for name in subdirs + files)
        paths.extend(self.extra_paths)
        if self.lease_path:
            paths.extend(self.lease_path.parent.glob("." + self.lease_path.name + ".*"))
        for path in paths:
            self.remaining(whole=self.cleanup)
            try:
                info = path.lstat()
            except FileNotFoundError:
                continue
            identity = (info.st_dev, info.st_ino)
            if identity not in inodes:
                inodes.add(identity)
                total += info.st_blocks * 512
        return total

    def sample(self, force=False):
        self.remaining(whole=self.cleanup)
        if self.in_sample or (not force and time.monotonic() - self.last_sample < .15):
            return
        self.in_sample = True
        try:
            rows = self.rows()
            owned = self.owned(rows)
            rss = sum(row["rss"] for row in owned) + self.probe_rss
            allocated = self.allocated()
            self.result["samples"] += 1
            self.result["observed_peak_aggregate_rss_bytes"] = max(self.result["observed_peak_aggregate_rss_bytes"], rss)
            self.result["maximum_new_allocated_bytes"] = max(self.result["maximum_new_allocated_bytes"], allocated)
            self.last_sample = time.monotonic()
            sample = {"utc": utc(), "aggregate_rss_bytes": rss, "new_allocated_bytes": allocated,
                      "owned_count": len(owned)}
            if rss > RSS_LIMIT or allocated > NEW_LIMIT:
                self.result["resource_limit_observed"] = sample
                if not self.cleanup:
                    raise RuntimeError("owned total resource budget exceeded")
            if allocated > NEW_LIMIT - TERMINAL_RESERVE and not self.cleanup:
                self.result["terminal_headroom_reached"] = sample
                raise RuntimeError("terminal receipt reserve reached within unchanged total NEW budget")
            # During cleanup up to2MiB of the12MiB reserve is available for final
            # samples;8MiB result+2MiB independent closure remain protected.
            sample_reserve = 10 * 1024 ** 2 if self.cleanup else TERMINAL_RESERVE
            self.write_metadata(self.root / "OUTER-SAMPLES.jsonl",
                (json.dumps(sample) + "\n").encode(), append=True, reserve=sample_reserve)
            owned_ids = {(row["pid"], row["birth"]) for row in owned}
            foreign = [row for row in rows if Path(row["comm"]).name in FORBIDDEN
                       and (row["pid"], row["birth"]) not in owned_ids]
            if foreign and not self.cleanup:
                self.result["foreign_compiler_observed"] = foreign
                raise RuntimeError("original no-compilers window lost")
            return sample
        finally:
            self.in_sample = False

    def digest(self, path):
        value = hashlib.sha256()
        with Path(path).open("rb") as stream:
            while True:
                self.sample()
                block = stream.read(1024 * 1024)
                if not block:
                    break
                value.update(block)
        self.sample()
        return value.hexdigest()

    def write_json(self, name, value):
        self.sample()
        raw = (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode()
        if len(raw) > 8 * 1024 ** 2:
            raise ValueError("bounded evidence size exceeded")
        self.write_metadata(self.root / name, raw)
        self.sample()

    def write_metadata(self, path, raw, append=False, reserve=TERMINAL_RESERVE):
        """Preflight our controlled metadata writes, not compiler/Git writes.

        The concurrent external producers remain sampled, not quota-enforced.
        We never deduct an existing file's blocks to make a rewrite appear to
        fit. Two filesystem blocks conservatively cover allocation/dir growth.
        """
        self.remaining(whole=self.cleanup)
        block = max(4096, os.statvfs(self.root).f_frsize)
        growth = ((len(raw) + block - 1) // block) * block + 2 * block
        before = self.allocated()
        if before + growth + reserve > NEW_LIMIT:
            raise RuntimeError("metadata preflight refuses terminal headroom use: " + str(path))
        with Path(path).open("ab" if append else "wb") as stream:
            stream.write(raw)

    def command(self, label, argv, maximum, cwd=None, stdin=None, allow_lazy=False, capacity=True, auxiliary=False):
        self.remaining()
        phase = {"label": label, "argv": list(map(str, argv)), "cwd": str(cwd or self.root),
                 "started_utc": utc(), "timeout_seconds": maximum}
        self.result["phases"].append(phase)
        log = self.root / "outer-logs" / (str(len(self.result["phases"])) + "-" + label)
        environment = dict(self.env)
        if not allow_lazy:
            environment["GIT_NO_LAZY_FETCH"] = "1"
        else:
            environment.pop("GIT_NO_LAZY_FETCH", None)
        previous_active = self.active
        with log.with_suffix(".stdout").open("wb") as stdout, log.with_suffix(".stderr").open("wb") as stderr:
            self.active = subprocess.Popen(argv, cwd=cwd or self.root, env=environment, stdout=stdout,
                stderr=stderr, stdin=subprocess.PIPE if stdin is not None else subprocess.DEVNULL, start_new_session=True)
            process = self.active
            self.children.append(process)
            self.groups[process.pid] = None  # Popen established this new session.
            self.all_groups.add(process.pid)
            phase.update(pid=process.pid, pgid=process.pid)
            if stdin is not None:
                # Only the 18 short sparse patterns are ever supplied here.
                if len(stdin) > 16384:
                    raise ValueError("stdin exceeds prepared sparse pattern bound")
                process.stdin.write(stdin)
                process.stdin.close()
            began = time.monotonic()
            while process.poll() is None:
                self.sample(force=True)
                if time.monotonic() - began >= maximum:
                    raise TimeoutError("phase deadline: " + label)
                if capacity and time.monotonic() - self.last_capacity >= 5:
                    self.capacity(entry=False)
                time.sleep(min(.1, self.remaining()))
            phase["returncode"] = process.returncode
            phase["seconds"] = time.monotonic() - began
        self.active = previous_active
        phase["finished_utc"] = utc()
        phase["stdout_sha256"] = self.digest(log.with_suffix(".stdout"))
        phase["stderr_sha256"] = self.digest(log.with_suffix(".stderr"))
        self.sample(force=True)
        if process.returncode:
            raise RuntimeError("original command failed: " + label + " rc=" + str(process.returncode))
        # A capacity probe can finish while the primary Git/Swift phase remains
        # live. It must not mistake that explicitly owned primary for a leak.
        if not auxiliary and self.owned(self.rows(), include_controller=False):
            raise RuntimeError("phase descendants remain: " + label)
        return read_small(log.with_suffix(".stdout"), 2 * 1024 ** 2)

    def capacity(self, entry=False):
        # Capacity helpers also run under the finite process observer. Their
        # command() calls suppress only recursive capacity calls, never budgets.
        pressure = int(self.command("pressure", ["/usr/sbin/sysctl", "-n", "kern.memorystatus_vm_pressure_level"], 5, capacity=False, auxiliary=True))
        memory = self.command("memory", ["/usr/bin/memory_pressure", "-Q"], 5, capacity=False, auxiliary=True).decode()
        percent = int(re.search(r"System-wide memory free percentage:\s*(\d+)%", memory).group(1))
        total = int(self.command("ram-total", ["/usr/sbin/sysctl", "-n", "hw.memsize"], 5, capacity=False, auxiliary=True))
        vm = self.command("vm-stat", ["/usr/bin/vm_stat"], 5, capacity=False, auxiliary=True).decode()
        page = int(re.search(r"page size of (\d+) bytes", vm).group(1))
        pages = {key: int(value) for key, value in re.findall(r"^(.+?):\s+(\d+)\.", vm, re.M)}
        reclaimable = page * sum(pages.get(key, 0) for key in ["Pages free", "Pages inactive", "Pages speculative"])
        owned_rss = sum(row["rss"] for row in self.owned(self.rows())) + self.probe_rss
        allocated = self.allocated()
        free = shutil.disk_usage("/System/Volumes/Data").free
        own_ram_remaining = RSS_LIMIT if entry else max(0, RSS_LIMIT - owned_rss)
        own_disk_remaining = NEW_LIMIT if entry else max(0, NEW_LIMIT - allocated)
        needed_ram = self.os_ram + self.foreign_ram + own_ram_remaining
        needed_disk = self.os_disk + self.foreign_disk + own_disk_remaining
        value = {"utc": utc(), "entry_full_own": entry, "pressure": pressure, "memory_free_percent": percent,
                 "available_ram_estimate_bytes": total * percent // 100, "reclaimable_ram_bytes": reclaimable,
                 "disk_free_bytes": free, "required_ram_bytes": needed_ram, "required_disk_bytes": needed_disk,
                 "own_rss_already_counted_bytes": owned_rss, "own_allocated_already_counted_bytes": allocated,
                 "own_remaining_ram_bytes": own_ram_remaining, "own_remaining_new_bytes": own_disk_remaining}
        self.last_capacity = time.monotonic()
        self.write_metadata(self.root / "OUTER-CAPACITY.jsonl", (json.dumps(value) + "\n").encode(), append=True)
        if pressure != 1 or total * percent // 100 < needed_ram or reclaimable < GIB or free < needed_disk:
            raise RuntimeError("live capacity refused: " + json.dumps(value))
        return value

    def git(self, label, arguments, cwd=None, maximum=15, stdin=None, allow_lazy=False):
        return self.command(label, ["/usr/bin/git", "-c", "core.hooksPath=" + str(self.root / "empty-hooks"),
            "-c", "gc.auto=0", "-c", "maintenance.auto=false", *arguments], maximum,
            cwd=cwd or self.source, stdin=stdin, allow_lazy=allow_lazy)

    def validate_source(self, phase):
        if self.git(phase + "-head", ["rev-parse", "HEAD"]).decode().strip() != REVISION:
            raise ValueError("real private HEAD mismatch")
        if self.git(phase + "-clean", ["status", "--porcelain=v1", "--untracked-files=all"]):
            raise ValueError("real private index or worktree is not clean")
        expected = {entry["path"]: entry for entry in self.inputs}
        raw = self.git(phase + "-tree", ["ls-tree", "-r", "-z", "HEAD", "--", *expected])
        actual = {}
        for item in raw.split(b"\0"):
            if item:
                prefix, path = item.split(b"\t", 1)
                mode, kind, blob = prefix.decode().split()
                if kind != "blob":
                    raise ValueError("nonblob source input")
                actual[path.decode()] = {"mode": mode, "git_blob": blob}
        if set(actual) != set(expected):
            raise ValueError("private tree path set differs")
        physical = set()
        for directory, subdirs, files in os.walk(self.source, followlinks=False):
            self.sample()
            if Path(directory) == self.source:
                subdirs[:] = [name for name in subdirs if name != ".git"]
            physical.update(str((Path(directory) / name).relative_to(self.source)) for name in files)
        if physical != set(expected):
            raise ValueError("sparse checkout is not exactly the 18 original files")
        for relative, entry in expected.items():
            path = self.source / relative
            info = path.lstat()
            mode = "100755" if info.st_mode & stat.S_IXUSR else "100644"
            if not stat.S_ISREG(info.st_mode) or info.st_size != entry["bytes"] or mode != entry["mode"]:
                raise ValueError("physical source file shape differs: " + relative)
            if actual[relative] != {"mode": entry["mode"], "git_blob": entry["git_blob"]}:
                raise ValueError("source Git blob/mode differs: " + relative)
            if self.digest(path) != entry["sha256"]:
                raise ValueError("physical source bytes differ: " + relative)
        self.write_json("SOURCE-VERIFIED-" + phase + ".json", {"utc": utc(), "revision": REVISION,
            "current_reference": CURRENT_REFERENCE, "files": self.inputs, "real_index_clean": True,
            "real_sparse_paths": sorted(physical)})

    def validate_zip(self, phase, full=False):
        before = {"head": self.git("zip-" + phase + "-head", ["rev-parse", "HEAD"], cwd=ZIP_DONOR).decode().strip(),
                  "status": self.git("zip-" + phase + "-status", ["status", "--porcelain=v1", "--untracked-files=all"], cwd=ZIP_DONOR).decode()}
        if before["status"]:
            raise ValueError("donor changed; do not touch an active or dirty donor")
        if self.git("zip-" + phase + "-tree", ["rev-parse", ZIP_REVISION + "^{tree}"], cwd=ZIP_DONOR).decode().strip() != ZIP_TREE:
            raise ValueError("original ZIP tree differs")
        if full:
            for index, entry in enumerate(self.zip_inputs):
                raw = self.git("zip-input-" + str(index), ["show", ZIP_REVISION + ":" + entry["path"]], cwd=ZIP_DONOR)
                blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
                if len(raw) != entry["bytes"] or blob != entry["git_blob"] or hashlib.sha256(raw).hexdigest() != entry["sha256"]:
                    raise ValueError("original ZIP object differs: " + entry["path"])
        return before

    def prepare(self):
        self.result["entry_capacity"] = self.capacity(entry=True)
        self.result["host"] = self.command("hostname", ["/bin/hostname"], 5).decode().strip()
        if self.result["host"] != "b9c3396a-d75c-4700-870e-9cb7387c97ae":
            raise ValueError("wrong Mac2 host")
        if self.digest(STORAGE) != STORAGE_SHA:
            raise ValueError("original managed helper changed")
        for name, expected in SEED_HASHES.items():
            if self.digest(self.root / name) != expected:
                raise ValueError("prepared input differs: " + name)
        self.inputs = json.loads(read_small(self.root / "CURRENT-18-INPUTS.json"))["files"]
        self.zip_inputs = json.loads(read_small(self.root / "ZIP-OBJECT-MANIFEST.json"))["files"]
        if len(self.inputs) != 18 or len(self.zip_inputs) != 26:
            raise ValueError("prepared exact input counts differ")
        self.zip_before = self.validate_zip("before", full=True)
        # Real Git, separate repository. No shared bare mutation, fake HEAD or
        # synthesized index. Network and checkout are monitored in the same cap.
        self.source.mkdir()
        self.git("init", ["init", "--quiet"])
        self.git("remote", ["remote", "add", "origin", REMOTE])
        self.git("promisor", ["config", "remote.origin.promisor", "true"])
        self.git("blob-filter", ["config", "remote.origin.partialclonefilter", "blob:none"])
        self.git("fetch", ["fetch", "--no-tags", "--no-recurse-submodules", "--depth=1", "--filter=blob:none", "origin", REVISION], maximum=120, allow_lazy=True)
        self.git("sparse-init", ["sparse-checkout", "init", "--no-cone"])
        patterns = "".join("/" + entry["path"] + "\n" for entry in self.inputs).encode()
        self.git("sparse-set", ["sparse-checkout", "set", "--no-cone", "--stdin"], stdin=patterns)
        self.git("checkout", ["checkout", "--detach", REVISION], maximum=120, allow_lazy=True)
        self.validate_source("before")
        # Execute only the exact original helper's read-only plan function.
        # This identifies the original inner lock/lease paths for NEW accounting;
        # no outer lease is invented and no foreign lease is altered.
        code = ("import json,sys,types;sys.path.insert(0,'/Users/m1/.local/share/mac-storage');"
                "import mac_storage as s;print(json.dumps(s.plan(types.SimpleNamespace(workspace=sys.argv[1],"
                "project='Maktabah / Otzaria',profile='core-sefaria-cancellation-'+sys.argv[2],dependency_file=[]))))")
        raw = self.command("original-storage-plan", [sys.executable, "-c", code, str(self.source), self.evidence.name], 20)
        plan = json.loads(raw)
        if plan["workspace"] != str(self.source) or not re.fullmatch(r"[0-9a-f]{24}", plan["job_key"]):
            raise ValueError("unexpected original plan identity")
        if plan["workspace_lock_key"] != hashlib.sha256(str(self.source).encode()).hexdigest()[:24] + ".workspace.lock":
            raise ValueError("unexpected original lock identity")
        self.storage_plan = plan
        self.lease_path = STATE / "leases" / (plan["job_key"] + ".json")
        lock_path = STATE / "locks" / plan["workspace_lock_key"]
        if self.lease_path.exists() or lock_path.exists():
            raise ValueError("private original plan unexpectedly already has custody")
        self.extra_paths = [self.lease_path, lock_path]
        self.write_json("ORIGINAL-STORAGE-PLAN.json", plan)
        self.result["before_original_runner_capacity"] = self.capacity(entry=False)

    def execute_original(self):
        args = [sys.executable, str(self.root / "run_controls_rebound.py"), "--repo", str(self.source),
                "--revision", REVISION, "--out", str(self.evidence)]
        for selector in SELECTORS:
            args.extend(["--case", selector])
        self.result["original_runner_entered_utc"] = utc()
        self.command("original-five-selectors", args, 390)
        component = json.loads(read_small(self.evidence / "RESULT.json"))
        if (component.get("status") != "PASS" or component.get("compile") != "PASS"
                or component.get("runtime") != "EXECUTED" or component.get("selected") != 5
                or component.get("accepted") != 5 or [case["name"] for case in component.get("cases", [])] != SELECTORS):
            raise ValueError("original exact five-case result is not PASS")
        bindings = json.loads(read_small(self.evidence / "SOURCE-BINDINGS.json"))
        expected = {entry["path"]: entry for entry in self.inputs}
        expected.update({"ZIP/" + entry["path"]: entry for entry in self.zip_inputs})
        actual = {}
        for entry in bindings:
            key = ("ZIP/" if entry["kind"] == "original pinned ZIPFoundation dependency" else "") + entry["path"]
            if key in actual:
                raise ValueError("duplicate original source binding")
            actual[key] = entry
        if set(actual) != set(expected):
            raise ValueError("original44 exact binding set differs")
        for key, entry in expected.items():
            if actual[key]["sha256"] != entry["sha256"] or actual[key]["bytes"] != entry["bytes"]:
                raise ValueError("executed source binding differs: " + key)
        self.result["component"] = {"status": "PASS", "compile": "PASS", "runtime": "EXECUTED",
                                    "selected": 5, "accepted": 5, "assertions": component["assertions"],
                                    "result_sha256": self.digest(self.evidence / "RESULT.json"),
                                    "bindings_sha256": self.digest(self.evidence / "SOURCE-BINDINGS.json")}
        self.validate_source("after")
        self.result["zip_after"] = self.validate_zip("after")
        if self.result["zip_after"] != self.zip_before or self.digest(STORAGE) != STORAGE_SHA:
            raise ValueError("donor or original helper changed during the attempt")
        lease = json.loads(read_small(self.lease_path, 65536))
        if (lease.get("state") != "finished" or lease.get("owner") != AGENT or lease.get("run") != RUN
                or lease.get("child_pid") is not None or lease.get("estimate_incremental_bytes") != 0):
            raise ValueError("original owner lease did not close")
        self.result["original_closed_lease"] = lease
        self.result["status"] = "ORIGINAL_FIVE_COMPONENT_PASS"

    def stop_owned(self):
        # No killpg. Signal only the same PID/birth identities we actually
        # observed under this controller; reacquire each identity before signal.
        for sig in (signal.SIGTERM, signal.SIGKILL):
            candidates = self.owned(self.rows(), include_controller=False)
            # Stop the direct orchestrator before children, preventing new forks.
            candidates.sort(key=lambda row: row["ppid"] != os.getpid())
            for row in candidates:
                self.remaining(whole=True)
                fresh = next((item for item in self.rows()
                              if item["pid"] == row["pid"] and item["birth"] == row["birth"]), None)
                if fresh:
                    try:
                        os.kill(fresh["pid"], sig)
                    except ProcessLookupError:
                        pass
            for process in self.children:
                try:
                    process.wait(timeout=min(.2, self.remaining(whole=True)))
                except subprocess.TimeoutExpired:
                    pass
            if not self.owned(self.rows(), include_controller=False):
                return

    def finish(self):
        self.cleanup = True
        try:
            if self.owned(self.rows(), include_controller=False):
                self.stop_owned()
            self.result["closure1"] = {"utc": utc(), "remaining": self.owned(self.rows(), include_controller=False)}
            self.result["closure2"] = {"utc": utc(), "remaining": self.owned(self.rows(), include_controller=False)}
            if self.result["closure1"]["remaining"] or self.result["closure2"]["remaining"]:
                self.result["status"] = "OWNED_CLOSURE_INCOMPLETE"
            self.sample(force=True)
            if self.result.get("resource_limit_observed"):
                self.result["resource_status"] = "LIMIT_OBSERVED_NOT_FULL_RESOURCE_PASS"
            else:
                self.result["resource_status"] = "SAMPLED_WITHIN_OWN_ENVELOPE"
            self.result["allocated_before_terminal_receipt_bytes"] = self.allocated()
            self.result["seen_identities"] = list(self.seen.values())
            self.result["reaped_probe_identities"] = list(self.reaped_probes.values())
            self.result["remaining_known_groups"] = self.groups
            self.result["known_process_groups"] = sorted(self.all_groups)
            self.result["counted_external_original_paths"] = list(map(str, self.extra_paths))
            # A killed original runner may leave a retained original lease. We
            # report its real state; we never mark it finished on its behalf.
            if self.lease_path and self.lease_path.exists():
                self.result["terminal_original_lease"] = json.loads(read_small(self.lease_path, 65536))
            product_result = self.evidence / "RESULT.json"
            if product_result.exists():
                raw_product = read_small(product_result)
                product = json.loads(raw_product)
                self.result["retained_original_product_result"] = {
                    "sha256": hashlib.sha256(raw_product).hexdigest(),
                    "status": product.get("status"), "compile": product.get("compile"),
                    "runtime": product.get("runtime"), "selected": product.get("selected"),
                    "accepted": product.get("accepted"), "assertions": product.get("assertions"),
                    "error": product.get("error"),
                }
        except BaseException as error:
            self.result["closure_error"] = str(error)
            self.result["status"] = "OWNED_CLOSURE_UNCONFIRMED"
        self.result["completed_utc"] = utc()
        self.result["whole_seconds_from_stage"] = time.time() - self.grant["entry_epoch"]
        self.result["independent_controller_closure"] = "REQUIRED_AFTER_EXIT"
        # Terminal write is finite and within the reserved cleanup interval.
        raw = (json.dumps(self.result, ensure_ascii=False, indent=2) + "\n").encode()
        if len(raw) > 8 * 1024 ** 2:
            raise RuntimeError("terminal receipt exceeds bound")
        required_terminal = ((len(raw) + 4095) // 4096) * 4096 + 2 * 1024 ** 2 + 8192
        if self.allocated() + required_terminal > NEW_LIMIT:
            # Never use the receipt itself to cross a known exhausted ceiling.
            # Existing original logs/results remain; this failure is observable
            # in the provider stdout and is not a successful custody return.
            self.lock.close()
            print(json.dumps({"status": "TERMINAL_RECEIPT_BUDGET_REFUSED", "utc": utc(),
                              "original_logs_retained": str(self.evidence),
                              "independent_closure": "REQUIRED_WITH_NEW_READ_ADMISSION"}), flush=True)
            signal.setitimer(signal.ITIMER_REAL, 0)
            self.result["status"] = "TERMINAL_RECEIPT_BUDGET_REFUSED"
            return
        (self.root / "OUTER-RESULT.json").write_bytes(raw)
        self.lock.close()
        print(json.dumps({"status": self.result["status"], "utc": self.result["completed_utc"],
                          "result_sha256": hashlib.sha256(raw).hexdigest(),
                          "independent_closure": "REQUIRED_AFTER_EXIT"}), flush=True)
        signal.setitimer(signal.ITIMER_REAL, 0)


# Diagnostic-only adapter. Original Custodian methods above are byte-exact.
# The previous owner's preparation and expired allocation are provenance only.
import http.server
import threading
import urllib.parse
import io
import zipfile
import traceback
import textwrap

DIAGNOSTIC_INPUTS = json.loads("{\"/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01/original-evidence/CancellationControls\":{\"bytes\":919896,\"sha256\":\"276d7f7e13c2fbe1760f1aa9c8636f754b4a965e86c4dee121a09074ee9424e1\"},\"/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01/original-evidence/modules/libZIPFoundation.dylib\":{\"bytes\":520344,\"sha256\":\"c85af8f3fd56277a9387e20c9141dd416ed1da78d9a26468ac4a9b623b086a0a\"},\"/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01/original-evidence/modules/libMaktabahBackgroundCore.dylib\":{\"bytes\":143792,\"sha256\":\"b81e72ef9dd6732e5078460adc1540f8700aaf06b601b9ec4b1f7b3c74f4b498\"},\"/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01/run_controls_rebound.py\":{\"bytes\":21604,\"sha256\":\"15ac6fe9de9f44ee9a6b2976cce438102859fb72dffb756418fff793b5216805\"},\"/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01/original-evidence/fixtures/new-ExistingWork.zip\":{\"bytes\":187,\"sha256\":\"0d97066b03b52bfe80f95361e25efb33e1202b20d1c7f3a57e2687c98fdcc56a\"},\"/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01/original-evidence/fixtures/new-NewWork.zip\":{\"bytes\":172,\"sha256\":\"f97f34ecff9cb000b5f3b108756d85f41172cba64199ab5eb0bea457520c9401\"},\"/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01/original-evidence/fixtures/old-ExistingWork.zip\":{\"bytes\":187,\"sha256\":\"626589df82f7a6046c6ec2b06f4e5690f480acb2a61883c8d35a3d2f3e8f7780\"}}")
LLDB = "/Applications/Xcode.app/Contents/Developer/usr/bin/lldb"
LLDB_SHA = "5e6e3e58b72965d939d0712282f691f2c08e95b79f0785d754166053676d0226"
HTTP_SEGMENTS = json.loads("{\"make_zip\":{\"original_start_line\":133,\"original_end_line\":140,\"sha256\":\"ab8ecee883792b480270beec3f23fcac31b63cc3c294465793a1949895058ac5\",\"text\":\"def make_zip(entries):\\n    stream = io.BytesIO()\\n    with zipfile.ZipFile(stream, 'w', zipfile.ZIP_STORED) as archive:\\n        for name, content in entries.items():\\n            info = zipfile.ZipInfo(name, (2000, 1, 1, 0, 0, 0))\\n            info.external_attr = 0o100644 << 16\\n            archive.writestr(info, content)\\n    return stream.getvalue()\"},\"mark\":{\"original_start_line\":248,\"original_end_line\":248,\"sha256\":\"f0b6e939f7cfb7605ab5fb37462a5ae63aedbec787f63ca2e94b17c4808c0568\",\"text\":\"def mark(event): (events / event).write_text(str(time.time()))\"},\"wait\":{\"original_start_line\":249,\"original_end_line\":253,\"sha256\":\"a6f8ce0d614a8423fe03879baf3bd5e1b02294fd0a0feef0dbb59532ec7c01da\",\"text\":\"def wait(event):\\n            deadline = time.monotonic() + 9\\n            while not (events / event).exists():\\n                if time.monotonic() >= deadline: raise TimeoutError(event)\\n                time.sleep(.001)\"},\"Handler\":{\"original_start_line\":254,\"original_end_line\":297,\"sha256\":\"2bccf2fa3fa08902cb360778c8a92aab9bcecd1c5c64ee04638b154af908f217\",\"text\":\"class Handler(http.server.BaseHTTPRequestHandler):\\n            def log_message(self, *a): pass\\n            def do_POST(self): self.do_GET()\\n            def do_GET(self):\\n                try:\\n                    target = urllib.parse.urlparse(self.path)\\n                    body = self.rfile.read(int(self.headers.get('Content-Length', '0')))\\n                    with request_lock:\\n                        count['all'] += 1\\n                        ordinal = count['all']\\n                        if target.path == '/makeBundle': count['makeBundle'] += 1\\n                        bundle_ordinal = count['makeBundle']\\n                        requests.append({'path': self.path, 'method': self.command, 'body': body.decode(), 'time': time.time()})\\n                        write_json(case / 'HTTP-REQUESTS.json', requests)\\n                    if ordinal == 1 and scenario in ['waiting', 'successor', 'latecancel']:\\n                        mark('first-request-held'); wait('release-first-request')\\n                    if target.path.endswith('/last_updated.json') and scenario == 'snapshot':\\n                        mark('snapshot-request-held'); wait('release-snapshot-response')\\n                    if target.path == '/makeBundle' and bundle_ordinal == 2 and scenario == 'successor':\\n                        mark('successor-request-held'); wait('release-successor-request')\\n                    title = 'ExistingWork' if kind == 'update' else 'NewWork'\\n                    payload = make_zip({title + '.zip': book_bytes[('new', title)]})\\n                    if target.path.endswith('/packages.json'):\\n                        value = [{'en': 'FixturePackage', 'he': 'בדיקה', 'parent': None, 'size': len(payload),\\n                            'indexes': [title], 'color': None}]\\n                    elif target.path.endswith('/last_updated.json'):\\n                        value = {'schema_version': '7', 'titles': {'ExistingWork': 'new', 'NewWork': 'new'}}\\n                    elif target.path == '/packageData':\\n                        assert urllib.parse.parse_qs(target.query) == {'package': ['FixturePackage'], 'schema_version': ['7']}\\n                        value = ['/fixture-bundle.zip']\\n                    elif target.path == '/makeBundle':\\n                        assert urllib.parse.parse_qs(target.query) == {'schema_version': ['7']}\\n                        assert self.command == 'POST' and json.loads(body) == {'books': [title]}\\n                        value = {'bundleArray': ['/fixture-bundle.zip'], 'downloadSize': len(payload)}\\n                    elif target.path == '/fixture-bundle.zip': value = None\\n                    else: raise AssertionError('unexpected original route: ' + self.path)\\n                    raw = payload if value is None else json.dumps(value).encode()\\n                    self.send_response(200)\\n                    self.send_header('Content-Type', 'application/zip' if value is None else 'application/json')\\n                    self.send_header('Content-Length', str(len(raw)))\\n                    self.end_headers(); self.wfile.write(raw)\\n                except (BrokenPipeError, ConnectionResetError): pass\\n                except BaseException:\\n                    (case / ('HTTP-ERROR-' + str(time.time_ns()) + '.txt')).write_text(traceback.format_exc())\"}}")

class Diagnostic(Custodian):
    def prepare(self):
        self.result.update(schema="otzaria.actions-startup-diagnostic/1",
            scope="one exact original snapshot-package under LLDB; diagnostic only",
            behavioral_acceptance="NOT_CLAIMED", original_five="NOT_REPLAYED",
            compile="NOT_RUN", app_build="NOT_RUN", native="NOT_RUN",
            physical="NOT_RUN", testflight="NOT_RUN")
        self.result["entry_capacity"] = self.capacity(entry=True)
        host = self.command("hostname", ["/bin/hostname"], 5).decode().strip()
        if host != "b9c3396a-d75c-4700-870e-9cb7387c97ae":
            raise ValueError("wrong original Mac2 host")
        self.result["host"] = host
        checked = []
        for name, pin in DIAGNOSTIC_INPUTS.items():
            p = Path(name)
            info = p.lstat()
            if not stat.S_ISREG(info.st_mode) or info.st_size != pin["bytes"]:
                raise ValueError("diagnostic original input shape differs: " + name)
            value = self.digest(p)
            if value != pin["sha256"]:
                raise ValueError("diagnostic original input differs: " + name)
            checked.append({"path": name, **pin})
        if self.digest(LLDB) != LLDB_SHA:
            raise ValueError("original LLDB executable changed")
        self.write_json("EXACT-INPUTS-BEFORE.json", {"inputs": checked, "lldb_sha256": LLDB_SHA})
        for name, item in HTTP_SEGMENTS.items():
            if hashlib.sha256(item["text"].encode()).hexdigest() != item["sha256"]:
                raise ValueError("original HTTP excerpt differs: " + name)
        self.result["original_http_segments_exact"] = True

    def execute_original(self):
        self.result["diagnostic_started_utc"] = utc()
        case = self.root / "cases" / "snapshot-package"
        events = case / "events"
        events.mkdir(parents=True)
        old = Path("/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01/original-evidence")
        fixtures = old / "fixtures"
        book_bytes = {}
        for version, title in [("old", "ExistingWork"), ("new", "ExistingWork"), ("new", "NewWork")]:
            book_bytes[(version, title)] = (fixtures / (version + "-" + title + ".zip")).read_bytes()
        requests = []
        request_lock = threading.Lock()
        count = {"all": 0, "makeBundle": 0}
        # Bind the unchanged original functions in the original loopback scope.
        env = dict(globals())
        env.update(case=case, events=events, requests=requests, request_lock=request_lock,
            count=count, scenario="snapshot", kind="package", book_bytes=book_bytes,
            write_json=lambda path, value: self.write_metadata(path,
                (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True)+"\n").encode()))
        for name in ["make_zip", "mark", "wait", "Handler"]:
            lines = HTTP_SEGMENTS[name]["text"].splitlines()
            normalized = lines[0] + ("\n" + textwrap.dedent("\n".join(lines[1:])) if len(lines)>1 else "")
            # Only indentation changes to execute a nested original definition
            # at this private adapter's top level. Tokens and behavior are retained.
            if len(lines)>1:
                normalized = lines[0] + "\n" + "\n".join("    " + x for x in textwrap.dedent("\n".join(lines[1:])).splitlines())
            exec(compile(normalized, "<original-HTTP-"+name+">", "exec"), env)
        class ObservedHTTPServer(http.server.ThreadingHTTPServer):
            def __init__(self, *args, **kwargs):
                self.handler_lock = threading.Lock()
                self.handler_threads = []
                super().__init__(*args, **kwargs)
            def process_request(self, request, client_address):
                # Record before start, so shutdown cannot miss a not-yet-entered
                # handler. The original process_request_thread still handles
                # the exact HTTP method and closes its own request socket.
                handler = threading.Thread(target=self.process_request_thread,
                    args=(request, client_address), daemon=True)
                with self.handler_lock:
                    self.handler_threads.append(handler)
                handler.start()
        server = ObservedHTTPServer(("127.0.0.1", 0), env["Handler"])
        server.daemon_threads = True
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.env["HQ_EVENTS"] = str(events)
        argv = [LLDB, "--batch", "--no-lldbinit", "--no-use-colors",
            "--one-line-before-file", "settings set target.disable-aslr false",
            "--one-line-on-crash", "thread backtrace all",
            "--one-line-on-crash", "process kill", "--one-line", "run", "--",
            str(old / "CancellationControls"), "snapshot-package", str(case / "store"),
            str(fixtures), str(server.server_port)]
        self.write_json("DIAGNOSTIC-ARGV.json", {"argv": argv, "HQ_EVENTS": str(events),
            "no_attach": True, "no_permission_changes": True, "selector_invocations": 1})
        error = None
        try:
            self.command("one-startup-diagnostic", argv, 25)
        except BaseException as caught:
            error = str(caught)
            self.result["diagnostic_error"] = error
        finally:
            # Shutdown is bounded by the original 9-second HTTP wait, which
            # runs in daemon handlers; serve_forever is stopped independently.
            server.shutdown()
            server.server_close()
            thread.join(timeout=min(2, self.remaining(whole=True)))
            # The original handler wait is 9 seconds. Drain every recorded
            # handler within the existing whole/cleanup deadline before any
            # final receipt can claim closure; no handler oracle is changed.
            drain_deadline = time.monotonic() + min(12, self.remaining(whole=True))
            with server.handler_lock:
                handlers = list(server.handler_threads)
            for handler in handlers:
                handler.join(timeout=max(0, drain_deadline-time.monotonic()))
            remaining_handlers = [handler.name for handler in handlers if handler.is_alive()]
            self.result["http_handler_closure"] = {"count": len(handlers),
                "remaining": remaining_handlers, "accept_thread_alive": thread.is_alive(),
                "observed_at": utc()}
            if remaining_handlers or thread.is_alive():
                raise RuntimeError("owned HTTP threads did not close within deadline")
        self.result["http_requests"] = len(requests)
        self.result["http_errors"] = [p.name for p in case.glob("HTTP-ERROR-*")]
        for name, pin in DIAGNOSTIC_INPUTS.items():
            if self.digest(name) != pin["sha256"]:
                raise ValueError("original diagnostic input changed: " + name)
        self.result["original_inputs_unchanged_after"] = True
        self.result["status"] = "DIAGNOSTIC_CAPTURED" if error is None else "DIAGNOSTIC_FAILED"
        self.result["acceptance_qualification"] = "Debugger may alter timing. No product PASS or five-case acceptance."

def main():
    if len(sys.argv) != 2:
        raise SystemExit("usage: run_actions_diagnostic.py <new private root>")
    controller = Diagnostic(sys.argv[1])
    try:
        controller.prepare()
        controller.execute_original()
    except BaseException as error:
        controller.result["status"] = "REFUSED_OR_ABORTED"
        controller.result["error"] = str(error)
    finally:
        controller.finish()
    return 0 if controller.result["status"] == "DIAGNOSTIC_CAPTURED" else 1

if __name__ == "__main__":
    sys.exit(main())
