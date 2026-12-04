from pathlib import Path
import ast
import datetime
import hashlib
import json
import os
import runpy
import subprocess
import sys
import tarfile

sys.dont_write_bytecode = True
E = Path('/mnt/development/projects/evidence/otz-completion-annotation-normalized-range-29cba681')
W = Path('/mnt/development/projects/agent-workspaces/Maktabah-otz-completion-annotation-normalized-range-20261204')
R = E / 'darwin-receipts'
BASE = 'b0bd0d4b260e9b7bb5333f0ce98fa5f1f7b68a43'
PRODUCT = 'Source/LibraryBackend/Annotations/Annotation+LibraryResolution.swift'
RUNNER = 'Tests/HQ/annotations/AnnotationNormalizedRangeControls.py'
BEFORE = '58f3be9e7e1d5b9291236bbda7dd51c6aaac47664816e7c9d784833830862f55'
AFTER = '54610a8f0acd0b8986343602f34fa7945a945bae69080128fe5037d1c621cbbd'
FIXTURE = '9e2f484e09e1037c1bc212ceac08d11d79dd8a4db76b35b1c7afbd048906fccc'
CONTROLLER = '8f31dfcbbadef499accbe7f0d3fff80326757f696f0ec0d9adffc281b01572de'
NATIVE = '/Users/m1/builds/Maktabah-b0bd0d4b-annotation-normalized-range-29cba681'


def sha(b):
    return hashlib.sha256(b).hexdigest()


def blob(b):
    return hashlib.sha1(b'blob ' + str(len(b)).encode() + b'\0' + b).hexdigest()


def read_json(path):
    return json.loads(path.read_text())


def git_bytes(path):
    p = subprocess.run(['runuser', '-u', 'ubuntu', '--', 'env', 'GIT_NO_LAZY_FETCH=1',
                        'GIT_OPTIONAL_LOCKS=0', 'git', '-C', str(W), 'cat-file', 'blob',
                        BASE + ':' + path], capture_output=True, timeout=20)
    assert p.returncode == 0, p.stderr.decode()
    return p.stdout


def member(text, signature):
    start = text.index(signature)
    opening = text.index('{', start)
    depth = 0
    for i in range(opening, len(text)):
        if text[i] == '{':
            depth += 1
        elif text[i] == '}':
            depth -= 1
            if depth == 0:
                return text[start:i + 1]
    raise AssertionError(signature)


archive = E / 'NATIVE-RAW-EVIDENCE.tar.gz'
assert archive.stat().st_size == 338695
assert sha(archive.read_bytes()) == '4ce3a9174f50252044a9c835c4ad3fbf498acae9b2399bd9089584e221368f04'
index_bytes = (R / 'RAW-INDEX.json').read_bytes()
assert sha(index_bytes) == '440e3ad0c57ac8e1177d3fbc7a9d4d5d20967697519fa3d6508404c1fb88feae'
index = json.loads(index_bytes)
assert len(index['files']) == 92
with tarfile.open(archive) as tar:
    assert len(tar.getmembers()) == 93
    assert tar.extractfile('RAW-INDEX.json').read() == index_bytes
    for row in index['files']:
        b = (R / row['path']).read_bytes()
        assert b == tar.extractfile(row['path']).read()
        assert len(b) == row['bytes'] and sha(b) == row['sha256']

# Static fixture reconstruction only: no main(), compiler, runtime or test replay.
assert sha((W / RUNNER).read_bytes()) == FIXTURE
fixture = runpy.run_path(str(W / RUNNER), run_name='otz_static_normalized_fixture_review')
expected_product = fixture['PRODUCT_NAMES']
expected_setup = fixture['SETUP_NAMES']
assert len(expected_product) == len(set(expected_product)) == 80
assert len(expected_setup) == len(set(expected_setup)) == 4
expected_generated = {'Controls.swift': fixture['generated_driver']().encode(),
                      'MemoryReadPorts.swift': fixture['PORTS'].encode()}
