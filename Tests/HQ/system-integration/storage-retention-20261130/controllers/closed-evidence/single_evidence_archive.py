"""Four explicitly qualified compressed evidence files, one transaction at a time.

Separate adapter of the frozen dc66e449 single-file controller. Its upload,
readback, full separate restore, locks and exact unlink/recovery mechanics are
unchanged. The pinned qualification supplies the complete four-path allowlist;
no parent-directory or filename-pattern authorization is accepted. Historical
unknown source/run identities remain unknown. Import/check never offloads.
"""
import argparse
import contextlib
import datetime
import fcntl
import hashlib
import json
import os
import pathlib
import re
import signal
import stat
import subprocess
import sys
import time
import uuid

from native_metadata import DarwinMetadata, identity, sha256_file
from stream_control import free_bytes, now, run, save_json

P = pathlib.Path
MAC_OWNER_ROOT = P('/Users/m1')
HELPER = MAC_OWNER_ROOT / '.local/bin/archive-object.py'
HELPER_SHA = '349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe'
RCLONE = MAC_OWNER_ROOT / '.local/bin/rclone'
PYTHON = P('/opt/homebrew/bin/python3.12')
STATE = MAC_OWNER_ROOT / 'builds/otzaria-system-integration-20261130/verification/storage-20261130/evidence-single-file-controller-20261130'
SCHEMA = 'maktabah.single-closed-evidence-custody/1'
RESERVE = 2 * 1024**3
PROOF_CAP = 64 * 1024**2
OPERATION_SECONDS = 900
OWNER = '/root/apple_surface_research'
QUALIFICATION = P(__file__).resolve().parent.parent / 'qualification'
QUALIFICATION_SHA = '52d824e3a2fc339cb7331d8ab828b844a6a02593386c34ead4e8c4baf2c94d06'
PROVENANCE_SHA = '7b3e2f2f603914bebc7ceed6abe044a6d7cf8c6c0ed836b3042485ba65c7de52'
RCLONE_SHA = 'da7c43d491e41966f4af7f5f4ac34f7dac2c8866e3675393ef0316ebc57ccd42'


def normalize(record):
    """Keep nanoseconds lossless across JSON/JavaScript custody tools."""
    result = json.loads(json.dumps(record))
    for section in ('identity', 'portable'):
        for key in ('mtimeNS', 'ctimeNS'):
            if key in result.get(section, {}):
                result[section][key] = str(result[section][key])
    return result


def read_json(path, digest=None):
    path = P(path)
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 8 * 1024**2:
        raise ValueError('small regular immutable JSON input required')
    raw = path.read_bytes()
    if digest is not None and hashlib.sha256(raw).hexdigest() != digest:
        raise ValueError('reviewed JSON bytes changed')
    return json.loads(raw)


def no_alias(path, may_be_absent=False):
    path = P(path)
    if not path.is_absolute() or '..' in path.parts:
        raise ValueError('exact absolute path required')
    for parent in reversed([path, *path.parents]):
        if parent.is_symlink():
            raise ValueError('symlink in exact path')
        if not parent.exists() and (parent != path or not may_be_absent):
            raise FileNotFoundError(str(parent))
    return path


def code_hashes():
    root = P(__file__).resolve().parent
    return {name: sha256_file(root / name) for name in
            ('single_evidence_archive.py', 'native_metadata.py', 'stream_control.py')}


def remote_parts(remote):
    prefix = 'dev_archive_crypt:archives/Maktabah-Otzaria/'
    if not remote.startswith(prefix):
        raise ValueError('archive is outside the reviewed encrypted project namespace')
    relative = remote.removeprefix('dev_archive_crypt:')
    parts = relative.split('/')
    if any(not x or x in ('.', '..') or '\\' in x or ':' in x
           or any(ord(c) < 32 for c in x) for x in parts):
        raise ValueError('invalid encrypted archive object path')
    return parts


