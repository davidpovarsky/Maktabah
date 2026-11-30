import ast
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path('/home/ubuntu/otzaria-wave3-current-sdk-ownership-composition-20261130')
BASE = 'bcb77efeca0be22c018f7e4c5a4dff8d6e496ccf'
CANONICAL = '54365005d203732bbb3d92d309cdb4ad2ba61e6b'
CONTROL = Path('/home/ubuntu/otzaria-current-sdk-ownership-composition-controls-20261130-r1')
PRIOR = ROOT / 'docs/hq-integration/current-hosted-logging-adoption-20261130'
OUT = ROOT / 'docs/hq-integration/current-hosted-ownership-composition-20261130'


def git(*args):
    return subprocess.check_output(['runuser', '-u', 'ubuntu', '--', 'git',
        '--no-optional-locks', '-C', str(ROOT), *args],
        env={**os.environ, 'GIT_NO_LAZY_FETCH': '1'})


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def record(raw):
    return {'bytes': len(raw), 'sha256': sha(raw)}


def methods(raw, name):
    tree = ast.parse(raw)
    cls = next(n for n in tree.body if isinstance(n, ast.ClassDef) and n.name == name)
    return sorted(n.name for n in cls.body if isinstance(n, ast.FunctionDef) and n.name.startswith('test_'))


assert git('rev-parse', 'HEAD').decode().strip() == BASE
assert not OUT.exists(), 'Do not replace an existing evidence packet'
canonical_receipt = json.loads((PRIOR / 'controls/FINAL-CONTROLS.json').read_bytes())
compatibility = json.loads((PRIOR / 'controls/UPSTREAM-COMPATIBILITY-RESULT.json').read_bytes())
inverse = json.loads((PRIOR / 'controls/EXACT-INVERSES.json').read_bytes())
source_reuse = json.loads((PRIOR / 'controls/reused-source-composition/RESULT.json').read_bytes())
current_result = json.loads((CONTROL / 'RESULT.json').read_bytes())
assert current_result['status'] == 'PASS'
assert (current_result['tests'], current_result['failures'], current_result['errors'], current_result['skipped']) == (35, 0, 0, 0)
assert sha((CONTROL / 'CONTROL_LOG.txt').read_bytes()) == current_result['control_log_sha256']
for path, expected in current_result['source_sha256'].items():
    assert sha((ROOT / path).read_bytes()) == expected, path

canonical_sources = {}
for path, expected in canonical_receipt['tested_files'].items():
    raw = (ROOT / path).read_bytes()
    assert record(raw) == expected, path
    assert raw == git('show', CANONICAL + ':' + path), path
    canonical_sources[path] = expected

# The original transport tests and their unchanged adapters are also compared
# with the exact canonical commit; no historical result is rerun or rewritten.
additional_dependencies = [
    'Scripts/CI/test-original-editor-hosted-admission.py',
    'Scripts/CI/test_original_editor_shared_runtime.py',
    'Scripts/CI/restore-original-editor-distribution.py',
    'Scripts/CI/original_editor_local_admission.py',
    'Scripts/CI/original-editor-hosted-files-miniapps-public-contract.json',
    'Scripts/CI/original_editor_hanlin_equivalence.py',
    'Scripts/CI/miniapps-source-equivalence-9565-9bcdecfc.json',
    'Scripts/CI/prepare-hanlin-sdk.py',
]
dependency_identity = {}
for path in additional_dependencies:
    raw = (ROOT / path).read_bytes()
    assert raw == git('show', CANONICAL + ':' + path), path
    dependency_identity[path] = record(raw)

historical_files = {}
for path in sorted(PRIOR.rglob('*')):
    if not path.is_file():
        continue
    relative = path.relative_to(ROOT).as_posix()
    raw = path.read_bytes()
    assert raw == git('show', CANONICAL + ':' + relative), relative
    historical_files[relative] = record(raw)

