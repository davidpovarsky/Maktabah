from pathlib import Path
import gzip, hashlib, io, json, tarfile, time

root = Path('/Users/m1/validation/otz-completion-reader-navigation-limits-29cba681')
phases = ['baseline01', 'baseline02', 'baseline03', 'candidate01']
sha = lambda raw: hashlib.sha256(raw).hexdigest()
selected = {}
excluded = []
for phase in phases:
    folder = root / phase
    assert folder.is_dir(), phase
    for path in folder.rglob('*'):
        if not path.is_file() or 'module-cache' in path.relative_to(folder).parts:
            continue
        if path.name == 'reader-navigation-limits-controls':
            excluded.append({'path': str(path.relative_to(root)), 'bytes': path.stat().st_size,
                             'sha256': sha(path.read_bytes()), 'reason': 'Compiled binary retained on host; source/commands/output archived.'})
            continue
        selected[str(path.relative_to(root))] = path.read_bytes()
    for path in root.glob(phase + '-*'):
        if path.is_file(): selected[path.name] = path.read_bytes()
for folder in ['diagnostic01', 'trace-callback-fixture']:
    for path in (root / folder).rglob('*'):
        if path.is_file(): selected[str(path.relative_to(root))] = path.read_bytes()
for pattern in ['BASELINE-STAGED*.json', 'launcher.py', 'TRACE-CALLBACK-STAGED.json',
                'CANDIDATE-STAGED.json', 'CANDIDATE-SOURCE.json', 'PRODUCT.patch']:
    for path in root.glob(pattern):
        if path.is_file(): selected[path.name] = path.read_bytes()

a = json.loads(selected['baseline03/RESULT.json'])
b = json.loads(selected['candidate01/RESULT.json'])
ai = json.loads(selected['baseline03/INPUTS.json'])
bi = json.loads(selected['candidate01/INPUTS.json'])
assert (a['passed'], a['failed'], a['setup_passed'], a['setup_failed']) == (121, 93, 81, 0)
assert (b['passed'], b['failed'], b['setup_passed'], b['setup_failed']) == (214, 0, 81, 0)
assert a['compile_exit'] == b['compile_exit'] == 0
assert a['runtime_exit'] == a['runner_exit'] == 1
assert b['runtime_exit'] == b['runner_exit'] == 0
assert not a['setup_errors'] and not b['setup_errors']
assert ai['runner_sha256'] == bi['runner_sha256'] == '2f574944461d8b8449e2871d599f52430616d342aec61b38fc034ef6a53549f7'
assert ai['compiler'] == bi['compiler']
assert ai['expected_inventory_sha256'] == bi['expected_inventory_sha256']
changed = [p for p in ai['source_inputs'] if ai['source_inputs'][p] != bi['source_inputs'][p]]
assert changed == ['Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift']
for phase in ['baseline03', 'candidate01']:
    result = json.loads(selected[phase + '/RESULT.json'])
    cases = json.loads(selected[phase + '/CASES.json'])
    expected = json.loads(selected[phase + '/EXPECTED-INVENTORY.json'])
    assert cases['completed'] is True and not cases['setupErrors']
    for key, expected_key, count in [('checks', 'product', 214), ('setupChecks', 'setup', 81)]:
        rows = cases[key]
        assert len(rows) == count
        assert [{k: r[k] for k in ['group', 'name', 'expected']} for r in rows] == expected[expected_key]
        assert all(r['passed'] is (r['actual'] == r['expected']) for r in rows)
    assert json.loads(selected[phase + '-WRAPPER.json'])['owned_group_remaining'] == []

index = {'created_at': time.time(), 'files': [
    {'path': p, 'bytes': len(b), 'sha256': sha(b)} for p, b in sorted(selected.items())],
    'excluded_artifacts': excluded, 'excluded_module_caches': True,
    'qualified_pair': ['baseline03', 'candidate01'],
    'unqualified': {'baseline01': 'Missing original model dependency compile failure; no runtime.',
                    'baseline02': 'Test trace callback inherited MainActor; SIGTRAP before complete CASES.',
                    'diagnostic01': 'LLDB permission refusal before inferior launch; no stack; never retried.'}}
raw_index = (json.dumps(index, indent=2) + '\n').encode()
(root / 'RAW-INDEX.json').write_bytes(raw_index)
selected['RAW-INDEX.json'] = raw_index
archive = root / 'NATIVE-RAW.tar.gz'
assert not archive.exists()
with archive.open('xb') as f:
    with gzip.GzipFile(filename='', mode='wb', fileobj=f, mtime=0) as gz:
        with tarfile.open(fileobj=gz, mode='w') as tar:
            for name, raw in sorted(selected.items()):
                entry = tarfile.TarInfo(name)
                entry.size = len(raw); entry.mtime = 0; entry.uid = entry.gid = 0
                entry.mode = 0o644
                tar.addfile(entry, io.BytesIO(raw))
receipt = {'archive': str(archive), 'sha256': sha(archive.read_bytes()), 'bytes': archive.stat().st_size,
           'raw_files': len(index['files']), 'archive_members': len(selected),
           'index_sha256': sha(raw_index), 'qualified_counts': [[121, 93, 81, 0], [214, 0, 81, 0]],
           'changed_original_inputs': changed, 'compiler': ai['compiler']}
(root / 'NATIVE-ARCHIVE.json').write_text(json.dumps(receipt, indent=2) + '\n')
print(json.dumps(receipt))