def qualified_record(candidate):
    """Map the actual no-follow stat/ls/xattr receipt into the original format.

    Root observed permission bits separately from regular-file type. Birth time
    was not recorded; it is neither invented nor part of this profile. All
    original inode/ctime, bytes and portable-metadata comparisons remain exact.
    """
    original = candidate['identity']
    acl = candidate['aclObservation'].splitlines()
    if (not original['regular'] or original['nlink'] != 1 or original['flags']
            or candidate['xattrNames'] or candidate['ancestorSymlinks']
            or candidate['ancestorStoragePins'] or len(acl) != 1
            or not acl[0].startswith(stat.filemode(stat.S_IFREG | original['mode']) + ' ')):
        raise ValueError('original simple-file metadata observation is incomplete or unsupported')
    identity_fields = ('device', 'inode', 'bytes', 'mtimeNS', 'ctimeNS',
                       'mode', 'uid', 'gid', 'nlink')
    ident = {key: original[key] for key in identity_fields}
    ident['mode'] = stat.S_IFREG | original['mode']
    portable = {key: original[key] for key in ('mode', 'uid', 'gid', 'flags', 'mtimeNS', 'bytes')}
    portable.update(type='file', xattrs={}, aclBase64='', sha256=candidate['sha256'])
    return normalize({'identity': ident, 'portable': portable})


def qualified_inputs():
    qualification = read_json(QUALIFICATION / 'MANIFEST.json', QUALIFICATION_SHA)
    provenance = read_json(QUALIFICATION / 'PROVENANCE.json', PROVENANCE_SHA)
    candidates = qualification['candidates']
    if len(candidates) != 4 or len({item['sha256'] for item in candidates}) != 4:
        raise ValueError('the exact four-file qualification allowlist differs')
    sidecars = {}
    for item in provenance['records']:
        proofs = ([item['adjacentProof']] if 'adjacentProof' in item else [])
        proofs += item.get('adjacentProofs', [])
        sidecars[item['path']] = [{key: proof[key] for key in ('path', 'bytes', 'sha256')}
                                  for proof in proofs]
    return candidates, sidecars


def load_candidate(path, digest, object_sha):
    plan = read_json(path, digest)
    if plan.get('schema') != SCHEMA or plan.get('controllerHashes') != code_hashes():
        raise ValueError('reviewed manifest/controller identity differs')
    if plan.get('helperSHA256') != HELPER_SHA or plan.get('owner') != OWNER:
        raise ValueError('reviewed original helper/owner differs')
    if (plan.get('qualifiedInputManifestSHA256') != QUALIFICATION_SHA
            or plan.get('qualifiedProvenanceSHA256') != PROVENANCE_SHA
            or plan.get('rcloneSHA256') != RCLONE_SHA
            or plan.get('scope') != 'FOUR_EXPLICIT_CLOSED_COMPRESSED_EVIDENCE_FILES'):
        raise ValueError('exact evidence qualification or tool scope differs')
    candidates, sidecars = qualified_inputs()
    allowed = {item['sha256']: item for item in candidates}
    actual = plan.get('objects', [])
    if len(actual) != 4 or {item.get('sha256') for item in actual} != set(allowed):
        raise ValueError('manifest is not the complete exact four-file allowlist')
    for item in actual:
        pinned = allowed[item['sha256']]
        if (item.get('source') != pinned['source'] or item.get('bytes') != pinned['bytes']
                or item.get('retainedQualificationRecord') != pinned
                or item.get('historicalProvenance') != pinned['provenance']
                or item.get('record') != qualified_record(pinned)
                or item.get('protectedSidecars') != sidecars[pinned['source']]
                or item.get('consumerRoots') != [str(P(pinned['source']).parent)]
                or item.get('nativeOrReleaseAcceptance') is not False):
            raise ValueError('exact qualified path, provenance, metadata or retained sidecars differ')
        wanted_remote = ('dev_archive_crypt:archives/Maktabah-Otzaria/closed-evidence/'
                         + item['sha256'] + '/' + P(pinned['source']).name)
        if item.get('remote') != wanted_remote:
            raise ValueError('exact evidence content-addressed remote differs')
    rows = [r for r in plan.get('objects', []) if r.get('sha256') == object_sha]
    if len(rows) != 1:
        raise ValueError('exactly one reviewed object must be selected')
    row = rows[0]
    if not re.fullmatch('[a-f0-9]{64}', object_sha):
        raise ValueError('exact SHA256 object selector required')
    source = P(row['source'])
    parts = remote_parts(row['remote'])
    if parts[-1] != source.name or object_sha not in parts:
        raise ValueError('remote basename/content address differs')
    portable = row['record']['portable']
    if (portable['type'] != 'file' or portable['sha256'] != object_sha
            or portable['bytes'] != row['bytes'] or portable['bytes'] <= 0
            or portable['xattrs'] or portable['aclBase64'] or portable['flags']):
        raise ValueError('file content or unqualified outer metadata differs')
    if row['record']['identity']['nlink'] != 1:
        raise ValueError('a hardlink group is outside the single-file contract')
    if row.get('nativeOrReleaseAcceptance') is not False:
        raise ValueError('cold custody may not claim native/release acceptance')
    return plan, row