assert sha((R / 'launch_annotation_normalized_component.py').read_bytes()) == CONTROLLER
phases = {}
inputs_join = []
generated_join = []
all_cases = []
base_cache = {}
for phase, source_sha, expected_counts, expected_exit in [
        ('baseline02', BEFORE, (51, 29), 1), ('candidate01', AFTER, (80, 0), 0)]:
    P = R / phase
    result = read_json(P / 'RESULT.json')
    cases = read_json(P / 'CASES.json')
    manifest = read_json(P / 'INPUTS.json')
    commands = read_json(P / 'COMMANDS.json')
    launch = read_json(R / (phase + '-LAUNCH.json'))
    outer = read_json(R / (phase + '-WRAPPER.json'))
    after = read_json(R / (phase + '-AFTER.json'))
    fit = read_json(R / (phase + '-FIT.json'))
    assert result['qualified'] and result['inputs_unchanged'] and not result['setup_errors']
    assert result['compile_exit'] == 0 and result['runtime_exit'] == expected_exit
    assert result['strict_wrapper_exit'] == expected_exit
    assert (result['product_pass'], result['product_fail']) == expected_counts
    assert result['qualification_pass'] == 4 and result['qualification_fail'] == 0
    assert after['ownProcessGroup'] == [] and outer['ownProcessGroup'] == []
    assert outer['qualifiedComponentCompletion'] and not outer['outerTimedOut']
    assert not outer['orchestrationError'] and outer['cleanup'] == []
    assert outer['childExit'] == outer['exit'] == expected_exit and outer['inputsUnchanged']
    assert outer['componentResultSHA256'] == sha((P / 'RESULT.json').read_bytes())
    assert launch['launcherSHA256'] == CONTROLLER and launch['runnerSHA256'] == FIXTURE
    assert launch['sourceSHA256'] == source_sha
    assert launch['fitSHA256'] == sha((R / (phase + '-FIT.json')).read_bytes())
    assert fit['admitted'] and fit['existing_own_scope']['rows'] == []
    assert fit['reclaimableEstimateBytes'] == fit['pageSize'] * sum(
        fit['pages'][k] for k in ['Pages free', 'Pages inactive', 'Pages speculative'])
    assert len(manifest['inputs']) == 7 and len(manifest['generated']) == 2
    assert len(manifest['whole_originals']) == 3 and len(manifest['read_only_references']) == 3
    for row in manifest['inputs']:
        path = row['path']
        b = (P / 'inputs' / path).read_bytes()
        assert len(b) == row['bytes'] and sha(b) == row['sha256'] and blob(b) == row['blob']
        if path == RUNNER:
            assert sha(b) == FIXTURE and b == (W / path).read_bytes()
        else:
            if path not in base_cache:
                base_cache[path] = git_bytes(path)
            original = base_cache[path]
            if phase == 'baseline02' or path != PRODUCT:
                assert b == original
            else:
                assert b == (W / path).read_bytes() and sha(b) == AFTER
        inputs_join.append({'phase': phase, 'path': path, 'bytes': len(b),
                            'sha256': sha(b), 'blob': blob(b), 'role': row['role']})
    for row in manifest['generated']:
        b = (P / row['path']).read_bytes()
        assert b == expected_generated[row['path']] and sha(b) == row['sha256']
        generated_join.append({'phase': phase, 'path': row['path'], 'sha256': sha(b), 'bytes': len(b)})
    assert read_json(P / 'EXPECTED-INVENTORY.json') == {'product': expected_product, 'qualification': expected_setup}
    for key, names in [('product', expected_product), ('qualification', expected_setup)]:
        assert [x['name'] for x in cases[key]] == names
        for row in cases[key]:
            assert isinstance(row['passed'], bool)
            assert row['passed'] == (row['actualJSON'] == row['expectedJSON'])
            # Parse both independent recorded values; no normalizer/mapping-derived oracle.
            json.loads(row['actualJSON']); json.loads(row['expectedJSON'])
    assert sum(not x['passed'] for x in cases['product']) == expected_counts[1]
    assert all(x['passed'] for x in cases['qualification'])
    assert [x['kind'] for x in commands] == ['compiler-version', 'compile', 'runtime']
    for command in commands:
        assert not command['timeout'] and not command['launch_error']
        for stream in ['stdout', 'stderr']:
            b = (P / (command['kind'] + '.' + stream)).read_bytes()
            assert len(b) == command[stream + '_bytes'] and sha(b) == command[stream + '_sha256']
    assert commands[0]['exit'] == commands[1]['exit'] == 0
    assert commands[2]['exit'] == expected_exit
    assert json.loads((P / 'runtime.stdout').read_bytes()) == cases
    for name in ['compile.stdout', 'compile.stderr', 'runtime.stderr']:
        assert (P / name).read_bytes() == b''
    actual_inputs = [arg for arg in commands[1]['argv'] if arg.endswith('.swift')]
    assert actual_inputs == manifest['compiler_inputs'] and len(actual_inputs) == 5
    for path in actual_inputs:
        relative = path.split('/' + phase + '/', 1)[1]
        assert (P / relative).is_file()
    normalize = lambda value: json.dumps(value, sort_keys=True).replace(NATIVE + '/' + phase, '<PHASE>')
    phases[phase] = {
        'result_sha256': sha((P / 'RESULT.json').read_bytes()), 'cases_sha256': sha((P / 'CASES.json').read_bytes()),
        'inputs_sha256': sha((P / 'INPUTS.json').read_bytes()), 'compile_exit': 0,
        'runtime_exit': expected_exit, 'strict_wrapper_exit': expected_exit, 'outer_exit': expected_exit,
        'product': {'pass': expected_counts[0], 'fail': expected_counts[1], 'total': 80},
        'separate_qualification': {'pass': 4, 'fail': 0}, 'whole_originals': 3,
        'source_references_only': 3, 'compiler_inputs': 5, 'full_owned_group_terminal': True,
        'cleanup_signals': 0, 'inputs_unchanged': True, 'host': result['host'], 'platform': result['platform'],
        'compiler': launch['compiler'], 'sdk': launch['sdk'], 'python': launch['python'],
        'normalized_effective_environment': normalize(launch['child_environment']),
        'normalized_compile_argv': normalize(commands[1]['argv']),
        'foundationReferences': cases['foundationReferences'],
        'compile_seconds': commands[1]['seconds'], 'runtime_seconds': commands[2]['seconds'],
        'compile_stderr_bytes': 0, 'runtime_stderr_bytes': 0,
        'version_stderr': (P / 'compiler-version.stderr').read_text(),
        'launch_sha256': sha((R / (phase + '-LAUNCH.json')).read_bytes()),
        'after_sha256': sha((R / (phase + '-AFTER.json')).read_bytes()),
    }
    all_cases.append(cases)

