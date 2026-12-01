"""Adopt only the exact completed scope01 metadata capsule; no archive I/O or deletion."""
import fcntl
import hashlib
import json
import os
import pathlib
import stat
import sys

sys.dont_write_bytecode = True
CODE = pathlib.Path(__file__).resolve().parent
STATE = pathlib.Path('/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130/legacy-products-01-controller-20261130')
OLD_PLAN = STATE / 'plan-gc-durable-9ba7ea734c244249bfa56cdbef415dc7/PLAN.json'
OLD_ATTEMPT = OLD_PLAN.parent / 'attempt-e36ac4f7bd1e4c058dfeb182203635a7'
CAPSULE = OLD_ATTEMPT / 'directory-metadata'
PROOF_ROOT = STATE.parent / 'gc-native-transport-20261130'
NEW_PLAN_SHA = 'eb03a9e0e75602c03d953605da9dc63e34f302c6e566071c7a81e47d268b857e'
PINS = {
    'controller.py': '895164a2f577af636d36a290a717e912f5da9bb965139ecd8c7a42b90bb5fcd0',
    'gc_archive_transport.py': '4f8b1a8e275681424c2fde00a57a7b8287aa2f19622f934c7568b3ea1015c586',
    'gc_cipher_durability.py': 'cc07744de64dc2d97b39485e63316c96ab6297fe22f84d701a97c9199f4c237b',
    'native_metadata.py': '4560cb655f892cae8327f60f6e5e01f7f32ec340b7c3f79d00fa305d7a68f3d4',
    'stream_control.py': '3b809d6a568fb513fbe20f056b98eda79a0f39a66522a970c851d009a0b3ace5',
}
PROOF_SHA = 'a64cd5c6b0dafcfa37220ffeffa43da54af5af668f3615806031f8b5aa22423a'
DURABILITY_SHA = '4a5e04abf948fc907527e3e1d7b70972db9ac1b42e25455e43779670f3de04ae'
VERIFIED_SHA = '3d8e3918d18d77263e3b4aa0dd9e203c700befc70d5bbfbcd7fbc489a8e3e811'
CIPHER_SHA = '59dc2fe8db7a60cac73da4864ea43ff29ffd18c260362a440da69e25096140a3'
FAILURE_SHA = '990f1be6c8b82c5dd41aa210cdebe6bf802db11805c01cfc807b28bedfe428ee'
PARENT_SHA = 'c6c9c99b80bbaf293cb79e1bd6ad3a9f063c48e21107e4efa255332d1dfae0ae'
OLD_PLAN_SHA = '1a263907ebe5db680b12b0c8cb577035e6b7f4f89dd741406d159a81928a8201'
REMOTE = ('dev_archive_crypt:archives/Maktabah-Otzaria/closed-products/legacy-products-01/'
          + PARENT_SHA + '/ab2587b9e1aa46e88e38721d1b282eae/directory-metadata.tar.gz')
ARCHIVE = {'bytes': 10240, 'sha256': '176f48ca7957c6e0538dfb0a88b116142d286d843bbdf22b2432ea029a9c6896'}


def need(condition, message):
    if not condition:
        raise RuntimeError(message)


def exact_record(path, expected_sha, maximum=65536):
    path = pathlib.Path(path)
    need(path.resolve(strict=True) == path, 'Pinned record has a linked or absent path')
    before = path.stat()
    immutable = lambda s: (s.st_dev, s.st_ino, s.st_mode, s.st_uid, s.st_gid,
                           s.st_nlink, s.st_size, s.st_mtime_ns, s.st_ctime_ns)
    need(stat.S_ISREG(before.st_mode) and before.st_uid == 501 and before.st_nlink == 1
         and before.st_size <= maximum, 'Pinned record type, owner or size differs')
    with path.open('rb') as handle:
        need(immutable(os.fstat(handle.fileno())) == immutable(before), 'Pinned record changed before read')
        raw = handle.read(maximum + 1)
        need(immutable(os.fstat(handle.fileno())) == immutable(before), 'Pinned record changed during read')
    need(immutable(path.stat()) == immutable(before) and len(raw) <= maximum
         and hashlib.sha256(raw).hexdigest() == expected_sha, 'Pinned record bytes differ')
    return json.loads(raw)


