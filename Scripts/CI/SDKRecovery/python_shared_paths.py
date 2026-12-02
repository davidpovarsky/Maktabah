"""Inventory the authentic Python 3.12.10 footprint; optionally back it up privately.

No installer, package/source modification, cache marker, process signalling or
registration operation exists here. A verified private restore is not admission
to installation or evidence that any previous SDK process has settled.
"""
import ctypes
import datetime as dt
import errno
import fnmatch
import hashlib
import os
from pathlib import Path, PurePosixPath
import platform
import stat
import subprocess
import sys
import tarfile
import time

from source_inputs import (ReviewError, SafeArgumentParser, bind_static, encoded, identity, json_value,
                           need, read_file, sha)


FRAMEWORK = "/Library/Frameworks/Python.framework"
VERSION = FRAMEWORK + "/Versions/3.12"
TOOLCACHE = "/Users/runner/hostedtoolcache/Python"
UNIX_LINKS = ("2to3", "2to3-3.12", "idle3", "idle3.12", "pydoc3", "pydoc3.12",
              "python3", "python3-config", "python3-intel64", "python3.12",
              "python3.12-config", "python3.12-intel64")
CONDITIONAL_LINKS = ("pip3.12", "pip3", "pip")
PROFILES = (".tcshrc", ".cshrc", ".bash_profile", ".bash_login", ".profile",
            ".zprofile", ".config/fish/config.fish")
RECEIPTS = tuple("org.python.Python." + suffix + "-3.12" for suffix in (
    "PythonFramework", "PythonApplications", "PythonUnixTools", "PythonDocumentation",
    "PythonProfileChanges", "PythonInstallPip"))


def utc():
    return dt.datetime.now(dt.timezone.utc).isoformat()


def absolute(value):
    need(isinstance(value, str) and value.startswith("/") and value != "/"
         and str(PurePosixPath(value)) == value and ".." not in PurePosixPath(value).parts
         and not any(ord(c) < 32 or ord(c) == 127 for c in value), "UNREVIEWED_PATH")
    return value


class Budget:
    def __init__(self, entries=100000, byte_limit=8 * 1024**3, seconds=600):
        need(type(entries) is int and entries > 0 and type(byte_limit) is int
             and byte_limit > 0 and 0 < seconds <= 3600, "INVALID_INVENTORY_BOUND")
        self.entries, self.byte_limit = entries, byte_limit
        self.deadline = time.monotonic() + seconds
        self.count = self.bytes = 0

    def tick(self, byte_count=0):
        self.bytes += byte_count
        need(time.monotonic() < self.deadline, "INVENTORY_TIME_BOUND")
        need(self.bytes <= self.byte_limit and self.count <= self.entries, "INVENTORY_SIZE_BOUND")


