"""Read frozen History evidence; never execute a fixture or alter its receipts."""
import ast
import datetime
import hashlib
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent
BASE = ROOT / 'mac1-partial' / 'raw'
CONT = ROOT / 'candidate-continuation-owned-namespace'
RAW = CONT / 'raw'
PINS = {
    'baseline_admission': (BASE / 'ADMISSION.json', 'f4cf72ba5f94cd7933ecd425a2c7439ab1069bcef64ea47be2b141bd2be30cac'),
    'baseline_result': (BASE / 'RESULT.json', 'aa1bb2538f879520253e4dd236f8cd23e9f05dda211105a60a25ab4ce560ea19'),
    'baseline_closure': (BASE / 'INDEPENDENT_CLOSURE.json', 'cd9d9dbd7b713a3b26021b2dfacc0d761b284e82f8ee0fae4adba7dfaa5e2fc1'),
    'candidate_admission': (RAW / 'ADMISSION.json', 'e96edcdc82b6b8d393cf44df1baeeac2a2cf484569b65b2a57b31e17f822cbf9'),
    'candidate_result': (RAW / 'RESULT.json', 'b834ff58dcd134f8f46fb2c8e13ed2c1393fe48c7a906680245669c8cdd71fef'),
    'candidate_closure': (RAW / 'INDEPENDENT_CLOSURE.json', '572b1c1ee829094c8a15609662531d6450cb9465e0bab0888ae5353290dd7505'),
}

def sha(data):
    return hashlib.sha256(data).hexdigest()

def stamp(text):
    return datetime.datetime.fromisoformat(text).timestamp()

def read_json(path):
    return json.loads(path.read_bytes())

receipts = {}
for key, (path, expected) in PINS.items():
    data = path.read_bytes()
    assert sha(data) == expected, ('immutable_receipt_hash', key)
    receipts[key] = json.loads(data)

ba, br, bc = (receipts['baseline_' + x] for x in ['admission', 'result', 'closure'])
ca, cr, cc = (receipts['candidate_' + x] for x in ['admission', 'result', 'closure'])
assert br['status'] == cr['status'] == 'REFUSED_OR_ABORTED'
assert br['error'].startswith('capacity_gate_failed:')
assert cr['error'] == 'list indices must be integers or slices, not str'
assert br['component_execution_status'] == cr['component_execution_status'] == 'REFUSED_OR_ABORTED'

payload = read_json(CONT / 'payload_PREPARED_NO_GRANT.json')
assert len(payload['inputs']) == 10
assert sum(len(v['content'].encode()) for v in payload['inputs'].values()) == 129454
source_manifest = []
for filename, key in ba['source_files'].items():
    v = payload['inputs'][key]
    data = v['content'].encode()
    h = sha(data)
    blob = hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
    assert h == v['sha256'] == ba['inputs'][key]['sha256'] == ca['inputs'][key]['sha256']
    assert blob == v['git_blob_sha'] == ba['inputs'][key]['git_blob_sha'] == ca['inputs'][key]['git_blob_sha']
    assert br['source_input_sha256'][filename] == cr['source_input_sha256'][filename] == h
    for closure in [bc, cc]:
        rows = [r for r in closure['source_input_readback'] if r['path'] == filename]
        assert len(rows) == 1 and rows[0]['exact'] is True
        assert rows[0]['expected_sha256'] == rows[0]['observed_sha256'] == rows[0]['terminal_sha256'] == h
        assert rows[0]['expected_git_blob'] == rows[0]['observed_git_blob'] == blob
    source_manifest.append({'path': filename, 'sha256': h, 'git_blob': blob})
assert ba['source_files'] == ca['source_files']
driver = payload['inputs']['driver']['content']
assert sha(driver.encode()) == '4c15815a79a1bdf0d724ba7d9c45dcf0d009324b148665060d5cef719abbc903'
assert 'let suite = UserDefaults.suitePrefix + UUID().uuidString' in driver
assert 'selectSuite(suite, requireEmpty: true)' in driver

