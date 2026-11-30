"""One reviewed batch of the explicitly closed Hanlin Products directory.

prepare is read-only to Products. execute requires the exact prepared plan hash.
No Products upload or deletion is performed merely by importing this module.
"""
import argparse
import contextlib
import fcntl
import hashlib
import json
import os
import pathlib
import shutil
import stat
import subprocess
import time
import uuid

from native_metadata import DarwinMetadata, compare_restored, entries, identity, manifest, relative_path, retire_frozen_entries, restored_budget, sha256_file
from stream_control import free_bytes, now, run, save_json, stream

HOME = pathlib.Path('/Users/m1')
SOURCE = HOME / 'builds/hanlin-testflight-149101-20261125/source/build/SimulatorDerivedData/Build/Products'
STATE = HOME / 'builds/otzaria-system-integration-20261130/verification/storage-20261130/hanlin-149101-products-controller-20261130'
INVENTORY = HOME / 'builds/otzaria-system-integration-20261130/verification/storage-20261130/hanlin-149101-products-candidate-20261130/QUALIFIED_INVENTORY.json'
INVENTORY_SHA = 'a79e0e1d0af0e0fcd3d56c9ca8201bb234076b49e741e9b5621c27bc713e73be'
RCLONE = HOME / '.local/bin/rclone'
TAR = pathlib.Path('/usr/bin/tar')
RESERVE = 1024 * 1024 * 1024
SMALL_BATCH = 128 * 1024 * 1024
PRESERVE_SUFFIXES = ('.xctestrun', '.dia', '.json', '.log', '.plist', '.txt')
PRESERVE_UNITS = {'PluginExecutables/A2UISchemaGeneratorPlugin.dSYM':
    'Observed UF_COMPRESSED on PackagePlugin.swiftinterface; complete compressed-metadata restoration is not qualified.',
    'Release-iphonesimulator/metadata-generation-stderr-arm64.txt':
    'Original NativeScript metadata-generator command/diagnostic log; retained as original evidence.'}
PARENTS = ['.', 'Release', 'Release-iphonesimulator', 'PluginExecutables']
GUIDANCE_HASHES = {'/Users/m1/builds/hanlin-testflight-149101-20261125/source/AGENTS.md': '2592ed787e1654a43451e3cc95492ca5ed9879f01dff100da75b4d23c083460f', '/Users/m1/builds/hanlin-testflight-149101-20261125/source/PROJECT_AGENT_GUIDANCE.md': '18ec5f5a4159563922cbd68ac04b3f8f1a8e17af3eca1178a5df720371cb196e', '/Users/m1/builds/hanlin-testflight-149101-20261125/source/docs/continuation-20261117/OWNER_AUTHORIZATION_20261118.md': 'bb6a179cbd1c38ac42de5bb1ca75f2cbe796379f5230b3a5b7b034d236f96b6e'}


def read_json(path):
    return json.loads(pathlib.Path(path).read_text())


def own_code_hashes():
    directory = pathlib.Path(__file__).resolve().parent
    return {name: sha256_file(directory / name) for name in ('controller.py', 'native_metadata.py', 'stream_control.py')}


def index():
    path = STATE / 'INDEX.json'
    return read_json(path) if path.exists() else {'schemaVersion': 1, 'source': str(SOURCE), 'capsule': None, 'batches': []}


def update_index(value):
    assert value['source'] == str(SOURCE)
    pointer = SOURCE.parent / 'Products.archive-index.json'
    if pointer.exists():
        prior = read_json(pointer)
        if prior.get('controller') != 'closed-hanlin-products-v1' or prior.get('source') != str(SOURCE):
            raise RuntimeError('source-side recovery index belongs to another owner')
    save_json(STATE / 'INDEX.json', value, replace=(STATE / 'INDEX.json').exists())
    save_json(pointer, {'schemaVersion': 1, 'controller': 'closed-hanlin-products-v1',
        'source': str(SOURCE), 'index': str(STATE / 'INDEX.json'),
        'indexSHA256': sha256_file(STATE / 'INDEX.json'), 'at': now(),
        'restoreOrder': 'Create newContainer/Products. Extract each verified product batch into newContainer/Products; extract the original Products directory metadata capsule into newContainer LAST.',
        'nativeOrSigningAcceptance': False, 'recovery': value}, replace=pointer.exists())