class MacMetadata:
    """Read physical-link ACLs and xattrs, never execute a file being inspected.

    Apple Libc acl.h blob be4df84e and acl_file.c blob 6b62d13f define this ABI;
    filesec.c blob 64e73d0e uses ENOENT for a missing ACL property. ENOENT is
    accepted only while the *file* identity remains present and unchanged.
    EPERM, EACCES, ENOTSUP and every other error remain failures.
    """
    def __init__(self):
        need(sys.platform == "darwin", "MAC_METADATA_REQUIRED")
        self.lib = ctypes.CDLL("/usr/lib/libSystem.B.dylib", use_errno=True)
        # Darwin sys/xattr.h: pathname calls take XATTR_NOFOLLOW, not the
        # Linux-only os.listxattr/getxattr Python interface.
        self.lib.listxattr.argtypes = (ctypes.c_char_p, ctypes.c_void_p,
                                      ctypes.c_size_t, ctypes.c_int)
        self.lib.listxattr.restype = ctypes.c_ssize_t
        self.lib.getxattr.argtypes = (ctypes.c_char_p, ctypes.c_char_p,
                                     ctypes.c_void_p, ctypes.c_size_t,
                                     ctypes.c_uint32, ctypes.c_int)
        self.lib.getxattr.restype = ctypes.c_ssize_t
        self.lib.acl_get_link_np.argtypes = (ctypes.c_char_p, ctypes.c_int)
        self.lib.acl_get_link_np.restype = ctypes.c_void_p
        self.lib.acl_to_text.argtypes = (ctypes.c_void_p, ctypes.POINTER(ctypes.c_ssize_t))
        self.lib.acl_to_text.restype = ctypes.c_void_p
        self.lib.acl_free.argtypes = (ctypes.c_void_p,)
        self.lib.acl_free.restype = ctypes.c_int

    def _xattr_call(self, operation, path, *args):
        ctypes.set_errno(0)
        result = getattr(self.lib, operation)(os.fsencode(path), *args)
        if result < 0:
            raise OSError(ctypes.get_errno(), operation, str(path))
        return result

    def _xattrs(self, path):
        options = 0x0001  # XATTR_NOFOLLOW; inspect the physical link itself.
        size = self._xattr_call("listxattr", path, None, 0, options)
        # sys/xattr.h limits each name to 127 bytes, plus its terminating NUL.
        need(size <= 1024 * 128, "XATTR_COUNT_BOUND")
        names_buffer = ctypes.create_string_buffer(max(1, size))
        observed = self._xattr_call("listxattr", path, names_buffer, size, options)
        need(observed == size, "XATTR_NAMES_CHANGED")
        encoded_names = names_buffer.raw[:size]
        need(not encoded_names or encoded_names.endswith(b"\0"), "XATTR_NAMES_INVALID")
        names = encoded_names.split(b"\0")[:-1] if encoded_names else []
        need(len(names) <= 1024, "XATTR_COUNT_BOUND")
        need(all(0 < len(name) <= 127 for name in names)
             and len(set(names)) == len(names), "XATTR_NAMES_INVALID")
        attrs = {}
        for name in sorted(os.fsdecode(value) for value in names):
            encoded_name = os.fsencode(name)
            size = self._xattr_call("getxattr", path, encoded_name, None, 0, 0, options)
            need(size <= 16 * 1024**2, "XATTR_SIZE_BOUND")
            value_buffer = ctypes.create_string_buffer(max(1, size))
            observed = self._xattr_call("getxattr", path, encoded_name,
                                       value_buffer, size, 0, options)
            need(observed == size, "XATTR_VALUE_CHANGED")
            raw = value_buffer.raw[:size]
            attrs[name] = {"bytes": len(raw), "sha256": sha(raw)}
        return attrs

    def __call__(self, path):
        before = identity(path.lstat())
        attrs = self._xattrs(path)
        ctypes.set_errno(0)
        acl = self.lib.acl_get_link_np(os.fsencode(path), 0x100)
        error = ctypes.get_errno()
        text = b""
        if not acl:
            need(error == errno.ENOENT, "ACL_READ_FAILED")
        else:
            ptr = None
            try:
                size = ctypes.c_ssize_t()
                ptr = self.lib.acl_to_text(acl, ctypes.byref(size))
                need(ptr and 0 <= size.value <= 1024**2, "ACL_ENCODING_FAILED")
                text = ctypes.string_at(ptr, size.value)
            finally:
                if ptr:
                    self.lib.acl_free(ptr)
                self.lib.acl_free(acl)
        need(identity(path.lstat()) == before, "METADATA_IDENTITY_CHANGED")
        entries = [line for line in text.splitlines() if line and not line.startswith(b"!#")]
        return {"xattrs": attrs, "aclSHA256": sha(text), "aclBytes": len(text), "aclEntries": len(entries)}