# Count the original check calls, including its six-check retained() helper.
# The whole Driver is pinned above; this does not substitute any oracle.
retained = driver.split('static func retained(', 1)[1].split('static func run(', 1)[0]
retained_count = len(re.findall(r'\bcheck\(', retained))
assert retained_count == 6
body = driver.split('static func all() {', 1)[1].split('static func verifyRestart(', 1)[0]
matches = list(re.finditer(r'run\("([^"]+)"\)', body))
expected = []
for i, match in enumerate(matches):
    part = body[match.end():matches[i + 1].start() if i + 1 < len(matches) else len(body)]
    count = len(re.findall(r'\bcheck\(', part)) + retained_count * len(re.findall(r'\bretained\(c, source:', part))
    expected.append((match.group(1), count))
restart_body = driver.split('static func verifyRestart(', 1)[1].split('static func finish()', 1)[0]
assert 'CaseResult(name: "independent_process_restart"' in restart_body
expected.append(('independent_process_restart', len(re.findall(r'\bcheck\(', restart_body))))
assert len(expected) == 17 and sum(count for _, count in expected) == 112
assert sum(count for _, count in expected[:-1]) == 108 and expected[-1][1] == 4

def verify_variant(directory, admission, result, label, expected_failed):
    phases = [p for p in result['phases'] if p['name'] in [label + '-producer-run', label + '-restart-run']]
    assert [p['name'] for p in phases] == [label + '-producer-run', label + '-restart-run']
    combined = []
    for phase, count, assertions in zip(phases, [16, 1], [108, 4]):
        stdout = (directory / (phase['name'] + '.stdout.log')).read_bytes()
        stderr = (directory / (phase['name'] + '.stderr.log')).read_bytes()
        assert sha(stdout) == phase['stdout_sha256'] and sha(stderr) == phase['stderr_sha256']
        actual = json.loads(stdout)
        assert actual == phase['case_result'] and not actual.get('setupError')
        assert len(actual['cases']) == actual['caseCount'] == count
        assert sum(c['assertions'] for c in actual['cases']) == actual['assertions'] == assertions
        failures = sum(bool(c['failures']) for c in actual['cases'])
        assert failures == actual['failed'] and actual['passed'] == count - failures
        assert phase['returncode'] == (1 if failures else 0)
        combined.extend(actual['cases'])
    assert [(c['name'], c['assertions']) for c in combined] == expected
    assert sum(bool(c['failures']) for c in combined) == expected_failed
    producer, restart = phases
    assert producer['pid'] != restart['pid']
    assert producer['completed_utc'] < restart['started_utc']
    plan = producer['case_result']['restart']
    assert restart['command'] == [producer['command'][0], '--verify-restart', plan['root'], plan['folder'], plan['suite'], plan['expected']]
    boundary = [r for r in result['restart_boundaries'] if r['variant'] == label]
    assert len(boundary) == 1 and boundary[0]['producer_pid'] == producer['pid']
    assert boundary[0]['original_database_handles_retired_by_producer_exit'] is True
    assert stamp(producer['completed_utc']) <= stamp(boundary[0]['observed_absent_utc']) < stamp(restart['started_utc'])
    v = result['variants'][label]
    assert v['cases'] == 17 and v['assertions'] == 112 and v['failed'] == expected_failed and v['passed'] == 17 - expected_failed
    assert v['producer_pid'] == producer['pid'] and v['restart_pid'] == restart['pid']
    assert 0 < v['combined_run_elapsed_seconds'] <= 5
    assert stamp(restart['completed_utc']) - stamp(producer['started_utc']) <= 5
    return [{'name': c['name'], 'assertions': c['assertions'], 'failures': c['failures']} for c in combined]

