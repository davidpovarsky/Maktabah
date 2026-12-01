"""Replay only the exact known scope01 object; no PUT or capsule creation path."""
import fcntl
import hashlib
import json
import os
import pathlib
import shutil
import stat
import sys
import uuid

sys.dont_write_bytecode = True
REPLAY_CODE = pathlib.Path(__file__).resolve().parent
STATE_PATH = pathlib.Path('/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130/legacy-products-01-controller-20261130')
ORIGINAL_CODE = STATE_PATH / 'code-gc-durable-895164a2'
PLAN_PATH = STATE_PATH / 'plan-gc-durable-8956e39e698a4c6785f146f2fdf3c113/PLAN.json'
PLAN_SHA = 'eb03a9e0e75602c03d953605da9dc63e34f302c6e566071c7a81e47d268b857e'
FAILED_ATTEMPT = PLAN_PATH.parent / 'attempt-0370e1ddc0e54fbabb03ddcf7b191ccd'
PRIOR_OUTPUT = FAILED_ATTEMPT / 'products'
PROOF_ROOT = STATE_PATH.parent / 'gc-native-transport-20261130'
REMOTE = 'dev_archive_crypt:archives/Maktabah-Otzaria/closed-products/legacy-products-01/95b2475b9b593ee8a7641bc766f092b59c358e008146dfb59d82f76f2e0cdc96/b66349ddb4504ba0973ecdc9f3238f4f/products.tar.gz'
ARCHIVE = {'bytes':466882560, 'sha256':'52ff8826667a2d03dae9776051d1363b9cb2543dc8d05d9d15ab6c08c7ed9dfa'}
FAILURE_SHA = 'b698a5071464c2d4d1038cedb40d34a6004c58ff2d6c5ae4ef624472ebdc84b1'
PINS = {
 'controller.py':'895164a2f577af636d36a290a717e912f5da9bb965139ecd8c7a42b90bb5fcd0',
 'gc_archive_transport.py':'4f8b1a8e275681424c2fde00a57a7b8287aa2f19622f934c7568b3ea1015c586',
 'gc_cipher_durability.py':'cc07744de64dc2d97b39485e63316c96ab6297fe22f84d701a97c9199f4c237b',
 'native_metadata.py':'4560cb655f892cae8327f60f6e5e01f7f32ec340b7c3f79d00fa305d7a68f3d4',
 'stream_control.py':'3b809d6a568fb513fbe20f056b98eda79a0f39a66522a970c851d009a0b3ace5',
}
PROOF_SHA = 'a64cd5c6b0dafcfa37220ffeffa43da54af5af668f3615806031f8b5aa22423a'
DURABILITY_SHA = '4a5e04abf948fc907527e3e1d7b70972db9ac1b42e25455e43779670f3de04ae'
INDEX_SHA = 'f05fb9ef72096c6b8ae7e90b6dfae96c65b87543cc6fc7ea20ea4b785b3058b9'
POINTER_SHA = '8842310ab1cb6d4ec33e135ecf773c3bd87d3308ca675013c34bf4c99ef5129b'
REUSED = {
 'UPLOAD.json':'60e3c5a43b286974db9f4a16c56efb9e45d651e8d16b7857452a608c9e9e420d',
 'READBACK.json':'0fe7263d3da7cedb3e8dc5d8d6557290e3aff597db5eea02a141c09571278fb0',
 'CIPHER_MAP.json':'be258d271fd371dfd7afbd5004de33c41cc1f80780b37fbb56c1227d22996caa',
 'CIPHER_MAP.stdout':'db628672a1fdb773ca6151eac1995ebf770c7e14a1675dc8867b810ccd8eaa9f',
 'CIPHER_UNMAP.json':'b62ed6949e3d4d933b449104654f2eebd40d0b96a25b7d65006efc698fa547b9',
 'CIPHER_UNMAP.stdout':'3ba6092a6d80bfaf846d40d20e229c2b4ed69fd06016297c222489a40d468e10',
 'CIPHER_OBSERVE.json':'9b1edb8a2ca588cb103b874a97eacecff82de351dc9883ea06bd151226ad87ef',
 'CIPHER_OBSERVE.stdout':'5fe5bd475d80be2cf80ee74227530d7dc2af5f9e7cccd3bc91bf50d9ccc68360',
 'CIPHER_OBSERVATION.json':'71e0308d878ddb1380d3d3a6076b71bf6f2f2cb2ffecab7e371eaab405e6a8ce',
}
REPLAY_PLAN = None
REPLAY_PLAN_SHA = None
REPLAY_ADMISSION = None


