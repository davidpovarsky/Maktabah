"""Fresh, explicitly selected Sentinel transport for the exact Debug mirror.

This module transports two authenticated metadata reads. It does not qualify an
SDK or application. The existing hosted admission metadata validator still owns
that decision. Its default direct-gh route and all-three producer stay intact.

An authorized controller carries the real Sentinel launch and terminal replies;
this is the same trust boundary as the existing authenticated tool transport.
The consumer creates the nonce, checks the complete response custody, and never
accepts a pre-existing mirror snapshot or an unknown remote outcome.
"""
import argparse
import base64
from datetime import datetime, timedelta, timezone
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import platform
import re
import secrets
import subprocess
import sys
import time
import zlib

import original_editor_debug_job_admission as debug_job

SELECTOR_ENV = 'OTZARIA_DEBUG_MIRROR_TRANSPORT'
SELECTOR = 'sentinel-fresh-get-v1'
WINDOWS_HOST = 'host_7ec8382e82747448'
WINDOWS_LINK = 'link_6aefae9b293081918ad9ab56a057a2e4'
REQUEST_SCHEMA = 'otzaria.debug-live-mirror-request/1'
WORKER_SCHEMA = 'otzaria.debug-live-mirror-worker/1'
TERMINAL_SCHEMA = 'otzaria.debug-live-mirror-terminal/1'
INPUT_PATH = 'Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json'
MODULE_PATH = 'Scripts/CI/original_editor_debug_live_mirror.py'
CONTROL_PATHS = (
    MODULE_PATH,
    'Scripts/CI/original_editor_hosted_admission.py',
    'Scripts/CI/original_editor_debug_job_admission.py',
    'Scripts/CI/original_editor_current_hosted_ownership.py',
    'Scripts/CI/current-hosted-sdk-ownership-review-38d21777.json',
    INPUT_PATH,
)
ENDPOINT = 'repos/davidpovarsky/Maktabah/releases/465371587'
READS = ([ENDPOINT], [ENDPOINT + '/assets?per_page=100', '--paginate', '--slurp'])
REQUEST_SECONDS = 600
GET_SECONDS = 90
REQUEST_LIMIT = 32768
OUTPUT_LIMIT = 60000
BODY_LIMIT = 1048576
TERMINAL_LIMIT = 196608
EMPTY_SHA256 = hashlib.sha256(b'').hexdigest()


def need(value, message):
    if not value:
        raise RuntimeError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return (json.dumps(value, sort_keys=True, separators=(',', ':'), allow_nan=False) + '\n').encode()


def document(raw):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            need(key not in result, 'Duplicate JSON key in live transport')
            result[key] = value
        return result
    def invalid(_):
        raise RuntimeError('Non-finite JSON in live transport')
    return json.loads(raw, object_pairs_hook=unique, parse_constant=invalid)


def now():
    return datetime.now(timezone.utc)


def timestamp(value):
    need(isinstance(value, str), 'Missing live transport timestamp')
    try:
        result = datetime.fromisoformat(value.replace('Z', '+00:00'))
    except ValueError as error:
        raise RuntimeError('Malformed live transport timestamp') from error
    need(result.tzinfo is not None, 'Naive live transport timestamp')
    return result


def exact(value, expected, message):
    need(debug_job.identical(value, expected), message)


def read(path, limit):
    path = Path(path)
    need(path.is_file() and not path.is_symlink() and path.stat().st_size <= limit,
         'Missing, linked or oversized live transport file: ' + str(path))
    raw = path.read_bytes()
    need(len(raw) <= limit, 'Live transport file grew beyond its bound')
    return raw


def owned(root, path):
    root = Path(root).resolve()
    path = Path(path)
    if not path.is_absolute():
        path = root / path
    try:
        parts = path.relative_to(root).parts
    except ValueError as error:
        raise RuntimeError('Live transport path is outside the consumer checkout') from error
    need(parts and parts[0] == 'build' and not ({'.', '..'} & set(parts)),
         'Live transport may write only its owned build evidence')
    cursor = root
    for part in parts:
        cursor /= part
        need(not cursor.is_symlink(), 'Linked live transport evidence path')
    return path


