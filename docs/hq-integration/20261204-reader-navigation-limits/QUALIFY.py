from pathlib import Path
import argparse, hashlib, importlib.util, json, os, subprocess, tarfile, time

p = argparse.ArgumentParser()
p.add_argument('--repo', type=Path, required=True)
p.add_argument('--evidence', type=Path, required=True)
p.add_argument('--git-user')
a = p.parse_args()
ev = a.evidence.resolve(); repo = a.repo.resolve(); raw = ev / 'darwin-receipts'
sha = lambda b: hashlib.sha256(b).hexdigest()
blob = lambda b: hashlib.sha1(b'blob ' + str(len(b)).encode() + b'\0' + b).hexdigest()
product = 'Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift'
runner = 'Tests/HQ/reader/ReaderNavigationLimitsControls.py'
base = '82ed7d0c6f89a730ea24cdb56f387f450d353ce8'
pair = ['baseline03', 'candidate01']
run_bytes = (repo / runner).read_bytes()
assert sha(run_bytes) == '2f574944461d8b8449e2871d599f52430616d342aec61b38fc034ef6a53549f7'
spec = importlib.util.spec_from_file_location('qualified_navigation_controls', repo / runner)
module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
index = json.loads((raw / 'RAW-INDEX.json').read_text())
assert len(index['files']) == 373
with tarfile.open(ev / 'NATIVE-RAW.tar.gz', 'r:gz') as tar:
    assert len(tar.getmembers()) == 374
    for row in index['files']:
        b = (raw / row['path']).read_bytes()
        assert len(b) == row['bytes'] and sha(b) == row['sha256']
        assert tar.extractfile(row['path']).read() == b
archive_hash = sha((ev / 'NATIVE-RAW.tar.gz').read_bytes())
assert archive_hash == '9d32157f951a39d226be9058bd40a76130b357d172b20410cb278a1f69a5d464'