class Scanner:
    """Bounded no-follow inventory. A fixture root is available only to unit tests."""
    def __init__(self, root, metadata, budget=None):
        self.root = Path(root)
        need(self.root.is_absolute() and self.root.resolve(strict=True) == self.root
             and self.root.is_dir(), "PHYSICAL_SCAN_ROOT_REQUIRED")
        self.metadata = metadata
        self.budget = budget or Budget()
        self.rows, self.guards = {}, {}

    def path(self, logical):
        return self.root / absolute(logical).lstrip("/")

    def physical_parents(self, logical):
        path = self.path(logical)
        chain = list(reversed(path.parents))
        for parent in chain:
            if parent != self.root and self.root not in parent.parents:
                continue
            try:
                value = parent.lstat()
            except FileNotFoundError:
                self.guards[str(parent)] = None
                return False
            need(stat.S_ISDIR(value.st_mode), "ALIASED_OR_NON_DIRECTORY_ANCESTOR")
            item = identity(value)
            old = self.guards.setdefault(str(parent), item)
            need(old == item, "ANCESTOR_CHANGED")
        return True

    def metadata_row(self, logical):
        self.budget.count += 1
        self.budget.tick()
        path = self.path(logical)
        if not self.physical_parents(logical):
            return {"path": logical, "kind": "absent"}
        try:
            before = path.lstat()
        except FileNotFoundError:
            self.guards[str(path)] = None
            return {"path": logical, "kind": "absent"}
        kind = ("directory" if stat.S_ISDIR(before.st_mode) else
                "file" if stat.S_ISREG(before.st_mode) else
                "symlink" if stat.S_ISLNK(before.st_mode) else "unsupported")
        need(kind != "unsupported", "SPECIAL_FILE_OUTSIDE_BACKUP_SCOPE")
        row = {"path": logical, "kind": kind, "identity": identity(before),
               "flags": getattr(before, "st_flags", 0),
               "birthtimeNS": getattr(before, "st_birthtime_ns", None)}
        if row["birthtimeNS"] is None and hasattr(before, "st_birthtime"):
            row["birthtimeNS"] = round(before.st_birthtime * 10**9)
        if kind == "file":
            need(before.st_nlink == 1, "HARDLINK_REQUIRES_EXPANDED_CUSTODY")
            digest = hashlib.sha256()
            with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW), "rb") as stream:
                need(identity(os.fstat(stream.fileno())) == identity(before), "OPEN_IDENTITY_CHANGED")
                while chunk := stream.read(1024**2):
                    self.budget.tick(len(chunk))
                    digest.update(chunk)
                need(identity(os.fstat(stream.fileno())) == identity(before), "OPEN_CONTENT_CHANGED")
            row["sha256"] = digest.hexdigest()
        elif kind == "symlink":
            row["target"] = os.readlink(path)
            need(not any(ord(c) < 32 for c in row["target"]), "AMBIGUOUS_LINK_TARGET")
        row.update(self.metadata(path))
        need(identity(path.lstat()) == identity(before), "NAMED_ENTRY_CHANGED")
        return row

    def add(self, logical, *, recursive=False, backup=True, profile=False):
        row = self.metadata_row(logical)
        row["backup"] = backup
        if profile:
            need(row["kind"] in ("absent", "file"), "PROFILE_ALIAS_REQUIRES_EXPANDED_CUSTODY")
        if recursive:
            need(row["kind"] in ("absent", "directory"), "TREE_ALIAS_REQUIRES_EXPANDED_CUSTODY")
        previous = self.rows.get(logical)
        if previous:
            need({k: v for k, v in previous.items() if k != "backup"}
                 == {k: v for k, v in row.items() if k != "backup"}, "REVISITED_ENTRY_CHANGED")
            row["backup"] = previous["backup"] or backup
        self.rows[logical] = row
        if recursive and row["kind"] == "directory":
            for child in self.children(logical):
                path = logical + "/" + child
                value = self.path(path).lstat()
                need(value.st_dev == row["identity"]["st_dev"], "MOUNT_REQUIRES_EXPANDED_CUSTODY")
                # A leaf symlink is retained, never followed.
                self.add(path, recursive=stat.S_ISDIR(value.st_mode), backup=backup)
        return row

    def children(self, logical):
        need(self.physical_parents(logical), "MISSING_DISCOVERY_PARENT")
        path = self.path(logical)
        before = path.lstat()
        need(stat.S_ISDIR(before.st_mode), "PHYSICAL_DISCOVERY_DIRECTORY_REQUIRED")
        fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            need(identity(os.fstat(fd)) == identity(before), "DISCOVERY_OPEN_CHANGED")
            with os.scandir(fd) as stream:
                names = []
                for entry in stream:
                    self.budget.tick()
                    need(len(names) < self.budget.entries, "DISCOVERY_COUNT_BOUND")
                    absolute(logical + "/" + entry.name)
                    names.append(entry.name)
            need(identity(os.fstat(fd)) == identity(before), "DISCOVERY_CHANGED")
        finally:
            os.close(fd)
        self.guards[str(path)] = identity(before)
        return sorted(names)

    def discover_versions(self):
        start = self.add(TOOLCACHE, backup=False)
        if start["kind"] == "absent":
            return []
        need(start["kind"] == "directory", "TOOLCACHE_ALIAS_REQUIRES_REVIEW")
        queue, matches, seen = [TOOLCACHE], [], 0
        while queue:
            parent = queue.pop()
            need(len(PurePosixPath(parent).parts) <= 128, "DISCOVERY_DEPTH_BOUND")
            for name in self.children(parent):
                seen += 1
                need(seen <= self.budget.entries, "DISCOVERY_COUNT_BOUND")
                path = parent + "/" + name
                value = self.path(path).lstat()
                kind = stat.S_IFMT(value.st_mode)
                if fnmatch.fnmatchcase(name, "3.12.*"):
                    # Authentic find is recursive and -e can follow a matched link.
                    need(kind != stat.S_IFLNK, "MATCHED_VERSION_ALIAS_REQUIRES_REVIEW")
                    if kind == stat.S_IFDIR:
                        matches.append(path)
                if kind == stat.S_IFDIR:
                    queue.append(path)
        return sorted(matches)

    def settle(self):
        for name, before in self.guards.items():
            self.budget.tick()
            try:
                actual = identity(Path(name).lstat())
            except FileNotFoundError:
                actual = None
            need(actual == before, "INVENTORY_ANCESTOR_OR_ABSENCE_CHANGED")
        # Recheck identities, including leaves whose contents/metadata were read.
        for row in self.rows.values():
            if row["kind"] == "absent":
                try:
                    self.path(row["path"]).lstat()
                except FileNotFoundError:
                    pass
                else:
                    raise ReviewError("ABSENT_ENTRY_APPEARED")
            else:
                need(identity(self.path(row["path"]).lstat()) == row["identity"], "INVENTORY_LEAF_CHANGED")