def save_new(path, raw):
    """Publish complete bytes atomically, without overwriting any prior record."""
    path = Path(path)
    need(not path.is_symlink() and not path.exists(), 'Live transport record already exists')
    temporary = path.with_name('.' + path.name + '.' + secrets.token_hex(16) + '.tmp')
    try:
        with temporary.open('xb') as handle:
            handle.write(raw)
            handle.flush()
            os.fsync(handle.fileno())
        os.link(temporary, path)
    finally:
        if temporary.exists():
            temporary.unlink()


def git(root, *args):
    environment = dict(os.environ, GIT_OPTIONAL_LOCKS='0', GIT_NO_LAZY_FETCH='1', GIT_TERMINAL_PROMPT='0')
    return subprocess.check_output(['git', '-C', str(root), *args], env=environment, timeout=60)


def validate_scope(config):
    need(debug_job.FIELD in config and debug_job.workflow_conclusion(config) == 'failure',
         'Live transport is reserved for the explicit successful Debug job')
    transport = config.get('hosted_transport', {})
    expected = {
        'repository': 'davidpovarsky/Maktabah', 'release_id': 465371587,
        'tag_name': 'otzaria-sdk-debug-job-38d217775b3e-run46588607805',
        'target_commitish': '1f7d95ee3137284dadfcae9976417673739445e9',
    }
    exact({key: transport.get(key) for key in expected}, expected, 'Unreviewed private Debug mirror')


def consumer_binding(root, config, clean=False):
    root = Path(root).resolve()
    validate_scope(config)
    head = git(root, 'rev-parse', 'HEAD').decode().strip()
    need(re.fullmatch('[0-9a-f]{40}', head), 'Missing exact consumer commit')
    controls = {}
    for relative in CONTROL_PATHS:
        path = root / relative
        need(not path.is_symlink(), 'Linked consumer control input')
        raw = read(path, BODY_LIMIT)
        need(raw == git(root, 'show', 'HEAD:' + relative), 'Consumer control is not its committed bytes: ' + relative)
        controls[relative] = {'bytes': len(raw), 'sha256': sha(raw)}
    need(read(Path(__file__), BODY_LIMIT) == read(root / MODULE_PATH, BODY_LIMIT),
         'Executing helper differs from the committed consumer helper')
    exact(document(read(root / INPUT_PATH, BODY_LIMIT)), config, 'Consumer admission object differs from committed input')
    if clean:
        need(not git(root, 'status', '--porcelain=v1', '--untracked-files=normal').strip(),
             'Authenticated metadata worker requires its exact clean consumer checkout')
    return {'head': head, 'controls': controls, 'sdk_source_sha': debug_job.SOURCE_SHA,
            'sdk_run_id': debug_job.RUN_ID, 'sdk_job_id': debug_job.JOB_ID,
            'workflow_conclusion': 'failure', 'job_conclusion': 'success'}


def make_request(binding, nonce, created):
    return {'schema': REQUEST_SCHEMA, 'transport': SELECTOR, 'nonce': nonce,
            'created_at': created.isoformat(), 'expires_at': (created + timedelta(seconds=REQUEST_SECONDS)).isoformat(),
            'timeout_seconds': REQUEST_SECONDS, 'host_id': WINDOWS_HOST, 'link_id': WINDOWS_LINK,
            'consumer': binding, 'reads': [{'method': 'GET', 'argv': ['gh', 'api', *arguments],
                                          'timeout_seconds': GET_SECONDS} for arguments in READS],
            'sdk_admitted': False, 'app_native_acceptance_granted': False, 'release_acceptance_granted': False}


