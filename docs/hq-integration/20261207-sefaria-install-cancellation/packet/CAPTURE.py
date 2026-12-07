#!/usr/bin/env python3
"""Capture closed Sefaria proofs, including native products, with metadata custody."""
from pathlib import Path
import fcntl, hashlib, json, os, signal, stat, subprocess, sys, tarfile, time, traceback, types

root = Path('/Users/m1/builds/otz-sefaria-install-cancellation-9227dcfc')
repo = root / 'source'
out = root / 'evidence-packet02'
source_sha = 'f6325a7b7e452c483a6a49324046a3a728bca1f0'
base_sha = 'c8142aea70ef9fe69a4230d97fb7cd7c2c9f8f58'
manager_path = 'Source/Sefaria/Downloads/SefariaPackageManager.swift'
sys.path.insert(0, '/Users/m1/.local/share/mac-storage')
import mac_storage as storage

def sha(data): return hashlib.sha256(data).hexdigest()
def write_json(path, data): path.write_text(json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + '\n')
def git(*args): return subprocess.check_output(['git', *args], cwd=repo)
def xattrs(path):
    names = subprocess.check_output(['/usr/bin/xattr', '-s', str(path)], text=True).splitlines()
    result = {}
    for name in names:
        value = subprocess.check_output(['/usr/bin/xattr', '-p', '-x', '-s', name, str(path)], text=True)
        result[name] = sha(bytes.fromhex(value))
    return result
def group_members(pgid):
    p = subprocess.run(['/bin/ps', '-axo', 'pid=,pgid=,stat='], capture_output=True, text=True)
    if p.returncode: return None
    return [x for x in p.stdout.splitlines() if len(x.split()) >= 3
            and int(x.split()[1]) == pgid and not x.split()[2].startswith('Z')]

assert not out.exists()
assert git('rev-parse', 'HEAD').decode().strip() == source_sha
assert git('rev-parse', 'HEAD^').decode().strip() == base_sha
assert git('diff', '--name-only', base_sha, source_sha).decode().splitlines() == [manager_path]
assert not git('diff', '--name-only', '--', 'Source')
assert sha((repo / manager_path).read_bytes()) == 'dc4639eb97820030e4d3ddb6779e0c8394bd2397c8c6432105f103e8520e92f6'
for phase in ['baseline02', 'candidate02']:
    lease = json.loads((root / phase / 'LEASE-CLOSED.json').read_bytes())
    assert lease['state'] == 'finished' and lease['child_pid'] is None and lease['estimate_incremental_bytes'] == 0
assert sha((root / 'baseline02/RESULT.json').read_bytes()) == 'a6ddb94d544f73973edb34c02c4a0d994ab2744b4a39b328b78aa1fc39286c67'
assert sha((root / 'candidate02/RESULT.json').read_bytes()) == '6ba076f8906b3aca0e3435b7a10690023f2259cf5ed9a4254f71b1aa062db97b'
plan = storage.plan(types.SimpleNamespace(workspace=str(repo), project='Maktabah / Otzaria',
    profile='core-sefaria-evidence-packet02', dependency_file=[]))
lock = (storage.STATE / 'locks' / plan['workspace_lock_key']).open('a')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
peers = storage.leases()
assert not any(x.get('workspace') == str(repo) for x in peers)
free, own, margin = storage.free(), 64 * 1024**2, 4 * 1024**3
other = sum(max(0, int(x.get('estimate_incremental_bytes', 0))) for x in peers)
assert free >= own + margin + other
out.mkdir()
(out / 'CAPTURE.py').write_bytes(Path(__file__).read_bytes())
write_json(out / 'ADMISSION.json', {'free_bytes': free, 'own_growth_bytes': own, 'OS_margin_bytes': margin,
    'peer_growth_bytes': other, 'peers': peers, 'time': storage.utc(), 'plan': plan,
    'manager_sha256': sha(Path(storage.__file__).read_bytes())})
lease_path = storage.STATE / 'leases' / (plan['job_key'] + '.json')
assert not lease_path.exists()
record = {**plan, 'state': 'running', 'pid': os.getpid(), 'child_pid': None,
    'owner': 'agent-b29c2b753ef0482c98d6d982a51a0b32', 'source': source_sha,
    'conversation': 'conv-9227dcfc3ed74da0baa2c7a3511287d1', 'estimate_incremental_bytes': own,
    'started': storage.utc()}
storage.atomic(lease_path, record)
child = None
result = {'status': 'PREPARING', 'source': source_sha, 'baseline': base_sha,
    'review': {'task': '1220539630830553', 'comment': '1221243241169342',
        'scope': 'Independent Reader source/data-safety review; no reviewer test rerun or standalone receipt'},
    'excluded': ['baseline02/module-cache', 'candidate02/module-cache'],
    'retention': 'All native executable/dylib/Swift module products retained. No local file removed.'}