for field in ['host', 'platform', 'compiler', 'sdk', 'python', 'normalized_effective_environment',
              'normalized_compile_argv', 'foundationReferences', 'version_stderr']:
    assert phases['baseline02'][field] == phases['candidate01'][field], field
assert all_cases[0]['qualification'] == all_cases[1]['qualification']
changes = []
for a, b in zip(all_cases[0]['product'], all_cases[1]['product']):
    assert a['name'] == b['name'] and a['expectedJSON'] == b['expectedJSON']
    if a['actualJSON'] != b['actualJSON']:
        changes.append({'name': a['name'], 'before': json.loads(a['actualJSON']),
                        'after': json.loads(b['actualJSON']), 'expected': json.loads(a['expectedJSON'])})
assert len(changes) == 29
assert [x['name'] for x in changes] == [x['name'] for x in all_cases[0]['product'] if not x['passed']]
a = base_cache[PRODUCT].decode(); b = (W / PRODUCT).read_text(); inverse = b
members = []
for signature in ['    static func normalizedRange(of needle:', '    private static func normalized(_ value:']:
    old, new = member(a, signature), member(b, signature)
    assert inverse.count(new) == 1
    inverse = inverse.replace(new, old)
    members.append({'signature': signature.strip(), 'before_sha256': sha(old.encode()), 'after_sha256': sha(new.encode())})