def need(value, message):
    if not value:
        raise RuntimeError(message)


def immutable(s):
    return (s.st_dev, s.st_ino, s.st_mode, s.st_uid, s.st_gid,
            s.st_nlink, s.st_size, s.st_mtime_ns, s.st_ctime_ns)


def exact_bytes(path, digest, maximum=65536):
    path = pathlib.Path(path)
    need(path.resolve(strict=True) == path, 'Pinned record path differs')
    before = path.stat()
    need(stat.S_ISREG(before.st_mode) and before.st_uid == 501 and before.st_nlink == 1
         and before.st_size <= maximum, 'Pinned record owner/type/bound differs')
    with path.open('rb') as handle:
        need(immutable(os.fstat(handle.fileno())) == immutable(before), 'Pinned record changed before read')
        raw = handle.read(maximum + 1)
        need(immutable(os.fstat(handle.fileno())) == immutable(before), 'Pinned record changed during read')
    need(immutable(path.stat()) == immutable(before) and len(raw) <= maximum
         and hashlib.sha256(raw).hexdigest() == digest, 'Pinned bytes changed')
    return raw


def exact_record(path, digest, maximum=65536):
    return json.loads(exact_bytes(path, digest, maximum))


def replay_binding():
    return {'schema':'otzaria.existing-products-restore-replay/1',
            'reviewedPlan':{'path':str(REPLAY_PLAN), 'sha256':REPLAY_PLAN_SHA},
            'sourceHashes':REPLAY_ADMISSION['replaySourceHashes'],
            'preservedFailure':{'path':str(FAILED_ATTEMPT / 'RESULT.json'), 'sha256':FAILURE_SHA},
            'existingRemote':REMOTE, 'archive':ARCHIVE, 'newUploads':0,
            'unchangedOriginalPlan':{'path':str(PLAN_PATH), 'sha256':PLAN_SHA}}


def require_initial_index():
    current = exact_record(STATE_PATH / 'INDEX.json', INDEX_SHA)
    pointer = exact_record(SOURCE.parent / 'Products.archive-index.json', POINTER_SHA)
    need(current['source'] == str(SOURCE) and current['capsule'] is not None
         and current['batches'] == [] and pointer['recovery'] == current
         and pointer['indexSHA256'] == INDEX_SHA, 'The adopted capsule-only index changed')
    transport.check_index(current)
    durability.check_index(current)
    return current


def admit_existing_object():
    failure = exact_record(FAILED_ATTEMPT / 'RESULT.json', FAILURE_SHA, 400000)
    need(failure['state'] == 'FAILED_OR_PARTIAL_PRESERVE_REMAINING_SOURCE'
         and failure['originalDeletions'] == [] and failure['allocationWindowHandbackAllowed'] is True
         and failure['plan'] == str(PLAN_PATH) and failure['planSHA256'] == PLAN_SHA,
         'Prior restore failure is not the exact settled zero-retirement attempt')
    old_restore = exact_record(PRIOR_OUTPUT / 'RESTORE.json',
        '25d88853e82c1354272e7f2678cce4802960398d20aef5ba780b24df7e6c16f7')
    need(old_restore['state'] == 'FAILED' and old_restore['exitCodes'] == [0,0]
         and old_restore['pump']['error']['type'] == 'BrokenPipeError'
         and old_restore['producer'] == [str(RCLONE),'cat',REMOTE],
         'This replay is only for the recorded extractor EOF pipe failure')
    for name, digest in REUSED.items():
        exact_bytes(PRIOR_OUTPUT / name, digest)
    for name in ('UPLOAD.json','READBACK.json'):
        record = exact_record(PRIOR_OUTPUT / name, REUSED[name])
        need(record['state'] == 'PASS' and record['eof'] is True
             and {k:record[k] for k in ('bytes','sha256')} == ARCHIVE
             and all(v == 0 for v in record['exitCodes']), 'Complete original object proof differs')
        need((record['consumer'][:3] == [str(RCLONE),'rcat',REMOTE]) if name == 'UPLOAD.json'
             else record['producer'] == [str(RCLONE),'cat',REMOTE], 'Original object command differs')
    settled = durability.execution_settlement(FAILED_ATTEMPT)
    need(settled == failure['executionSettlement'] and settled['allocationWindowHandbackAllowed'] is True,
         'Original local/remote work no longer has exact settled custody')
    require_initial_index()
    return settled


