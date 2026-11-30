#!/usr/bin/env python3
"""One unchanged Apple speech fixture with verified pre-test unified logging.

This is an independent diagnostic, never application/SDK/Release114 acceptance.
The source is an exact five-file packet, not a claimed full repository checkout.
Only the simulator created by this invocation and its process groups are owned.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import struct
import subprocess
import time
import uuid

CONTRACT_SHA256 = 'bdb7c726761d9020aeed9502acb43ba0cdd7f904e1fa57a1aad343290126dd83'
MARKER_SHA256 = 'cc3176e7f368577c42223f45da50a6317018c02a3735b6f10c098e4f70e5d0ed'
ORIGINAL_SOURCE = '151060023534e3ce81bd3e54566359ceb35c851c'
GIB = 1024**3
# Observed installed iOS27.0 QA device: 3.03GiB. Allow a cold, dependency-free
# fixture cache up to 2GiB, 256MiB live log and 512MiB result/metadata, rounded
# upward to 6GiB. These are admission estimates, not claimed measured outputs.
OWNED_PHASE_BUDGET = 6 * GIB
OS_MARGIN = GIB
CONCURRENT_GROWTH_ALLOWANCE = 768 * 1024**2
LOG_LIMIT = 256 * 1024**2
FIXTURE = 'Tests/Diagnostics/NativeSpeechToolchain'
TEST = 'VoiceOverHostProbeUITests/VoiceOverHostProbeUITests/testAppleVoiceOverEnablesAndProducesSpeech'
MARKER_SUBSYSTEM = 'org.otzaria.diagnostics.voiceover-stream'
# Keep the diagnostic boundary, including relevant XPC/process lifecycle,
# without the unrelated cold-boot debug traffic observed in attempt 2.
CAPTURE_PREDICATE = '''subsystem == "org.otzaria.diagnostics.voiceover-stream"
OR subsystem CONTAINS[c] "accessibility"
OR subsystem CONTAINS[c] "voiceover"
OR subsystem CONTAINS[c] "axruntime"
OR process == "VoiceOverHostProbe" OR process == "VoiceOverHostProbeUITests-Runner"
OR process == "testmanagerd" OR process == "voiceoverd" OR process == "VoiceOver" OR process == "AccessibilityUIServer"
OR process == "VoiceOverTouch"
OR process == "vot"
OR senderImagePath CONTAINS[c] "/Accessibility"
OR senderImagePath CONTAINS[c] "/VoiceOver"
OR senderImagePath CONTAINS[c] "/AXRuntime"
OR composedMessage CONTAINS[c] "AXVoiceOverAutomation"
OR composedMessage CONTAINS[c] "com.apple.VoiceOverTouch"
OR composedMessage CONTAINS[c] "org.otzaria.diagnostics.voiceover-host"
OR ((subsystem == "com.apple.xpc" OR subsystem == "com.apple.xpc.transaction"
     OR subsystem == "com.apple.runningboard" OR subsystem == "com.apple.FrontBoard"
     OR subsystem == "com.apple.launchservices" OR process == "SpringBoard"
     OR process == "backboardd" OR process == "launchd_sim")
    AND (composedMessage CONTAINS[c] "VoiceOverHostProbe"
         OR composedMessage CONTAINS[c] "voiceoverd"
         OR composedMessage CONTAINS[c] "VoiceOverTouch"
         OR composedMessage CONTAINS[c] "AccessibilityUIServer"
         OR composedMessage CONTAINS[c] "com.apple.accessibility"))'''


def require(value, message):
    if not value:
        raise RuntimeError(message)


def now():
    return datetime.now(timezone.utc).isoformat()


def digest(path):
    value = hashlib.sha256()
    with Path(path).open('rb') as stream:
        for block in iter(lambda: stream.read(1024**2), b''):
            value.update(block)
    return value.hexdigest()


def write(path, value):
    Path(path).write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')


def verify_fixture(source, contract, *, initial=False):
    require(contract['original_source'] == ORIGINAL_SOURCE and len(contract['original_fixture_files']) == 5,
            'Only the unchanged original five-file fixture is authorized')
    actual = {}
    for row in contract['original_fixture_files']:
        name = row['path']
        path = source / name
        require(name.startswith(FIXTURE + '/') and path.resolve() == path and path.is_file()
                and not path.is_symlink(), 'Missing or aliased original fixture input')
        raw = path.read_bytes()
        require(len(raw) == row['bytes'] and hashlib.sha256(raw).hexdigest() == row['sha256']
                and hashlib.sha1(('blob ' + str(len(raw)) + '\0').encode() + raw).hexdigest() == row['git_blob'],
                'Original source differs: ' + name)
        actual[name] = row['sha256']
    if initial:
        require(set(actual) == {p.relative_to(source).as_posix() for p in (source / FIXTURE).rglob('*') if p.is_file()},
                'The staged fixture contains an unreviewed extra file')
    return actual


def marker_record(path, marker, proof, executable):
    if not path.is_file():
        return None
    require(path.stat().st_size <= LOG_LIMIT, 'Owned unified-log budget exceeded')
    with path.open('rb') as stream:
        for line in stream:
            if marker.encode() not in line:
                continue
            try:
                value = json.loads(line)
            except (ValueError, UnicodeDecodeError):
                continue
            if (isinstance(value, dict) and value.get('eventMessage') == marker
                    and value.get('subsystem') == MARKER_SUBSYSTEM and value.get('timestamp')
                    and type(value.get('processID')) is int and value['processID'] == proof['pid']
                    and value.get('processImagePath') == str(executable)):
                return value
    return None


def subscription_record(path):
    if not path.is_file():
        return None
    require(path.stat().st_size <= LOG_LIMIT, 'Owned unified-log budget exceeded')
    with path.open('rb') as stream:
        for line in stream:
            try:
                value = json.loads(line)
            except (ValueError, UnicodeDecodeError):
                continue
            if isinstance(value, dict) and value.get('timestamp') and value.get('eventType'):
                return {k: value.get(k) for k in ('timestamp', 'eventType', 'subsystem', 'processID')}
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-root', type=Path, required=True)
    parser.add_argument('--contract', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--derived-data', type=Path, required=True)
    parser.add_argument('--controller-source', required=True)
    args = parser.parse_args()
    source, out, cache = args.source_root.absolute(), args.output.absolute(), args.derived_data.absolute()
    home = Path.home().resolve()
    require(re.fullmatch('[a-f0-9]{40}', args.controller_source), 'Exact committed controller source required')
    require(source.resolve(strict=True) == source and source.is_relative_to(home / 'builds'),
            'Use the exact isolated source packet under the owner build root')
    require(out.resolve() == out and out.is_relative_to(source.parent) and not out.exists(),
            'Evidence output must be fresh and inside the owned packet directory')
    require(cache.resolve() == cache and cache.parent == home / 'caches/DerivedData'
            and cache.name.startswith('otzaria-voiceover-stream-') and not cache.exists(),
            'Use a fresh owned fixture cache only')
    raw = args.contract.read_bytes()
    require(hashlib.sha256(raw).hexdigest() == CONTRACT_SHA256, 'Original fixture contract changed')
    contract = json.loads(raw)
    inputs = verify_fixture(source, contract, initial=True)
    marker_source = Path(__file__).resolve().with_name('voiceover-stream-marker.c')
    require(marker_source.is_file() and not marker_source.is_symlink()
            and digest(marker_source) == MARKER_SHA256, 'Pinned diagnostic marker source is absent or changed')
    out.mkdir(parents=True)
    receipt = {'schema': 'otzaria.original-voiceover-continuous-stream-diagnostic/1',
               'status': 'NOT_RUN', 'started_at': now(), 'original_source': ORIGINAL_SOURCE,
               'source_packet_kind': 'EXACT_FIVE_ORIGINAL_FILES_NOT_FULL_CHECKOUT',
               'controller_source': args.controller_source, 'controller_sha256': digest(__file__),
               'marker_source_sha256': MARKER_SHA256,
               'contract_sha256': CONTRACT_SHA256, 'source_before': inputs,
               'application_native_qualified': False, 'sdk_qualified': False,
               'release114_qualified': False, 'testflight_uploaded': False,
               'test_invocations': 0, 'commands': [], 'capacity': [], 'cleanup': []}
    env = dict(os.environ)
    env['DEVELOPER_DIR'] = '/Applications/Xcode.app/Contents/Developer'
    streams = []
    device = None
    prior_ids = set()
    next_capacity = 0.0
    monitoring_stream = False
    test_started = False
    cancelled = False

    def interrupt(signum, _):
        nonlocal cancelled
        cancelled = True
        raise InterruptedError('Owned diagnostic received signal ' + str(signum))

    for signum in (signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, interrupt)

    def checkpoint():
        write(out / 'RESULT.json', receipt)

    def measure(phase, *, admission=False):
        raw_df = subprocess.check_output(['/bin/df', '-k', '/System/Volumes/Data'], text=True, timeout=10)
        free = int(raw_df.splitlines()[-1].split()[3]) * 1024
        paths = [source.parent]
        if cache.exists(): paths.append(cache)
        if device:
            path = home / 'Library/Developer/CoreSimulator/Devices' / device
            if path.exists(): paths.append(path)
        raw_du = subprocess.check_output(['/usr/bin/du', '-sk', *map(str, paths)], text=True, timeout=20)
        owned = sum(int(line.split()[0]) * 1024 for line in raw_du.splitlines())
        row = {'phase': phase, 'at': now(), 'available_bytes': free, 'owned_physical_bytes': owned,
               'owned_total_budget_bytes': OWNED_PHASE_BUDGET, 'os_margin_bytes': OS_MARGIN,
               'concurrent_growth_allowance_bytes': CONCURRENT_GROWTH_ALLOWANCE}
        receipt['capacity'].append(row)
        checkpoint()
        require(owned <= OWNED_PHASE_BUDGET, 'Actual owned fixture allocation exceeded its admitted phase budget')
        require(free >= OS_MARGIN + (CONCURRENT_GROWTH_ALLOWANCE if admission else 0),
                'Measured remaining Mac space cannot support the owned phase safely')
        if admission:
            require(free >= max(0, OWNED_PHASE_BUDGET - owned) + OS_MARGIN + CONCURRENT_GROWTH_ALLOWANCE,
                    'The bounded original fixture phase does not fit current physical capacity')
        return row

    def stop(process):
        if process.poll() is None:
            try: os.killpg(process.pid, signal.SIGTERM)
            except ProcessLookupError: pass
            try: process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                try: os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError: pass
                process.wait(timeout=10)

    def monitor():
        nonlocal next_capacity
        if cancelled:
            raise InterruptedError('Owned diagnostic was cancelled')
        if monitoring_stream:
            for process, path, _ in streams:
                require(process.poll() is None, 'Continuous simulator log stream ended before test completion')
                require(path.stat().st_size <= LOG_LIMIT, 'Continuous simulator log exceeded its bounded allocation')
        if time.monotonic() >= next_capacity:
            measure('running-test' if test_started else 'pre-test')
            next_capacity = time.monotonic() + 10

    def run(argv, label, timeout=30, *, allow_failure=False, cleanup=False):
        stdout, stderr = out / (label + '.stdout.log'), out / (label + '.stderr.log')
        entry = {'argv': list(map(str, argv)), 'started_at': now(), 'timeout_seconds': timeout,
                 'stdout': stdout.name, 'stderr': stderr.name, 'returncode': None}
        receipt['commands'].append(entry)
        checkpoint()
        process = None
        try:
            with stdout.open('xb') as output, stderr.open('xb') as error:
                process = subprocess.Popen(argv, cwd=source, env=env, stdout=output, stderr=error,
                                           start_new_session=True)
                entry['pid'] = process.pid
                deadline = time.monotonic() + timeout
                while process.poll() is None:
                    if not cleanup: monitor()
                    require(time.monotonic() < deadline, 'Owned command exceeded deadline: ' + label)
                    time.sleep(0.25)
                entry['returncode'] = process.returncode
        finally:
            if process is not None:
                stop(process)
                entry['returncode'] = process.returncode
            entry.update(finished_at=now(), stdout_sha256=digest(stdout) if stdout.is_file() else None,
                         stderr_sha256=digest(stderr) if stderr.is_file() else None)
            checkpoint()
        require(allow_failure or entry['returncode'] == 0, 'Owned command failed: ' + label)
        return entry['returncode'], stdout

    def text_command(argv, label, timeout=30):
        _, path = run(argv, label, timeout)
        require(path.stat().st_size <= 4 * 1024**2, 'Oversized diagnostic metadata response')
        return path.read_text()

    def await_subscription():
        deadline = time.monotonic() + 45
        while time.monotonic() < deadline:
            monitor()
            value = subscription_record(streams[0][1])
            if value is not None:
                return {'observed_at': now(), 'record': value, 'marker_readiness_proven': False}
            time.sleep(0.25)
        raise RuntimeError('No actual filtered subscription record appeared; original test remains NOT_RUN')

    def await_marker(prefix, label):
        require(receipt.get('subscription_started'), 'A live structured subscription must precede readiness probes')
        executable = out / 'voiceover-stream-marker'
        for index in range(1, 4):
            require(streams and streams[0][0].poll() is None, 'Simulator stream is not live before marker')
            marker = prefix + uuid.uuid4().hex
            probe = {'marker': marker, 'label': label, 'attempt': index, 'started_at': now(),
                     'status': 'EMITTING_INSTRUMENTATION_ONLY'}
            receipt.setdefault('marker_probes', []).append(probe)
            checkpoint()
            _, path = run(['/usr/bin/xcrun', 'simctl', 'spawn', device, str(executable), marker],
                          label + '-' + str(index), timeout=20)
            require(path.stat().st_size <= 4096, 'Oversized marker identity record')
            proof = json.loads(path.read_bytes())
            require(type(proof.get('pid')) is int and proof['pid'] > 0 and proof.get('marker') == marker
                    and isinstance(proof.get('simulator_udid'), str)
                    and proof['simulator_udid'].upper() == device.upper(),
                    'Marker did not report the actual owned Simulator identity and process')
            probe.update(emission_finished_at=now(), original_child_identity=proof)
            checkpoint()
            deadline = time.monotonic() + 15
            while time.monotonic() < deadline:
                monitor()
                value = marker_record(streams[0][1], marker, proof, executable)
                if value is not None:
                    probe.update(status='OBSERVED_IN_OWNED_SIMULATOR_STREAM', observed_at=now(), record=value)
                    checkpoint()
                    return probe
                time.sleep(0.25)
            probe.update(status='EMITTED_NOT_OBSERVED', observation_finished_at=now())
            checkpoint()
        raise RuntimeError('No genuine bounded readiness probe was captured; original test remains NOT_RUN')

    try:
        require('SIMCTL_CHILD_SIMULATOR_UDID' not in env, 'Caller-supplied Simulator identity is not accepted')
        measure('before-simulator', admission=True)
        receipt['host_os'] = text_command(['/usr/bin/sw_vers'], 'host-os')
        receipt['xcode'] = text_command(['/usr/bin/xcodebuild', '-version'], 'xcode').strip()
        require(receipt['xcode'] == 'Xcode 27.0\nBuild version 27A266a', 'Exact requested Xcode is unavailable')
        receipt['sdk'] = text_command(['/usr/bin/xcrun', '--sdk', 'iphonesimulator', '--show-sdk-version'], 'sdk').strip()
        require(receipt['sdk'] == '27.0', 'Exact requested Simulator SDK is unavailable')
        receipt['swift'] = text_command(['/usr/bin/xcrun', 'swift', '--version'], 'swift')
        sdk_path = text_command(['/usr/bin/xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], 'sdk-path').strip()
        # The installed runtime has log but no logger. This tiny executable
        # emits only the unique public readiness marker; it is outside all
        # five original fixture files and both original Xcode targets.
        run(['/usr/bin/xcrun', '--sdk', 'iphonesimulator', 'clang', '-target',
             'arm64-apple-ios27.0-simulator', '-isysroot', sdk_path, '-Wall', '-Wextra', '-Werror',
             '-O0', '-g0', str(marker_source), '-o', str(out / 'voiceover-stream-marker')],
            'compile-diagnostic-marker', 60)
        receipt['marker_executable_sha256'] = digest(out / 'voiceover-stream-marker')
        runtimes = json.loads(text_command(['/usr/bin/xcrun', 'simctl', 'list', 'runtimes', '-j'], 'runtimes'))['runtimes']
        selected = [r for r in runtimes if r.get('isAvailable') and r.get('version') == '27.0'
                    and r.get('buildversion') == '24A434'
                    and r.get('identifier') == 'com.apple.CoreSimulator.SimRuntime.iOS-27-0']
        require(len(selected) == 1, 'Exact installed original runtime is unavailable')
        receipt['runtime'] = {k: selected[0][k] for k in ('identifier', 'version', 'buildversion', 'isAvailable')}
        # simctl spawn treats a leading slash as a literal HOST path. The
        # installed /usr/bin/log is a macOS executable, so use the actual
        # Simulator binary from this exact observed runtime instead.
        runtime_root = Path(selected[0]['runtimeRoot'])
        require(runtime_root == Path(selected[0]['bundlePath']) / 'Contents/Resources/RuntimeRoot'
                and runtime_root.is_absolute() and runtime_root.resolve(strict=True) == runtime_root,
                'The observed Simulator runtime root is missing or aliased')
        runtime_log = runtime_root / 'usr/bin/log'
        require(runtime_log.is_file() and not runtime_log.is_symlink() and os.access(runtime_log, os.X_OK),
                'The exact runtime logging executable is unavailable')
        with runtime_log.open('rb') as stream:
            header = stream.read(32)
        require(len(header) == 32 and struct.unpack('<IIIIIIII', header)[:4]
                == (0xfeedfacf, 0x0100000c, 0, 2),
                'The runtime log must be a thin arm64 executable')
        log_build = text_command(['/usr/bin/xcrun', 'vtool', '-show-build', str(runtime_log)],
                                 'simulator-log-platform')
        platforms = re.findall(r'^\s*platform\s+(\S+)\s*$', log_build, re.MULTILINE)
        require(platforms == ['IOSSIMULATOR'], 'The logging executable has the wrong platform')
        receipt['runtime_log'] = {'path': str(runtime_log), 'sha256': digest(runtime_log),
                                  'build_metadata': log_build,
                                  'resolution': 'LITERAL_HOST_PATH_TO_OBSERVED_SIMULATOR_RUNTIME_BINARY'}
        types = json.loads(text_command(['/usr/bin/xcrun', 'simctl', 'list', 'devicetypes', '-j'], 'device-types'))['devicetypes']
        models = [v for v in types if v.get('name') == 'iPad Pro 11-inch (M5)']
        require(len(models) == 1, 'Exact original iPad model is unavailable')
        before = json.loads(text_command(['/usr/bin/xcrun', 'simctl', 'list', 'devices', '-j'], 'devices-before'))
        prior_ids = {v['udid'] for items in before['devices'].values() for v in items}
        name = 'Otzaria Speech Stream ' + str(uuid.uuid4())
        receipt['device_creation_name'] = name
        checkpoint()
        device = text_command(['/usr/bin/xcrun', 'simctl', 'create', name, models[0]['identifier'],
                               selected[0]['identifier']], 'create-owned-device').strip()
        require(re.fullmatch('[0-9A-Fa-f-]{36}', device) and device not in prior_ids, 'Invalid newly created owned device')
        receipt['owned_device'] = {'udid': device, 'name': name, 'preexisting': False}
        checkpoint()
        run(['/usr/bin/xcrun', 'simctl', 'boot', device], 'boot', 60)
        run(['/usr/bin/xcrun', 'simctl', 'bootstatus', device, '-b'], 'bootstatus', 150)
        measure('before-stream-and-test', admission=True)
        stdout, stderr = out / 'simulator-unified.ndjson', out / 'simulator-unified.stderr.log'
        stream_argv = ['/usr/bin/xcrun', 'simctl', 'spawn', device, str(runtime_log), 'stream',
                       '--style', 'ndjson', '--level', 'debug', '--timeout', '15m',
                       '--predicate', CAPTURE_PREDICATE]
        with stdout.open('xb') as output, stderr.open('xb') as error:
            stream = subprocess.Popen(stream_argv, cwd=source, env=env, stdout=output, stderr=error,
                                      start_new_session=True)
        streams.append((stream, stdout, stderr))
        receipt['continuous_stream'] = {'argv': stream_argv, 'pid': stream.pid, 'started_at': now(),
                                        'byte_limit': LOG_LIMIT, 'mode': 'OWNED_SIMULATOR_FILTERED_DIAGNOSTIC',
                                        'predicate_sha256': hashlib.sha256(CAPTURE_PREDICATE.encode()).hexdigest()}
        monitoring_stream = True
        receipt['subscription_started'] = await_subscription()
        checkpoint()
        receipt['stream_ready'] = await_marker('OTZARIA_SPEECH_READY_', 'stream-ready-marker')
        checkpoint()
        verify_fixture(source, contract, initial=True)
        result_bundle = out / 'voiceover.xcresult'
        argv = ['/usr/bin/xcodebuild', 'test', '-project', str(source / FIXTURE / 'VoiceOverHostProbe.xcodeproj'),
                '-scheme', 'VoiceOverHostProbe', '-destination', 'platform=iOS Simulator,id=' + device,
                '-parallel-testing-enabled', 'NO', '-only-testing:' + TEST,
                '-derivedDataPath', str(cache), '-resultBundlePath', str(result_bundle)]
        receipt['test_invocations'] = 1
        test_started = True
        receipt['test_started_at'] = now()
        checkpoint()
        code, _ = run(argv, 'xcodebuild-test', 600, allow_failure=True)
        receipt['test_finished_at'] = now()
        receipt['xcodebuild_exit_code'] = code
        receipt['stream_finished'] = await_marker('OTZARIA_SPEECH_FINISHED_', 'stream-finished-marker')
        monitoring_stream = False
        stop(stream)
        summary = text_command(['/usr/bin/xcrun', 'xcresulttool', 'get', 'test-results', 'summary',
                                '--path', str(result_bundle)], 'apple-summary', 60)
        value = json.loads(summary)
        receipt['actual_test_counts'] = {k: value.get(k) for k in
            ('passedTests', 'failedTests', 'skippedTests', 'expectedFailures', 'totalTestCount')}
        receipt['source_after'] = verify_fixture(source, contract)
        require(receipt['source_after'] == receipt['source_before'], 'Original source changed during diagnostic')
        passed = (code == 0 and value.get('result') == 'Passed' and value.get('passedTests') == 1
                  and value.get('totalTestCount') == 1 and value.get('failedTests') == 0
                  and value.get('skippedTests') == 0 and value.get('expectedFailures') == 0)
        receipt['status'] = 'PASS_INDEPENDENT_APPLE_SPEECH_ONLY' if passed else 'ORIGINAL_APPLE_SPEECH_FAILED_WITH_CONTINUOUS_CAPTURE'
    except BaseException as error:
        receipt['status'] = 'DIAGNOSTIC_ABORTED_AFTER_TEST_START' if test_started else 'DIAGNOSTIC_NOT_RUN'
        receipt['error'] = {'type': type(error).__name__, 'message': str(error)}
    finally:
        monitoring_stream = False
        for process, stdout, stderr in streams:
            try:
                stop(process)
                receipt['continuous_stream'].update(returncode=process.returncode, finished_at=now(),
                    stdout_bytes=stdout.stat().st_size, stdout_sha256=digest(stdout), stderr_sha256=digest(stderr))
            except BaseException as error:
                receipt['cleanup'].append({'stream_error': repr(error)})
        # Recover only this invocation's exact create result if interruption
        # occurred between simctl returning its new UUID and recording it.
        created_output = out / 'create-owned-device.stdout.log'
        if device is None and receipt.get('device_creation_name') and created_output.is_file():
            possible = created_output.read_text().strip()
            if re.fullmatch('[0-9A-Fa-f-]{36}', possible) and possible not in prior_ids:
                device = possible
                receipt['owned_device'] = {'udid': device, 'name': receipt['device_creation_name'],
                                            'preexisting': False, 'recovered_from_own_create_output': True}
        if device and receipt.get('owned_device', {}).get('udid') == device:
            for operation in ('shutdown', 'delete'):
                try:
                    code, _ = run(['/usr/bin/xcrun', 'simctl', operation, device], 'owned-' + operation,
                                  45, allow_failure=True, cleanup=True)
                    receipt['cleanup'].append({'operation': operation, 'udid': device, 'returncode': code})
                except BaseException as error:
                    receipt['cleanup'].append({'operation': operation, 'error': repr(error)})
        try:
            receipt['source_after'] = verify_fixture(source, contract)
            measure('completion')
        except BaseException as error:
            receipt['completion_error'] = repr(error)
            if receipt['status'] == 'PASS_INDEPENDENT_APPLE_SPEECH_ONLY':
                receipt['status'] = 'DIAGNOSTIC_COMPLETION_CHECK_FAILED'
        receipt['finished_at'] = now()
        checkpoint()
        print(json.dumps({k: receipt[k] for k in ('status', 'test_invocations', 'finished_at')}, sort_keys=True), flush=True)
    return 0 if receipt['status'] == 'PASS_INDEPENDENT_APPLE_SPEECH_ONLY' else 1


if __name__ == '__main__':
    raise SystemExit(main())
