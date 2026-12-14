"""One-shot original-namespace closure after the operator's actual terminal.

Refusal prints to stdout and never creates the immutable receipt. No process is
signalled, no test is started, no binary/cache/source is removed or rewritten.
"""
import datetime
import hashlib
import json
import os
from pathlib import Path
import shutil
import socket
import sys

ROOT = Path('/Users/m1/builds/otz-yael-share-v4-d6a5d86b-20261214-attempt01-mac1')
OWNER = 'agent-cfb3fbf4cb3d4e55a600079c057abe9e'
OPERATOR = 'agent-5825c837e44b4244a90dcd86eebe1b4a'
receipt_written = False
last_observations = []


class ClosureRefusal(RuntimeError):
    pass


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def require_terminal(result):
    required = {'status', 'component_execution_status', 'completed_utc', 'completed_within_whole_budget',
                'terminal_errors', 'controller_pid', 'controller_birth', 'closure1', 'closure2',
                'seen_identities', 'known_process_groups', 'source_input_sha256', 'source_unchanged', 'phase_custody_complete'}
    if not required.issubset(result):
        raise ClosureRefusal('operator RESULT has no complete terminal record')
    terminals = {'COMPONENT_PASS', 'COMPONENT_FAILED', 'REFUSED_OR_ABORTED', 'TERMINAL_CLOSURE_FAILED',
                 'WHOLE_DEADLINE_EXCEEDED', 'OWNED_RESOURCE_BUDGET_EXCEEDED', 'SOURCE_INPUT_CHANGED'}
    if result['status'] not in terminals or result['component_execution_status'] not in terminals:
        raise ClosureRefusal('operator RESULT is not terminal')
    try:
        completed = datetime.datetime.fromisoformat(result['completed_utc'])
    except (TypeError, ValueError) as error:
        raise ClosureRefusal('invalid terminal timestamp') from error
    if completed.tzinfo is None or completed > datetime.datetime.now(datetime.timezone.utc):
        raise ClosureRefusal('terminal stamp must be a past timezone-bound value')
    if type(result['completed_within_whole_budget']) is not bool or not isinstance(result['terminal_errors'], list):
        raise ClosureRefusal('incomplete terminal field types')
    if type(result['controller_pid']) is not int or result['controller_pid'] <= 1 or not result['controller_birth']:
        raise ClosureRefusal('missing original controller identity')


def require_closed(observations):
    if len(observations) != 2:
        raise ClosureRefusal('two independent closed observations are required')
    for item in observations:
        if not item['controller_pid_absent'] or not item['all_known_pid_birth_absent'] \
                or not item['all_recorded_process_groups_absent'] or item['remaining']:
            raise ClosureRefusal('controller, retained PID/birth or recorded group remains; do not write receipt')


def allocation():
    seen = set()
    total = 0
    for path in [ROOT, *ROOT.rglob('*')]:
        info = path.lstat()
        identity = (info.st_dev, info.st_ino)
        if identity not in seen:
            total += info.st_blocks * 512
            seen.add(identity)
    return total