def validate_context(value):
    need(isinstance(value, dict) and set(value) == {
        "schema", "effectiveUser", "effectiveHome", "effectiveShell", "opensslCAFile",
        "observedAt", "sourceObservationSHA256"}, "CONTEXT_FIELDS_DIFFER")
    need(value["schema"] == "otzaria.python31210-installer-context/1", "CONTEXT_SCHEMA_DIFFERS")
    home = absolute(value["effectiveHome"])
    need(home.startswith("/Users/") or home == "/private/var/root", "UNREVIEWED_INSTALLER_HOME")
    need(isinstance(value["effectiveUser"], str) and value["effectiveUser"]
         and all(c.isalnum() or c in "_-" for c in value["effectiveUser"]), "INVALID_INSTALLER_USER")
    absolute(value["effectiveShell"])
    ca = absolute(value["opensslCAFile"])
    need(ca.startswith(VERSION + "/"), "CA_PATH_OUTSIDE_REVIEWED_FRAMEWORK")
    import re
    need(re.fullmatch(r"[a-f0-9]{64}", value["sourceObservationSHA256"] or ""), "CONTEXT_PROVENANCE_MISSING")
    observed = dt.datetime.fromisoformat(value["observedAt"])
    need(observed.tzinfo is not None, "CONTEXT_TIMEZONE_MISSING")
    return value