@contextlib.contextmanager
def maintenance_locks():
    end = time.monotonic() + 120
    while True:
        held = []
        try:
            for relative in ('.local/state/mac-storage/maintenance.lock', 'caches/.scaleway-cache-maintenance.lock'):
                handle = (HOME / relative).open('a')
                held.append(handle)
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except BlockingIOError:
            for handle in held:
                handle.close()
            if time.monotonic() >= end:
                raise TimeoutError('existing maintenance owner retained the shared locks')
            time.sleep(2)
    try:
        yield
    finally:
        for handle in reversed(held):
            handle.close()


def ownership(selected, open_files=False):
    for path, expected in GUIDANCE_HASHES.items():
        if sha256_file(path) != expected:
            raise RuntimeError('source-owned guidance changed and requires review')
    if SOURCE.resolve() != SOURCE or not SOURCE.is_dir():
        raise RuntimeError('exact original Products root is unavailable')
    if any((path / '.storage-pin').exists() for path in [SOURCE] + list(SOURCE.parents)):
        raise RuntimeError('a retention pin protects this source')
    rows = {}
    ps = subprocess.run(['/bin/ps', '-axo', 'pid=,ppid=,args='], capture_output=True, text=True, check=True).stdout
    for line in ps.splitlines():
        fields = line.split(None, 2)
        if len(fields) == 3:
            rows[int(fields[0])] = (int(fields[1]), fields[2])
    ancestors = set()
    pid = os.getpid()
    while pid in rows and pid not in ancestors:
        ancestors.add(pid)
        pid = rows[pid][0]
    if any(pid not in ancestors and str(SOURCE.parent.parent) in argv for pid, (_, argv) in rows.items()):
        raise RuntimeError('another process refers to this exact old derived-data root')
    if open_files:
        unopened(SOURCE)  # One bounded exact-root check also covers incoming unit users.


def unopened(path):
    args = ['/usr/sbin/lsof', '-nP', '-Fpn']
    args += ['+D', str(path)] if path.is_dir() and not path.is_symlink() else [str(path)]
    result = subprocess.run(args, capture_output=True, text=True, timeout=20)
    if result.returncode != 1 or result.stdout.strip() or result.stderr.strip():
        raise RuntimeError('selected original/owned restore is open or its open-file status is unqualified')


def unit_groups(inventory, retired):
    if inventory['source'] != str(SOURCE) or inventory['errors']:
        raise RuntimeError('inventory source/qualification differs')
    units = {item['path']: item for item in inventory['units']}
    actual_units = {str(item.relative_to(SOURCE)) for item in SOURCE.iterdir() if item.name not in PARENTS[1:]}
    for name in PARENTS[1:]:
        actual_units.update(str(item.relative_to(SOURCE)) for item in (SOURCE / name).iterdir())
    if actual_units != set(units) - retired:
        raise RuntimeError('original top-level product ownership changed')
    eligible = {name for name in units if name not in retired and name not in PRESERVE_UNITS
        and not name.lower().endswith(PRESERVE_SUFFIXES)}
    parent = {name: name for name in units}
    def find(name):
        while parent[name] != name:
            parent[name] = parent[parent[name]]
            name = parent[name]
        return name
    for name, unit in units.items():
        relative_path(name)
        if name in retired:
            continue
        if not os.path.lexists(SOURCE / name):
            raise RuntimeError('unrecorded missing product unit: ' + name)
        for link in unit['symlinks']:
            relative_path(link['path'])
            if not (SOURCE / link['path']).is_symlink() or os.readlink(SOURCE / link['path']) != link['target']:
                raise RuntimeError('original symlink topology changed')
            if os.path.isabs(link['target']):
                raise RuntimeError('absolute product symlink needs a separately reviewed relocation contract')
            resolved = os.path.realpath(SOURCE / link['path'])
            if not resolved.startswith(str(SOURCE) + '/'):
                raise RuntimeError('product symlink escaped Products')
            target = str(pathlib.Path(resolved).relative_to(SOURCE))
            owners = [candidate for candidate in units if target == candidate or target.startswith(candidate + '/')]
            if not owners:
                raise RuntimeError('product symlink target has no declared unit owner')
            other = max(owners, key=len)
            if other in retired:
                raise RuntimeError('a live unit depends on an already retired unit')
            parent[find(other)] = find(name)
    groups = {}
    for name in units:
        groups.setdefault(find(name), []).append(name)
    result = []
    for values in groups.values():
        if set(values) <= eligible:
            result.append({'units': sorted(values), 'logicalBytes': sum(units[name]['logicalBytes'] for name in values)})
    return sorted(result, key=lambda item: (item['logicalBytes'], item['units']))