def main(expected):
    global receipt_written, last_observations
    if expected['root'] != str(ROOT) or expected['owner_agent_id'] != OWNER \
            or expected['operator_agent_id'] != OPERATOR:
        raise ClosureRefusal('unexpected namespace or owner')
    if os.getuid() != 501 or os.getgid() != 20 \
            or socket.gethostname() != '109bcd84-6a7a-475f-9c53-0cf427912d04':
        raise ClosureRefusal('unexpected original host identity')
    receipt_path = ROOT / 'INDEPENDENT-CLOSURE.json'
    if receipt_path.exists() or receipt_path.is_symlink():
        raise ClosureRefusal('never overwrite a prior independent closure')
    admission_bytes = (ROOT / 'ADMISSION.json').read_bytes()
    result_bytes = (ROOT / 'RESULT.json').read_bytes()
    admission = json.loads(admission_bytes)
    result = json.loads(result_bytes)
    require_terminal(result)
    if admission['agent_id'] != OWNER or admission['operator_agent_id'] != OPERATOR \
            or admission['conversation_id'] != 'conv-d6a5d86b81754bb3adec6ba9b7762ceb':
        raise ClosureRefusal('admission ownership mismatch')
    if admission['input_sha256'] != expected['input_sha256']:
        raise ClosureRefusal('admission differs from the exact dispatched input set')
    identity = admission['controller_identity']
    if identity['pid'] != result['controller_pid'] or identity['birth'] != result['controller_birth']:
        raise ClosureRefusal('controller identity differs from original admission')
    for name in ['acceptance/mac_guard.py', 'acceptance/process_custody.py', 'acceptance/independent_closure.py']:
        if sha((ROOT / name).read_bytes()) != expected['input_sha256'][name]:
            raise ClosureRefusal('carrier source custody changed: ' + name)
    if sha(Path(__file__).read_bytes()) != expected['input_sha256']['acceptance/independent_closure.py']:
        raise ClosureRefusal('verifier does not match the frozen carrier')
    sys.path.insert(0, str(ROOT / 'acceptance'))
    from process_custody import snapshot, closure_observation, require_phase_custody
    known = result['seen_identities'] + result.get('reaped_observation_identities', [])
    groups = set(result['known_process_groups'])
    if any(type(g) is not int or g <= 1 or g == identity['pgid'] for g in groups):
        raise ClosureRefusal('invalid recorded private group')
    phase_bytes = None
    if 'driver_pid' in result:
        phase_bytes = (ROOT / 'CARRIER-PHASES.json').read_bytes()
        phases = json.loads(phase_bytes)
        phase_groups = require_phase_custody(phases)
        if result['phase_custody_complete'] is not True:
            raise ClosureRefusal('operator could not prove complete phase custody')
        if not phase_groups.issubset(groups) or result['driver_pid'] not in groups:
            raise ClosureRefusal('phase custody groups are missing from the terminal controller')

    def observe():
        rows, _ = snapshot()
        value = closure_observation(rows, result['controller_pid'], known, groups)
        return {'utc': now(), **value}

    first = observe()
    last_observations = [first]
    # Refuse before any receipt preparation when the original PID is present,
    # including a later reused PID. This never becomes a signal/adoption claim.
    if not first['controller_pid_absent']:
        raise ClosureRefusal('original controller PID is still present')
    input_rows = []
    for name, expected_hash in expected['input_sha256'].items():
        raw = (ROOT / name).read_bytes()
        terminal_hash = result['source_input_sha256'].get(name)
        input_rows.append({'path': name, 'bytes': len(raw), 'sha256': sha(raw),
                           'expected_sha256': expected_hash, 'terminal_sha256': terminal_hash,
                           'exact': sha(raw) == expected_hash == terminal_hash})
    allocated = allocation()
    verifier_transport = Path(__file__).stat().st_blocks * 512
    reserve = 2**20
    charged = allocated + admission['entry_transport_allocated_bytes'] + verifier_transport + reserve
    observations = [first, observe()]
    last_observations = observations
    require_closed(observations)
    if (ROOT / 'ADMISSION.json').read_bytes() != admission_bytes or (ROOT / 'RESULT.json').read_bytes() != result_bytes:
        raise ClosureRefusal('terminal source changed during independent readback')
    if phase_bytes is not None and (ROOT / 'CARRIER-PHASES.json').read_bytes() != phase_bytes:
        raise ClosureRefusal('phase custody source changed during independent readback')
    if charged > 128 * 2**20:
        raise ClosureRefusal('owned evidence reserve exhausted')
    receipt = {'owner_agent_id': OWNER, 'operator_agent_id': OPERATOR, 'verifier_agent_id': OWNER,
               'root': str(ROOT), 'independent_verification_utc': now(),
               'controller_pid': result['controller_pid'], 'controller_birth': result['controller_birth'],
               'admission_sha256': sha(admission_bytes), 'result_sha256': sha(result_bytes),
               'actual_status': result['status'], 'component_execution_status': result['component_execution_status'],
               'process_observations': observations, 'source_input_readback': input_rows,
               'all_inputs_exact': all(row['exact'] for row in input_rows),
               'known_pid_birth_count': len(known), 'known_process_group_count': len(groups),
               'physical_process_closure_proven': True, 'own_future_ram_bytes': 0, 'own_future_new_bytes': 0,
               'budgeted_new_before_receipt_bytes': charged,
               'fixture_runs_started_by_verifier': 0, 'foreign_resources_released': False,
               'qualification': 'Original process/input closure only; no retrospective resource admission, app, native, physical-device or TestFlight acceptance. Retained data is not deleted.'}
    encoded = (json.dumps(receipt, ensure_ascii=False, indent=2) + '\n').encode()
    unit = max(4096, os.statvfs(ROOT).f_frsize)
    needed = ((len(encoded) + unit - 1) // unit) * unit + unit
    if needed > reserve or shutil.disk_usage(ROOT).free < needed:
        raise ClosureRefusal('no original evidence write headroom')
    # Only reached after a terminal RESULT, controller absence and TWO fully
    # closed observations. Exclusive create protects the immutable path.
    with receipt_path.open('xb') as stream:
        receipt_written = True
        stream.write(encoded)
    if receipt_path.read_bytes() != encoded:
        raise RuntimeError('independent receipt readback differs')
    raw_names = ['ADMISSION.json', 'RESULT.json', 'INDEPENDENT-CLOSURE.json', 'driver.log',
                 'CARRIER-PHASES.json', 'evidence/result.json', 'evidence/parse.log',
                 'evidence/compile.log', 'evidence/run.log']
    files = {}
    transferred = 0
    for name in raw_names:
        path = ROOT / name
        if not path.is_file():
            continue
        data = path.read_bytes()
        record = {'bytes': len(data), 'sha256': sha(data)}
        if transferred + len(data) <= 2**20:
            record['content'] = data.decode()
            transferred += len(data)
        else:
            record['content_omitted'] = 'Retained at exact original path; requires a separate bounded copy'
        files[name] = record
    print(json.dumps({'closure': receipt, 'closure_sha256': sha(encoded), 'files': files,
                      'raw_content_bytes_transferred': transferred}, ensure_ascii=False))


if __name__ == '__main__':
    try:
        main(json.loads(sys.argv[1]))
    except BaseException as error:
        print(json.dumps({'status': 'ERROR_AFTER_RECEIPT_WRITE' if receipt_written else 'REFUSED_INDEPENDENT_CLOSURE_NOT_WRITTEN', 'root': str(ROOT),
                          'reason': str(error), 'utc': now(), 'receipt_written': receipt_written,
                          'process_observations': last_observations,
                          'fixture_runs_started_by_verifier': 0}, ensure_ascii=False))
        raise SystemExit(1)
