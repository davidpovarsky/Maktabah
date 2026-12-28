#!/usr/bin/env python3
"""Exact whole-source SQLite/import controls; provider/UI execution is separate."""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import os
import platform
import shutil
import subprocess
import sys
import time

SOURCES = [
    'Source/Features/Annotations/Models/Annotation.swift',
    'Source/ChavrusaText/NotesSync/AnnotationSyncQueue.swift',
    'Source/Features/Annotations/Database/AnnotationRepository.swift',
    'Source/ChavrusaText/Annotations/AnnotationCloudImportIdentity.swift',
    'Source/Core/Database/SQLiteDatabase.swift',
    'Source/Core/CloudKit/SyncPendingStore.swift',
    'Source/ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift',
    'Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift',
    'Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift',
    'Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift',
    'Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorPersistence.swift',
    'Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorCloudOwnership.swift',
    'Source/ChavrusaText/Annotations/LocalEditor/AnnotationCloudEnvelope.swift',
    'Source/ChavrusaText/Annotations/LocalEditor/AnnotationCloudEnvelopeStore.swift',
    'Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReplayInventory.swift',
    'Tests/HQ/sqlite/UnusedZstdBoundary.swift',
    'Tests/HQ/annotation-cloud-envelope/ComponentBoundary.swift',
    'Tests/HQ/annotation-cloud-envelope/Acceptance.swift',
]

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--source-root', type=Path, required=True)
    parser.add_argument('--evidence', type=Path, required=True)
    args = parser.parse_args()
    root, evidence = args.source_root.resolve(), args.evidence.resolve()
    evidence.mkdir(parents=True, exist_ok=False)
    report = {'scope': 'ACTUAL_SQLITE_ORIGINAL_REPOSITORY_RICH_IMPORT', 'status': 'FAILED',
              'started': datetime.datetime.now(datetime.timezone.utc).isoformat(),
              'host': platform.platform(), 'native_ui': 0, 'cloudkit_transport': 0,
              'anytype_runtime': 0, 'app_relaunch': 0, 'commands': []}
    try:
        if shutil.disk_usage(evidence).free < 2 * 1024**3:
            raise RuntimeError('Measured capacity reserve unavailable')
        package = evidence / 'package'
        target = package / 'Sources/Acceptance'
        target.mkdir(parents=True)
        core = root / 'Source/Otzaria/Actions'
        files = SOURCES + [str(x.relative_to(root)) for x in sorted(core.rglob('*'))
                           if x.is_file() and '.build' not in x.parts and x.suffix in ('.swift', '.json')]
        files += ['Tests/HQ/annotation-cloud-envelope/run.py', 'Tests/HQ/annotation-cloud-envelope/LoggingBoundary.swift']
        report['inputs'] = {p: {'sha256': sha(root / p), 'bytes': (root / p).stat().st_size} for p in files}
        for path in SOURCES:
            shutil.copyfile(root / path, target / Path(path).name)
        targets, dependencies = [], []
        if sys.platform.startswith('linux'):
            for module, header, library in [('SQLite3', '/usr/include/sqlite3.h', 'sqlite3'),
                                             ('COpenSSL', '/usr/include/openssl/sha.h', 'crypto')]:
                if not Path(header).is_file():
                    raise RuntimeError('Existing system header missing: ' + header)
                directory = package / 'Sources' / module
                directory.mkdir()
                (directory / 'module.modulemap').write_text('module ' + module + ' [system] { header ' + json.dumps(header) + ' link ' + json.dumps(library) + ' export * }\n')
                targets.append('.systemLibrary(name: ' + json.dumps(module) + ')')
                dependencies.append(json.dumps(module))
            log = package / 'Sources/OSLog'
            log.mkdir()
            shutil.copyfile(root / 'Tests/HQ/annotation-cloud-envelope/LoggingBoundary.swift', log / 'Logging.swift')
            targets.append('.target(name: "OSLog")'); dependencies.append('"OSLog"')
            report['digest'] = 'Actual system OpenSSL SHA256'
            report['logging_boundary'] = 'Inert Linux OSLog compiler boundary'
        elif sys.platform == 'darwin':
            report['digest'] = 'Production CryptoKit SHA256'
            report['logging_boundary'] = 'Actual Apple OSLog'
        else:
            raise RuntimeError('Installed Linux or Apple Swift toolchain required')
        dependencies.append('.product(name: "OtzariaActionCore", package: "actions")')
        targets.append('.executableTarget(name: "Acceptance", dependencies: [' + ','.join(dependencies) + '], swiftSettings: [.define("ANNOTATION_OPENSSL_CONTROLS", .when(platforms: [.linux])), .unsafeFlags(["-strict-concurrency=complete"])], linkerSettings: [.linkedLibrary("sqlite3")])')
        manifest = '// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: "CloudEnvelopeControls", platforms: [.macOS(.v15)], dependencies: [.package(path: ' + json.dumps(str(core)) + ')], targets: [' + ','.join(targets) + '], swiftLanguageModes: [.v6])\n'
        (package / 'Package.swift').write_text(manifest)
        swift = shutil.which('swift')
        if not swift:
            raise RuntimeError('Existing Swift compiler unavailable')
        report['swift'] = subprocess.check_output([swift, '--version'], text=True)
        def run(command, label, timeout):
            started = time.monotonic()
            with (evidence / (label + '.stdout.log')).open('w') as out, (evidence / (label + '.stderr.log')).open('w') as err:
                result = subprocess.run(command, cwd=root, stdout=out, stderr=err, timeout=timeout)
            report['commands'].append({'command': command, 'label': label, 'exit': result.returncode,
                                       'seconds': time.monotonic() - started})
            if result.returncode:
                raise RuntimeError(label + ' exit ' + str(result.returncode))
        command = [swift, 'build', '--package-path', str(package), '--scratch-path', str(evidence / 'build'), '-j', '2']
        run(command, 'compile', 300)
        binary = Path(subprocess.check_output(command + ['--show-bin-path'], text=True).strip()) / 'Acceptance'
        report['executable_sha256'] = sha(binary)
        fixtures = evidence / 'fixtures'
        fixtures.mkdir()
        run([str(binary), 'cases', str(fixtures)], 'cases', 120)
        report['cases'] = json.loads((fixtures / 'CASES.json').read_text())
        if not report['cases'] or any(x['status'] != 'PASS' for x in report['cases']):
            raise RuntimeError('Actual component case failure')
        for mode in ('cold-write', 'cold-read'):
            run([str(binary), mode, str(fixtures)], mode, 30)
        first = json.loads((fixtures / 'cold-write.json').read_text())
        second = json.loads((fixtures / 'cold-read.json').read_text())
        if first['pid'] == second['pid'] or first['rows'] != second['rows'] or first['pending'] != second['pending']:
            raise RuntimeError('Distinct-process original queue replay mismatch')
        report['cold_processes'] = [first, second]
        report['source_unchanged'] = report['inputs'] == {p: {'sha256': sha(root / p), 'bytes': (root / p).stat().st_size} for p in files}
        if not report['source_unchanged']:
            raise RuntimeError('Product or test source changed during control')
        report['status'] = 'PASS_SQLITE_IMPORT_AND_DURABLE_QUEUE_COMPONENT'
    except Exception as error:
        report['error'] = repr(error)
    finally:
        report['finished'] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        report['owned_bytes'] = sum(x.stat().st_blocks * 512 for x in evidence.rglob('*') if x.is_file())
        (evidence / 'RESULT.json').write_text(json.dumps(report, indent=2) + '\n')
        print(json.dumps({k: report.get(k) for k in ('status', 'error', 'owned_bytes')}))
    return 0 if report['status'].startswith('PASS_') else 1

if __name__ == '__main__':
    raise SystemExit(main())