baseline_cases = verify_variant(BASE, ba, br, 'baseline', 11)
candidate_cases = verify_variant(RAW, ca, cr, 'candidate', 0)
assert set(br['variants']) == {'baseline'} and set(cr['variants']) == {'candidate'}
assert len(cr['phases']) == 2  # No baseline replay and no new compilation.
assert cr['prior_baseline'] == br['variants']['baseline'] == ca['continuation_provenance']['baseline']
compiles = [p for p in br['phases'] if p['name'].endswith('-compile')]
assert [p['name'] for p in compiles] == ['baseline-compile', 'candidate-compile']
for phase in compiles:
    assert phase['returncode'] == 0 and 0 <= phase['elapsed_seconds'] <= 45
    for stream in ['stdout', 'stderr']:
        assert sha((BASE / (phase['name'] + '.' + stream + '.log')).read_bytes()) == phase[stream + '_sha256']
    label = phase['name'].split('-')[0]
    assert phase['command'] == [ba['swiftc'], '-parse-as-library', '-swift-version', '6', '-strict-concurrency=complete', '-j', '1', '-sdk', ba['sdk'], '-module-cache-path', ba['root'] + '/cache', 'SQLiteDatabase.swift', 'SyncPendingStore.swift', 'ReadingEntry.swift', 'Array+Chunked.swift', 'HistoryDatabaseManager_' + label + '.swift', 'FixturePorts.swift', 'Driver.swift', '-lsqlite3', '-o', ba['root'] + '/' + label + '-migration']
assert ba['swiftc'] == ca['swiftc'] and ba['swift_version'] == ca['swift_version'] and ba['sdk'] == ca['sdk']
binary = '87faf45fdd1f1fe18907b91d90f3816d851a8d5c1c7acfe4aa6637ecca49c184'
assert ca['continuation_provenance']['files']['candidate-migration']['sha256'] == cr['retained_candidate_binary_sha256'] == cc['compiled_binary_readback']['sha256'] == binary
assert cc['compiled_binary_readback']['bytes'] == ca['continuation_provenance']['files']['candidate-migration']['bytes'] == 615536
provenance = read_json(ROOT / 'mac1-partial' / 'BINARY_PROVENANCE.json')
assert provenance['files']['candidate-migration']['sha256'] == binary

for label, admission, result, closure in [('baseline', ba, br, bc), ('candidate', ca, cr, cc)]:
    assert admission['whole_seconds_budget'] == result['whole_budget_seconds'] == 120
    assert result['terminal_reserve_seconds'] == 15
    assert admission['new_bytes_budget'] == 128 * 2**20 and admission['aggregate_rss_budget'] == 512 * 2**20
    assert result['terminal_errors'] == [] and result['completed_within_whole_budget'] is True
    assert stamp(result['completed_utc']) <= admission['deadline_epoch']
    # entry_utc is rounded to six decimal places; the original epoch keeps
    # binary float precision. Only this representation comparison tolerates
    # one microsecond; all actual phase/deadline inequalities stay exact.
    assert abs(admission['deadline_epoch'] - stamp(admission['entry_utc']) - 120) <= 0.000001
    assert result['observed_peak_aggregate_rss_bytes'] <= 512 * 2**20
    assert max(result['maximum_budgeted_new_bytes'], result['final_budgeted_new_bytes'], closure['budgeted_new_before_receipt_bytes']) <= 128 * 2**20
    gate = admission['gate']
    assert gate['pressure'] == 1 and gate['estimated_available_ram'] >= gate['required_ram'] and gate['disk_free'] >= gate['required_disk'] and not gate['unknown_compilers']
    for phase in result['phases']:
        assert stamp(phase['completed_utc']) <= admission['deadline_epoch'] - 15
        cap = phase['capacity']
        assert cap['pressure'] == 1 and cap['available_memory_estimate_bytes'] >= cap['required_memory_bytes'] and cap['disk_free_bytes'] >= cap['required_disk_bytes']
        assert cap['foreign_forecasts_unchanged'] is True
    assert closure['physical_process_closure_proven'] is True and closure['all_ten_inputs_exact'] is True
    assert closure['actual_status'] == closure['component_execution_status'] == result['status']
    assert closure['own_future_ram_bytes'] == closure['own_future_new_bytes'] == 0
    assert closure['foreign_resources_released'] is False and closure['fixture_runs_started_by_verifier'] == 0
    assert closure['admission_sha256'] == PINS[label + '_admission'][1] and closure['result_sha256'] == PINS[label + '_result'][1]
    assert len(closure['process_observations']) == 2
    for check in closure['process_observations']:
        assert check['controller_pid_absent'] and check['all_known_pid_birth_absent'] and check['all_known_phase_groups_absent'] and check['remaining'] == []