def inventory(scanner, context):
    context = validate_context(context)
    matches = set(scanner.discover_versions()) | {TOOLCACHE + "/3.12.10"}
    for version in sorted(matches):
        row = scanner.add(version)
        need(row["kind"] in ("absent", "directory"), "VERSION_PARENT_NOT_PHYSICAL")
        scanner.add(version + "/arm64", recursive=True)
        scanner.add(version + "/arm64.complete")
        if row["kind"] == "directory":
            for sibling in scanner.children(version):
                if sibling not in ("arm64", "arm64.complete"):
                    scanner.add(version + "/" + sibling, backup=False)
    for path in ("/Library/Frameworks", FRAMEWORK, FRAMEWORK + "/Versions",
                 "/Applications", "/usr/local", "/usr/local/bin",
                 "/Users/runner/hostedtoolcache", TOOLCACHE):
        row = scanner.add(path)
        need(row["kind"] in ("absent", "directory"), "SHARED_PARENT_NOT_PHYSICAL")
    scanner.add(VERSION, recursive=True)
    scanner.add("/Applications/Python 3.12", recursive=True)
    for relative in ("Python", "Resources", "Headers", "Versions/Current"):
        scanner.add(FRAMEWORK + "/" + relative)
    for name in UNIX_LINKS + CONDITIONAL_LINKS + ("python",):
        row = scanner.add("/usr/local/bin/" + name, backup=name != "python")
        need(row["kind"] != "directory", "UNIX_ENTRY_DIRECTORY_REQUIRES_REVIEW")
    home = context["effectiveHome"]
    for path in (home, home + "/.config", home + "/.config/fish"):
        row = scanner.add(path)
        need(row["kind"] in ("absent", "directory"), "PROFILE_PARENT_NOT_PHYSICAL")
    for relative in PROFILES:
        for suffix in ("", ".pysave"):
            scanner.add(home + "/" + relative + suffix, profile=True)
    scanner.add(context["opensslCAFile"])
    scanner.add("/private/var/db/receipts")
    for identifier in RECEIPTS:
        for suffix in (".plist", ".bom"):
            scanner.add("/private/var/db/receipts/" + identifier + suffix)
    scanner.settle()
    return {"schema": "otzaria.python31210-private-inventory/1", "observedAt": utc(),
            "sourceContext": context, "root": str(scanner.root),
            "syntheticFixture": scanner.root != Path("/"),
            "platform": sys.platform, "toolcacheMatches": sorted(matches),
            "recursiveRoots": [VERSION, "/Applications/Python 3.12"]
                              + [v + "/arm64" for v in sorted(matches)],
            "entries": [scanner.rows[k] for k in sorted(scanner.rows)],
            "readBytes": scanner.budget.bytes, "installationPermitted": False,
            "originalProcessCustodyVerified": False, "packageDatabaseRestorePermitted": False,
            "requiredExternalReview": ["actual effective installer identity and CA-path provenance",
                                       "current installer/process and shared-path consumers",
                                       "exact registered package metadata and receipt locations",
                                       "native signature/default choices and coordinated allocation"]}


def comparable(row):
    if row["kind"] == "absent":
        return {"kind": "absent"}
    return {**{k: row.get(k) for k in ("kind", "sha256", "target", "flags", "birthtimeNS",
                                      "xattrs", "aclSHA256", "aclEntries")},
            **{k: row["identity"][k] for k in ("st_mode", "st_uid", "st_gid", "st_mtime_ns")},
            "fileBytes": row["identity"]["st_size"] if row["kind"] == "file" else None}


