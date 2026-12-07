#!/usr/bin/env python3
"""Original immutable encrypted archive helper, fresh destination and full restore proof."""
from pathlib import Path
import fcntl, hashlib, json, os, signal, stat, subprocess, sys, tarfile, time, traceback, types
root = Path('/Users/m1/builds/otz-sefaria-install-cancellation-9227dcfc')
repo, out = root / 'source', root / 'archive01'
packet = root / 'evidence-packet02'
archive = packet / 'sefaria-install-cancellation-f6325a7b-acceptance.tar.gz'
expected_hash = '8e513f37b1e515016f8c2afe29adf093c8e2fc783fffb5a81e3139fdf2665617'
subpath = 'Maktabah-Otzaria/conv-9227dcfc3ed74da0baa2c7a3511287d1/core-storage'
remote = 'dev_archive_crypt:evidence/' + subpath + '/' + archive.name
helper = Path('/Users/m1/.local/bin/archive-object.py')
python = '/opt/homebrew/bin/python3.12'
sys.path.insert(0, '/Users/m1/.local/share/mac-storage')
import mac_storage as storage
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def write_json(p, value): p.write_text(json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + '\n')
def members(pgid):
    p = subprocess.run(['/bin/ps', '-axo', 'pid=,pgid=,stat='], capture_output=True, text=True)
    if p.returncode: return None
    return [x for x in p.stdout.splitlines() if len(x.split()) >= 3 and int(x.split()[1]) == pgid
        and not x.split()[2].startswith('Z')]
def attrs(path):
    names = subprocess.check_output(['/usr/bin/xattr', '-s', str(path)], text=True).splitlines()
    return {name: hashlib.sha256(bytes.fromhex(subprocess.check_output(
        ['/usr/bin/xattr', '-p', '-x', '-s', name, str(path)], text=True))).hexdigest() for name in names}
assert sha(archive) == expected_hash
assert sha(helper) == '349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe'
assert not out.exists()
plan = storage.plan(types.SimpleNamespace(workspace=str(repo), project='Maktabah / Otzaria',
    profile='core-sefaria-archive01', dependency_file=[]))
lock = (storage.STATE / 'locks' / plan['workspace_lock_key']).open('a')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
peers = storage.leases()
assert not any(x.get('workspace') == str(repo) for x in peers)
before, growth, margin = storage.free(), 64 * 1024**2, 4 * 1024**3
other = sum(max(0, int(x.get('estimate_incremental_bytes', 0))) for x in peers)
assert before >= growth + margin + other
out.mkdir(); (out / 'SUPERVISOR.py').write_bytes(Path(__file__).read_bytes())
write_json(out / 'ADMISSION.json', {'free_bytes': before, 'own_growth_bytes': growth,
    'OS_margin_bytes': margin, 'peer_growth_bytes': other, 'peers': peers, 'time': storage.utc(), 'plan': plan})
lease_path = storage.STATE / 'leases' / (plan['job_key'] + '.json')
assert not lease_path.exists()
lease = {**plan, 'state': 'running', 'pid': os.getpid(), 'child_pid': None,
    'estimate_incremental_bytes': growth, 'owner': 'agent-b29c2b753ef0482c98d6d982a51a0b32',
    'source': 'f6325a7b7e452c483a6a49324046a3a728bca1f0', 'remote': remote,
    'conversation': 'conv-9227dcfc3ed74da0baa2c7a3511287d1', 'started': storage.utc()}
storage.atomic(lease_path, lease)
child = None
commands = []
result = {'status': 'STARTED', 'source': str(archive), 'remote': remote, 'sha256': expected_hash,
    'bytes': archive.stat().st_size, 'local_deleted': False, 'helper_sha256': sha(helper)}
def close_group(proc):
    for sig in [signal.SIGTERM, signal.SIGKILL]:
        if members(proc.pid) == []: break
        try: os.killpg(proc.pid, sig)
        except ProcessLookupError: pass
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline and members(proc.pid) != []: time.sleep(.05)
    while members(proc.pid) != []:
        lease['hold_reason'] = 'archive child group not confirmed absent'
        storage.atomic(lease_path, lease); time.sleep(1)
    proc.wait()