def validate_request(request, observed):
    need(isinstance(request, dict), 'Missing live transport request')
    nonce = request.get('nonce')
    need(isinstance(nonce, str) and re.fullmatch('[0-9a-f]{64}', nonce), 'Invalid live transport nonce')
    created, expires = timestamp(request.get('created_at')), timestamp(request.get('expires_at'))
    need(created <= observed < expires and expires - created == timedelta(seconds=REQUEST_SECONDS),
         'Live transport request is not within its exact finite freshness window')
    binding = request.get('consumer')
    need(isinstance(binding, dict), 'Missing consumer binding')
    expected = make_request(binding, nonce, created)
    exact(request, expected, 'Live transport request changed its fixed operation or scope')
    need(re.fullmatch('[0-9a-f]{40}', binding.get('head', '')) is not None,
         'Live transport request lacks an exact consumer commit')
    expected_identity = {'sdk_source_sha': debug_job.SOURCE_SHA, 'sdk_run_id': debug_job.RUN_ID,
                         'sdk_job_id': debug_job.JOB_ID, 'workflow_conclusion': 'failure', 'job_conclusion': 'success'}
    exact({key: binding.get(key) for key in expected_identity}, expected_identity, 'Live transport changed actual SDK attribution')
    need(set(binding) == {'head', 'controls', *expected_identity} and isinstance(binding.get('controls'), dict)
         and set(binding['controls']) == set(CONTROL_PATHS), 'Incomplete committed consumer control binding')
    for record in binding['controls'].values():
        need(isinstance(record, dict) and set(record) == {'bytes', 'sha256'}
             and type(record.get('bytes')) is int and 0 < record['bytes'] <= BODY_LIMIT
             and isinstance(record.get('sha256'), str) and re.fullmatch('[0-9a-f]{64}', record['sha256']),
             'Malformed committed consumer control digest')
    return created, expires


def packed_body(raw):
    need(0 < len(raw) <= BODY_LIMIT, 'GitHub metadata response exceeds its bound')
    return {'bytes': len(raw), 'sha256': sha(raw), 'zlib_base64': base64.b64encode(zlib.compress(raw, 9)).decode()}


def unpack_body(value):
    need(isinstance(value, dict) and set(value) == {'bytes', 'sha256', 'zlib_base64'}
         and type(value.get('bytes')) is int and 0 < value['bytes'] <= BODY_LIMIT
         and isinstance(value.get('zlib_base64'), str) and len(value['zlib_base64']) <= OUTPUT_LIMIT,
         'Malformed bounded GitHub response bytes')
    try:
        compressed = base64.b64decode(value['zlib_base64'], validate=True)
        inflater = zlib.decompressobj()
        raw = inflater.decompress(compressed, BODY_LIMIT + 1)
        need(inflater.eof and not inflater.unused_data and not inflater.unconsumed_tail,
             'Truncated, concatenated or oversized compressed GitHub response')
    except (ValueError, zlib.error) as error:
        raise RuntimeError('Invalid compressed GitHub response') from error
    need(len(raw) == value['bytes'] and sha(raw) == value.get('sha256'), 'GitHub response byte custody differs')
    return raw