@contextlib.contextmanager
def maintenance_locks():
    # Same paths, acquisition order and bounded contention semantics as the
    # existing reviewed Hanlin archive controller. No lock substitution.
    end = time.monotonic() + 120
    while True:
        held = []
        try:
            for relative in ('.local/state/mac-storage/maintenance.lock',
                             'caches/.scaleway-cache-maintenance.lock'):
                handle = (MAC_OWNER_ROOT / relative).open('a')
                held.append(handle)
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except BlockingIOError:
            for handle in held:
                handle.close()
            if time.monotonic() >= end:
                raise TimeoutError('existing maintenance owner retained the shared locks')
            time.sleep(2)
        except BaseException:
            for handle in held:
                handle.close()
            raise
    try:
        yield
    finally:
        for handle in reversed(held):
            handle.close()


def unopened(path):
    p = subprocess.run(['/usr/sbin/lsof', '-nP', '-Fpn', str(path)],
                       capture_output=True, text=True, timeout=20)
    if p.returncode != 1 or p.stdout.strip() or p.stderr.strip():
        raise RuntimeError('exact file is open or its open-file status is unqualified')


def lease_conflicts(leases, references):
    conflicts = []
    for filename, value in leases:
        if value.get('state') == 'finished':
            continue
        text = json.dumps(value, sort_keys=True)
        if any(ref in text for ref in references):
            conflicts.append(filename)
    return conflicts


class MacOperations:
    def __init__(self, plan):
        if sys.platform != 'darwin' or os.geteuid() != 501 or P.home() != MAC_OWNER_ROOT:
            raise RuntimeError('existing authorized m1 Mac account required')
        self.plan = plan
        self.metadata = DarwinMetadata()

    def record(self, path):
        observed = normalize(self.metadata.record(path))
        return {key: observed[key] for key in ('identity', 'portable')}

    def tools(self):
        if sha256_file(HELPER) != HELPER_SHA or sha256_file(RCLONE) != self.plan['rcloneSHA256']:
            raise RuntimeError('reviewed original archive helper/rclone changed')
        no_alias(HELPER)
        no_alias(RCLONE)
        if not PYTHON.is_file():
            raise RuntimeError('existing Python 3.12 interpreter is unavailable')

    def ownership(self, row, absent=False):
        source = no_alias(row['source'], may_be_absent=absent)
        for ancestor in source.parents:
            if os.path.lexists(ancestor / '.storage-pin'):
                raise RuntimeError('a retention pin protects this exact source')
        references = [str(source), row['sha256'], *row.get('consumerRoots', [])]
        leases = []
        for p in sorted((MAC_OWNER_ROOT / '.local/state/mac-storage/leases').glob('*.json')):
            leases.append((str(p), read_json(p)))
        conflicts = lease_conflicts(leases, references)
        if conflicts:
            raise RuntimeError('a registered unfinished consumer lease references the selected object')
        p = subprocess.run(['/bin/ps', '-axo', 'pid=,ppid=,args='],
                           capture_output=True, text=True, check=True, timeout=10)
        rows = {}
        for line in p.stdout.splitlines():
            fields = line.split(None, 2)
            if len(fields) == 3:
                rows[int(fields[0])] = (int(fields[1]), fields[2])
        own = set()
        pid = os.getpid()
        while pid in rows and pid not in own:
            own.add(pid)
            pid = rows[pid][0]
        if any(pid not in own and any(ref in args for ref in references)
               for pid, (_, args) in rows.items()):
            raise RuntimeError('another process references the selected object or original consumer root')
        if not absent:
            unopened(source)
        return {'at': now(), 'registeredLeaseConflicts': [], 'processConflicts': [],
                'exactOpenFileCheck': 'PASS' if not absent else 'SOURCE_ABSENT',
                'owner': OWNER, 'plannedConsumerDeclarations': self.plan['ownerDeclarations']}

    def free(self):
        return free_bytes()

    def run(self, output, name, argv, seconds):
        self.tools()
        record = run(output, name, argv, seconds=seconds, floor=RESERVE)
        sizes = sum(p.stat().st_size for p in P(output).iterdir() if p.is_file())
        if sizes > PROOF_CAP:
            raise RuntimeError('bounded command proof envelope exceeded')
        for suffix in ('.stdout', '.stderr'):
            with (P(output) / (name + suffix)).open('rb') as handle:
                os.fsync(handle.fileno())
        return record

    def apply_metadata(self, path, expected):
        no_alias(path)
        if expected['xattrs'] or expected['aclBase64'] or expected['flags']:
            raise RuntimeError('nonempty metadata needs a separately reviewed container')
        st = P(path).stat()
        if st.st_uid != expected['uid'] or st.st_gid != expected['gid']:
            raise RuntimeError('new restore has different ownership')
        os.chmod(path, expected['mode'], follow_symlinks=False)
        os.utime(path, ns=(st.st_atime_ns, int(expected['mtimeNS'])), follow_symlinks=False)

    def unopened(self, path):
        unopened(path)