def cleanup_failed_restore(attempt, selected, expected):
    # This is reproducible failed scratch, never original Products retirement.
    root = PRIOR_OUTPUT / 'native-restore' / 'Products'
    container = root.parent
    need(root.resolve(strict=True) == root and container.resolve(strict=True) == container,
         'Failed scratch path changed')
    for path, inode in ((container,94491008),(root,94491009)):
        value = path.lstat()
        need(stat.S_ISDIR(value.st_mode) and value.st_dev == 16777232
             and value.st_ino == inode and value.st_uid == 501 and value.st_gid == 20
             and value.st_mode == 16832, 'The exact owned failed scratch was replaced')
    need({p.name for p in container.iterdir()} == {'Products'}, 'Failed restore container has new contents')
    unopened(root)
    reader = DarwinMetadata()
    frozen = manifest(root, ['.'], reader)
    allowed = {'.'} | set(expected)
    for relative in selected:
        allowed.update(str(p) for p in pathlib.PurePosixPath(relative).parents)
    need(set(frozen).issubset(allowed) and '.' in frozen
         and all(item['identity']['device'] == 16777232 and item['identity']['uid'] == 501
                 for item in frozen.values()), 'Failed scratch has unowned or undeclared entries')
    snapshot = attempt / 'FAILED_RESTORE_MANIFEST.json'
    snapshot_sha = save_json(snapshot, frozen)
    before = free_bytes()
    intent = {'schema':'otzaria.reconstructible-failed-restore-cleanup/1',
        'state':'DURABLE_SCRATCH_CLEANUP_INTENT', 'root':str(root),
        'failure':{'path':str(FAILED_ATTEMPT / 'RESULT.json'),'sha256':FAILURE_SHA},
        'existingArchive':ARCHIVE, 'manifest':{'path':str(snapshot),'sha256':snapshot_sha},
        'rootIdentity':frozen['.']['identity'], 'originalProductsRemoved':0,
        'reason':'Reproducible failed extraction only; complete known object retained',
        'freeBeforeBytes':before, 'at':now()}
    save_json(attempt / 'FAILED_RESTORE_CLEANUP_INTENT.json', intent)
    unopened(root)
    need(entries(root,['.']) == {k:v['identity'] for k,v in frozen.items()},
         'Owned failed scratch changed before cleanup')
    removed = retire_frozen_entries(root, {k:v for k,v in frozen.items() if k != '.'},
                                    {'.':frozen['.']})
    # The last two empty directories remain anchored to their observed parents.
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    parent_fd = os.open(PRIOR_OUTPUT, flags)
    container_fd = None
    try:
        container_fd = os.open('native-restore', flags, dir_fd=parent_fd)
        need(os.fstat(container_fd).st_ino == 94491008 and os.fstat(container_fd).st_dev == 16777232,
             'Failed restore container identity changed')
        value = os.stat('Products',dir_fd=container_fd,follow_symlinks=False)
        need(value.st_ino == 94491009 and value.st_dev == 16777232 and stat.S_ISDIR(value.st_mode),
             'Failed restore root identity changed')
        os.rmdir('Products', dir_fd=container_fd)
        os.fsync(container_fd)
        value = os.stat('native-restore',dir_fd=parent_fd,follow_symlinks=False)
        need(value.st_ino == 94491008 and value.st_dev == 16777232, 'Failed container name changed')
        os.rmdir('native-restore', dir_fd=parent_fd)
        os.fsync(parent_fd)
    finally:
        if container_fd is not None:
            os.close(container_fd)
        os.close(parent_fd)
    save_json(attempt / 'FAILED_RESTORE_CLEANUP.json', {
        **intent, 'state':'EXACT_FAILED_SCRATCH_REMOVED', 'finishedAt':now(),
        'removedEntries':removed+2, 'originalProductsRemoved':0,
        'freeAfterBytes':free_bytes(), 'observedFreeBytesChange':free_bytes()-before})


