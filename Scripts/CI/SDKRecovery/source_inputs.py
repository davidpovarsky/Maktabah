"""Pinned, read-only source inputs for the separately reviewed recovery tools."""
import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import stat


BASE_SOURCE = "cf1557d2e4a6a5509a0b5ad17c324709058ea6b2"
SDK_SOURCE = "be91054a401c4d70d1d31a81730c8dfbd281ab0d"
STATIC_INPUTS = {
    "SHARED_PATH_BACKUP_PLAN.md": "ce101c4fb105b98f6d52163ad75b5b46f3abce8a96150c4d0a341c2c4d795004",
    "DEBUG_RUNNER_REPLACEMENT_DESIGN.md": "32ac2c3592f4cb1589e371963c8cca8a03b2ad87daf63a9ebeee76843241ee9b",
    "inspection-v1/ACTUAL_SETUP_SH.txt": "27c564b926f67b01acaa113a22f4b8cb11ef4ea3a85b535bada4d33120852f01",
    "inspection-v1/ACTUAL_PACKAGE_SCRIPT_SOURCES.json": "cd3ef286deda2587aa5eb3dcb33406c4b1803a4f27cb78238f19333527e21dac",
    "inspection-v1/FOOTPRINT_DERIVED.json": "6d10719e94fed5b9803b45eedf028ef5e3935120fb617d038ba527e71cd0d92b",
    "inspection-v1/PAYLOAD_AND_SCRIPT_MANIFEST.json": "c9bfa705d9f409767ce1c43b8dca4dce9240153f0963386a57d2905499a48324",
}
ORIGINAL_INPUTS = {
    "listener_owner.py": "31d2a01c91d55974e27c354a11d8509a1985036743552e004df810ceeb7ff05b",
    "native_registration.py": "b4ff9772453d13822cbd2a2e4931812e4b6284da9f17caafe6a912c8a4df692a",
    "prepare_payloads.py": "c06ae786d8c6e0a42aa8e42bf202f4cca095f2b609208ca9ce391a39eefc315f",
    "runner_route.py": "3cb648fac861afe6ba8651ec371108838cafd2dee6873dce688cbd848fdc472f",
    "dedicated-runner-route.json": "7ecbbd04caa53266d2b7416278a6158b7600b3f267daba0a615dd1c1022bba08",
    "RUNNERS-20261201T221731.json": "08aac0e7797769a6b6bec9c722f5ffbd3bfaedeef9d975e4fef259178b7dbd07",
    "RUNNER-INVENTORY-RECORD.json": "d219977918f837e110416463adb833a3f3bd7813ed509bf0bb0b450e5d9bbac7",
}


class ReviewError(RuntimeError):
    """A bounded check failed; never turn missing/unknown evidence into absence."""


class SafeArgumentParser(argparse.ArgumentParser):
    def error(self, message):
        # Argparse normally repeats unknown argument values. This interface
        # accepts no secrets and must not echo one accidentally supplied.
        self.exit(2, "Invalid or unsupported arguments; no operation performed.\n")


def need(value, code):
    if not value:
        raise ReviewError(code)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return (json.dumps(value, sort_keys=True, indent=2) + "\n").encode()


def identity(value):
    return {key: getattr(value, key) for key in (
        "st_dev", "st_ino", "st_mode", "st_uid", "st_gid", "st_size",
        "st_mtime_ns", "st_ctime_ns", "st_nlink")}


def read_file(path, expected=None, limit=8 * 1024**2):
    """Bootstrap the pinned original reader without importing any original runner."""
    path = Path(path)
    before = path.lstat()
    need(path.is_absolute() and path.resolve(strict=True) == path
         and stat.S_ISREG(before.st_mode) and before.st_nlink == 1
         and before.st_size <= limit, "PHYSICAL_BOUNDED_INPUT_REQUIRED")
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW), "rb") as stream:
        need(identity(os.fstat(stream.fileno())) == identity(before), "OPEN_IDENTITY_CHANGED")
        raw = stream.read(limit + 1)
        need(identity(os.fstat(stream.fileno())) == identity(before), "OPEN_INPUT_CHANGED")
    need(len(raw) == before.st_size and identity(path.lstat()) == identity(before),
         "NAMED_INPUT_CHANGED")
    need(expected is None or sha(raw) == expected, "SOURCE_DIGEST_CHANGED")
    return raw


def json_value(raw):
    def pairs(items):
        value = {}
        for key, item in items:
            need(key not in value, "DUPLICATE_JSON_KEY")
            value[key] = item
        return value
    return json.loads(raw, object_pairs_hook=pairs)


def bind_static(root):
    root = Path(root)
    return {name: sha(read_file(root / name, digest))
            for name, digest in STATIC_INPUTS.items()}


def select_original(raw, names, scope, filename):
    """Compile only exact named pure definitions from already hash-pinned bytes.

    Original module-level registration/owner code, process functions and imports
    are never executed. No guard is rewritten or patched.
    """
    selected = []
    found = set()
    for node in ast.parse(raw, filename=filename).body:
        name = node.name if isinstance(node, ast.FunctionDef) else None
        if isinstance(node, ast.Assign) and len(node.targets) == 1:
            target = node.targets[0]
            name = target.id if isinstance(target, ast.Name) else None
        if name in names:
            need(name not in found, "DUPLICATE_ORIGINAL_DEFINITION")
            selected.append(node)
            found.add(name)
    need(found == set(names), "ORIGINAL_DEFINITION_MISSING")
    exec(compile(ast.Module(body=selected, type_ignores=[]), filename, "exec"), scope)
    return scope


def bind_original(root):
    root = Path(root)
    owner = read_file(root / "listener_owner.py", ORIGINAL_INPUTS["listener_owner.py"])
    reader = select_original(owner, {"need", "sha", "identity", "read"},
                             {"hashlib": hashlib, "os": os, "stat": stat}, "listener_owner.py")
    raw = {name: reader["read"](root / name, digest)
           for name, digest in ORIGINAL_INPUTS.items()}
    names = {"DESCRIPTOR_PATH", "DESCRIPTOR_SCHEMA", "ROUTE", "REPOSITORY", "WORKFLOW",
             "BRANCH", "ROLE_LABELS", "COMMON_LABELS", "DESCRIPTOR_KEYS", "require",
             "positive", "labels", "validate_runner_descriptor"}
    route = select_original(raw["runner_route.py"], names,
                            {"hashlib": hashlib, "json": json, "re": re}, "runner_route.py")
    return raw, route