assert ba['private_preferences_before'] == []
reviewed = ca['reviewed_prior_preferences']
assert len(reviewed) == len(ca['private_preferences_before']) == 15
assert reviewed == cc['reviewed_prior_preferences_unchanged']
old_identities = {p['path']: p for p in br['private_preferences_retained']}
old_bytes = {p['path']: p for p in bc['allocation_before_receipt']['private_preferences']}
assert {p['path'] for p in reviewed} == set(old_identities) == set(old_bytes)
for entry in reviewed:
    assert entry['uid'] == 501 and entry['bytes'] == 42
    assert entry['sha256'] == old_bytes[entry['path']]['sha256'] == '9261ecceda608ef174256e5fdc774c1e6e3dcf533409c1bc393d490d01c713f1'
    assert entry['inode'] == old_identities[entry['path']]['inode'] and entry['device'] == old_identities[entry['path']]['device']

original_controller = (BASE / 'run_mac_component.py').read_text()
candidate_controller = (RAW / 'run_mac_component.py').read_text()
assert sha(candidate_controller.encode()) == '9b6d20c7db0fd67a607a9e7bc4dd3dc1a9ffe867b4421c12c8c8d3771ab177e6'
assert sha(original_controller.encode()) == ba['controller_sha256']
def functions(source):
    return {n.name: ast.get_source_segment(source, n) for n in ast.walk(ast.parse(source)) if isinstance(n, ast.FunctionDef)}
old_functions, new_functions = functions(original_controller), functions(candidate_controller)
assert old_functions.keys() == new_functions.keys()
assert all(old_functions[name] == new_functions[name] for name in old_functions)
assert 'prior=process_rows()' in candidate_controller and 'b=prior["baseline"]' in candidate_controller
assert 'result.setdefault("variants",{})[label]=' in candidate_controller
assert candidate_controller.index('result.setdefault("variants",{})[label]=') < candidate_controller.index('b=prior["baseline"]')
assert br['variants']['baseline']['failed'] > 0 and cr['variants']['candidate']['failed'] == 0

report = {
    'qualification': 'ORIGINAL_COMPONENT_PHASES_AND_CLOSURE_VERIFIED_WITH_OUTER_BOOKKEEPING_FAILURE',
    'read_only_checks_passed': True,
    'raw_outer_results_unchanged': {'baseline': br['status'], 'candidate': cr['status']},
    'candidate_bookkeeping_error': cr['error'],
    'diagnosis': 'The existing restart process snapshot assigned a list to prior. The continuation summary later indexed prior as provenance after recording both successful phase results. This qualifier does not rewrite or reclassify either outer receipt.',
    'baseline': br['variants']['baseline'],
    'candidate': cr['variants']['candidate'],
    'original_case_contract': [{'name': name, 'assertions': count} for name, count in expected],
    'baseline_case_failures': baseline_cases,
    'candidate_case_failures': candidate_cases,
    'receipts': {key: digest for key, (_, digest) in PINS.items()},
    'source_manifest': source_manifest,
    'retained_candidate_binary_sha256': binary,
    'binary_hash_first_observed_after_original_compile_and_closure': provenance.get('utc'),
    'resource_and_custody_functions_byte_exact': sorted(old_functions),
    'runtime_scope': 'Real SQLite and private Foundation suites; both original compiles, baseline17/112 and candidate17/112 plus actual producer-exit/restart. No app, device, shared-folder or native UI acceptance.',
    'fixture_executions_started_by_qualifier': 0,
    'controller_or_receipt_files_modified_by_qualifier': 0,
    'measurement_limit': 'RSS/process guards are the original sampled observations, not a continuous hardware maximum.',
}
print(json.dumps(report, indent=2, ensure_ascii=False))
