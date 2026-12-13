#!/usr/bin/env python3
"""Pure ACL-calculation checks only: no file mutations, helper or server launch."""
import ast
import errno
import hashlib
import json
from pathlib import Path
import stat
import struct
import sys
import types

source = Path(sys.argv[1]).read_bytes()
tree = ast.parse(source)
names = {"AcceptanceError", "require", "sha", "parse_default_acl_bytes",
         "read_default_acl", "projected_creation_mode"}
body = [node for node in tree.body if isinstance(node, (ast.ClassDef, ast.FunctionDef)) and node.name in names]
assert len(body) == len(names)
scope = {"Path": Path, "hashlib": hashlib, "struct": struct, "stat": stat, "errno": errno}
exec(compile(ast.fix_missing_locations(ast.Module(body=body, type_ignores=[])), "<pure-acl-functions>", "exec"), scope)
checks = []
UNDEFINED = 0xFFFFFFFF

def encoded(entries, version=2):
    return struct.pack("<I", version) + b"".join(struct.pack("<HHI", *row) for row in entries)

def passes(name, condition):
    assert condition, name
    checks.append({"name": name, "status": "PASS"})

def refuses(name, callback, expected):
    try:
        callback()
    except scope["AcceptanceError"] as error:
        passes(name, str(error) == expected)
    else:
        raise AssertionError(name + ": unexpectedly accepted")

actual_rows = [(1, 7, UNDEFINED), (4, 7, UNDEFINED), (8, 7, 1003), (16, 7, UNDEFINED), (32, 5, UNDEFINED)]
actual = scope["parse_default_acl_bytes"](encoded(actual_rows))
mode = scope["projected_creation_mode"]
passes("observed default ACL yields directory 02775 despite umask 022", mode(0o777, 0o022, actual, 0o2775, directory=True) == 0o2775)
passes("observed default ACL yields file 0664 without inherited setgid", mode(0o666, 0o022, actual, 0o2775, directory=False) == 0o664)
passes("default ACL also supersedes restrictive umask 077", mode(0o666, 0o077, actual, 0o2775, directory=False) == 0o664)
masked = scope["parse_default_acl_bytes"](encoded([(1, 7, UNDEFINED), (4, 7, UNDEFINED), (16, 4, UNDEFINED), (32, 0, UNDEFINED)]))
passes("group permission class uses MASK rather than GROUP_OBJ", masked["groupClassSource"] == "MASK" and mode(0o777, 0o022, masked, 0o755, directory=True) == 0o740)
passes("requested regular-file mode removes execute permissions", mode(0o666, 0o022, masked, 0o755, directory=False) == 0o640)
unmasked = scope["parse_default_acl_bytes"](encoded([(1, 7, UNDEFINED), (4, 5, UNDEFINED), (32, 1, UNDEFINED)]))
passes("without MASK group class uses GROUP_OBJ", unmasked["groupClassSource"] == "GROUP_OBJ" and mode(0o777, 0o022, unmasked, 0o755, directory=True) == 0o751)
passes("absent ACL applies umask and parent directory setgid", mode(0o777, 0o022, None, 0o2775, directory=True) == 0o2755)
passes("absent ACL normal file uses umask and no setgid", mode(0o666, 0o022, None, 0o2775, directory=False) == 0o644)

parse = scope["parse_default_acl_bytes"]
refuses("unsupported ACL version fails", lambda: parse(encoded(actual_rows, 3)), "default_acl_version_unsupported")
refuses("truncated ACL fails", lambda: parse(encoded(actual_rows)[:-1]), "default_acl_length_invalid")
refuses("unknown ACL tag fails", lambda: parse(encoded([(99, 7, UNDEFINED)] + actual_rows[1:])), "default_acl_tag_or_permission_invalid")
refuses("permission bit outside rwx fails", lambda: parse(encoded([(1, 8, UNDEFINED)] + actual_rows[1:])), "default_acl_tag_or_permission_invalid")
refuses("duplicate singleton fails", lambda: parse(encoded([actual_rows[0]] + actual_rows)), "default_acl_singleton_invalid")
refuses("named entry without MASK fails", lambda: parse(encoded([row for row in actual_rows if row[0] != 16])), "default_acl_named_entries_require_mask")
refuses("qualifier on unnamed entry fails", lambda: parse(encoded([(1, 7, 1003)] + actual_rows[1:])), "default_acl_qualifier_invalid")
refuses("undefined named qualifier fails", lambda: parse(encoded([actual_rows[0], actual_rows[1], (8, 7, UNDEFINED), actual_rows[3], actual_rows[4]])), "default_acl_qualifier_invalid")
refuses("duplicate named qualifier fails", lambda: parse(encoded(actual_rows[:3] + [actual_rows[2]] + actual_rows[3:])), "default_acl_named_qualifier_duplicate")
refuses("unordered ACL fails", lambda: parse(encoded([actual_rows[1], actual_rows[0]] + actual_rows[2:])), "default_acl_entry_order_invalid")

class MockDirectory:
    def lstat(self):
        return types.SimpleNamespace(st_mode=stat.S_IFDIR | 0o2775)

def read_error(code):
    raise OSError(code, "synthetic fixture")

scope["os"] = types.SimpleNamespace(getxattr=lambda *args, **kwargs: read_error(errno.ENODATA))
passes("ENODATA alone represents absent default ACL", scope["read_default_acl"](MockDirectory()) == (None, None))
scope["os"] = types.SimpleNamespace(getxattr=lambda *args, **kwargs: read_error(errno.EACCES))
refuses("permission-denied ACL read does not fall back to umask", lambda: scope["read_default_acl"](MockDirectory()), "default_acl_read_failed_or_unsupported")
scope["os"] = types.SimpleNamespace(getxattr=lambda *args, **kwargs: read_error(errno.EOPNOTSUPP))
refuses("unsupported ACL read does not fall back to umask", lambda: scope["read_default_acl"](MockDirectory()), "default_acl_read_failed_or_unsupported")
print(json.dumps({"scope": __doc__, "sourceSHA256": hashlib.sha256(source).hexdigest(), "status": "PASS", "checks": checks, "count": len(checks), "runtimeAcceptance": "NOT RUN"}, ensure_ascii=False))