def validate_archive(path, selected):
    expected = {row["path"].lstrip("/"): row for row in selected if row["kind"] != "absent"}
    found = set()
    with tarfile.open(path, "r:") as archive:
        for member in archive:
            name = member.name.rstrip("/")
            need(name and not name.startswith("/") and ".." not in PurePosixPath(name).parts
                 and str(PurePosixPath(name)) == name, "ARCHIVE_ESCAPE")
            need(name not in found, "DUPLICATE_ARCHIVE_MEMBER")
            found.add(name)
            # libarchive stores AppleDouble companions alongside the exact member.
            actual = name
            apple_double = name not in expected and PurePosixPath(name).name.startswith("._")
            if apple_double:
                actual = str(PurePosixPath(name).with_name(PurePosixPath(name).name[2:]))
            need(actual in expected, "UNSELECTED_ARCHIVE_MEMBER")
            if apple_double:
                need(member.isfile(), "INVALID_APPLEDOUBLE_MEMBER")
                continue
            kind = expected[name]["kind"]
            need((kind == "file" and member.isfile()) or
                 (kind == "directory" and member.isdir()) or
                 (kind == "symlink" and member.issym()
                  and member.linkname == expected[name]["target"]), "ARCHIVE_TYPE_OR_LINK_CHANGED")
    need(set(expected) <= found, "ARCHIVE_MEMBER_MISSING")