def prepare(maximum_logical_bytes=None):
    explicit_cap = maximum_logical_bytes is not None
    maximum_logical_bytes = SMALL_BATCH if maximum_logical_bytes is None else maximum_logical_bytes
    if not 1024 * 1024 <= maximum_logical_bytes <= SMALL_BATCH:
        raise ValueError('small-batch limit must be between 1 MiB and 128 MiB')
    if sha256_file(INVENTORY) != INVENTORY_SHA:
        raise RuntimeError('size/topology inventory is not the reviewed original')
    STATE.mkdir(exist_ok=True)
    current = index()
    retired = {name for batch in current['batches'] if batch['status'] == 'RETIRED' for name in batch['units']}
    groups = unit_groups(read_json(INVENTORY), retired)
    chosen = []
    logical = 0
    for group in groups:
        if logical + group['logicalBytes'] > maximum_logical_bytes:
            if chosen:
                break
            if explicit_cap:
                raise RuntimeError('the smallest complete unit exceeds this smaller batch limit')
        chosen.extend(group['units'])
        logical += group['logicalBytes']
        if logical > maximum_logical_bytes:
            break  # A larger indivisible closure is a single later batch.
    if not chosen:
        raise RuntimeError('no remaining independent, non-proof product unit')
    ownership(chosen, open_files=True)
    reader = DarwinMetadata()
    frozen = manifest(SOURCE, chosen, reader)
    actual_logical = sum(v['portable'].get('bytes', 0) for v in frozen.values())
    if actual_logical != logical or (actual_logical > maximum_logical_bytes and
            (explicit_cap or len(chosen) != len(groups[0]['units']))):
        raise RuntimeError('current whole-unit size no longer matches the bounded reviewed inventory')
    for relative, record in frozen.items():
        if record['portable']['type'] == 'symlink':
            target = str(pathlib.Path(os.path.realpath(SOURCE / relative)).relative_to(SOURCE))
            if os.path.isabs(record['portable']['target']) or target not in frozen:
                raise RuntimeError('selected archive is not a complete relocatable symlink closure')
    for item in frozen.values():
        value = item['portable']
        if value['uid'] != os.geteuid() or value['gid'] != os.getegid() or value['flags'] != 0:
            raise RuntimeError('non-default ownership or file flags need explicit native retirement review')
    parents_path = STATE / 'ORIGINAL_PARENT_METADATA.json'
    if not parents_path.exists():
        save_json(parents_path, {name: reader.record(SOURCE / name, content=False) for name in PARENTS})
    capsule = read_json(parents_path)
    plan_dir = STATE / ('plan-' + uuid.uuid4().hex)
    plan_dir.mkdir()
    manifest_sha = save_json(plan_dir / 'SOURCE_MANIFEST.json', frozen)
    budget = restored_budget(frozen)
    plan = {'schemaVersion': 1, 'state': 'PREPARED_NO_TRANSFER_OR_DELETION', 'at': now(),
        'source': str(SOURCE), 'sourceAssociation': {'status': 'UNKNOWN', 'revision': None, 'run': None,
            'note': 'The directory label is not source/run evidence. This plan establishes exact artifact recovery only.'},
        'units': chosen, 'logicalBytes': actual_logical,
        'maximumSmallBatchLogicalBytes': maximum_logical_bytes,
        'requestedMaximumLogicalBytes': maximum_logical_bytes if explicit_cap else None,
        'indivisibleLargeBatch': actual_logical > SMALL_BATCH,
        'entries': len(frozen), 'sourceManifest': str(plan_dir / 'SOURCE_MANIFEST.json'),
        'sourceManifestSHA256': manifest_sha, 'directoryMetadata': str(parents_path),
        'directoryMetadataSHA256': sha256_file(parents_path), 'restorationBudgetBytes': budget,
        'admissionReserveBytes': RESERVE, 'inFlightFloorBytes': 512 * 1024 * 1024,
        'freeAtPreparationBytes': free_bytes(), 'sourceInventorySHA256': INVENTORY_SHA,
        'sourceGuidanceSHA256': GUIDANCE_HASHES,
        'controllerHashes': own_code_hashes(), 'toolHashes': {'tar': sha256_file(TAR), 'rclone': sha256_file(RCLONE)},
        'preservedDescriptors': sorted(item['path'] for item in read_json(INVENTORY)['units'] if item['path'].lower().endswith(PRESERVE_SUFFIXES)),
        'preservedUnqualifiedUnits': PRESERVE_UNITS,
        'metadataContract': ['exact paths', 'file SHA256/bytes', 'symlink literals', 'mode', 'uid/gid', 'mtimeNS', 'flags', 'xattrs', 'extended ACL'],
        'archiveLayout': {'capsule': 'Products/...; extract into newContainer last',
            'productBatch': 'contents of Products; extract into newContainer/Products'},
        'birthtime': 'Recorded as provenance; no birthtime restoration claim. Inode/ctime qualify source stability only.',
        'nativeOrSigningAcceptance': False}
    plan['admittedAtPreparation'] = plan['freeAtPreparationBytes'] >= budget + RESERVE
    sha = save_json(plan_dir / 'PLAN.json', plan)
    print(json.dumps({'plan': str(plan_dir / 'PLAN.json'), 'sha256': sha, 'units': chosen,
        'logicalBytes': plan['logicalBytes'], 'entries': len(frozen), 'restorationBudgetBytes': budget,
        'freeBytes': plan['freeAtPreparationBytes'], 'reserveBytes': RESERVE,
        'admitted': plan['admittedAtPreparation'], 'uploaded': False, 'deleted': False}), flush=True)


