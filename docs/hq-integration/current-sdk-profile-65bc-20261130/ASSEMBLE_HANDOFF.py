import ast
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path('/home/ubuntu/otzaria-wave3-current-sdk-profile-65bc-20261130')
BASE = '27c6dbcdbc1591037039c45cc921065dec17a58a'
OUT = ROOT / 'docs/hq-integration/current-sdk-profile-65bc-20261130'
TEST = 'Scripts/CI/test_current_hosted_source_profiles.py'
PREFIX = '/home/ubuntu/otzaria-current-sdk-profile-65bc-controls-20261130-r'


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def rec(path):
    raw = path.read_bytes()
    return {'bytes': len(raw), 'sha256': sha(raw)}


def git(*args):
    return subprocess.check_output(['runuser', '-u', 'ubuntu', '--', 'git', '--no-optional-locks',
        '-C', str(ROOT), *args], env={**os.environ, 'GIT_NO_LAZY_FETCH': '1'})


def nodes(text):
    return {(type(node).__name__, node.name): ast.get_source_segment(text, node)
            for node in ast.walk(ast.parse(text)) if isinstance(node, (ast.FunctionDef, ast.ClassDef))}


assert not OUT.exists()
assert git('rev-parse', 'HEAD').decode().strip() == BASE
attempts = []
sources = []
all_passed = {}
for index, expected in [(1, (21, 0, 6)), (2, (6, 1, 0)), (3, (1, 0, 0))]:
    folder = Path(PREFIX + str(index))
    result = json.loads((folder / 'RESULT.json').read_bytes())
    log = (folder / 'CONTROL_LOG.txt').read_text()
    assert (result['tests'], result['failures'], result['errors']) == expected
    assert result['skipped'] == 0 and sha(log.encode()) == result['control_log_sha256']
    rows = re.findall(r'^(test_\S+) \(([^\n]+)\) \.\.\. (ok|FAIL|ERROR)$', log, re.MULTILINE)
    assert len(rows) == result['tests']
    passed = [name for name, _, status in rows if status == 'ok']
    assert len(passed) == expected[0] - expected[1] - expected[2]
    for name in passed:
        assert name not in all_passed, 'An already passed case was unnecessarily repeated'
        all_passed[name] = index
    raw = (folder / 'INPUT_test_current_hosted_source_profiles.py').read_bytes() if index < 3 else (ROOT / TEST).read_bytes()
    assert sha(raw) == result['source_sha256'][TEST]
    sources.append(raw.decode())
    for path, digest in result['source_sha256'].items():
        if path != TEST:
            assert sha((ROOT / path).read_bytes()) == digest, path
    attempts.append({'attempt': index, 'result': rec(folder / 'RESULT.json'),
        'log': rec(folder / 'CONTROL_LOG.txt'), 'input_test_source': {'bytes': len(raw), 'sha256': sha(raw)},
        'status': result['status'], 'tests': result['tests'], 'failures': result['failures'],
        'errors': result['errors'], 'passed_case_names': passed,
        'refusal_subcases_actually_executed': 104 if index == 2 else 0})

assert len(all_passed) == 21
first, second, final = [nodes(text) for text in sources]
for name in attempts[0]['passed_case_names']:
    if ('FunctionDef', name) in first:
        assert first['FunctionDef', name] == final['FunctionDef', name], name
    # The other eight assertions are byte-identical imported canonical/generator
    # files, already authenticated against all three actual run input maps.
for name in attempts[1]['passed_case_names']:
    assert second['FunctionDef', name] == final['FunctionDef', name], name
for name in ('sha', 'git', 'load', 'import_copy', 'metadata'):
    assert first['FunctionDef', name] == final['FunctionDef', name], name
for name in ('fixture', 'retarget'):
    assert second['FunctionDef', name] == final['FunctionDef', name], name
assert first['ClassDef', 'AdditionalSourceOriginalGateControls'] == final['ClassDef', 'AdditionalSourceOriginalGateControls']
old_line = "fixture.config.update(fixture.identity, source_tree=review['sdk_source_tree'])"
new_line = "fixture.config.update(source_sha=review['sdk_source_sha'], source_tree=review['sdk_source_tree'])"
assert first['FunctionDef', 'retarget'].replace(old_line, new_line) == final['FunctionDef', 'retarget']

preserved_paths = [
    'Scripts/CI/current-hosted-sdk-ownership-review.json',
    'Scripts/CI/original_editor_hosted_admission.py',
    'Scripts/CI/original_editor_shared_runtime.py',
    'Scripts/CI/hq-original-editor-app-target.rb',
    'Scripts/CI/hq-original-editor-ruby-context.rb',
    'Scripts/CI/original_editor_shared_product_ownership.rb',
    'Scripts/CI/SDKPrivateMirror/test_prepare_hosted_admissions.py',
    'Scripts/CI/test_original_editor_current_hosted_ownership.py',
    'Scripts/CI/final_integration_source.py',
    'Scripts/CI/final-integration-source.inputs.json',
    'Scripts/CI/hq-stage2-focused-apple.inputs.json',
    'Scripts/CI/hq-stage2-otzaria-test-additions.json',
]
preserved = {}
for path in preserved_paths:
    assert (ROOT / path).read_bytes() == git('show', BASE + ':' + path), path
    preserved[path] = rec(ROOT / path)
