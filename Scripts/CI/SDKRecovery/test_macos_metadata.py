"""Focused Darwin metadata controls for the original SDKRecovery reader.

Native positive/denial/identity cases use only new owned synthetic fixtures.
FFI refusal cases inject only syscall results around that same original reader;
they are boundary controls, not operating-system permission/size observations.
No authentic Python footprint, installer, backup or registration is touched.
"""
import argparse
import ctypes
import datetime
import errno
import hashlib
import json
import os
from pathlib import Path
import platform
import stat
import sys
import unittest

import python_shared_paths as original


class LibProxy:
    def __init__(self, library, **overrides):
        self.library, self.overrides = library, overrides

    def __getattr__(self, name):
        if name in self.overrides:
            return self.overrides[name]
        return getattr(self.library, name)


class MacMetadataControls(unittest.TestCase):
    fixture_root = None

    def setUp(self):
        self.root = self.fixture_root / self._testMethodName
        self.root.mkdir(mode=0o700)
        self.path = self.root / "file"
        self.path.write_bytes(b"synthetic SDKRecovery metadata fixture\n")
        self.meta = original.MacMetadata()
        self.lib = self.meta.lib

    def add_attr(self, path, name, value):
        self.lib.setxattr.argtypes = (ctypes.c_char_p, ctypes.c_char_p,
                                     ctypes.c_void_p, ctypes.c_size_t,
                                     ctypes.c_uint32, ctypes.c_int)
        self.lib.setxattr.restype = ctypes.c_int
        buffer = ctypes.create_string_buffer(value, max(1, len(value)))
        ctypes.set_errno(0)
        result = self.lib.setxattr(os.fsencode(path), os.fsencode(name),
                                  buffer, len(value), 0, 0x0001)
        if result != 0:
            raise OSError(ctypes.get_errno(), "fixture setxattr", str(path))

    def test_native_empty_file_and_directory(self):
        for path in (self.path, self.root):
            with self.subTest(kind="file" if path == self.path else "directory"):
                metadata = self.meta(path)
                self.assertEqual(metadata["xattrs"], {})
                self.assertEqual(metadata["aclEntries"], 0)
                self.assertEqual(set(metadata),
                                 {"xattrs", "aclSHA256", "aclBytes", "aclEntries"})

    def test_native_binary_empty_and_unicode_attribute_hashes(self):
        values = {"org.otzaria.sdkrecovery.binary": b"\x00\xff\x01test\x00",
                  "org.otzaria.sdkrecovery.empty": b"",
                  "org.otzaria.sdkrecovery.שלום": "תורה".encode()}
        for name, value in values.items():
            self.add_attr(self.path, name, value)
        metadata = self.meta(self.path)
        expected = {name: {"bytes": len(value),
                           "sha256": hashlib.sha256(value).hexdigest()}
                    for name, value in values.items()}
        self.assertEqual(metadata["xattrs"], expected)
        self.assertNotIn("value", json.dumps(metadata))

    def test_native_physical_symlink_does_not_read_target_attributes(self):
        self.add_attr(self.path, "org.otzaria.sdkrecovery.target", b"target-only")
        link = self.root / "link"
        link.symlink_to(self.path.name)
        target = self.meta(self.path)
        linked = self.meta(link)
        self.assertIn("org.otzaria.sdkrecovery.target", target["xattrs"])
        self.assertEqual(linked["xattrs"], {})
        self.assertTrue(link.is_symlink())

    def test_native_permission_denial_is_not_absence(self):
        denied = self.root / "denied"
        denied.mkdir(mode=0o700)
        child = denied / "child"
        child.write_bytes(b"owned synthetic denied child")
        denied.chmod(0o000)
        try:
            with self.assertRaises(PermissionError):
                self.meta(child)
        finally:
            denied.chmod(0o700)

    def test_native_identity_change_during_read_is_refused(self):
        actual = self.lib.listxattr
        changed = False

        def mutate_after_read(*args):
            nonlocal changed
            value = actual(*args)
            if not changed:
                self.path.write_bytes(b"synthetic changed physical identity")
                changed = True
            return value

        self.meta.lib = LibProxy(self.lib, listxattr=mutate_after_read)
        with self.assertRaisesRegex(original.ReviewError, "METADATA_IDENTITY_CHANGED"):
            self.meta(self.path)
        self.assertTrue(changed)

    def test_ffi_list_errors_are_preserved(self):
        for phase in ("query", "read"):
            for code in (errno.EACCES, errno.EPERM, errno.ENOTSUP, errno.ENOENT):
                with self.subTest(phase=phase, errno=code):
                    def fail_at_phase(path, buffer, size, options):
                        if (buffer is None) == (phase == "query"):
                            ctypes.set_errno(code)
                            return -1
                        return 0
                    self.meta.lib = LibProxy(self.lib, listxattr=fail_at_phase)
                    with self.assertRaises(OSError) as error:
                        self.meta(self.path)
                    self.assertEqual(error.exception.errno, code)

    def test_ffi_value_errors_are_preserved(self):
        self.add_attr(self.path, "org.otzaria.sdkrecovery.error", b"x")
        for phase in ("query", "read"):
            for code in (errno.EACCES, errno.EPERM, errno.ENOTSUP,
                         errno.ENOATTR, errno.ERANGE):
                with self.subTest(phase=phase, errno=code):
                    def fail_at_phase(path, name, buffer, size, position, options):
                        if (buffer is None) == (phase == "query"):
                            ctypes.set_errno(code)
                            return -1
                        return 1
                    self.meta.lib = LibProxy(self.lib, getxattr=fail_at_phase)
                    with self.assertRaises(OSError) as error:
                        self.meta(self.path)
                    self.assertEqual(error.exception.errno, code)

    def test_ffi_name_length_changes_are_refused(self):
        for queried, observed in ((0, 1), (2, 1), (2, 3)):
            with self.subTest(queried=queried, observed=observed):
                def changing(path, buffer, size, options):
                    return queried if buffer is None else observed
                self.meta.lib = LibProxy(self.lib, listxattr=changing)
                with self.assertRaisesRegex(original.ReviewError, "XATTR_NAMES_CHANGED"):
                    self.meta(self.path)

    def test_ffi_name_count_and_encoding_bounds_are_refused(self):
        cases = [(b"missing-final-nul", "XATTR_NAMES_INVALID"),
                 (b"\0", "XATTR_NAMES_INVALID"),
                 (b"a\0a\0", "XATTR_NAMES_INVALID"),
                 (b"x" * 128 + b"\0", "XATTR_NAMES_INVALID"),
                 (b"".join(("name" + str(i)).encode() + b"\0"
                           for i in range(1025)), "XATTR_COUNT_BOUND")]
        for payload, code in cases:
            with self.subTest(case=code, bytes=len(payload)):
                def names(path, buffer, size, options):
                    if buffer is not None:
                        ctypes.memmove(buffer, payload, len(payload))
                    return len(payload)
                def unexpected_value(*args):
                    raise AssertionError("Rejected name list reached value read")
                self.meta.lib = LibProxy(self.lib, listxattr=names,
                                         getxattr=unexpected_value)
                with self.assertRaisesRegex(original.ReviewError, code):
                    self.meta(self.path)
        calls = []
        def oversized_names(path, buffer, size, options):
            calls.append(buffer is None)
            return 1024 * 128 + 1
        self.meta.lib = LibProxy(self.lib, listxattr=oversized_names)
        with self.assertRaisesRegex(original.ReviewError, "XATTR_COUNT_BOUND"):
            self.meta(self.path)
        self.assertEqual(calls, [True])

    def test_ffi_value_length_changes_are_refused(self):
        self.add_attr(self.path, "org.otzaria.sdkrecovery.change", b"x")
        for queried, observed in ((0, 1), (2, 1), (2, 3)):
            with self.subTest(queried=queried, observed=observed):
                def changing(path, name, buffer, size, position, options):
                    return queried if buffer is None else observed
                self.meta.lib = LibProxy(self.lib, getxattr=changing)
                with self.assertRaisesRegex(original.ReviewError, "XATTR_VALUE_CHANGED"):
                    self.meta(self.path)

    def test_ffi_value_size_bound_precedes_buffer_allocation(self):
        self.add_attr(self.path, "org.otzaria.sdkrecovery.large", b"x")
        calls = []
        def oversized(path, name, buffer, size, position, options):
            calls.append(buffer is None)
            return 16 * 1024**2 + 1
        self.meta.lib = LibProxy(self.lib, getxattr=oversized)
        with self.assertRaisesRegex(original.ReviewError, "XATTR_SIZE_BOUND"):
            self.meta(self.path)
        self.assertEqual(calls, [True])