def verify_sidecars(row):
    for item in row['protectedSidecars']:
        p = no_alias(item['path'])
        if not p.is_file() or p.stat().st_size != item['bytes'] or sha256_file(p) != item['sha256']:
            raise RuntimeError('an original retained PACKET/sidecar changed')


def assert_original(ops, row):
    if ops.record(no_alias(row['source'])) != row['record']:
        raise RuntimeError('reviewed source identity, bytes or metadata changed')
    verify_sidecars(row)


def archive_observation(ops, output, remote):
    parts = remote_parts(remote)
    parent = 'dev_archive_crypt:'
    for index, component in enumerate(parts):
        name = 'remote-' + str(index)
        ops.run(output, name, [str(RCLONE), 'lsjson', parent, '--max-depth', '1'], 55)
        raw = (output / (name + '.stdout')).read_bytes()
        if len(raw) > 8 * 1024**2:
            raise RuntimeError('authenticated archive listing exceeded its bound')
        listing = json.loads(raw)
        if not isinstance(listing, list) or any(not isinstance(x, dict) for x in listing):
            raise RuntimeError('remote response is not an authenticated directory listing')
        found = [x for x in listing if x.get('Name') == component]
        if not found:
            return {'status': 'AUTHENTICATED_ABSENT', 'parent': parent,
                    'component': component, 'listingSHA256': hashlib.sha256(raw).hexdigest()}
        if len(found) != 1:
            raise RuntimeError('remote object name is ambiguous')
        if index == len(parts) - 1:
            if found[0].get('IsDir') is not False:
                raise RuntimeError('reviewed archive object is not a regular object')
            return {'status': 'AUTHENTICATED_EXISTS', 'remote': remote,
                    'listingSHA256': hashlib.sha256(raw).hexdigest(), 'bytes': found[0].get('Size')}
        if found[0].get('IsDir') is not True:
            raise RuntimeError('remote parent is not a directory')
        parent = 'dev_archive_crypt:' + '/'.join(parts[:index + 1])
    raise RuntimeError('remote object observation did not terminate')


def helper_receipt(output, name, expected):
    path = output / (name + '.stdout')
    data = read_json(path)
    if any(data.get(k) != v for k, v in expected.items()):
        raise RuntimeError('original archive helper receipt differs from the exact object')
    return {'path': str(path), 'sha256': sha256_file(path), 'value': data}


