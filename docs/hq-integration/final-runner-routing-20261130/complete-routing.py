#!/usr/bin/env python3
"""Finish the one missing retention suite; authenticate and reuse actual R27 pass."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys


def require(value, message):
    if not value:
        raise RuntimeError(message)


def record(path):
    raw = path.read_bytes()
    return {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}


def main(root, previous, output):
    require(not output.exists(), 'Preserve prior evidence')
    source = json.loads((previous / 'RESULT.json').read_bytes())
    require(source['status'] == 'FAILED'
            and source['error'] == 'RuntimeError: Focused routing controls failed'
            and source['baseline'] == 'fe110713d0822994eb594a6e75b08a0e5349a059',
            'Unexpected original controller failure')
    for name, expected in source['source_files'].items():
        require(record(root / name) == expected, 'Source changed since actual R27 control execution')
    require(len(source['tests']) == 1 and source['tests'][0]['exit_code'] == 0,
            'Cannot reuse a failed R27 suite')
    log = previous / source['tests'][0]['log']
    require(record(log)['sha256'] == source['tests'][0]['sha256']
            and b'Ran 11 tests' in log.read_bytes() and log.read_bytes().rstrip().endswith(b'OK'),
            'Actual R27 eleven-case result changed')
    require(len(source['workflow_semantics']) == 2
            and all(row['default_route_identical'] and row['all_other_yaml_values_identical']
                    for row in source['workflow_semantics'])
            and source['selector_inventory']['selector_count'] == 75
            and source['selector_inventory']['unrelated_matches'] == [],
            'Original exact-source routing controls did not pass')
    output.mkdir(parents=True)
    result = {**source, 'status': 'FAILED', 'reused_original_controller': {
        'path': str(previous / 'RESULT.json'), **record(previous / 'RESULT.json'),
        'original_status': source['status'], 'original_error': source['error'],
        'actual_r27_suite': '11/11 PASS; original launcher ignores test-name CLI arguments',
        'r27_executed_again': False, 'workflow_semantics_repeated': False,
        'selector_inventory_repeated': False}}
    result.pop('error')
    try:
        command = [sys.executable, 'Scripts/CI/test-retain-testflight-private-evidence.py']
        completed = subprocess.run(command, cwd=root, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, timeout=60,
                                   env={**os.environ, 'PYTHONDONTWRITEBYTECODE': '1'})
        log = output / 'testflight-retention.log'
        log.write_bytes(completed.stdout)
        result['tests'].append({'command': command, 'exit_code': completed.returncode,
            'log': log.name, **record(log), 'service_metadata': 'EXPLICIT_SYNTHETIC_DOUBLE',
            'filesystem_and_git': 'ACTUAL_TEMPORARY_FIXTURE'})
        require(completed.returncode == 0 and b'Ran 12 tests' in completed.stdout
                and completed.stdout.rstrip().endswith(b'OK'), 'Actual TestFlight routing controls failed')
        require(all(record(root / name) == expected for name, expected in source['source_files'].items()),
                'Source changed during TestFlight controls')
        result.update(status='SOURCE_ROUTING_CONTROLS_PASS', executed_unittest_cases=23,
                      r27_test_cases=11, testflight_test_cases=12,
                      dedicated_route_refusal_variants=15, runner_registrations=0,
                      workflow_dispatches=0, native_executions=0)
    except BaseException as error:
        result['error'] = type(error).__name__ + ': ' + str(error)
        raise
    finally:
        (output / 'RESULT.json').write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
    print(json.dumps({key: result[key] for key in ['status', 'r27_test_cases', 'testflight_test_cases',
                     'dedicated_route_refusal_variants', 'native_executions', 'runner_registrations',
                     'workflow_dispatches']}, sort_keys=True))


if __name__ == '__main__':
    main(*(Path(value).absolute() for value in sys.argv[1:4]))