def private_directory(path, metadata):
    path = Path(path)
    parent = path.parent
    value = parent.lstat()
    need(parent.resolve(strict=True) == parent and stat.S_ISDIR(value.st_mode)
         and value.st_uid == os.geteuid() and stat.S_IMODE(value.st_mode) == 0o700
         and metadata(parent)["aclEntries"] == 0, "PRIVATE_OWNED_PARENT_REQUIRED")
    parent_fd = os.open(parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    child_fd = None
    try:
        need(identity(os.fstat(parent_fd)) == identity(value), "PRIVATE_PARENT_OPEN_CHANGED")
        os.mkdir(path.name, mode=0o700, dir_fd=parent_fd)  # Exclusive; no reuse.
        created = os.stat(path.name, dir_fd=parent_fd, follow_symlinks=False)
        need(stat.S_ISDIR(created.st_mode) and created.st_uid == os.geteuid()
             and stat.S_IMODE(created.st_mode) == 0o700, "PRIVATE_CREATED_DIRECTORY_REQUIRED")
        child_fd = os.open(path.name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW,
                           dir_fd=parent_fd)
        need(identity(os.fstat(child_fd)) == identity(created), "PRIVATE_CHILD_OPEN_CHANGED")
        os.fsync(parent_fd)
        need(metadata(path)["aclEntries"] == 0, "PRIVATE_DESTINATION_ACL_REQUIRED")
        named_parent = parent.lstat()
        need(parent.resolve(strict=True) == parent
             and (named_parent.st_dev, named_parent.st_ino, named_parent.st_uid,
                  named_parent.st_gid, named_parent.st_mode)
             == (value.st_dev, value.st_ino, value.st_uid, value.st_gid, value.st_mode),
             "PRIVATE_NAMED_PARENT_CHANGED")
        need(identity(os.fstat(child_fd)) == identity(created)
             and identity(os.stat(path.name, dir_fd=parent_fd, follow_symlinks=False)) == identity(created)
             and identity(path.lstat()) == identity(created), "PRIVATE_NAMED_CHILD_CHANGED")
    finally:
        if child_fd is not None:
            os.close(child_fd)
        os.close(parent_fd)
    return path


def save_private(path, raw):
    path = Path(path)
    parent = path.parent
    before = parent.lstat()
    need(parent.resolve(strict=True) == parent and stat.S_ISDIR(before.st_mode)
         and before.st_uid == os.geteuid() and stat.S_IMODE(before.st_mode) == 0o700,
         "PRIVATE_OUTPUT_PARENT_CHANGED")
    directory_fd = os.open(parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        need(identity(os.fstat(directory_fd)) == identity(before), "PRIVATE_PARENT_OPEN_CHANGED")
        fd = os.open(path.name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                     0o600, dir_fd=directory_fd)
        with os.fdopen(fd, "wb") as stream:
            stream.write(raw)
            stream.flush()
            os.fsync(stream.fileno())
        os.fsync(directory_fd)
        after = parent.lstat()
        need((after.st_dev, after.st_ino, after.st_uid, after.st_mode)
             == (before.st_dev, before.st_ino, before.st_uid, before.st_mode), "PRIVATE_PARENT_CHANGED")
        need(read_file(path, sha(raw), len(raw)) == raw, "PRIVATE_RECORD_READBACK_DIFFERS")
    finally:
        os.close(directory_fd)
    return {"bytes": len(raw), "sha256": sha(raw)}


def private_backup(before, output, metadata, limits):
    need(sys.platform == "darwin" and os.geteuid() == 0 and before["root"] == "/"
         and before["syntheticFixture"] is False, "NATIVE_PRIVILEGED_BACKUP_REVIEW_REQUIRED")
    need(not any(key in os.environ for key in ("TAR_OPTIONS", "COPYFILE_DISABLE", "COPY_EXTENDED_ATTRIBUTES_DISABLE")),
         "ARCHIVE_ENVIRONMENT_OVERRIDE_REFUSED")
    output = Path(output)
    selected = [row for row in before["entries"] if row["backup"]]
    need(not any(output == Path(root) or Path(root) in output.parents for root in before["recursiveRoots"]),
         "BACKUP_INSIDE_SELECTED_SCOPE")
    payload = sum(r.get("identity", {}).get("st_size", 0) for r in selected if r["kind"] == "file")
    metadata_bytes = sum(sum(x["bytes"] for x in r.get("xattrs", {}).values()) + r.get("aclBytes", 0)
                         for r in selected)
    # PAX + private restore, measured source bytes/metadata, bounded header/log
    # overhead, and the unchanged original 2GiB OS reserve. No idle/load gate.
    estimated = 2 * (payload + metadata_bytes + 4096 * len(selected)) + 16 * 1024**2
    volume = os.statvfs(output)
    free = volume.f_bavail * volume.f_frsize
    need(free >= estimated + 2 * 1024**3, "INSUFFICIENT_MEASURED_PRIVATE_BACKUP_CAPACITY")
    tar = "/usr/bin/tar"
    version = subprocess.run([tar, "--version"], check=True, capture_output=True, timeout=10).stdout
    need(b"bsdtar" in version, "BSDTAR_REQUIRED")
    save_private(output / "TAR_VERSION.txt", version)
    names = b"".join(os.fsencode(r["path"].lstrip("/")) + b"\0" for r in selected if r["kind"] != "absent")
    save_private(output / "PATHS.nul", names)
    archive = output / "payload.pax"
    create = [tar, "--create", "--format=pax", "--mac-metadata", "--acls", "--xattrs",
              "--fflags", "--numeric-owner", "--no-recursion", "--null", "-C", "/",
              "-T", str(output / "PATHS.nul"), "-f", "-"]
    # No compression subprocess; only this exact child may be joined on timeout.
    with os.fdopen(os.open(archive, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as out:
        with os.fdopen(os.open(output / "CREATE.stderr", os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as err:
            subprocess.run(create, stdout=out, stderr=err, check=True, timeout=limits["seconds"])
            out.flush(); os.fsync(out.fileno())
    validate_archive(archive, selected)
    probe = private_directory(output / "restore-probe", metadata)
    extract = [tar, "--extract", "--preserve-permissions", "--same-owner", "--numeric-owner",
               "--mac-metadata", "--acls", "--xattrs", "--fflags", "--keep-old-files",
               "--safe-writes", "-f", str(archive), "-C", str(probe)]
    with os.fdopen(os.open(output / "RESTORE.stderr", os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as err:
        subprocess.run(extract, stdout=subprocess.DEVNULL, stderr=err, check=True, timeout=limits["seconds"])
    restored = Scanner(probe, metadata, Budget(**limits))
    for row in selected:
        actual = restored.add(row["path"])
        need(comparable(actual) == comparable(row), "RESTORE_METADATA_OR_CONTENT_DIFFERS")
    restored.settle()
    after = inventory(Scanner(Path("/"), metadata, Budget(**limits)), before["sourceContext"])
    need(after["entries"] == before["entries"] and after["toolcacheMatches"] == before["toolcacheMatches"],
         "LIVE_SOURCE_CHANGED_DURING_BACKUP")
    # Stream readback; retain the archive, all private logs and the restore probe.
    digest = hashlib.sha256()
    with archive.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024**2), b""):
            digest.update(chunk)
    return {"schema": "otzaria.python31210-private-backup/1", "finishedAt": utc(),
            "archiveBytes": archive.stat().st_size, "archiveSHA256": digest.hexdigest(),
            "verifiedRestoredEntries": len(selected), "nativePrivateRestoreVerified": True,
            "freeBeforeBytes": free, "estimatedIncrementalBytes": estimated,
            "requiredExternalReview": before["requiredExternalReview"],
            "installationPermitted": False, "originalProcessCustodyVerified": False,
            "packageDatabaseRestorePermitted": False, "registrationPermitted": False,
            "sdkAcceptance": False, "createArgv": create, "restoreArgv": extract}


def main():
    parser = SafeArgumentParser(description=__doc__)
    parser.add_argument("--static-review", type=Path, required=True)
    parser.add_argument("--context", type=Path, required=True)
    parser.add_argument("--context-sha256", required=True)
    parser.add_argument("--output", type=Path, required=True, help="New directory under an existing private owned 0700 parent")
    parser.add_argument("--private-backup", action="store_true", help="Explicit later native private-copy/restore only; never runs setup")
    parser.add_argument("--max-entries", type=int, default=100000)
    parser.add_argument("--max-bytes", type=int, default=8 * 1024**3)
    parser.add_argument("--seconds", type=int, default=600)
    args = parser.parse_args()
    output = None
    try:
        need(sys.platform == "darwin" and platform.machine() == "arm64", "LIVE_APPLE_HOST_REQUIRED")
        bindings = bind_static(args.static_review)
        context = json_value(read_file(args.context, args.context_sha256, 16384))
        context = validate_context(context)
        metadata = MacMetadata()
        need(args.output.is_absolute()
             and not any(args.output == Path(p) or Path(p) in args.output.parents for p in
                         (FRAMEWORK, TOOLCACHE, "/Applications/Python 3.12", "/usr/local/bin",
                          "/private/var/db/receipts", context["effectiveHome"] + "/.config/fish")),
             "OUTPUT_OVERLAPS_REVIEWED_SOURCE_SCOPE")
        output = private_directory(args.output, metadata)
        limits = {"entries": args.max_entries, "byte_limit": args.max_bytes, "seconds": args.seconds}
        value = inventory(Scanner(Path("/"), metadata, Budget(**limits)), context)
        value["staticBindings"] = bindings
        value["contextSHA256"] = args.context_sha256
        receipt = save_private(output / "INVENTORY.json", encoded(value))
        result = private_backup(value, output, metadata, limits) if args.private_backup else {
            "state": "READ_ONLY_INVENTORY_RETAINED", "nativePrivateRestoreVerified": False,
            "installationPermitted": False, "originalProcessCustodyVerified": False}
        result["inventory"] = receipt
        closed = save_private(output / "RESULT.json", encoded(result))
        print(encoded({"state": result.get("state", "PRIVATE_RESTORE_VERIFIED_ONLY"),
                       "result": closed, "installationPermitted": False}).decode(), end="")
        return 0
    except Exception as error:
        # Never print raw profiles, xattrs, command output, token-like inputs or environment.
        value = {"state": "FAILED_RETAINED", "errorType": type(error).__name__,
                 "code": str(error) if isinstance(error, ReviewError) else "READ_OR_BACKUP_FAILED",
                 "nativePrivateRestoreVerified": False, "installationPermitted": False}
        if output is not None:
            save_private(output / "FAILURE.json", encoded(value))
        print(encoded(value).decode(), end="")
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
