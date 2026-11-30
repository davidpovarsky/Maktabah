"""Read-only Darwin metadata and stable content manifests for archived products."""
import base64
import ctypes
import errno
import hashlib
import os
import pathlib
import stat
import sys


def identity(value):
    return {key: getattr(value, name) for key, name in (
        ('device', 'st_dev'), ('inode', 'st_ino'), ('bytes', 'st_size'),
        ('mtimeNS', 'st_mtime_ns'), ('ctimeNS', 'st_ctime_ns'),
        ('mode', 'st_mode'), ('uid', 'st_uid'), ('gid', 'st_gid'), ('nlink', 'st_nlink'))}


def sha256_file(path):
    result = hashlib.sha256()
    with pathlib.Path(path).open('rb') as source:
        for block in iter(lambda: source.read(4 * 1024 * 1024), b''):
            result.update(block)
    return result.hexdigest()


def relative_path(value):
    path = pathlib.PurePosixPath(value)
    if value == '.':
        return path
    if (not value or path.is_absolute() or any(part in ('', '.', '..') for part in value.split('/'))
            or '\x00' in value or '\n' in value or '\r' in value):
        raise ValueError('unsupported or non-relative product path')
    return path


class DarwinMetadata:
    """Declarations read from the installed sys/xattr.h and sys/acl.h.

    XATTR_NOFOLLOW=1; ACL_TYPE_EXTENDED=0x100. No setter, credentials,
    filesystem traversal outside the selected root, or native replacement is used.
    """
    def __init__(self):
        if sys.platform != 'darwin':
            raise RuntimeError('native metadata qualification requires macOS')
        self.lib = ctypes.CDLL(None, use_errno=True)
        self.lib.listxattr.argtypes = [ctypes.c_char_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int]
        self.lib.listxattr.restype = ctypes.c_ssize_t
        self.lib.getxattr.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_void_p,
                                      ctypes.c_size_t, ctypes.c_uint32, ctypes.c_int]
        self.lib.getxattr.restype = ctypes.c_ssize_t
        self.lib.acl_get_link_np.argtypes = [ctypes.c_char_p, ctypes.c_int]
        self.lib.acl_get_link_np.restype = ctypes.c_void_p
        self.lib.acl_to_text.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_ssize_t)]
        self.lib.acl_to_text.restype = ctypes.c_void_p
        self.lib.acl_free.argtypes = [ctypes.c_void_p]
        self.lib.acl_free.restype = ctypes.c_int

    def _check(self, result, operation, path):
        if result < 0:
            error = ctypes.get_errno()
            raise OSError(error, operation + ': ' + os.strerror(error), str(path))
        return result

    def attributes(self, path):
        encoded = os.fsencode(path)
        length = self._check(self.lib.listxattr(encoded, None, 0, 1), 'listxattr', path)
        names = ctypes.create_string_buffer(max(1, length))
        actual = self._check(self.lib.listxattr(encoded, names, length, 1), 'listxattr', path)
        if actual != length:
            raise RuntimeError('attribute names changed during observation')
        output = {}
        for name in sorted(value for value in names.raw[:actual].split(b'\0') if value):
            size = self._check(self.lib.getxattr(encoded, name, None, 0, 0, 1), 'getxattr', path)
            buffer = ctypes.create_string_buffer(max(1, size))
            received = self._check(self.lib.getxattr(encoded, name, buffer, size, 0, 1), 'getxattr', path)
            if received != size:
                raise RuntimeError('attribute value changed during observation')
            output[base64.b64encode(name).decode('ascii')] = base64.b64encode(buffer.raw[:received]).decode('ascii')
        return output

    def acl(self, path):
        ctypes.set_errno(0)
        acl = self.lib.acl_get_link_np(os.fsencode(path), 0x100)
        if not acl:
            error = ctypes.get_errno()
            if error == errno.ENOENT:
                # Apple's acl_file.c returns filesec_get_property(FILESEC_ACL)
                # after successful lstatx_np; an absent ACL also reports ENOENT.
                # An absent path still throws here. record() additionally requires
                # the same complete no-follow identity before/after this call.
                pathlib.Path(path).lstat()
                return ''
            raise OSError(error, 'acl_get_link_np: ' + os.strerror(error), str(path))
        text = None
        try:
            length = ctypes.c_ssize_t()
            text = self.lib.acl_to_text(acl, ctypes.byref(length))
            if not text or length.value < 0:
                error = ctypes.get_errno()
                raise OSError(error, 'acl_to_text: ' + os.strerror(error), str(path))
            return base64.b64encode(ctypes.string_at(text, length.value)).decode('ascii')
        finally:
            if text:
                self.lib.acl_free(text)
            self.lib.acl_free(acl)

    def record(self, path, content=True):
        path = pathlib.Path(path)
        before = path.lstat()
        if stat.S_ISDIR(before.st_mode):
            kind = 'directory'
        elif stat.S_ISREG(before.st_mode):
            kind = 'file'
        elif stat.S_ISLNK(before.st_mode):
            kind = 'symlink'
        else:
            raise ValueError('unsupported product entry type: ' + str(path))
        if kind == 'file' and before.st_nlink != 1:
            raise ValueError('new hardlink requires a reviewed complete link group')
        portable = {'type': kind, 'mode': stat.S_IMODE(before.st_mode), 'uid': before.st_uid,
            'gid': before.st_gid, 'flags': getattr(before, 'st_flags', 0),
            'mtimeNS': before.st_mtime_ns, 'xattrs': self.attributes(path), 'aclBase64': self.acl(path)}
        # Inode and ctime qualify original stability. Birth time is retained as
        # observed provenance; the archive's verified metadata contract below
        # explicitly covers mode/owner/mtime/flags/xattrs/ACL and link literals.
        observed = {'identity': identity(before), 'birthtimeObserved': getattr(before, 'st_birthtime', None)}
        if kind == 'file':
            portable['bytes'] = before.st_size
            if content:
                fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
                try:
                    if identity(os.fstat(fd)) != identity(before):
                        raise RuntimeError('file changed before hashing')
                    h = hashlib.sha256()
                    while True:
                        block = os.read(fd, 4 * 1024 * 1024)
                        if not block:
                            break
                        h.update(block)
                    if identity(os.fstat(fd)) != identity(before):
                        raise RuntimeError('file changed during hashing')
                    portable['sha256'] = h.hexdigest()
                finally:
                    os.close(fd)
        elif kind == 'symlink':
            portable['target'] = os.readlink(path)
        if identity(path.lstat()) != identity(before):
            raise RuntimeError('entry changed during metadata observation')
        return {'portable': portable, **observed}


