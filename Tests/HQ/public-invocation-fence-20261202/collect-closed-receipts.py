#!/usr/bin/env python3
"""Read retained closed evidence. Does not compile, run tests or modify product."""
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT = Path('/mnt/development/projects/worktrees/Maktabah-otz-pro03-public-invocation-20261202')
BASE = '4e7262920401d3cc8766b116f854404f45bf0f63'
EVIDENCE = ROOT / 'build/artifacts/public-invocation-fence-20261202'
DOCS = ROOT / 'docs/hq-integration/20261202-pro03-public-invocation'
PACKET_SHA = 'bc7530589a62e3c302f659c591f30a2a335d25e1bcd5aeb9a02129e03da10570'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def record(path):
    data = path.read_bytes()
    return {'path': str(path), 'bytes': len(data), 'sha256': sha(data)}


def method(text, marker):
    assert text.count(marker) == 1, (marker, text.count(marker))
    start = text.index(marker)
    end = text.index('\n    }\n', start) + len('\n    }\n')
    return text[start:end].encode()


def write_once(path, data):
    if path.exists():
        assert path.read_bytes() == data, ('existing report differs', str(path))
        return
    with path.open('xb') as f:
        f.write(data)


def main():
    packet_raw = (EVIDENCE / 'source-candidate-06/SOURCE.json').read_bytes()
    assert sha(packet_raw) == PACKET_SHA
    packet = json.loads(packet_raw)
    assert len(packet['files']) == 17
    for entry in packet['files']:
        assert sha((ROOT / entry['path']).read_bytes()) == entry['sha256'], entry['path']
    attempts = sorted(EVIDENCE.glob('attempt-*/RESULT.json'))
    assert len(attempts) == 15
    receipts = []
    all_passed = set()
    for p in attempts:
        result = json.loads(p.read_bytes())
        inputs_path = p.parent / 'INPUTS.json'
        inputs = json.loads(inputs_path.read_bytes())
        assert sha(inputs_path.read_bytes()) == result['inputs_sha256'], str(p)
        log_path = p.parent / 'swift-test.log'
        log = log_path.read_bytes()
        if 'compilation_and_controls' in result:
            execution = result['compilation_and_controls']
        else:
            # The original leaf runner retains the same fields at the root.
            execution = {'exit': result['exit'], 'timed_out': result['timed_out'],
                         'seconds': result['seconds'], 'bytes': result['log_bytes'],
                         'sha256': result['log_sha256']}
        assert sha(log) == execution['sha256'], str(log_path)
        assert len(log) == execution['bytes'], str(log_path)
        assert result.get('ended_utc') and not execution['timed_out'], str(p)
        text = log.decode('utf-8', errors='strict')
        parsed_cases = [{'name': a, 'status': b} for a, b in re.findall(
            r"Test Case '([^']+)' (passed|failed) \(", text)]
        assert parsed_cases == result['cases'], ('case parse mismatch', str(p))
        assert sum(x['status'] == 'passed' for x in parsed_cases) == result['passed']
        assert sum(x['status'] == 'failed' for x in parsed_cases) == result['failed']
        all_passed.update(x['name'] for x in parsed_cases if x['status'] == 'passed')
        warning_lines = [line for line in text.splitlines() if 'warning:' in line]
        # Keep raw ANSI/OSC evidence, count source-position diagnostics separately
        # from the compiler's repeated annotated excerpt lines.
        plain = re.sub(r'\x1b\[[0-?]*[ -/]*[@-~]', '', text)
        warning_diagnostics = [line for line in plain.splitlines()
                               if re.search(r':\d+:\d+: warning:', line)]
        receipts.append({
            'attempt': p.parent.name,
            'result': record(p), 'inputs': record(inputs_path), 'raw_log': record(log_path),
            'started_utc': result['started_utc'], 'ended_utc': result['ended_utc'],
            'command': result['command'], 'exit': execution['exit'],
            'duration_seconds': execution['seconds'], 'status': result['status'],
            'passed': result['passed'], 'failed': result['failed'], 'cases': parsed_cases,
            'scope': result['scope'],
            'source_packet_sha256': inputs.get('source_packet_sha256'),
            'warnings': warning_lines,
            'warning_diagnostics': warning_diagnostics,
            'App': result['App'], 'native': result['native'], 'provider': result['provider'],
        })
    # This is a historical distinct-method count, not one run on candidate06.
    assert len(all_passed) == 51, len(all_passed)
    report = {
        'schema': 'otz-pro03-public-invocation-retained-receipts.v1',
        'collection': 'Read retained raw logs and manifests only; no compiler/test/native execution.',
        'collector_repairs': ['Accepted the existing leaf runner top-level result schema.',
                              'Retained ANSI warning lines and separately counted source-position diagnostics.'],
        'base': BASE, 'candidate06_source_manifest_sha256': PACKET_SHA,
        'canonical_evidence': str(EVIDENCE), 'attempts': receipts,
        'distinct_methods_ever_passed': len(all_passed),
        'distinct_passed_method_names': sorted(all_passed),
        'current_candidate_direct_attempts': ['attempt-13-generic-source-observations',
                                            'attempt-14-session-literals',
                                            'attempt-15-current-core-render'],
        'count_limit': '51 distinct focused methods passed across the retained development chain; not a single candidate06 51-case run.',
        'retained_failure_notes': {
            'attempt-01-baseline': 'Original Core/orchestrator race baseline: six assertion failures in one method.',
            'attempt-02-candidate01': 'Actual original Core reader tuple mismatch; repaired only in the separately retained attempt03.',
            'attempt-05-parent-red': 'Legitimate original same-preparation parent then selection failed after parent effect.',
            'attempt-07-inner-render-red': 'Original owner race observed; initial synthetic descriptor mismatch disclosed and corrected before attempt08.',
            'attempt-09-leaf-boundaries': 'Synthetic fixture compile failure: four missing MainActor annotations; zero test cases executed.',
            'attempt-10-leaf-fixture-actors': 'Author-discovered final original-observation gap in Phone/Search/Saved helper group.',
            'attempt-12-generic-final-latch-red': 'Independent generic final-latch finding reproduced through actual NativeComponentRevealOwner.',
        },
        'warning_attribution': 'Raw warning lines retained per attempt. Weak-variable and captured mutable Bool diagnostics are in synthetic downstream fixture sources; this report does not claim group-wide warning-free compilation.',
        'acceptance': {'App': 'NOT_BUILT', 'Apple_semantic_compile': 'NOT_RUN',
                       'native': 'NOT_RUN', 'provider': 'NOT_RUN', 'physical_device': 'NOT_RUN'},
    }
    leaf_inputs_path = EVIDENCE / 'attempt-11-original-latches/INPUTS.json'
    leaf_inputs = json.loads(leaf_inputs_path.read_bytes())
    markers = {
        'FIELD_REVEAL_DEFAULT': '    func reveal(requestID: UUID, validate: @MainActor () throws -> Void) throws',
        'FIELD_REVEAL_BOUNDARY': '    func reveal(requestID: UUID, beforeOriginalEffect: (@MainActor () throws -> Void)?,',
        'FIELD_RELEASE': '    func releaseFocus(requestID: UUID) {',
        'PARENT_DEFAULT': '    func willCall(_ step: Step) throws {',
        'PARENT_BOUNDARY': '    func willCall(_ step: Step, beforeOriginalEffect: (@MainActor () throws -> Void)?) throws {',
    }
    reuse = []
    for entry in leaf_inputs['extractions']:
        label = entry['label']
        marker = markers.get(label)
        if marker is None:
            marker = ('    func bindOriginalEffect(requestID: UUID,' if label.endswith('_BIND')
                      else '    private func beforeOriginalEffect(_ value: Pending) throws {')
        body = method((ROOT / entry['path']).read_text(), marker)
        assert len(body) == entry['method_bytes'] and sha(body) == entry['method_sha256'], label
        reuse.append({**entry, 'current_file_sha256': sha((ROOT / entry['path']).read_bytes()),
                      'current_method_sha256': sha(body), 'method_byte_exact': True})
    assert len(reuse) == 19
    module_comparison = []
    for entry in leaf_inputs['modules']:
        actual_sha = sha((ROOT / entry['path']).read_bytes())
        if entry['path'].endswith('/NativeComponentRevealOwner.swift'):
            assert actual_sha == '6adb8825430ef302c0b47a56a8f249b33ff85cf1e5d65ac3f7a55f3569fd2252'
            disposition = 'Changed in candidate06, actually compiled/exercised by attempts13-15; prior generic owner proof not relabelled.'
        else:
            assert actual_sha == entry['sha256'], entry['path']
            disposition = 'Byte-exact original portable dependency.'
        module_comparison.append({'path': entry['path'], 'prior_sha256': entry['sha256'],
                                  'current_sha256': actual_sha, 'disposition': disposition})
    reuse_report = {
        'schema': 'otz-pro03-public-invocation-source-reuse.v1',
        'candidate06_source_manifest_sha256': PACKET_SHA,
        'inspection': 'Read-only comparison of retained extraction digests and current original source; no tests rerun.',
        'prior_leaf_inputs': record(leaf_inputs_path),
        'leaf_method_comparisons': reuse, 'dependency_comparisons': module_comparison,
        'earlier_leaf_baseline': {
            'attempt': 'attempt-10-leaf-fixture-actors',
            'scope': 'Fourteen methods passed on candidate04. Its Phone/Search/Saved final checks changed in candidate05 and are represented by the failed-group and new positive/second-latch controls in attempt11.',
        },
        'prior_invocation_and_parent_controls': {
            'attempts': ['attempt-02-candidate01', 'attempt-03-reader-fix',
                         'attempt-04-reader-boundaries', 'attempt-06-parent-phases'],
            'scope': 'Twenty distinct controls remain tied to their original source snapshots. This report does not assert a twenty-case replay or whole-program equivalence on candidate06. Later actual Core/render and Session/literal controls cover the newly changed boundaries.',
        },
        'changed_admission_integration': {
            'attempt': 'attempt-15-current-core-render',
            'reason': 'The generic source-observation admission changed in candidate06; only the affected original Core-to-render case was rebound to the genuine original observation facet and run once.',
        },
        'limits': 'Method and dependency identity support bounded source evidence reuse, not Apple/App/native acceptance.',
    }
    DOCS.mkdir(parents=True, exist_ok=True)
    for name, data in [('SOURCE.json', packet_raw),
                       ('RECEIPTS.json', (json.dumps(report, ensure_ascii=False, indent=2)+'\n').encode()),
                       ('REUSE.json', (json.dumps(reuse_report, ensure_ascii=False, indent=2)+'\n').encode())]:
        write_once(DOCS / name, data)
    print(json.dumps({'reports': [record(DOCS / n) for n in ['SOURCE.json','RECEIPTS.json','REUSE.json']],
                      'distinct_historical_passed': len(all_passed),
                      'exact_current_leaf_methods': len(reuse),
                      'portable_dependency_files': len(module_comparison),
                      'attempts': [{'attempt': x['attempt'], 'passed': x['passed'], 'failed': x['failed'],
                                    'warning_diagnostic_count': len(x['warning_diagnostics'])} for x in receipts]}, ensure_ascii=False))


if __name__ == '__main__':
    main()