def validate_terminal(request, request_raw, envelope, observed):
    created, expires = validate_request(request, observed)
    need(isinstance(envelope, dict) and set(envelope) == {
        'schema', 'request_sha256', 'recorded_at', 'launch_reply', 'notification', 'custody'},
        'Malformed authenticated terminal envelope')
    need(envelope['schema'] == TERMINAL_SCHEMA and envelope['request_sha256'] == sha(request_raw),
         'Sentinel response belongs to another live request')
    recorded = timestamp(envelope['recorded_at'])
    need(created <= recorded <= observed < expires, 'Sentinel response is stale or dated in the future')
    launch, notification = envelope['launch_reply'], envelope['notification']
    need(isinstance(launch, dict) and launch.get('ok') is True and launch.get('host') == WINDOWS_HOST
         and launch.get('tool') == 'script_run' and launch.get('status') == 'running'
         and isinstance(launch.get('job_id'), str) and re.fullmatch('job_[A-Za-z0-9]+', launch['job_id']),
         'Missing actual authenticated Windows Sentinel launch')
    need(isinstance(notification, dict) and notification.get('ok') is True, 'Sentinel response is unknown')
    for response in (launch, notification):
        if '_truncation' in response:
            need(isinstance(response['_truncation'], dict)
                 and response['_truncation'].get('response_truncated') is False,
                 'Sentinel tool response is truncated or its truncation state is unknown')
    job = notification.get('job', {})
    need(isinstance(job, dict) and job.get('id') == launch['job_id'] and job.get('type') == 'job_result'
         and job.get('host') == WINDOWS_HOST and job.get('tool') == 'script_run'
         and job.get('source') == 'script_run@' + WINDOWS_HOST,
         'Terminal response does not belong to the launched authenticated worker')
    need(job.get('status') == 'succeeded' and type(job.get('exit_code')) is int and job['exit_code'] == 0
         and job.get('error') is None and job.get('output_truncated') is False,
         'GET worker is not demonstrably successful; unknown, timeout and truncated outcomes are refused')
    started, finished = timestamp(job.get('started_at')), timestamp(job.get('finished_at'))
    queued = job.get('created_at')
    need(type(queued) in (int, float) and math.isfinite(queued), 'Missing actual Sentinel creation time')
    queued = datetime.fromtimestamp(queued, timezone.utc)
    need(created <= queued <= started <= finished <= recorded, 'Sentinel job is outside its live request or timestamps are unordered')
    output = job.get('output')
    need(isinstance(output, str) and 0 < len(output.encode()) <= OUTPUT_LIMIT, 'Missing or oversized actual worker output')
    worker = document(output)
    need(isinstance(worker, dict) and set(worker) == {
        'schema', 'nonce', 'request_sha256', 'consumer', 'started_at', 'finished_at', 'reads'}, 'Malformed actual GET worker result')
    need(worker['schema'] == WORKER_SCHEMA and worker['nonce'] == request['nonce']
         and worker['request_sha256'] == sha(request_raw), 'Actual GET worker did not receive this nonce and request')
    exact(worker['consumer'], request['consumer'], 'Actual GET worker used different committed consumer inputs')
    worker_start, worker_end = timestamp(worker['started_at']), timestamp(worker['finished_at'])
    need(started <= worker_start <= worker_end <= finished, 'Actual worker timestamps are outside its terminal job')
    reads = worker.get('reads')
    need(isinstance(reads, list) and len(reads) == 2, 'Exactly two original metadata operations are required')
    bodies, previous = [], worker_start
    for index, record in enumerate(reads):
        need(isinstance(record, dict) and set(record) == {
            'method', 'argv', 'timeout_seconds', 'started_at', 'finished_at', 'returncode', 'stdout', 'stderr'},
            'Malformed actual GitHub metadata operation')
        exact({key: record.get(key) for key in ('method', 'argv', 'timeout_seconds')}, request['reads'][index],
              'Authenticated worker changed an original GET endpoint or pagination')
        read_start, read_end = timestamp(record.get('started_at')), timestamp(record.get('finished_at'))
        need(previous <= read_start <= read_end <= worker_end
             and (read_end - read_start).total_seconds() <= GET_SECONDS + 5,
             'GitHub operation is stale, unordered or outside its finite execution bound')
        need(type(record.get('returncode')) is int and record['returncode'] == 0,
             'Original authenticated GitHub GET did not succeed')
        exact(record.get('stderr'), {'bytes': 0, 'sha256': EMPTY_SHA256}, 'Authenticated GitHub GET reported unexpected stderr')
        bodies.append(document(unpack_body(record['stdout'])))
        previous = read_end
    need(isinstance(bodies[0], dict) and isinstance(bodies[1], list)
         and all(isinstance(page, list) for page in bodies[1]), 'Malformed original release or paginated asset response')
    custody = envelope.get('custody')
    need(isinstance(custody, dict) and set(custody) == {'LAUNCH_REPLY.json', 'TERMINAL_NOTIFICATION.json'},
         'Missing raw authenticated Sentinel custody')
    for value in custody.values():
        need(isinstance(value, dict) and set(value) == {'bytes', 'sha256'}
             and type(value.get('bytes')) is int and 0 < value['bytes'] <= TERMINAL_LIMIT
             and isinstance(value.get('sha256'), str) and re.fullmatch('[0-9a-f]{64}', value['sha256']),
             'Malformed authenticated Sentinel custody digest')
    return bodies[0], bodies[1], {'sentinel_job_id': job['id'], 'worker_started_at': worker['started_at'],
        'worker_finished_at': worker['finished_at'], 'output_sha256': sha(output.encode()),
        'request_sha256': sha(request_raw), 'consumer': request['consumer'],
        'status': 'FRESH_AUTHENTICATED_RESPONSES_ONLY', 'sdk_admitted': False,
        'app_native_acceptance_granted': False, 'release_acceptance_granted': False}