def entries(root, selected):
    """Enumerate exact units, retaining directory symlinks without following them."""
    root = pathlib.Path(root)
    result = {}
    for value in selected:
        rel = relative_path(value)
        path = root / rel
        for ancestor in path.parents:
            if ancestor == root:
                break
            if ancestor.is_symlink():
                raise ValueError('source entry has a symlink ancestor')
        queue = [path]
        while queue:
            item = queue.pop()
            name = str(item.relative_to(root))
            relative_path(name)
            if name in result:
                raise ValueError('overlapping declared product units')
            value = item.lstat()
            result[name] = identity(value)
            if item.name == '.storage-pin':
                raise RuntimeError('retention pin inside selected product')
            if stat.S_ISDIR(value.st_mode):
                queue.extend(sorted(item.iterdir(), key=lambda p: os.fsencode(p.name), reverse=True))
            elif stat.S_ISLNK(value.st_mode):
                resolved = os.path.realpath(item)
                if resolved != str(root) and not resolved.startswith(str(root) + '/'):
                    raise ValueError('product symlink escapes the original Products root')
            elif not stat.S_ISREG(value.st_mode):
                raise ValueError('unsupported product entry')
    return dict(sorted(result.items(), key=lambda item: os.fsencode(item[0])))


def manifest(root, selected, reader=None):
    reader = reader or DarwinMetadata()
    before = entries(root, selected)
    result = {relative: reader.record(pathlib.Path(root) / relative) for relative in before}
    if entries(root, selected) != before:
        raise RuntimeError('product tree changed while freezing its manifest')
    return result


