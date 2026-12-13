#!/usr/bin/env python3
"""One finite Apple Swift source-component check; no app/native simulator."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]

def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()

def run(command, timeout, log, records):
    started = time.monotonic()
    with log.open('w') as output:
        child = subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
        expired = False
        try:
            code = child.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            expired = True
            os.killpg(child.pid, signal.SIGTERM)
            try: code = child.wait(timeout=2)
            except subprocess.TimeoutExpired:
                os.killpg(child.pid, signal.SIGKILL)
                code = child.wait(timeout=2)
    records.append({'command': command, 'pid': child.pid, 'exit': code, 'timeout': expired,
        'seconds': round(time.monotonic() - started, 3), 'log': str(log), 'sha256': sha(log)})
    return code, expired

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--swiftc', required=True, type=Path)
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--out', required=True, type=Path)
    args = parser.parse_args()
    if not args.swiftc.is_absolute() or not os.access(args.swiftc, os.X_OK) or not args.sdk.is_dir():
        parser.error('Existing approved Apple compiler/SDK required; no installation')
    pins = json.loads((ROOT / 'acceptance/PINS.json').read_text())
    for path, expected in pins['sha256'].items():
        if sha(ROOT / path) != expected: raise RuntimeError('Input changed: ' + path)
    product = (ROOT / 'candidate/Source/Otzaria/Reading/OtzariaReaderStudyViewWitness.swift').read_bytes()
    extracted = (ROOT / 'acceptance/generated/OriginalViewWitnessBody.swift').read_bytes()
    if product != b'#if os(iOS) && !MAKTABAH_EXTENSION\n' + extracted + b'#endif\n':
        raise RuntimeError('View witness differs beyond its outer platform guard')
    args.out.mkdir(parents=True, exist_ok=False)
    records = []
    result = {'scope': pins['scope'], 'result': 'INCOMPLETE', 'commands': records,
        'input_sha256': pins['sha256'], 'language_mode': 'Swift 5',
        'expected_cases': 55, 'expected_baseline_unsafe_effects': 3,
        'app_typecheck': 'NOT_RUN', 'app_build': 'NOT_RUN', 'native': 'NOT_RUN',
        'physical': 'NOT_RUN', 'testflight': 'NOT_RUN',
        'started_utc': datetime.datetime.now(datetime.timezone.utc).isoformat()}
    try:
        parse_command = [str(args.swiftc), '-frontend', '-parse', '-swift-version', '5',
            *[str(ROOT / path) for path in pins['parse_inputs']]]
        code, expired = run(parse_command, 10, args.out / 'parse.log', records)
        if code or expired: raise RuntimeError('Product source parse failed; keep original diagnostics')
        binary = args.out / 'view-witness-fixture'
        command = [str(args.swiftc), '-swift-version', '5', '-parse-as-library', '-j', '1',
            '-module-name', 'OtzariaReaderViewWitnessFixture',
            '-module-cache-path', str(args.out / 'module-cache'),
            *[str(ROOT / path) for path in pins['compile_inputs']], '-o', str(binary), '-sdk', str(args.sdk)]
        code, expired = run(command, 45, args.out / 'compile.log', records)
        if code or expired: raise RuntimeError('View witness component compile failed; keep original diagnostics')
        code, expired = run([str(binary)], 10, args.out / 'run.log', records)
        lines = (args.out / 'run.log').read_text().splitlines()
        cases = [line for line in lines if line.startswith('PASS ')]
        if code or expired or 'SUMMARY passed=55 failed=0' not in lines \
            or 'BASELINE_UNSAFE_EFFECTS 3' not in lines or len(cases) != 55 or len(set(cases)) != 55:
            raise RuntimeError('View witness fixture did not satisfy all frozen controls')
        if not all(sha(ROOT / path) == expected for path, expected in pins['sha256'].items()):
            raise RuntimeError('Input changed during component run')
        result['result'] = 'COMPONENT_PASS'
    finally:
        result['completed_utc'] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        (args.out / 'result.json').write_text(json.dumps(result, indent=2) + '\n')
        print(json.dumps(result))

if __name__ == '__main__': main()