def load_request(root, path):
    path = owned(root, path)
    need(path.name == 'REQUEST.json' and path.parent.name and path.parent.parent.name == 'live-mirror',
         'Not an owned live mirror request')
    raw = read(path, REQUEST_LIMIT)
    value = document(raw)
    validate_request(value, now())
    need(path.parent.name == value['nonce'], 'Nonce differs from its owned request directory')
    need(not (path.parent / 'CONSUMED.json').exists() and not (path.parent / 'UNKNOWN.json').exists(),
         'Live mirror request has already ended')
    return path, raw, value


def record_terminal(root, request_path):
    """Called by the authorized controller after retaining both real tool replies."""
    path, raw, request = load_request(root, request_path)
    config = document(read(Path(root) / INPUT_PATH, BODY_LIMIT))
    exact(consumer_binding(root, config), request['consumer'], 'Consumer control changed while awaiting authenticated GETs')
    custody, replies = {}, {}
    for name in ('LAUNCH_REPLY.json', 'TERMINAL_NOTIFICATION.json'):
        body = read(path.parent / name, TERMINAL_LIMIT)
        custody[name] = {'bytes': len(body), 'sha256': sha(body)}
        replies[name] = document(body)
    envelope = {'schema': TERMINAL_SCHEMA, 'request_sha256': sha(raw), 'recorded_at': now().isoformat(),
                'launch_reply': replies['LAUNCH_REPLY.json'], 'notification': replies['TERMINAL_NOTIFICATION.json'],
                'custody': custody}
    try:
        validate_terminal(request, raw, envelope, now())
    except Exception:
        save_new(path.parent / 'UNKNOWN.json', encoded({'status': 'AUTHENTICATED_OUTCOME_REFUSED',
                 'request_sha256': sha(raw), 'observed_at': now().isoformat(), 'sdk_admitted': False}))
        raise
    save_new(path.parent / 'TERMINAL.json', encoded(envelope))
    return {'status': 'AUTHENTICATED_TERMINAL_RECORDED', 'request_sha256': sha(raw),
            'sentinel_job_id': envelope['launch_reply']['job_id'], 'sdk_admitted': False}


def fresh_mirror(root, config, evidence):
    need(os.environ.get(SELECTOR_ENV) == SELECTOR, 'Unknown or empty explicit Debug mirror transport selector')
    binding = consumer_binding(root, config)
    nonce, started = secrets.token_hex(32), now()
    request = make_request(binding, nonce, started)
    request_raw = encoded(request)
    directory = owned(root, Path(evidence) / 'live-mirror' / nonce)
    directory.mkdir(parents=True)
    save_new(directory / 'REQUEST.json', request_raw)
    print(json.dumps({'debugMirrorRequest': str(directory / 'REQUEST.json'), 'nonce': nonce,
                      'requestSHA256': sha(request_raw), 'deadline': request['expires_at']}), flush=True)
    deadline = time.monotonic() + REQUEST_SECONDS
    while time.monotonic() < deadline:
        need(not (directory / 'UNKNOWN.json').exists(), 'Authenticated mirror transport outcome remains unknown')
        if (directory / 'TERMINAL.json').exists():
            try:
                need(not (directory / 'CONSUMED.json').exists(), 'Authenticated mirror response was already consumed')
                need(read(directory / 'REQUEST.json', REQUEST_LIMIT) == request_raw, 'Live mirror request bytes changed')
                envelope = document(read(directory / 'TERMINAL.json', TERMINAL_LIMIT))
                release, pages, receipt = validate_terminal(request, request_raw, envelope, now())
                for name, reference in envelope['custody'].items():
                    raw = read(directory / name, TERMINAL_LIMIT)
                    exact({'bytes': len(raw), 'sha256': sha(raw)}, reference, 'Raw Sentinel custody bytes changed')
                    expected = envelope['launch_reply' if name == 'LAUNCH_REPLY.json' else 'notification']
                    exact(document(raw), expected, 'Raw Sentinel custody differs from terminal envelope')
                exact(consumer_binding(root, config), binding, 'Consumer control changed before mirror response consumption')
                save_new(directory / 'CONSUMED.json', encoded({**receipt, 'consumed_at': now().isoformat()}))
                return release, pages
            except Exception:
                if not (directory / 'UNKNOWN.json').exists():
                    save_new(directory / 'UNKNOWN.json', encoded({'status': 'TERMINAL_CUSTODY_REFUSED',
                             'request_sha256': sha(request_raw), 'observed_at': now().isoformat(), 'sdk_admitted': False}))
                raise
        time.sleep(0.2)
    save_new(directory / 'UNKNOWN.json', encoded({'status': 'FINITE_REQUEST_DEADLINE',
             'request_sha256': sha(request_raw), 'observed_at': now().isoformat(), 'sdk_admitted': False}))
    raise RuntimeError('Fresh authenticated mirror request timed out; this nonce cannot be reused')