assert inverse == a and sha(a.encode()) == BEFORE and sha(b.encode()) == AFTER
assert sha((W / RUNNER).read_bytes()) == FIXTURE
initial = read_json(R / 'baseline01/RESULT.json')
assert not initial['qualified'] and initial['qualification_fail'] == 1
assert read_json(R / 'baseline01-AFTER.json')['ownProcessGroup'] == []
initial_case = read_json(R / 'baseline01/CASES.json')
assert [x['name'] for x in initial_case['qualification'] if not x['passed']] == ['foundation.contextual_lowercase']
record = {
    'schema': 'otz-annotation-normalized-range-pair/1', 'at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'qualified_pair': True, 'base': BASE, 'branch': 'otz/completion-annotation-normalized-range-20261204',
    'product': {'path': PRODUCT, 'before_sha256': BEFORE, 'after_sha256': AFTER, 'two_members': members,
                'all_other_bytes_exact': True}, 'runner': {'path': RUNNER, 'sha256': FIXTURE},
    'controller_sha256': CONTROLLER,
    'raw': {'archive': archive.name, 'sha256': sha(archive.read_bytes()), 'bytes': archive.stat().st_size,
            'index_sha256': sha(index_bytes), 'files': 92, 'tar_members': 93, 'all_mirrored_bytes_rehashed': True},
    'phases': phases, 'qualified_input_snapshots': inputs_join, 'generated_reconstructions': generated_join,
    'expected_product_names': expected_product, 'separate_qualification_names': expected_setup,
    'changed_product_observations': changes, 'unchanged_product_observations': 51,
    'unqualified_predecessor': {'phase': 'baseline01', 'result': initial,
        'reason': 'Independent Swift String lowercase reference produced [959,963], not assumed [959,962].',
        'status': 'UNQUALIFIED_RETAINED; no product acceptance; seven-literal fixture correction before qualified baseline02.'},
    'boundaries': [
        'Three complete original Foundation files plus two explicit fixture files; no product instrumentation, extracted replacement or duplicated normalizer.',
        'Memory repository read/equivalence ports; unused metadata ports fail fast. No database, identity persistence, editor, reader UI, App, SDK or original diagnostic execution.',
        'Whole-string Swift lowercased output remains original. Current observed Greek profile uses non-final sigma; no claim of final-sigma contextual behavior on this runtime.',
        'Both independent partial-prefix NSString reference searches returned NSNotFound. Their rejection controls pass; acceptance/projection of such a prefix was not demonstrated on this runtime.',
        'Literal original UTF16 intervals/excerpts are independent; removed-mark/directional trailing-span policy, original exact-first resolution/filter/sort/metadata behavior are preserved.',
        'Only baseline02/candidate01 is a matched acceptance pair. Earlier runner7098/PREPARE01 and runner3eff/unqualified baseline01 remain historical artifacts.',
        'Recorded durations are component observations, not a performance benchmark. Framework binaries are not individually hashed; actual host/compiler/SDK settings/environment and full source snapshots are bound.',
    ],
    'publication': 'Pending immutable isolated-branch publication; current candidate bound to exact worktree bytes.',
}
target = E / 'PAIR-QUALIFICATION.json'
with target.open('x') as f:
    json.dump(record, f, ensure_ascii=False, indent=2); f.write('\n')
print(json.dumps({'path': str(target), 'sha256': sha(target.read_bytes()),
                  'raw_files': 92, 'qualified_snapshots': len(inputs_join),
                  'generated_reconstructions': len(generated_join), 'changed_controls': len(changes),
                  'product_pair': [[51, 29], [80, 0]], 'qualification': [4, 4]}))