def authenticated_absence(output, remote):
    # Successful parent listings establish absence. A failed lookup, including
    # quota/auth failure, is never treated as "not found".
    relative = remote.removeprefix('dev_archive_crypt:')
    parts = relative.split('/')
    if not remote.startswith('dev_archive_crypt:archives/Hanlin/') or any(p in ('', '.', '..') for p in parts):
        raise ValueError('unexpected encrypted archive path')
    parent = 'dev_archive_crypt:'
    for offset, component in enumerate(parts):
        name = 'absence-' + str(offset)
        run(output, name, [str(RCLONE), 'lsjson', parent, '--max-depth', '1'], seconds=55)
        data = (pathlib.Path(output) / (name + '.stdout')).read_bytes()
        if len(data) > 8 * 1024 * 1024:
            raise RuntimeError('unexpectedly large archive parent listing')
        listing = json.loads(data)
        if not isinstance(listing, list):
            raise RuntimeError('archive parent listing is not an authenticated directory listing')
        matches = [item for item in listing if item.get('Name') == component]
        if not matches:
            return {'authenticatedParent': parent, 'absentComponent': component,
                'listingSHA256': hashlib.sha256(data).hexdigest()}
        if len(matches) != 1 or offset == len(parts) - 1 or not matches[0].get('IsDir'):
            raise RuntimeError('archive attempt path already exists or is ambiguous; no overwrite permitted')
        parent = 'dev_archive_crypt:' + '/'.join(parts[:offset + 1])
    raise RuntimeError('archive object is not absent')