products = {name: git('rev-parse', BASE + ':' + name).decode().strip()
            for name in ['Source', 'Vendor', 'Maktabah.xcodeproj', 'Maktabah-iOSUITests', 'MiniApps']}
assert not git('diff', '--name-only', '--', *products).strip()

paths = ['Scripts/CI/original_editor_current_hosted_ownership.py',
         'Scripts/CI/SDKPrivateMirror/prepare_hosted_admissions.py',
         'Scripts/CI/test_shared_host_product_scope.py', TEST,
         'Scripts/CI/current-hosted-sdk-ownership-review-65bc46aa.json']
handoff = {
    'schema': 'otzaria.exact-source-profile-adoption/1',
    'status': 'PASS_SOURCE_ONLY_21_CASE_COVERAGE_WITH_PRESERVED_FAILED_ATTEMPTS',
    'observed_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'base': BASE, 'files': {path: rec(ROOT / path) for path in paths},
    'sdk_source': '65bc46aa427e2b82852205678425ee80911728ec',
    'sdk_tree': '6e241a1ad3a68d29cb0993faaa7657e8b2178c0d',
    'source_review_sha256': '73b5192ed0c5ed10c5cacce80196f5132a72827e7c4168522893bdccc0f1e756',
    'canonical_bd9_review_unchanged': True,
    'independent_profile_review': {'path': 'docs/hq-integration/sdk-source-profile-65bc-independent-review-20261130/SOURCE_REVIEW.json',
        'sha256': '8470f8d184dd9e7b17fe0c0918f00788e02c6cf65fdcf8a6cc7e25f665a3cb4c'},
    'independent_consumer_source_review': {'path': 'docs/hq-integration/sdk-source-profile-65bc-independent-review-20261130/CONSUMER_FOLLOWUP_REVIEW.json',
        'sha256': '0ce967d5794c6f612b1fb7240b17d397223019cdd0c4a3853e18cc60f5397b22'},
    'independent_reviews_adopted_separately_by_root': True,
    'attempts': attempts, 'unique_passing_cases': all_passed,
    'unique_passing_case_count': 21, 'actual_refusal_subcases': 104,
    'first_attempt_metadata_limit': 'The first receipt records 104 planned subcases as a constant; its six fixture errors mean those subcases did not execute then. The actual 104 executed and passed in attempt two.',
    'reuse_basis': 'All production/profile/imported fixture inputs are exact across attempts. Unchanged successful method bodies and their used helpers were compared. Only six failed setup cases and then one negative reuse assertion repeated.',
    'historical_baseline_only': {
        'canonical_129_receipt': 'docs/hq-integration/current-hosted-logging-adoption-20261130/controls/FINAL-CONTROLS.json',
        'composition_35_receipt': 'docs/hq-integration/current-hosted-ownership-composition-20261130/COMPOSITION_RESULT.json',
        'not_claimed_to_test_the_new_whole_helper': True,
        'unchanged_predicate_bodies_and_drivers_compared_by_new_focused_control': True,
    },
    'preserved_files': preserved, 'product_trees_preserved': products,
    'only_explicit_reviewed_source_pairs_eligible': True,
    'unfinished_or_failed_whole_run_remains_refused': True,
    'sdk_acceptance_granted': False, 'native_acceptance_granted': False,
    'app_acceptance_granted': False, 'release_acceptance_granted': False,
    'final_bindings_generated': False, 'hosted_admission_configs_generated': False,
    'native_commands': 0, 'new_network_operations': 0,
}
OUT.mkdir(parents=True)
for index in (1, 2, 3):
    source = Path(PREFIX + str(index)); target = OUT / ('attempt-' + str(index)); target.mkdir()
    for name in ['RESULT.json', 'CONTROL_LOG.txt', 'INVOCATION.json', 'DRIVER_STDERR.txt']:
        shutil.copyfile(source / name, target / name)
    if index < 3:
        shutil.copyfile(source / 'INPUT_test_current_hosted_source_profiles.py', target / 'INPUT_test_current_hosted_source_profiles.py')
(OUT / 'SOURCE_HANDOFF.json').write_text(json.dumps(handoff, sort_keys=True, indent=2) + '\n')
for path in [OUT, *OUT.rglob('*')]: os.chown(path, 1001, 1001)
print(json.dumps({'status': handoff['status'], 'source_handoff': str(OUT / 'SOURCE_HANDOFF.json'),
    'source_handoff_sha256': sha((OUT / 'SOURCE_HANDOFF.json').read_bytes()),
    'unique_passing_cases': len(all_passed), 'attempts': [{key: row[key] for key in ['attempt', 'status', 'tests', 'failures', 'errors', 'result', 'log']} for row in attempts]}, indent=2))