def worker(root, request_raw):
    """Two GET-only operations on the existing authenticated Windows account."""
    need(platform.system() == 'Windows', 'Live authenticated metadata worker belongs to the authorized Windows host')
    need(len(request_raw) <= REQUEST_LIMIT, 'Oversized live mirror request')
    request = document(request_raw)
    validate_request(request, now())
    config = document(read(Path(root) / INPUT_PATH, BODY_LIMIT))
    exact(consumer_binding(root, config, clean=True), request['consumer'], 'Windows worker source differs from requesting consumer')
    directory = owned(root, Path('build') / 'debug-live-mirror-worker' / request['nonce'])
    directory.mkdir(parents=True)
    save_new(directory / 'REQUEST.json', request_raw)
    started = now()
    reads = []
    environment = dict(os.environ, GH_PROMPT_DISABLED='1', GIT_TERMINAL_PROMPT='0', GH_PAGER='cat', GH_DEBUG='')
    for index, operation in enumerate(request['reads']):
        validate_request(request, now())
        read_start = now()
        try:
            result = subprocess.run(operation['argv'], cwd=root, env=environment,
                                    capture_output=True, timeout=GET_SECONDS)
        except subprocess.TimeoutExpired as error:
            save_new(directory / 'READ_FAILURE.json', encoded({'status': 'GET_TIMEOUT', 'index': index,
                     'nonce': request['nonce'], 'request_sha256': sha(request_raw), 'sdk_admitted': False}))
            raise RuntimeError('Original authenticated GET timed out') from error
        read_end = now()
        for suffix, body in (('stdout', result.stdout), ('stderr', result.stderr)):
            save_new(directory / (str(index) + '-' + suffix + '.bin'), body)
        need(result.returncode == 0 and not result.stderr, 'Original authenticated GET failed; exact response retained on Windows')
        reads.append({**operation, 'started_at': read_start.isoformat(), 'finished_at': read_end.isoformat(),
                      'returncode': result.returncode, 'stdout': packed_body(result.stdout),
                      'stderr': {'bytes': len(result.stderr), 'sha256': sha(result.stderr)}})
    exact(consumer_binding(root, config, clean=True), request['consumer'], 'Windows consumer source changed during authenticated GETs')
    validate_request(request, now())
    result = {'schema': WORKER_SCHEMA, 'nonce': request['nonce'], 'request_sha256': sha(request_raw),
              'consumer': request['consumer'], 'started_at': started.isoformat(), 'finished_at': now().isoformat(), 'reads': reads}
    raw = encoded(result)
    need(len(raw) <= OUTPUT_LIMIT, 'Actual metadata output exceeds the bounded Sentinel transport')
    save_new(directory / 'WORKER_RESULT.json', raw)
    return raw


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='operation', required=True)
    run = sub.add_parser('worker')
    run.add_argument('--root', required=True, type=Path)
    run.add_argument('--request-base64', required=True)
    record = sub.add_parser('record')
    record.add_argument('--root', required=True, type=Path)
    record.add_argument('--request', required=True, type=Path)
    args = parser.parse_args()
    if args.operation == 'worker':
        need(len(args.request_base64) <= 4 * REQUEST_LIMIT // 3 + 8, 'Oversized request encoding')
        raw = base64.b64decode(args.request_base64, validate=True)
        sys.stdout.buffer.write(worker(args.root, raw))
        sys.stdout.buffer.flush()
    else:
        print(json.dumps(record_terminal(args.root, args.request)))


if __name__ == '__main__':
    main()