manifests = {}; cases_by_phase = {}; phases = {}
recon_root = ev / 'qualification-reconstruction'
assert not recon_root.exists(); recon_root.mkdir()
for phase in pair:
    folder = raw / phase
    manifest = json.loads((folder / 'INPUTS.json').read_text()); manifests[phase] = manifest
    cases = json.loads((folder / 'CASES.json').read_text()); cases_by_phase[phase] = cases
    result = json.loads((folder / 'RESULT.json').read_text())
    commands = json.loads((folder / 'COMMANDS.json').read_text())
    expected = json.loads((folder / 'EXPECTED-INVENTORY.json').read_text())
    assert (folder / 'runner.py').read_bytes() == run_bytes
    assert len(manifest['source_inputs']) == 38 and len(manifest['whole_sources']) == 26
    assert len(manifest['extractions']) == 22 and len(manifest['compile_inputs']) == 30
    for path, row in manifest['source_inputs'].items():
        b = (folder / 'inputs' / path).read_bytes()
        assert len(b) == row['bytes'] and sha(b) == row['sha256'] and blob(b) == row['git_blob']
    reconstructed, compiled = module.prepare(folder / 'inputs', recon_root / phase)
    assert reconstructed['generated'] == manifest['generated']
    assert reconstructed['extractions'] == manifest['extractions']
    assert reconstructed['coordinator_isolation'] == manifest['coordinator_isolation']
    assert reconstructed['task_observation'] == manifest['task_observation']
    assert reconstructed['expected_inventory_sha256'] == manifest['expected_inventory_sha256']
    for name, digest in manifest['generated'].items():
        assert sha((folder / 'generated' / name).read_bytes()) == digest
    assert len(compiled) == 30
    compile_step = next(c for c in commands if c['label'] == 'compile')
    assert compile_step['command'] == manifest['compile_command']
    for path in manifest['compile_inputs']: assert compile_step['command'].count(path) == 1
    for step in commands:
        for stream in ['stdout', 'stderr']:
            assert sha((folder / (step['label'] + '.' + stream)).read_bytes()) == step[stream + '_sha256']
    assert all(c['exit_code'] == 0 for c in commands if c['label'] != 'runtime')
    expected_exit = 1 if phase == 'baseline03' else 0
    assert next(c for c in commands if c['label'] == 'runtime')['exit_code'] == expected_exit
    assert result['compile_exit'] == 0 and result['runtime_exit'] == result['runner_exit'] == expected_exit
    assert cases['completed'] is True and not cases['setupErrors'] and not result['setup_errors']
    assert result['checks'] == cases['checks'] and result['setup_checks'] == cases['setupChecks']
    counts = {}
    for key, inventory_key, count in [('checks', 'product', 214), ('setupChecks', 'setup', 81)]:
        rows = cases[key]
        assert len(rows) == count
        assert len({(r['group'], r['name']) for r in rows}) == count
        assert [{k: r[k] for k in ['group', 'name', 'expected']} for r in rows] == expected[inventory_key]
        assert expected[inventory_key] == module.inventory()[inventory_key]
        assert all(r['passed'] is (r['actual'] == r['expected']) for r in rows)
        counts[inventory_key] = {'passed': sum(r['passed'] for r in rows), 'failed': sum(not r['passed'] for r in rows)}
    assert counts['product'] == ({'passed': 121, 'failed': 93} if phase == 'baseline03' else {'passed': 214, 'failed': 0})
    assert counts['setup'] == {'passed': 81, 'failed': 0}
    assert result['source_inputs_unchanged_after'] is True
    assert cases['defaultsBeforeCleanup'] == ['activeLibraryBackend.v1'] and cases['defaultsAfterCleanup'] == []
    assert (folder / 'compile.stderr').read_bytes() == (folder / 'runtime.stderr').read_bytes() == b''
    wrapper = json.loads((raw / (phase + '-WRAPPER.json')).read_text())
    assert wrapper['status'] == 'TERMINAL' and wrapper['exit_code'] == expected_exit and wrapper['owned_group_remaining'] == []
    assert wrapper['result_sha256'] == sha((folder / 'RESULT.json').read_bytes())
    phases[phase] = {'counts': counts, 'result_sha256': sha((folder / 'RESULT.json').read_bytes()),
                    'inputs_sha256': sha((folder / 'INPUTS.json').read_bytes()),
                    'cases_sha256': sha((folder / 'CASES.json').read_bytes()),
                    'compiler_exit': 0, 'runtime_exit': expected_exit, 'wrapper_exit': expected_exit,
                    'owned_processes_after': [], 'runtime_seconds': result['elapsed_seconds']}

ma, mb = [manifests[x] for x in pair]
assert ma['compiler'] == mb['compiler']
assert [p for p in ma['source_inputs'] if ma['source_inputs'][p] != mb['source_inputs'][p]] == [product]
assert [p for p in ma['generated'] if ma['generated'][p] != mb['generated'][p]] == ['OriginalReaderReceiver.swift']
ea = {(r['path'], r['marker']): r for r in ma['extractions']}
eb = {(r['path'], r['marker']): r for r in mb['extractions']}
assert [k for k in ea if ea[k] != eb[k]] == [(product, '    func updateNavigationLimits()')]
before = (raw / pair[0] / 'inputs' / product).read_bytes()
after = (raw / pair[1] / 'inputs' / product).read_bytes()
old_method, _, _ = module.member(before.decode(), '    func updateNavigationLimits()')
new_method, _, _ = module.member(after.decode(), '    func updateNavigationLimits()')
assert after.decode().replace(new_method, old_method, 1).encode() == before
assert (repo / product).read_bytes() == after
assert sha(after) == '493faa9900538d798bab1bc6ad88ce040a53784e078de8c36541ffe7d559b22a'