def current_manifest(selected, capsule=False):
    reader = DarwinMetadata()
    if capsule:
        return {name: reader.record(SOURCE / name, content=False) for name in selected}
    return manifest(SOURCE, selected, reader)


def qualified_restore(restore, selected, expected, capsule=False):
    restore = pathlib.Path(restore)
    if (restore.resolve() != restore or not str(restore).startswith(str(STATE) + '/plan-')
            or restore.name != 'Products' or restore.parent.name != 'native-restore'
            or {p.name for p in restore.parent.iterdir()} != {'Products'}):
        raise RuntimeError('owned restore path is not the exact independent location')
    if capsule:
        restored = {value: DarwinMetadata().record(restore / value, content=False) for value in selected}
        allowed = set(expected)
    else:
        restored = manifest(restore, selected)
        allowed = {'.'} | set(expected)
        for relative in selected:
            allowed.update(str(p) for p in pathlib.PurePosixPath(relative).parents)
    if set(entries(restore, ['.'])) != allowed:
        raise RuntimeError('restored archive has undeclared paths')
    compare_restored(expected, restored)
    return restored


def archive_and_restore(parent, name, selected, expected, manifest_sha, capsule=False):
    output = pathlib.Path(parent) / name
    output.mkdir()
    budget = restored_budget(expected)
    if free_bytes() < budget + RESERVE:
        raise RuntimeError('whole native restoration cannot fit with the 1GiB reserve')
    remote = 'dev_archive_crypt:archives/Hanlin/149101-closed-simulator-products/' + manifest_sha + '/' + uuid.uuid4().hex + '/' + name + '.tar.gz'
    absence = authenticated_absence(output, remote)
    save_json(output / 'ATTEMPT.json', {'at': now(), 'remote': remote, 'absence': absence,
        'state': 'UNPUBLISHED_FRESH_OBJECT', 'sourceManifestSHA256': manifest_sha})
    names = output / 'paths.nul'
    archive_names = [(SOURCE.name + ('/' + value if value != '.' else '')) if capsule else value for value in selected]
    names.write_bytes(b'\0'.join(os.fsencode(value) for value in archive_names) + b'\0')
    producer = [str(TAR), '--format', 'pax', '--mac-metadata', '--fflags', '--xattrs', '--acls',
        '--options', 'compression-level=1', '-czf', '-', '-C', str(SOURCE.parent if capsule else SOURCE), '--null', '-T', str(names)]
    if capsule:
        producer.insert(1, '--no-recursion')
    uploaded = stream(output, 'UPLOAD', producer, [str(RCLONE), 'rcat', remote,
        '--transfers', '1', '--checkers', '1', '--retries', '1', '--low-level-retries', '3',
        '--contimeout', '20s', '--timeout', '45s'])
    readback = stream(output, 'READBACK', [str(RCLONE), 'cat', remote])
    if uploaded != readback:
        raise RuntimeError('complete encrypted archive readback differs')
    if current_manifest(selected, capsule) != expected:
        raise RuntimeError('original content or identity changed during archival')
    if free_bytes() < budget + RESERVE:
        raise RuntimeError('whole native restoration no longer fits with the 1GiB reserve')
    container = output / 'native-restore'
    container.mkdir(mode=0o700)
    restore = container / SOURCE.name
    if not capsule:
        restore.mkdir(mode=0o700)
    restored_stream = stream(output, 'RESTORE', [str(RCLONE), 'cat', remote],
        [str(TAR), '--mac-metadata', '--fflags', '--xattrs', '--acls', '-xpf', '-', '-C', str(container if capsule else restore)])
    if restored_stream != uploaded:
        raise RuntimeError('native restoration consumed different archive bytes')
    restored = qualified_restore(restore, selected, expected, capsule)
    if current_manifest(selected, capsule) != expected:
        raise RuntimeError('original changed before completed restore qualification')
    receipt = {'schemaVersion': 1, 'at': now(), 'status': 'VERIFIED_FULL_NATIVE_RESTORE',
        'remote': remote, 'archive': uploaded, 'units': selected, 'sourceManifestSHA256': manifest_sha,
        'restore': str(restore), 'restoreManifest': restored, 'capsuleOnly': capsule,
        'extractIntoRelativeToNewContainer': '.' if capsule else 'Products',
        'metadataContract': ['file bytes/SHA', 'paths', 'link literals', 'mode', 'uid/gid', 'mtimeNS', 'flags', 'xattrs', 'ACL'],
        'originalDeleted': False, 'nativeOrSigningAcceptance': False}
    save_json(output / 'VERIFIED.json', receipt)
    return receipt