def restore_existing(parent, name, selected, expected, manifest_sha):
    need(name == 'products' and selected == ['Debug-iphonesimulator']
         and manifest_sha == '95b2475b9b593ee8a7641bc766f092b59c358e008146dfb59d82f76f2e0cdc96',
         'Only the exact failed Products object can be replayed')
    output = pathlib.Path(parent) / name
    output.mkdir(mode=0o700)
    binding = transport.current_binding()
    with maintenance_locks():
        admit_existing_object()
        ownership(selected,open_files=True)
        need(current_manifest(selected) == expected, 'Original source changed before replay')
        need(free_bytes() >= 2*1024**3 + 16*1024**2, 'Replay metadata and owned scratch admission does not fit')
        cleanup_failed_restore(pathlib.Path(parent), selected, expected)
    # Copy retained proof bytes with their original timestamps/PIDs in the JSON.
    # REUSED_PROOFS binds origin; these are not new upload/readback executions.
    reused = []
    for filename, digest in REUSED.items():
        raw = exact_bytes(PRIOR_OUTPUT / filename,digest)
        with (output / filename).open('xb') as handle:
            handle.write(raw); handle.flush(); os.fsync(handle.fileno())
        reused.append({'name':filename,'source':str(PRIOR_OUTPUT / filename),'sha256':digest})
    save_json(output / 'REUSED_PROOFS.json', {'at':now(),'records':reused,'newUploads':0,
        'newFullReadbackCommands':0,'existingObjectReplay':replay_binding()})
    transport.remote_identity(output)
    need(current_manifest(selected) == expected, 'Original source changed during replay admission')
    budget = restored_budget(expected)
    need(free_bytes() >= budget + RESERVE, 'Whole fresh native restore does not fit original reserve')
    container = output / 'native-restore'
    container.mkdir(mode=0o700)
    restore = container / SOURCE.name
    restore.mkdir(mode=0o700)
    observed = restore_stream(output,'RESTORE',[str(RCLONE),'cat',REMOTE],
        [str(TAR),'--mac-metadata','--fflags','--xattrs','--acls','-xpf','-','-C',str(restore)],
        ARCHIVE)
    need(observed == ARCHIVE, 'Complete replay input differs from original verified archive')
    restored = qualified_restore(restore,selected,expected)
    need(current_manifest(selected) == expected, 'Original changed before native replay verification')
    cipher = durability.finalize(output,
        {'path':str(output/'CIPHER_OBSERVATION.json'),'sha256':REUSED['CIPHER_OBSERVATION.json']},
        REMOTE,ARCHIVE)
    receipt = {'schemaVersion':1,'at':now(),'status':'VERIFIED_FULL_NATIVE_RESTORE',
        'remote':REMOTE,'archive':ARCHIVE,'units':selected,'sourceManifestSHA256':manifest_sha,
        'transport':binding,'ciphertextDurability':cipher,
        'ciphertextDurabilityPolicy':durability.current_binding(),
        'restore':str(restore),'restoreManifest':restored,'capsuleOnly':False,
        'extractIntoRelativeToNewContainer':'Products',
        'metadataContract':['file bytes/SHA','paths','link literals','mode','uid/gid','mtimeNS','flags','xattrs','ACL'],
        'originalDeleted':False,'nativeOrSigningAcceptance':False,
        'existingObjectReplay':replay_binding()}
    save_json(output/'VERIFIED.json',receipt)
    return receipt

def replay_execute(plan_path, expected_sha):
    plan_path = pathlib.Path(plan_path).resolve()
    if not str(plan_path).startswith(str(STATE) + '/plan-') or sha256_file(plan_path) != expected_sha:
        raise RuntimeError('exact reviewed plan path/hash required')
    plan = read_json(plan_path)
    durability.validate_plan(plan, STATE, own_code_hashes())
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
        'state': 'RUNNING', 'originalDeletions': [], 'nativeOrSigningAcceptance': False,
        'transport': transport.current_binding(),
        'ciphertextDurabilityPolicy': durability.current_binding(),
        'allocationWindowHandbackAllowed': False, 'existingObjectReplay': replay_binding()}
    save_json(attempt / 'RUNNING.json', record)
    try:
        current = index()
        transport.check_index(current)
        durability.check_index(current)
        current['transport'] = transport.current_binding()
        current['ciphertextDurabilityPolicy'] = durability.current_binding()
        require_initial_index()
        verified = restore_existing(attempt, 'products', plan['units'], expected, plan['sourceManifestSHA256'])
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
            pending['transport'] = transport.current_binding()
            pending['ciphertextDurability'] = verified['ciphertextDurability']
            pending['ciphertextDurabilityPolicy'] = durability.current_binding()
            pending['existingObjectReplay'] = replay_binding()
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
        try:
            record['executionSettlement'] = durability.execution_settlement(attempt)
            record['allocationWindowHandbackAllowed'] = record['executionSettlement']['allocationWindowHandbackAllowed']
        except BaseException as error:
            record['allocationWindowHandbackAllowed'] = False
            record['settlementObservationError'] = {'type': type(error).__name__, 'message': 'Exact local/remote settlement remains unqualified'}
        record['finishedAt'] = now()
        record['freeBytes'] = free_bytes()
        sha = save_json(attempt / 'RESULT.json', record)
        print(json.dumps({'result': str(attempt / 'RESULT.json'), 'sha256': sha, 'state': record['state'],
            'originalRemoved': len(record['originalDeletions']), 'freeBytes': record['freeBytes'],
            'allocationWindowHandbackAllowed': record['allocationWindowHandbackAllowed']}), flush=True)