class Result(unittest.TextTestResult):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.cases = []

    def addSuccess(self, test):
        super().addSuccess(test)
        self.cases.append({"test": test.id(), "state": "PASS",
                           "scope": ("actual Darwin owned synthetic fixture"
                                     if "test_native_" in test.id()
                                     else "injected syscall boundary on original Darwin reader")})

    def addFailure(self, test, error):
        super().addFailure(test, error)
        self.cases.append({"test": test.id(), "state": "FAIL"})

    def addError(self, test, error):
        super().addError(test, error)
        self.cases.append({"test": test.id(), "state": "ERROR"})


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--fixture-root", type=Path, required=True)
    parser.add_argument("--result", type=Path, required=True)
    args = parser.parse_args()
    if sys.platform != "darwin" or platform.machine() != "arm64":
        raise SystemExit("Actual Darwin arm64 required; no skipped substitute")
    if os.getuid() != os.geteuid() or os.geteuid() == 0:
        raise SystemExit("Normal non-root UID required")
    root = args.fixture_root
    if (not root.is_absolute() or root.parent.resolve(strict=True) != root.parent
            or os.path.lexists(root) or args.result.parent != root.parent
            or os.path.lexists(args.result)):
        raise SystemExit("New exclusive owned fixture/result paths required")
    parent = root.parent.lstat()
    if parent.st_uid != os.geteuid() or stat.S_IMODE(parent.st_mode) != 0o700:
        raise SystemExit("Existing 0700 owned fixture parent required")
    root.mkdir(mode=0o700)
    MacMetadataControls.fixture_root = root
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(MacMetadataControls)
    result = unittest.TextTestRunner(verbosity=2, resultclass=Result).run(suite)
    source = Path(original.__file__).read_bytes()
    receipt = {"schema": "otzaria.original-darwin-metadata-controls/1",
               "started_at": started,
               "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
               "uid": os.getuid(), "euid": os.geteuid(),
               "platform": sys.platform, "machine": platform.machine(),
               "runtime": sys.executable, "python": sys.version,
               "source": {"path": original.__file__, "bytes": len(source),
                          "sha256": hashlib.sha256(source).hexdigest()},
               "control_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
               "fixture_root": str(root),
               "tests_run": result.testsRun, "failures": len(result.failures),
               "errors": len(result.errors), "skips": len(result.skipped),
               "cases": result.cases, "passed": result.wasSuccessful(),
               "original_20_portable_controls_rerun": False,
               "authentic_footprint_inventory_invocations": 0,
               "installer_invocations": 0, "private_backup_invocations": 0}
    with args.result.open("x") as stream:
        stream.write(json.dumps(receipt, sort_keys=True, indent=2) + "\n")
    print(json.dumps(receipt, sort_keys=True))
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