try:
    members = []
    phases = ['baseline02', 'candidate02', 'source-preparation02', 'fixture-preparation01', 'evidence-packet01']
    for phase in phases:
        paths = [root / phase] + sorted((root / phase).rglob('*'))
        for p in paths:
            rel = p.relative_to(root)
            if 'module-cache' in rel.parts: continue
            st = p.lstat()
            assert not stat.S_ISLNK(st.st_mode), 'unexpected aliased evidence'
            assert stat.S_ISREG(st.st_mode) or stat.S_ISDIR(st.st_mode)
            item = {'path': str(rel), 'kind': 'file' if stat.S_ISREG(st.st_mode) else 'directory',
                'mode': stat.S_IMODE(st.st_mode), 'uid': st.st_uid, 'gid': st.st_gid,
                'mtime_ns': st.st_mtime_ns, 'flags': getattr(st, 'st_flags', 0),
                'xattrs': xattrs(p)}
            if item['kind'] == 'file':
                raw = p.read_bytes(); item.update(bytes=len(raw), sha256=sha(raw))
                assert p.stat().st_size == len(raw)
            members.append(item)
    write_json(out / 'MEMBERS.json', members)
    listing = out / 'ARCHIVE-PATHS.txt'
    listing.write_text(''.join(x['path'] + '\n' for x in members))
    archive = out / 'sefaria-install-cancellation-f6325a7b-acceptance.tar.gz'
    argv = ['/usr/bin/tar', '--format=pax', '--acls', '--xattrs', '--fflags', '--no-recursion',
        '-czf', str(archive), '-C', str(root), '-T', str(listing)]
    write_json(out / 'ARCHIVE-COMMAND.json', argv)
    previous, pending = {}, []
    for sig in [signal.SIGINT, signal.SIGTERM]:
        previous[sig] = signal.getsignal(sig)
        signal.signal(sig, lambda signum, frame: pending.append(signum))
    try:
        with (out / 'archive.log').open('wb') as log:
            child = subprocess.Popen(argv, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
            record['child_pid'] = child.pid; storage.atomic(lease_path, record)
            for sig, handler in previous.items(): signal.signal(sig, handler)
            if pending: raise KeyboardInterrupt('cancelled after child registration')
            code = child.wait(timeout=40)
        assert code == 0
        assert group_members(child.pid) == []
        child = None; record['child_pid'] = None; storage.atomic(lease_path, record)
    finally:
        for sig, handler in previous.items(): signal.signal(sig, handler)
    expected = {x['path']: x for x in members}
    seen = set()
    with tarfile.open(archive, 'r:gz') as tar:
        for item in tar:
            name = item.name.rstrip('/')
            assert name in expected and name not in seen, name
            seen.add(name); entry = expected[name]
            assert item.mode == entry['mode'] and item.uid == entry['uid'] and item.gid == entry['gid']
            if entry['kind'] == 'file':
                data = tar.extractfile(item).read()
                assert len(data) == entry['bytes'] and sha(data) == entry['sha256']
                assert (root / name).read_bytes() == data
            else: assert item.isdir()
    assert seen == set(expected)
    product_patch = git('diff', '--binary', base_sha, source_sha, '--', manager_path)
    (out / 'SOURCE-CHANGE.patch').write_bytes(product_patch)
    result.update(status='VERIFIED_CLOSED_EVIDENCE_PACKET', archive=str(archive),
        archive_bytes=archive.stat().st_size, archive_sha256=sha(archive.read_bytes()),
        manifest_sha256=sha((out / 'MEMBERS.json').read_bytes()), members=len(members),
        files=sum(x['kind'] == 'file' for x in members),
        uncompressed_file_bytes=sum(x.get('bytes', 0) for x in members),
        source_patch_sha256=sha(product_patch), verified_member_data=True, verified_mode_uid_gid=True,
        archive_container='macOS bsdtar PAX with ACL/xattrs/fflags, original timestamps; no recursion over excluded cache',
        remote_archive='NOT_YET_UPLOADED')
except BaseException as error:
    result.update(status='FAILED', error=str(error), traceback=traceback.format_exc())
    raise
finally:
    if child is not None:
        for sig in [signal.SIGTERM, signal.SIGKILL]:
            if group_members(child.pid) == []: break
            try: os.killpg(child.pid, sig)
            except ProcessLookupError: pass
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline and group_members(child.pid) != []: time.sleep(.05)
        while group_members(child.pid) != []:
            record['hold_reason'] = 'writer liveness not confirmed absent'
            storage.atomic(lease_path, record); time.sleep(1)
        child.wait()
    result['finished'] = storage.utc()
    write_json(out / 'RESULT.json', result)
    record.update(state='finished', child_pid=None, estimate_incremental_bytes=0,
        finished=storage.utc(), after_bytes=storage.free())
    storage.atomic(lease_path, record); write_json(out / 'LEASE-CLOSED.json', record)
    lock.close()
    print(json.dumps(result), flush=True)