def validate_verified(path, digest, row, manifest_sha):
    receipt = read_json(path, digest)
    if (receipt.get('schema') != SCHEMA or receipt.get('status') not in
            ('VERIFIED_ENCRYPTED_OFFLOAD', 'VERIFIED_SEPARATE_FILE_RESTORE')
            or receipt.get('manifestSHA256') != manifest_sha
            or receipt.get('source') != row['source'] or receipt.get('sha256') != row['sha256']
            or receipt.get('bytes') != row['bytes'] or receipt.get('remote') != row['remote']
            or receipt.get('helperSHA256') != HELPER_SHA):
        raise RuntimeError('existing verified receipt is not this exact reviewed object')
    if receipt['status'] == 'VERIFIED_SEPARATE_FILE_RESTORE':
        if (receipt.get('restoredPortable') != row['record']['portable']
                or not receipt.get('restoreProof') or not receipt.get('restorePath')):
            raise RuntimeError('existing separate-file restoration proof or metadata is missing/different')
    if not receipt.get('uploadProof'):
        raise RuntimeError('genuine original upload/readback proof is missing')
    for proof in ('uploadProof', 'restoreProof'):
        value = receipt.get(proof)
        if value is not None:
            actual = read_json(value['path'], value['sha256'])
            wanted = {'status': 'VERIFIED_OFFLOAD_OK' if proof == 'uploadProof' else 'VERIFIED_RESTORE_OK',
                      'remote': row['remote'], 'bytes': row['bytes'], 'sha256': row['sha256']}
            if proof == 'uploadProof':
                wanted.update(source=row['source'], local_deleted=False)
            else:
                if not receipt.get('restorePath'):
                    raise RuntimeError('retained restore proof has no exact destination binding')
                wanted['destination'] = receipt['restorePath']
            if any(actual.get(k) != v for k, v in wanted.items()):
                raise RuntimeError('retained original helper proof does not bind the exact object')
    return receipt


def publish_pointer(source, value):
    path = P(str(source) + '.archive-relocation.json')
    if os.path.lexists(path):
        old = read_json(path)
        for key in ('schema', 'source', 'sha256', 'manifestSHA256'):
            if old.get(key) != value.get(key):
                raise RuntimeError('adjacent recovery pointer belongs to another object/owner')
    save_json(path, value, replace=path.exists())
    return {'path': str(path), 'sha256': sha256_file(path)}