log_counts = {}
for name, count in [
    ('controls/final-test_original_editor_current_hosted_ownership.py.log', 27),
    ('controls/final-test_original_editor_shared_runtime.py.log', 24),
    ('controls/final-original-hosted-admission-controls.log', 46),
    ('controls/test_original_editor_hosted_device_signature.py.log', 13),
    ('controls/source-preparation/unittest.log', 19),
    ('controls/reused-source-composition/CONTROLS.log', 18),
]:
    raw = (PRIOR / name).read_bytes()
    text = raw.decode()
    assert re.findall(r'Ran (\d+) tests? in', text) == [str(count)], name
    if name == 'controls/reused-source-composition/CONTROLS.log':
        # This retained original driver prints its exact JSON result after
        # unittest's OK line. Preserve both parts instead of expecting EOF.
        prefix, trailer = text.rsplit('\nOK\n', 1)
        assert json.loads(trailer) == source_reuse
    else:
        assert text.rstrip().endswith('OK'), name
    log_counts[name] = {**record(raw), 'tests': count, 'executed_in_this_composition': False}
for row in canonical_receipt['results']:
    assert sha((PRIOR / row['log_path']).read_bytes()) == row['log_sha256']
preparation_result = json.loads((PRIOR / 'controls/source-preparation/RESULT.json').read_bytes())
for row in compatibility['results']:
    if row['test'] == 'test_original_editor_hosted_device_signature.py':
        assert sha((PRIOR / 'controls/test_original_editor_hosted_device_signature.py.log').read_bytes()) == row['log_sha256']
    else:
        # The original source-preparation driver writes unittest.log separately
        # and prints only this exact ordered summary to stdout. The upstream
        # wrapper's log hash binds that stdout, not the separate unittest log.
        order = ['status', 'scope', 'tests', 'failures', 'errors', 'skipped', 'git',
                 'transport', 'github_requests', 'apple_or_native_tests', 'sdk_acceptance_granted']
        printed = (json.dumps({key: preparation_result[key] for key in order}) + '\n').encode()
        assert sha(printed) == row['log_sha256']
for path, expected in preparation_result['inputs'].items():
    assert record((ROOT / path).read_bytes()) == expected, path
for row in inverse['rows']:
    assert sha((ROOT / row['path']).read_bytes()) == row['candidate_sha256']
assert source_reuse['tests'] == 18 and source_reuse['status'] == 'PASS'
for path, expected in source_reuse['tested_files'].items():
    if path == 'Scripts/CI/original_editor_shared_runtime.py':
        row = next(r for r in inverse['rows'] if r['path'] == path)
        assert row['restored_sha256'] == expected
    else:
        assert sha((ROOT / path).read_bytes()) == expected

scope_path = 'Scripts/CI/test_shared_host_product_scope.py'
generator_test_path = 'Scripts/CI/SDKPrivateMirror/test_prepare_hosted_admissions.py'
old_scope = methods(git('show', BASE + ':' + scope_path), 'ProductScopeControls')
new_scope = methods((ROOT / scope_path).read_bytes(), 'ProductScopeControls')
assert old_scope == new_scope and len(old_scope) == 23
old_generator = methods(git('show', BASE + ':' + generator_test_path), 'PreparationControls')
new_generator = methods((ROOT / generator_test_path).read_bytes(), 'PreparationControls')
assert len(old_generator) == 10 and len(new_generator) == 12
assert set(old_generator).issubset(new_generator)

preserved = {}
for path in [
    'Scripts/CI/hq-original-editor-app-target.rb',
    'Scripts/CI/hq-original-editor-ruby-context.rb',
    'Scripts/CI/original_editor_shared_product_ownership.rb',
    'Scripts/CI/test_original_editor_shared_product_ownership.rb',
    'Scripts/CI/final_integration_source.py',
    'Scripts/CI/final-integration-source.inputs.json',
    'Scripts/CI/hq-stage2-focused-apple.inputs.json',
    'Scripts/CI/hq-stage2-otzaria-test-additions.json',
]:
    raw = (ROOT / path).read_bytes()
    assert raw == git('show', BASE + ':' + path), path
    preserved[path] = record(raw)
product_trees = {name: git('rev-parse', BASE + ':' + name).decode().strip()
    for name in ['Source', 'Vendor', 'Maktabah.xcodeproj', 'Maktabah-iOSUITests', 'MiniApps']}
assert not git('diff', '--name-only', '--', *product_trees).strip()