def execute(plan_path, expected_sha):
    plan_path = pathlib.Path(plan_path).resolve()
    if not str(plan_path).startswith(str(STATE) + '/plan-') or sha256_file(plan_path) != expected_sha:
        raise RuntimeError('exact reviewed plan path/hash required')
    plan = read_json(plan_path)
    if plan['source'] != str(SOURCE) or plan['controllerHashes'] != own_code_hashes():
        raise RuntimeError('reviewed source/controller differs')
    if plan['toolHashes'] != {'tar': sha256_file(TAR), 'rclone': sha256_file(RCLONE)}:
        raise RuntimeError('reviewed native tool bytes changed')
    if sha256_file(plan['sourceManifest']) != plan['sourceManifestSHA256']:
        raise RuntimeError('reviewed source manifest differs')
    expected = read_json(plan['sourceManifest'])
    ownership(plan['units'], open_files=True)
    if current_manifest(plan['units']) != expected:
        raise RuntimeError('prepared original is no longer unchanged')
    attempt = plan_path.parent / ('attempt-' + uuid.uuid4().hex)
    attempt.mkdir()
    record = {'schemaVersion': 1, 'at': now(), 'plan': str(plan_path), 'planSHA256': expected_sha,
        'state': 'RUNNING', 'originalDeletions': [], 'nativeOrSigningAcceptance': False}
    save_json(attempt / 'RUNNING.json', record)
    try:
        current = index()
        if current['capsule'] is None:
            if sha256_file(plan['directoryMetadata']) != plan['directoryMetadataSHA256']:
                raise RuntimeError('original parent metadata changed')
            parents = read_json(plan['directoryMetadata'])
            if current_manifest(PARENTS, True) != parents:
                raise RuntimeError('original parent directories changed before their capsule')
            capsule = archive_and_restore(attempt, 'directory-metadata', PARENTS, parents,
                plan['directoryMetadataSHA256'], capsule=True)
            with maintenance_locks():
                # Native capsule restoration contains only these four owned directories.
                restored = pathlib.Path(capsule['restore'])
                qualified_restore(restored, PARENTS, parents, True)
                unopened(restored)
                current['capsule'] = {k: capsule[k] for k in ('remote', 'archive', 'sourceManifestSHA256', 'extractIntoRelativeToNewContainer')}
                current['capsule']['receipt'] = str(attempt / 'directory-metadata/VERIFIED.json')
                update_index(current)
                shutil.rmtree(restored)
                restored.parent.rmdir()
        verified = archive_and_restore(attempt, 'products', plan['units'], expected, plan['sourceManifestSHA256'])
        with maintenance_locks():
            ownership(plan['units'], open_files=True)
            if current_manifest(plan['units']) != expected:
                raise RuntimeError('original changed before retirement')
            restore = pathlib.Path(verified['restore'])
            qualified_restore(restore, plan['units'], expected)
            unopened(restore)
            current = index()
            pending = {'status': 'VERIFIED_STILL_LOCAL', 'units': plan['units'], 'remote': verified['remote'],
                'archive': verified['archive'], 'sourceManifest': plan['sourceManifest'],
                'sourceManifestSHA256': plan['sourceManifestSHA256'], 'receipt': str(attempt / 'products/VERIFIED.json')}
            pending['extractIntoRelativeToNewContainer'] = 'Products'
            current['batches'].append(pending)
            update_index(current)  # Durable recovery pointer precedes every source unlink.
            record['freeBeforeRetirementBytes'] = free_bytes()
            for value in plan['units']:
                path = SOURCE / value
                unit_records = {name: item for name, item in expected.items()
                    if name == value or name.startswith(value + '/')}
                if entries(SOURCE, [value]) != {name: item['identity'] for name, item in unit_records.items()}:
                    raise RuntimeError('a whole source unit changed immediately before unlink')
                record['deleteIntent'] = {'unit': value, 'expectedEntries': sorted(unit_records),
                    'state': 'DURABLE_INTENT_BEFORE_ANY_UNLINK', 'at': now()}
                save_json(attempt / 'PROGRESS.json', record, replace=(attempt / 'PROGRESS.json').exists())
                pending['deleteIntent'] = record['deleteIntent']
                update_index(current)
                before = free_bytes()
                removed = retire_frozen_entries(SOURCE, unit_records, read_json(plan['directoryMetadata']))
                record['originalDeletions'].append({'path': str(path), 'absent': not os.path.lexists(path),
                    'removedFrozenEntries': removed, 'observedFreeBytesChange': free_bytes() - before})
                record.pop('deleteIntent', None)
                save_json(attempt / 'PROGRESS.json', record, replace=(attempt / 'PROGRESS.json').exists())
                pending.pop('deleteIntent', None)
                pending['retiredUnits'] = [item['path'] for item in record['originalDeletions']]
                update_index(current)
            record['freeAfterOriginalRetirementBytes'] = free_bytes()
            unopened(restore)
            qualified_restore(restore, plan['units'], expected)
            shutil.rmtree(restore)
            restore.parent.rmdir()
            record['freeAfterOwnedRestoreCleanupBytes'] = free_bytes()
            pending['status'] = 'RETIRED'
            pending['retirementReceipt'] = str(attempt / 'RESULT.json')
            update_index(current)
        record['state'] = 'VERIFIED_BATCH_RETIRED'
    except BaseException as error:
        record['state'] = 'FAILED_OR_PARTIAL_PRESERVE_REMAINING_SOURCE'
        record['error'] = {'type': type(error).__name__, 'message': str(error)}
        raise
    finally:
        record['absenceReconciliation'] = {value: {
            'unitAbsent': not os.path.lexists(SOURCE / value),
            'expectedEntriesAbsent': [name for name in expected if (name == value or name.startswith(value + '/'))
                and not os.path.lexists(SOURCE / name)],
            'expectedEntriesPresent': [name for name in expected if (name == value or name.startswith(value + '/'))
                and os.path.lexists(SOURCE / name)]} for value in plan['units']}
        record['finishedAt'] = now()
        record['freeBytes'] = free_bytes()
        sha = save_json(attempt / 'RESULT.json', record)
        print(json.dumps({'result': str(attempt / 'RESULT.json'), 'sha256': sha, 'state': record['state'],
            'originalRemoved': len(record['originalDeletions']), 'freeBytes': record['freeBytes']}), flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='command', required=True)
    preparation = commands.add_parser('prepare')
    preparation.add_argument('--maximum-logical-bytes', type=int)
    command = commands.add_parser('execute')
    command.add_argument('--plan', required=True)
    command.add_argument('--plan-sha256', required=True)
    args = parser.parse_args()
    if args.command == 'prepare':
        prepare(args.maximum_logical_bytes)
    else:
        with (STATE / 'stream-owner.lock').open('a') as owner:
            fcntl.flock(owner, fcntl.LOCK_EX | fcntl.LOCK_NB)
            execute(args.plan, args.plan_sha256)