def run(argv, label, timeout=180):
    global child
    pending, prior = [], {}
    for sig in [signal.SIGINT, signal.SIGTERM]:
        prior[sig] = signal.getsignal(sig)
        signal.signal(sig, lambda signum, frame: pending.append(signum))
    try:
        with (out / (label + '.stdout')).open('wb') as stdout, (out / (label + '.stderr')).open('wb') as stderr:
            child = subprocess.Popen(argv, stdout=stdout, stderr=stderr, start_new_session=True)
            lease['child_pid'] = child.pid; storage.atomic(lease_path, lease)
            for sig, handler in prior.items(): signal.signal(sig, handler)
            if pending: raise KeyboardInterrupt('cancelled after archive child registration')
            code = child.wait(timeout=timeout)
        if members(child.pid) != []: close_group(child)
        child = None; lease['child_pid'] = None; storage.atomic(lease_path, lease)
        commands.append({'argv': argv, 'exit_code': code, 'stdout': label + '.stdout', 'stderr': label + '.stderr'})
        write_json(out / 'COMMANDS.json', commands)
        if code: raise RuntimeError(label + ' failed; raw output retained; no manual retry')
    finally:
        for sig, handler in prior.items(): signal.signal(sig, handler)
try:
    print(json.dumps({'status': 'ARCHIVE_ADMITTED', 'lease': plan['job_key'], 'remote': remote}), flush=True)
    run([python, str(helper), 'put', '--category', 'evidence', '--subpath', subpath, '--source', str(archive)], 'put')
    put = json.loads((out / 'put.stdout').read_text())
    assert put['status'] == 'VERIFIED_OFFLOAD_OK' and put['sha256'] == expected_hash and put['remote'] == remote
    restored = out / 'restored' / archive.name
    run([python, str(helper), 'get', '--remote', remote, '--sha256', expected_hash, '--dest', str(restored)], 'get')
    get = json.loads((out / 'get.stdout').read_text())
    assert get['status'] == 'VERIFIED_RESTORE_OK' and sha(restored) == expected_hash and sha(archive) == expected_hash
    manifest = json.loads((packet / 'MEMBERS.json').read_bytes())
    expected = {x['path']: x for x in manifest}
    with tarfile.open(restored, 'r:gz') as tar:
        actual = {x.name.rstrip('/'): x for x in tar}
        assert set(actual) == set(expected)
        for name, item in actual.items():
            assert not Path(name).is_absolute() and '..' not in Path(name).parts
            assert item.isfile() or item.isdir()
    unpacked = out / 'restore-tree'; unpacked.mkdir()
    run(['/usr/bin/tar', '--acls', '--xattrs', '--fflags', '-xpf', str(restored), '-C', str(unpacked)], 'extract', 40)
    for item in manifest:
        path = unpacked / item['path']; st = path.lstat()
        assert stat.S_IMODE(st.st_mode) == item['mode'], item['path']
        assert st.st_uid == item['uid'] and st.st_gid == item['gid'], item['path']
        assert st.st_mtime_ns == item['mtime_ns'], item['path']
        assert getattr(st, 'st_flags', 0) == item['flags'] and attrs(path) == item['xattrs'], item['path']
        if item['kind'] == 'file':
            assert stat.S_ISREG(st.st_mode) and st.st_size == item['bytes'] and sha(path) == item['sha256'], item['path']
        else: assert stat.S_ISDIR(st.st_mode)
    result.update(status='VERIFIED_ENCRYPTED_ARCHIVE_AND_RESTORE',
        upload=put, restore=get, restored_archive=str(restored), restored_tree=str(unpacked),
        members_verified=len(manifest), files_verified=sum(x['kind'] == 'file' for x in manifest),
        metadata_verified=['mode', 'uid', 'gid', 'mtime_ns', 'flags', 'xattr_value_sha256'],
        all_file_hashes_verified=True, archive_unchanged=True)
except BaseException as error:
    result.update(status='FAILED', error=str(error), traceback=traceback.format_exc())
finally:
    if child is not None: close_group(child)
    result.update(finished=storage.utc(), commands=commands)
    write_json(out / 'RESULT.json', result)
    lease.update(state='finished', child_pid=None, estimate_incremental_bytes=0,
        finished=storage.utc(), after_bytes=storage.free())
    storage.atomic(lease_path, lease); write_json(out / 'LEASE-CLOSED.json', lease)
    lock.close(); print(json.dumps(result), flush=True)
sys.exit(0 if result['status'] == 'VERIFIED_ENCRYPTED_ARCHIVE_AND_RESTORE' else 1)