own_paths = [
    'Scripts/CI/SDKPrivateMirror/prepare_hosted_admissions.py',
    generator_test_path, scope_path,
]
composition_sources = {path: record((ROOT / path).read_bytes()) for path in own_paths}
receipt = {
    'schema': 'otzaria.current-hosted-ownership-composition/1',
    'status': 'PASS_SOURCE_COMPOSITION_ONLY',
    'observed_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'base': BASE, 'canonical_source': CANONICAL,
    'reviewed_sdk_source': 'bd9f405238e466d3a988f104fc18d2098cc29bf2',
    'reviewed_sdk_tree': 'e4fbbb1136db3ad0576088124f67cf619bc7ff20',
    'current_source_review_sha256': 'd606a228210f6f53a69733d8d306161562683543441bde4c806efd83af7d3c0d',
    'canonical_tested_sources_exact': canonical_sources,
    'canonical_additional_dependencies_exact': dependency_identity,
    'canonical_evidence_exact': historical_files,
    'canonical_control_logs_reused': log_counts,
    'source_preparation_wrapper_stdout': {
        'sha256': sha(printed),
        'verification': 'Deterministically reproduced only the original printed summary from the retained RESULT and unchanged driver print statement; no test execution or new raw-log claim.',
        'separate_retained_unittest_log_sha256': sha((PRIOR / 'controls/source-preparation/unittest.log').read_bytes()),
    },
    'canonical_129_controls_reexecuted': False,
    'canonical_four_driver_inverses_reexecuted': False,
    'historical_18_source_control_scope': {
        'receipt_unchanged': True,
        'source_verifier_and_contract_bytes_unchanged': True,
        'runtime_was_original_34403': True,
        'current_runtime_original_logic_bound_by_canonical_exact_inverse': True,
        'current_runtime_integration_covered_separately_by_canonical_and_new_controls': True,
        'whole_historical_runtime_receipt_relabelled_as_current': False,
        'reexecuted': False,
    },
    'composition_sources': composition_sources,
    'original_23_scope_controls_retained': old_scope,
    'original_10_generator_controls_retained': old_generator,
    'new_generator_controls': sorted(set(new_generator) - set(old_generator)),
    'actual_composition_result': {**record((CONTROL / 'RESULT.json').read_bytes()),
        'path': 'COMPOSITION_RESULT.json', 'tests': 35, 'failures': 0, 'errors': 0, 'skipped': 0},
    'actual_composition_log': {**record((CONTROL / 'CONTROL_LOG.txt').read_bytes()), 'path': 'COMPOSITION_LOG.txt'},
    'product_trees_preserved': product_trees,
    'original_ruby_and_final_source_files_preserved': preserved,
    'future_sdk_profile_obligation': {
        'source': '65bc46aa427e2b82852205678425ee80911728ec',
        'tree': '6e241a1ad3a68d29cb0993faaa7657e8b2178c0d',
        'status': 'NOT_ADMITTED_REQUIRES_SEPARATE_EXACT_SOURCE_REVIEW_AND_EXPLICIT_SELECTOR',
        'canonical_bd9_profile_must_not_admit_it': True,
    },
    'sdk_qualified': False, 'native_qualified': False, 'app_qualified': False,
    'release_qualified': False, 'final_bindings_generated': False,
    'native_commands': 0, 'new_network_requests': 0,
}
OUT.mkdir(parents=True)
for source, name in [('RESULT.json', 'COMPOSITION_RESULT.json'), ('CONTROL_LOG.txt', 'COMPOSITION_LOG.txt'),
                     ('INVOCATION.json', 'COMPOSITION_INVOCATION.json'), ('DRIVER_STDERR.txt', 'COMPOSITION_STDERR.txt')]:
    shutil.copyfile(CONTROL / source, OUT / name)
(OUT / 'SOURCE_HANDOFF.json').write_text(json.dumps(receipt, indent=2, sort_keys=True) + '\n')
for path in [OUT, *OUT.rglob('*')]:
    os.chown(path, 1001, 1001)
print(json.dumps({'status': receipt['status'], 'source_handoff': str(OUT / 'SOURCE_HANDOFF.json'),
    'source_handoff_sha256': sha((OUT / 'SOURCE_HANDOFF.json').read_bytes()),
    'composition_result_sha256': sha((OUT / 'COMPOSITION_RESULT.json').read_bytes()),
    'canonical_exact_source_files': len(canonical_sources),
    'canonical_exact_evidence_files': len(historical_files),
    'fresh_controls': 35, 'reused_canonical_controls': 129, 'historical_source_controls': 18,
    'preserved_product_trees': product_trees}, indent=2))