def main(plan_argument):
    need(CODE == STATE / 'code-gc-durable-895164a2'
         and CODE.resolve(strict=True) == CODE, 'Exact corrected code owner is required')
    for name, expected in PINS.items():
        path = CODE / name
        need(path.resolve(strict=True) == path
             and hashlib.sha256(path.read_bytes()).hexdigest() == expected, 'Pinned code differs')
    sys.path.insert(0, str(CODE))
    import controller as owner
    need(owner.STATE == STATE and owner.own_code_hashes() == PINS, 'Original controller binding differs')
    plan_path = pathlib.Path(plan_argument)
    need(plan_path.name == 'PLAN.json' and plan_path.parent.parent == STATE
         and plan_path.parent.name.startswith('plan-gc-durable-')
         and plan_path != OLD_PLAN, 'Exact new plan owner is required')
    plan = exact_record(plan_path, NEW_PLAN_SHA)
    original_derived = exact_record(OLD_PLAN, OLD_PLAN_SHA)
    expected_plan = dict(original_derived)
    expected_plan['controllerHashes'] = PINS
    need(plan == expected_plan, 'Only the reviewed controller hash may differ from the failed plan')
    destination = plan_path.parent / 'capsule-adoption'
    need(not os.path.lexists(destination), 'A previous adoption attempt must be preserved')
    result = {
        'schema': 'otzaria.exact-completed-capsule-adoption/1', 'state': 'RUNNING',
        'at': owner.now(), 'plan': str(plan_path), 'planSHA256': NEW_PLAN_SHA,
        'preservedFailure': {'path': str(OLD_ATTEMPT / 'RESULT.json'), 'sha256': FAILURE_SHA},
        'preservedVerifiedCapsule': {'path': str(CAPSULE / 'VERIFIED.json'), 'sha256': VERIFIED_SHA},
        'uploads': 0, 'remoteCommands': 0, 'originalRemoved': 0,
        'retainedRestoreRemoved': False, 'nativeOrSigningAcceptance': False,
        'allocationWindowHandbackAllowed': False,
    }
    error = None
    wrote_attempt = False
    prior_remote_unknown = False
    step = 'acquire original locks'
    try:
        with (STATE / 'stream-owner.lock').open('a') as handle:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            with owner.maintenance_locks():
                need(owner.free_bytes() >= 2 * 1024**3 + 1024**2,
                     'Metadata-only one MiB plus two GiB admission is unavailable')
                destination.mkdir(mode=0o700)
                wrote_attempt = True
                owner.save_json(destination / 'RUNNING.json', result)
                step = 'install exact existing bindings'
                owner.transport.install(PROOF_ROOT / 'readback-4f8b1a8e/RESULT.json', PROOF_SHA, owner.RCLONE)
                owner.durability.install(PROOF_ROOT / 'durability-cc07744d/RESULT.json', DURABILITY_SHA)
                owner.durability.validate_plan(plan, STATE, owner.own_code_hashes())
                need(plan['toolHashes'] == {'tar': owner.sha256_file(owner.TAR),
                                          'rclone': owner.sha256_file(owner.RCLONE)}, 'Original tools changed')
                transport = owner.transport.current_binding()
                durability = owner.durability.current_binding()
                pointer = owner.SOURCE.parent / 'Products.archive-index.json'
                need(not os.path.lexists(STATE / 'INDEX.json') and not os.path.lexists(pointer),
                     'Existing index or pointer requires separate recovery review')
                step = 'bind completed capsule and exact failure'
                failure = exact_record(OLD_ATTEMPT / 'RESULT.json', FAILURE_SHA, 300000)
                need(failure['state'] == 'FAILED_OR_PARTIAL_PRESERVE_REMAINING_SOURCE'
                     and failure['error'] == {'type': 'RuntimeError',
                        'message': 'Existing archived objects have no matching explicit transport'}
                     and failure['originalDeletions'] == []
                     and failure['plan'] == str(OLD_PLAN) and failure['planSHA256'] == OLD_PLAN_SHA
                     and failure['allocationWindowHandbackAllowed'] is True
                     and not os.path.lexists(OLD_ATTEMPT / 'products'), 'Failure is not the qualified initial-index case')
                capsule = exact_record(CAPSULE / 'VERIFIED.json', VERIFIED_SHA)
                cipher = exact_record(CAPSULE / 'CIPHER_DURABILITY.json', CIPHER_SHA)
                restore = CAPSULE / 'native-restore/Products'
                need(capsule['status'] == 'VERIFIED_FULL_NATIVE_RESTORE' and capsule['capsuleOnly'] is True
                     and capsule['units'] == owner.PARENTS == ['.'] and capsule['originalDeleted'] is False
                     and capsule['sourceManifestSHA256'] == PARENT_SHA
                     and capsule['remote'] == REMOTE and capsule['archive'] == ARCHIVE
                     and capsule['extractIntoRelativeToNewContainer'] == '.'
                     and capsule['restore'] == str(restore)
                     and capsule['transport'] == transport and capsule['ciphertextDurabilityPolicy'] == durability,
                     'Completed capsule does not match the exact original scope and binding')
                need(capsule['ciphertextDurability']['path'] == str(CAPSULE / 'CIPHER_DURABILITY.json')
                     and capsule['ciphertextDurability']['sha256'] == CIPHER_SHA
                     and cipher['status'] == 'EXACT_CIPHER_DURABLE_AFTER_PLAINTEXT_PASS'
                     and cipher['synthetic'] is False and cipher['retiredSources'] == 0
                     and cipher['remote'] == REMOTE and cipher['archive'] == ARCHIVE
                     and cipher['transport'] == transport and cipher['ciphertextDurabilityPolicy'] == durability,
                     'Original ciphertext durability proof differs')
                step = 'observe retained command settlement'
                prior_remote_unknown = True
                settled = owner.durability.execution_settlement(OLD_ATTEMPT)
                need(settled == failure['executionSettlement']
                     and settled['allocationWindowHandbackAllowed'] is True,
                     'Retained exact command and remote-descriptor settlement differs')
                prior_remote_unknown = False
                result['retainedExecutionSettlement'] = settled
                step = 'recheck original parent and independent restore'
                parents = exact_record(STATE / 'ORIGINAL_PARENT_METADATA.json', PARENT_SHA)
                need(plan['directoryMetadata'] == str(STATE / 'ORIGINAL_PARENT_METADATA.json')
                     and plan['directoryMetadataSHA256'] == PARENT_SHA, 'Original parent owner differs')
                owner.ownership(owner.PARENTS, open_files=True)
                need(owner.current_manifest(owner.PARENTS, True) == parents, 'Original parent metadata changed')
                restored = owner.qualified_restore(restore, owner.PARENTS, parents, True)
                need(restored == capsule['restoreManifest'], 'Retained native restore identity changed')
                owner.unopened(restore)
                current = owner.index()
                need(current == {'schemaVersion': 1, 'source': str(owner.SOURCE),
                                 'capsule': None, 'batches': []}, 'The initial index is no longer empty')
                owner.transport.check_index(current)
                owner.durability.check_index(current)
                current['transport'] = transport
                current['ciphertextDurabilityPolicy'] = durability
                current['capsule'] = {key: capsule[key] for key in (
                    'remote', 'archive', 'sourceManifestSHA256', 'extractIntoRelativeToNewContainer',
                    'transport', 'ciphertextDurability', 'ciphertextDurabilityPolicy')}
                current['capsule']['receipt'] = str(CAPSULE / 'VERIFIED.json')
                step = 'publish through original index owner'
                owner.save_json(destination / 'ADOPTION_INTENT.json', {
                    **result, 'state': 'VALIDATED_CAPSULE_BEFORE_INDEX_PUBLICATION',
                    'index': str(STATE / 'INDEX.json'), 'pointer': str(pointer),
                    'recovery': current, 'retainedRestore': str(restore)})
                need(not os.path.lexists(STATE / 'INDEX.json') and not os.path.lexists(pointer),
                     'An index appeared before publication')
                owner.update_index(current)
                actual_index = owner.read_json(STATE / 'INDEX.json')
                actual_pointer = owner.read_json(pointer)
                index_sha = owner.sha256_file(STATE / 'INDEX.json')
                need(actual_index == current and actual_pointer['recovery'] == current
                     and actual_pointer['indexSHA256'] == index_sha
                     and actual_pointer['source'] == str(owner.SOURCE), 'Original durable index readback differs')
                result.update(state='EXISTING_VERIFIED_CAPSULE_ADOPTED',
                              index={'path': str(STATE / 'INDEX.json'), 'sha256': index_sha},
                              pointer={'path': str(pointer), 'sha256': owner.sha256_file(pointer)},
                              retainedRestore=str(restore))
        result['allocationWindowHandbackAllowed'] = True
    except BaseException as failure:
        error = failure
        result.update(state='ADOPTION_FAILED_PRESERVE_ALL_EXISTING_STATE',
                      error={'type': type(failure).__name__, 'stage': step,
                             'message': 'Exact capsule adoption refused; retained state is preserved'})
        # This adapter launches no asynchronous/network work. Original synchronous
        # subprocess.run calls wait (including timeout cleanup) before returning.
        # A failed retained remote-settlement observation still denies handback.
        result['allocationWindowHandbackAllowed'] = not prior_remote_unknown
    finally:
        result.update(finishedAt=owner.now(), freeBytes=owner.free_bytes())
        if wrote_attempt:
            sha = owner.save_json(destination / 'RESULT.json', result)
            print(json.dumps({'result': str(destination / 'RESULT.json'), 'sha256': sha,
                              'state': result['state'], 'uploads': 0, 'originalRemoved': 0,
                              'allocationWindowHandbackAllowed': result['allocationWindowHandbackAllowed']}), flush=True)
        else:
            print(json.dumps(result), flush=True)
    if error is not None:
        raise error


if __name__ == '__main__':
    need(len(sys.argv) == 2, 'One exact new plan argument is required')
    main(sys.argv[1])