def compare_restored(expected, actual):
    if set(expected) != set(actual):
        raise RuntimeError('restored path set differs from the exact source manifest')
    for relative in expected:
        if expected[relative]['portable'] != actual[relative]['portable']:
            raise RuntimeError('restored native content or metadata differs: ' + relative)


def retire_frozen_entries(root, frozen, parents):
    """Unlink only frozen names; an unexpected new entry is never recursively removed.

    Each parent is opened without following links and anchored to its retained
    device/inode. File content/metadata and its no-follow name identity are
    rechecked immediately before unlink. Directory timestamps legitimately change
    as this function removes children; other portable attributes must still match.
    """
    root = pathlib.Path(root)
    reader = DarwinMetadata()
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    originals = {**parents, **frozen}
    removed = 0
    for relative in sorted(frozen, key=lambda value: (-len(pathlib.PurePosixPath(value).parts), os.fsencode(value))):
        expected = frozen[relative]
        handles = []
        try:
            current = os.open(root, flags)
            handles.append(current)
            if any(getattr(os.fstat(current), attr) != originals['.']['identity'][key]
                   for key, attr in (('device', 'st_dev'), ('inode', 'st_ino'))):
                raise RuntimeError('original root identity changed')
            prefix = pathlib.PurePosixPath('.')
            for component in pathlib.PurePosixPath(relative).parts[:-1]:
                prefix /= component
                current = os.open(component, flags, dir_fd=current)
                handles.append(current)
                original = originals[str(prefix)]['identity']
                if any(getattr(os.fstat(current), attr) != original[key]
                       for key, attr in (('device', 'st_dev'), ('inode', 'st_ino'))):
                    raise RuntimeError('original parent directory identity changed')
            observed = reader.record(root / relative)
            if expected['portable']['type'] == 'directory':
                for key in ('device', 'inode', 'mode', 'uid', 'gid'):
                    if observed['identity'][key] != expected['identity'][key]:
                        raise RuntimeError('expected directory changed before empty-only removal')
                if ({k: v for k, v in observed['portable'].items() if k != 'mtimeNS'} !=
                        {k: v for k, v in expected['portable'].items() if k != 'mtimeNS'}):
                    raise RuntimeError('expected directory metadata changed before removal')
            elif observed != expected:
                raise RuntimeError('exact frozen file/link changed immediately before unlink')
            name = pathlib.PurePosixPath(relative).name
            if identity(os.stat(name, dir_fd=current, follow_symlinks=False)) != observed['identity']:
                raise RuntimeError('entry identity changed after final content/metadata qualification')
            if expected['portable']['type'] == 'directory':
                os.rmdir(name, dir_fd=current)  # New/undeclared children make this fail closed.
            else:
                os.unlink(name, dir_fd=current)
            os.fsync(current)
            removed += 1
        finally:
            for descriptor in reversed(handles):
                os.close(descriptor)
    return removed


def restored_budget(records):
    """Bound fresh APFS output from logical bytes, metadata and directory entries."""
    total = 0
    for record in records.values():
        value = record['portable']
        total += 8192
        if value['type'] == 'file':
            total += ((value['bytes'] + 4095) // 4096) * 4096
        for encoded in value['xattrs'].values():
            total += ((len(base64.b64decode(encoded)) + 4095) // 4096) * 4096
        total += len(base64.b64decode(value['aclBase64'])) * 2
    return total + 32 * 1024 * 1024