def fsync_directory(path):
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def unlink_exact(path, expected, ops):
    """Only one no-follow name; no recursive deletion or path substitution."""
    path = no_alias(path)
    ops.unopened(path)
    if ops.record(path) != expected:
        raise RuntimeError('file changed immediately before exact unlink')
    parent = path.parent
    parent_before = parent.stat()
    parent_fd = os.open(parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    fd = None
    try:
        if (os.fstat(parent_fd).st_dev, os.fstat(parent_fd).st_ino) != (parent_before.st_dev, parent_before.st_ino):
            raise RuntimeError('source parent identity changed')
        fd = os.open(path.name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=parent_fd)
        if normalize({'identity': identity(os.fstat(fd))})['identity'] != expected['identity']:
            raise RuntimeError('source descriptor identity differs before unlink')
        if normalize({'identity': identity(os.stat(path.name, dir_fd=parent_fd, follow_symlinks=False))})['identity'] != expected['identity']:
            raise RuntimeError('source name was replaced before unlink')
        os.unlink(path.name, dir_fd=parent_fd)
        os.fsync(parent_fd)
    finally:
        if fd is not None:
            os.close(fd)
        os.close(parent_fd)


def restore_recipe(row, manifest_path, manifest_sha, verified_path, verified_sha):
    return {'originalPath': row['source'], 'noOverwrite': True,
            'command': [str(PYTHON), str(P(__file__).resolve()), 'restore',
                        '--manifest', str(manifest_path), '--manifest-sha256', manifest_sha,
                        '--object', row['sha256'], '--verified-receipt', str(verified_path),
                        '--verified-sha256', verified_sha],
            'metadata': row['record']['portable'],
            'sourceInodeCtimeBirthtime': 'Historical stability evidence; not restored filesystem identities',
            'consumerRule': 'Restore the exact original compressed evidence file path before any existing consumer. Preserve historical source/run unknowns and all adjacent records; cold custody grants no fresh native, SDK or release acceptance.'}


def execute_one(ops, plan, row, manifest_path, manifest_sha, object_state,
                existing_verified=None):
    """Caller owns both real maintenance locks and the exact object owner lock."""
    object_state = P(object_state)
    attempt = object_state / ('attempt-' + uuid.uuid4().hex)
    attempt.mkdir(mode=0o700)
    record = {'schema': SCHEMA, 'state': 'RUNNING', 'at': now(), 'owner': OWNER,
              'source': row['source'], 'sha256': row['sha256'], 'bytes': row['bytes'],
              'remote': row['remote'], 'manifestSHA256': manifest_sha,
              'originalDeleted': False, 'nativeOrReleaseAcceptance': False,
              'freeAtStartBytes': ops.free()}
    save_json(attempt / 'START.json', record)
    try:
        record['ownership'] = ops.ownership(row)
        assert_original(ops, row)
        if ops.free() < row['bytes'] + RESERVE + PROOF_CAP:
            raise RuntimeError('separate exact-file restore plus reserve/proof budget does not fit')
        observed = archive_observation(ops, attempt, row['remote'])
        save_json(attempt / 'REMOTE.json', observed)
        old = None
        latest = object_state / 'LATEST.json'
        if existing_verified is None and latest.exists():
            prior = read_json(latest)
            if any(prior.get(k) != record.get(k) for k in ('source', 'sha256', 'manifestSHA256', 'remote')):
                raise RuntimeError('retained object index belongs to another reviewed source')
            existing_verified = (prior['verifiedReceipt'], prior['verifiedSHA256'])
        if existing_verified is not None:
            old = validate_verified(*existing_verified, row, manifest_sha)
        if observed['status'] == 'AUTHENTICATED_EXISTS':
            if old is None or observed['bytes'] != row['bytes']:
                raise RuntimeError('existing remote object lacks this exact verified receipt; no overwrite/reupload')
            upload_proof = old['uploadProof']
        else:
            if old is not None:
                raise RuntimeError('previously verified remote object is now absent; review its lost custody')
            parts = remote_parts(row['remote'])
            ops.run(attempt, 'PUT', [str(PYTHON), str(HELPER), 'put', '--category', parts[0],
                                    '--subpath', '/'.join(parts[1:-1]), '--source', row['source']],
                    OPERATION_SECONDS)
            upload_proof = helper_receipt(attempt, 'PUT', {
                'status': 'VERIFIED_OFFLOAD_OK', 'source': row['source'], 'remote': row['remote'],
                'bytes': row['bytes'], 'sha256': row['sha256'], 'local_deleted': False})
        # Persist genuine put/full-readback evidence before a possible get/quota
        # failure. A retry can reuse this object, but cannot retire without its
        # own fresh full independent get and metadata comparison below.
        archived = {**record, 'status': 'VERIFIED_ENCRYPTED_OFFLOAD', 'helperSHA256': HELPER_SHA,
                    'uploadProof': upload_proof, 'verifiedAt': now()}
        archive_path = attempt / 'ARCHIVE_VERIFIED.json'
        archive_sha = save_json(archive_path, archived)
        archive_index = {**record, 'state': 'ARCHIVE_VERIFIED_STILL_LOCAL',
                         'verifiedReceipt': str(archive_path), 'verifiedSHA256': archive_sha}
        save_json(latest, archive_index, replace=latest.exists())
        assert_original(ops, row)
        if ops.free() < row['bytes'] + RESERVE + PROOF_CAP:
            raise RuntimeError('new local restore no longer fits after upload/readback')
        restore_dir = attempt / 'separate-restore'
        restore_dir.mkdir(mode=0o700)
        restored = restore_dir / P(row['source']).name
        ops.run(attempt, 'GET', [str(PYTHON), str(HELPER), 'get', '--remote', row['remote'],
                                '--sha256', row['sha256'], '--dest', str(restored)], OPERATION_SECONDS)
        restore_proof = helper_receipt(attempt, 'GET', {
            'status': 'VERIFIED_RESTORE_OK', 'remote': row['remote'], 'destination': str(restored),
            'bytes': row['bytes'], 'sha256': row['sha256']})
        if set(restore_dir.iterdir()) != {restored}:
            raise RuntimeError('restore directory contains unfinished or foreign files')
        ops.apply_metadata(restored, row['record']['portable'])
        restored_record = ops.record(restored)
        if restored_record['portable'] != row['record']['portable']:
            raise RuntimeError('separate restored file bytes or outer metadata differ')
        with restored.open('rb') as f:
            os.fsync(f.fileno())
        fsync_directory(restore_dir)
        assert_original(ops, row)
        record['ownershipBeforeRetirement'] = ops.ownership(row)
        verified = {**record, 'status': 'VERIFIED_SEPARATE_FILE_RESTORE',
                    'helperSHA256': HELPER_SHA, 'uploadProof': upload_proof,
                    'restoreProof': restore_proof, 'restorePath': str(restored),
                    'restoredPortable': restored_record['portable'], 'verifiedAt': now()}
        verified_path = attempt / 'VERIFIED.json'
        verified_sha = save_json(verified_path, verified)
        pointer = {**record, 'state': 'VERIFIED_STILL_LOCAL',
                   'verifiedReceipt': str(verified_path), 'verifiedSHA256': verified_sha,
                   'restore': restore_recipe(row, manifest_path, manifest_sha, verified_path, verified_sha)}
        publish_pointer(row['source'], pointer)
        save_json(object_state / 'LATEST.json', pointer, replace=(object_state / 'LATEST.json').exists())
        assert_original(ops, row)
        ops.ownership(row)
        record['freeBeforeRetirementBytes'] = ops.free()
        intent = {**pointer, 'state': 'DURABLE_DELETE_INTENT', 'at': now(),
                  'expectedIdentity': row['record']['identity']}
        save_json(attempt / 'DELETE_INTENT.json', intent)
        publish_pointer(row['source'], intent)
        unlink_exact(P(row['source']), row['record'], ops)
        record['originalDeleted'] = True
        record['sourceAbsent'] = not os.path.lexists(row['source'])
        verify_sidecars(row)
        pointer.update(state='RETIRED_VERIFIED_ARCHIVE', retiredAt=now(), originalDeleted=True)
        publish_pointer(row['source'], pointer)
        save_json(object_state / 'LATEST.json', pointer, replace=True)
        # The new local restore is a proven temporary copy, never an expanded SDK.
        unlink_exact(restored, restored_record, ops)
        restore_dir.rmdir()
        fsync_directory(attempt)
        record.update(state='RETIRED_VERIFIED_ARCHIVE', finishedAt=now(),
                      freeAfterBytes=ops.free(), verifiedReceipt=str(verified_path),
                      verifiedSHA256=verified_sha, logicalRetiredBytes=row['bytes'])
        record['observedRetirementStageFreeDeltaBytes'] = record['freeAfterBytes'] - record['freeBeforeRetirementBytes']
        record['observedNetFreeDeltaBytes'] = record['freeAfterBytes'] - record['freeAtStartBytes']
        save_json(attempt / 'RESULT.json', record)
        return record
    except BaseException as error:
        record.update(state='FAILED_OR_INTERRUPTED', finishedAt=now(),
                      error={'type': type(error).__name__, 'message': str(error)},
                      sourcePresent=os.path.lexists(row['source']))
        if not record['sourcePresent'] and (attempt / 'DELETE_INTENT.json').exists():
            record['deletionObservation'] = 'SOURCE_ABSENT_AFTER_DURABLE_INTENT'
        save_json(attempt / 'RESULT.json', record)
        raise


def restore_exact(ops, row, manifest_sha, verified_path, verified_sha, output):
    verified = validate_verified(verified_path, verified_sha, row, manifest_sha)
    source = no_alias(row['source'], may_be_absent=True)
    if os.path.lexists(source):
        raise FileExistsError('restore never overwrites an existing original path')
    ops.ownership(row, absent=True)
    verify_sidecars(row)
    if ops.free() < row['bytes'] + RESERVE + PROOF_CAP:
        raise RuntimeError('exact-path recovery budget does not fit')
    output = P(output)
    output.mkdir(mode=0o700)
    restored = output / source.name
    ops.run(output, 'RESTORE', [str(PYTHON), str(HELPER), 'get', '--remote', row['remote'],
                               '--sha256', row['sha256'], '--dest', str(restored)], OPERATION_SECONDS)
    proof = helper_receipt(output, 'RESTORE', {'status': 'VERIFIED_RESTORE_OK',
                           'remote': row['remote'], 'destination': str(restored),
                           'bytes': row['bytes'], 'sha256': row['sha256']})
    ops.apply_metadata(restored, row['record']['portable'])
    if ops.record(restored)['portable'] != row['record']['portable']:
        raise RuntimeError('restored bytes/metadata differ before exact-path publication')
    ops.ownership(row, absent=True)
    verify_sidecars(row)
    no_alias(source, may_be_absent=True)
    if os.path.lexists(source):
        raise FileExistsError('another producer materialized the exact path')
    # Atomic no-clobber link; same host/state filesystem is independently checked.
    if restored.stat().st_dev != source.parent.stat().st_dev:
        raise RuntimeError('exact-path atomic recovery requires the same filesystem')
    with restored.open('rb') as f:
        os.fsync(f.fileno())
    os.link(restored, source, follow_symlinks=False)
    fsync_directory(source.parent)
    restored.unlink()
    fsync_directory(output)
    if ops.record(source)['portable'] != row['record']['portable']:
        raise RuntimeError('published exact-path recovery differs')
    result = {'schema': SCHEMA, 'state': 'RESTORED_EXACT_ORIGINAL_PATH', 'source': str(source),
              'sha256': row['sha256'], 'manifestSHA256': manifest_sha, 'remote': row['remote'],
              'proof': proof, 'restoredAt': now(), 'nativeOrReleaseAcceptance': False}
    save_json(output / 'RESULT.json', result)
    publish_pointer(source, result)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=('check', 'execute', 'restore'))
    parser.add_argument('--manifest', required=True)
    parser.add_argument('--manifest-sha256', required=True)
    parser.add_argument('--object', required=True)
    parser.add_argument('--verified-receipt')
    parser.add_argument('--verified-sha256')
    args = parser.parse_args()
    plan, row = load_candidate(args.manifest, args.manifest_sha256, args.object)
    ops = MacOperations(plan)
    ops.tools()
    if bool(args.verified_receipt) != bool(args.verified_sha256):
        parser.error('both existing receipt path and SHA256 are required')
    if args.command == 'check':
        ops.ownership(row)
        assert_original(ops, row)
        print(json.dumps({'state': 'CHECKED_NO_TRANSFER_OR_DELETION', 'source': row['source'],
                          'sha256': row['sha256'], 'freeBytes': ops.free(),
                          'requiredBytes': row['bytes'] + RESERVE + PROOF_CAP}))
        return
    if args.command == 'restore' and not args.verified_receipt:
        parser.error('exact verified archive receipt is required for recovery')
    no_alias(STATE.parent)
    STATE.mkdir(mode=0o700, exist_ok=True)
    no_alias(STATE)
    object_state = STATE / row['sha256']
    object_state.mkdir(mode=0o700, exist_ok=True)
    no_alias(object_state)
    with (object_state / 'owner.lock').open('a') as owner:
        fcntl.flock(owner, fcntl.LOCK_EX | fcntl.LOCK_NB)
        with maintenance_locks():
            save_json(object_state / ('OWNER-' + uuid.uuid4().hex + '.json'),
                      {'at': now(), 'pid': os.getpid(), 'owner': OWNER, 'source': row['source'],
                       'manifestSHA256': args.manifest_sha256, 'bothMaintenanceLocksHeld': True})
            existing = (args.verified_receipt, args.verified_sha256) if args.verified_receipt else None
            if args.command == 'execute':
                result = execute_one(ops, plan, row, args.manifest, args.manifest_sha256,
                                     object_state, existing_verified=existing)
            else:
                result = restore_exact(ops, row, args.manifest_sha256, *existing,
                                       object_state / ('recovery-' + uuid.uuid4().hex))
            print(json.dumps(result, sort_keys=True))


if __name__ == '__main__':
    def interrupted(signum, frame):
        raise KeyboardInterrupt('owned controller signal ' + str(signum))
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGINT, interrupted)
    main()