git_binding = []
prefix = ['runuser', '-u', a.git_user, '--'] if a.git_user else []
command = prefix + ['git', '-C', str(repo), 'ls-tree', '-r', '-z', base, '--', *ma['source_inputs']]
g = subprocess.run(command, capture_output=True, check=True)
tree = {}
for entry in g.stdout.split(b'\0'):
    if not entry: continue
    header, path = entry.split(b'\t', 1); mode, kind, object_id = header.decode().split()
    assert kind == 'blob'; tree[path.decode()] = object_id
assert len(tree) == 38
for path, row in ma['source_inputs'].items():
    assert tree[path] == row['git_blob'], path
    git_binding.append({'path': path, 'base_blob': tree[path], 'before_sha256': row['sha256'],
                        'after_sha256': mb['source_inputs'][path]['sha256'],
                        'candidate_blob': mb['source_inputs'][path]['git_blob']})

ips = raw / 'trace-callback-fixture/crash-diagnostic01/baseline02.ips'
assert len(ips.read_bytes()) == 11916 and sha(ips.read_bytes()) == '2152968563aa236fd9ac03d558f0fc8bd0bdca839b915e0803648a6ed9ce1ec3'
assert json.loads((raw / 'baseline01/RESULT.json').read_text())['compile_exit'] == 1
assert json.loads((raw / 'baseline02/RESULT.json').read_text())['runtime_exit'] == -5
assert 'cannot get permission to debug processes' in (raw / 'diagnostic01/lldb.stderr').read_text()
cleanup = json.loads((raw / 'baseline02-defaults-cleanup.json').read_text())
assert cleanup['before'] == {'activeLibraryBackend.v1': 'otzaria'} and cleanup['after'] == {} and cleanup['delete_exit'] == 0

report = {'created_at': time.time(), 'base': base, 'product_path': product,
          'product_before_sha256': sha(before), 'product_after_sha256': sha(after),
          'runner_sha256': sha(run_bytes), 'whole_file_method_inverse_exact': True,
          'fixed_inventory_sha256': ma['expected_inventory_sha256'], 'phases': phases,
          'same_compiler': ma['compiler'], 'source_bindings': git_binding,
          'unchanged_dependency_sources': 37, 'whole_original_files_per_phase': 26,
          'exact_extractions_per_phase': 22, 'unchanged_extractions': 21,
          'generated_inputs_reconstructed': 60, 'changed_generated_input': 'OriginalReaderReceiver.swift',
          'raw_archive_sha256': archive_hash, 'raw_files_verified': 373, 'archive_members': 374,
          'raw_index_sha256': sha((raw / 'RAW-INDEX.json').read_bytes()),
          'claim': 'Current-scope navigation-limit publication with exact scope-preserving book/part ABA allowed.',
          'qualified_boundaries': [
              'Whole original SQLiteDatabase and BookConnection execute actual disposable read-only SQL queries; original macOS adapter is disabled.',
              'Full original BackendCoordinator, with only its shared initializer reversibly bound to the new disposable suite; no provider registration.',
              'Exact original Reader receiver members and entire allocated method; task expression only gets an observed handle with exact inverse.',
              'Every negative case awaits the actual Task.value; no sleep oracle or replacement dispatcher.',
              'Original Observation callbacks change source during each observed write; guard is checked before each following write and callback.',
              'Task-lifetime retained connection/DB metadata is sampled, not an atomic cross-thread database/backend snapshot.',
              'No general request-generation cancellation, iOS adapter/provider/corpus execution, mounted UI, App, SDK or full native acceptance.'],
          'unqualified_attempts': index['unqualified'],
          'ips_sha256': sha(ips.read_bytes()), 'failed_suite_cleanup_exact': True}
out = ev / 'PAIR-QUALIFICATION.json'; assert not out.exists()
out.write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps({'path': str(out), 'sha256': sha(out.read_bytes()), 'phases': phases,
                  'git_bound_originals': 38, 'reconstructed_generated': 60, 'raw_files': 373}))