def main(reviewed_plan_path, reviewed_plan_sha):
    global REPLAY_PLAN, REPLAY_PLAN_SHA, REPLAY_ADMISSION, restore_stream
    need(os.getuid() == 501 and REPLAY_CODE.resolve(strict=True) == REPLAY_CODE
         and REPLAY_CODE.parent == STATE_PATH and REPLAY_CODE.name.startswith('code-restore-replay-'),
         'Exact versioned scope01 replay code required')
    REPLAY_PLAN = pathlib.Path(reviewed_plan_path)
    REPLAY_PLAN_SHA = reviewed_plan_sha
    need(REPLAY_PLAN == REPLAY_CODE / 'REPLAY_PLAN.json', 'Only the staged reviewed replay plan is accepted')
    REPLAY_ADMISSION = exact_record(REPLAY_PLAN,reviewed_plan_sha)
    need(REPLAY_ADMISSION['schema'] == 'otzaria.exact-scope01-restore-replay-plan/1'
         and REPLAY_ADMISSION['originalPlan'] == {'path':str(PLAN_PATH),'sha256':PLAN_SHA}
         and REPLAY_ADMISSION['failedAttempt'] == {'path':str(FAILED_ATTEMPT/'RESULT.json'),'sha256':FAILURE_SHA}
         and REPLAY_ADMISSION['remote'] == REMOTE and REPLAY_ADMISSION['archive'] == ARCHIVE
         and REPLAY_ADMISSION['reusedProofHashes'] == REUSED
         and REPLAY_ADMISSION['originalCodeHashes'] == PINS,
         'Replay plan differs from the exact existing object')
    need(set(REPLAY_ADMISSION['replaySourceHashes']) == {'replay_existing_products.py','restore_stream.py'},
         'Exactly the two reviewed replay sources are required')
    for name,digest in REPLAY_ADMISSION['replaySourceHashes'].items():
        exact_bytes(REPLAY_CODE/name,digest)
    need(ORIGINAL_CODE.resolve(strict=True) == ORIGINAL_CODE, 'Original code owner changed')
    for name,digest in PINS.items():
        exact_bytes(ORIGINAL_CODE/name,digest)
    sys.path.insert(0,str(ORIGINAL_CODE))
    import controller as owner
    import importlib.util
    spec = importlib.util.spec_from_file_location('scope01_exact_restore_stream',REPLAY_CODE/'restore_stream.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    restore_stream = module.restore_stream
    # Use the unchanged actual owner functions; only restoration and its recorded
    # replay admission differ. The final retirement block below is byte-identical.
    names = ('STATE','SOURCE','TAR','RCLONE','RESERVE','PARENTS','DarwinMetadata',
        'read_json','own_code_hashes','index','update_index','maintenance_locks',
        'ownership','unopened','current_manifest','qualified_restore','manifest',
        'entries','identity','retire_frozen_entries','restored_budget','sha256_file',
        'free_bytes','now','save_json','transport','durability')
    for name in names:
        globals()[name] = getattr(owner,name)
    need(owner.own_code_hashes() == PINS and owner.STATE == STATE_PATH, 'Original owner import differs')
    exact_record(PLAN_PATH,PLAN_SHA)
    owner.transport.install(PROOF_ROOT/'readback-4f8b1a8e/RESULT.json',PROOF_SHA,owner.RCLONE)
    owner.durability.install(PROOF_ROOT/'durability-cc07744d/RESULT.json',DURABILITY_SHA)
    with (STATE_PATH/'stream-owner.lock').open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        replay_execute(PLAN_PATH,PLAN_SHA)


if __name__ == '__main__':
    need(len(sys.argv) == 3, 'Exact reviewed replay plan path and SHA256 required')
    main(sys.argv[1],sys.argv[2])
