#!/usr/bin/env python3
"""Original Notebook SDK UIKit host, exact-source graph/build/test handoff.

Only the root-delegated Notebook editor owner dispatches this operational helper. It contains no app runtime or
replacement tests. The historical iOS6 receipts stay immutable and separate.
"""
from pathlib import Path
import argparse
from collections import Counter
import ctypes
import datetime
import errno
import fcntl
import hashlib
import json
import math
import os
import plistlib
import re
import signal
import stat
import subprocess
import sys
import time
import traceback

ROOT = Path('/Users/m1/builds/otz-maya-v2-6302672b/notebook3130-ios01')
CONTROL = ROOT / 'native-uikit3'
SOURCE_SHA = '3130f9acb75985f906a9e5a495938e96f7527c5c'
PROVIDER_SHA = None  # This SDK-only target has no external managed-provider dependency.
MANIFEST_SHA = '1a4d9fe24507e51b609e8a0e0ce904de852358e8e021fd7b775a62598c3e65ee'
LOCK_SHA = '35b29641565c16aaffddf1e853ae6ef3ac79b467fb17123c548b9f8498476660'
EXPECTED_SHA = '2f4bc29921e63ba324979251daae945a84465e5978c739f884e2712a33c5cda7'
ROOT_AGENT = 'agent-65fd71f2fada479eba99a2d312831a30'
PROFILE = 'ios27-Debug-OTZMaya3130-6302672b'
PACKAGE_KEY = 'e4c21eb7ee12213e52f381db'
WORKSPACE_LOCK_KEY = '03dcc1a834f0387005e3e03a.workspace.lock'
HELPER = '/Users/m1/.local/bin/mac-storage'
PHASE = None
EV = None
MANIFEST = None
BASELINE = ROOT / 'source/Packages/NotebookKit/Package.resolved'
PROJECT = ROOT / 'source/Packages/NotebookKit/NativeTests/iOS/NotebookEditorSDKNativeHost.xcodeproj'
PROJECT_LOCK = PROJECT / 'project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
TEST_TARGET = 'NotebookEditorSDKNativeTests'
TEST_CLASS = 'EditorSDKUIKitHostIdentityTests'


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def save(name, value):
    with (EV / name).open('x') as stream:
        stream.write(json.dumps(value, indent=2) + '\n')


# The next functions are copied from the reviewed Session15 resolver1259.
# Only checkout source-root and phase log/receipt bindings are adapted below.
def metadata(command, env, timeout=20):
    completed = subprocess.run(command, env=env, capture_output=True, text=True, timeout=timeout)
    if completed.returncode:
        raise RuntimeError('Read-only metadata command failed: ' + json.dumps({
            'command': command, 'exitCode': completed.returncode,
            'stderr': completed.stderr[:2000]}))
    return completed.stdout.strip()


def source_snapshot(root, manifest):
    observed, mismatches = [], []
    for row in manifest['files']:
        rel = Path(row['path'])
        assert not rel.is_absolute() and '..' not in rel.parts
        assert rel.parts[0] == 'source'
        path = root / rel
        item = {'path': row['path'], 'expectedGitMode': row['gitMode']}
        try:
            info = path.lstat()
            item['mode'] = format(stat.S_IMODE(info.st_mode), '04o')
            if row['gitMode'] == '120000':
                okay = stat.S_ISLNK(info.st_mode) and path.resolve().is_relative_to(root)
                body = os.readlink(path).encode() if stat.S_ISLNK(info.st_mode) else b''
                item['linkTarget'] = body.decode(errors='replace')
            else:
                okay = stat.S_ISREG(info.st_mode) and stat.S_IMODE(info.st_mode) == int(row['gitMode'][-3:], 8)
                body = path.read_bytes() if stat.S_ISREG(info.st_mode) else b''
            item.update(bytes=len(body), sha256=hashlib.sha256(body).hexdigest(),
                        gitBlob=hashlib.sha1(('blob ' + str(len(body)) + '\0').encode() + body).hexdigest())
            okay = okay and item['bytes'] == row['bytes'] and item['sha256'] == row['sha256'] and item['gitBlob'] == row['gitBlob']
        except OSError as error:
            okay = False
            item['error'] = str(error)
        item['matchesFrozenInput'] = bool(okay)
        observed.append(item)
        if not okay:
            mismatches.append(row['path'])
    return {'at': utc(), 'entryCount': len(observed), 'mismatches': mismatches, 'files': observed}


def location_key(value):
    return value.rstrip('/').removesuffix('.git').lower()


def cache_snapshot(plan, pins, env):
    folder = Path(plan['packages']) / 'repositories'
    assert folder.is_dir() and not folder.is_symlink()
    by_location = {location_key(pin['location']): name for name, pin in pins.items()}
    assert len(by_location) == 4
    found = {}
    for repo in sorted(folder.iterdir()):
        if not repo.is_dir():
            continue
        assert not repo.is_symlink(), ('Symlinked cache repository', str(repo))
        prefix = ['/usr/bin/git', '--no-optional-locks', '-C', str(repo)]
        assert metadata(prefix + ['rev-parse', '--is-bare-repository'], env) == 'true'
        origin = metadata(prefix + ['config', '--get', 'remote.origin.url'], env)
        identity = by_location.get(location_key(origin))
        assert identity is not None and identity not in found, ('Unexpected/duplicate cache repository', repo.name)
        revision = pins[identity]['state']['revision']
        metadata(prefix + ['cat-file', '-e', revision + '^{commit}'], env)
        found[identity] = {'path': str(repo), 'location': pins[identity]['location'],
                           'revisionObjectPresent': revision, 'bare': True}
    assert set(found) == set(pins), ('Incomplete original bare repository cache', sorted(found))
    return found


def checkout_snapshot(plan, pins, env, require_complete):
    folder = Path(plan['sources']) / 'checkouts'
    found = {}
    if folder.exists():
        assert folder.is_dir() and not folder.is_symlink()
        for checkout in sorted(folder.iterdir()):
            assert checkout.is_dir() and not checkout.is_symlink(), ('Unexpected checkout entry', checkout.name)
            identity = checkout.name.lower()
            assert identity in pins and identity not in found, ('Unexpected/duplicate checkout', identity)
            prefix = ['/usr/bin/git', '--no-optional-locks', '-C', str(checkout)]
            head = metadata(prefix + ['rev-parse', 'HEAD'], env)
            status = metadata(prefix + ['status', '--porcelain', '--untracked-files=normal'], env,
                              timeout=60 if identity == 'maktabah' else 20)
            found[identity] = {'path': str(checkout), 'head': head, 'status': status}
            assert head == pins[identity]['state']['revision'] and not status, found[identity]
    if require_complete:
        assert set(found) == set(pins), ('Incomplete resolved graph', sorted(found))
    return found


class ProcBSDInfo(ctypes.Structure):
    _fields_ = [(name, ctypes.c_uint32) for name in (
        'flags', 'status', 'xstatus', 'pid', 'ppid', 'uid', 'gid', 'ruid', 'rgid', 'svuid', 'svgid', 'rfu')]
    _fields_ += [('comm', ctypes.c_char * 16), ('name', ctypes.c_char * 32)]
    _fields_ += [(name, ctypes.c_uint32) for name in ('nfiles', 'pgid', 'jobc', 'tdev', 'tpgid')]
    _fields_ += [('nice', ctypes.c_int32), ('start_sec', ctypes.c_uint64), ('start_usec', ctypes.c_uint64)]


def process_identity(pid):
    # Same public PROC_PIDTBSDINFO layout already checked against the installed Apple SDK.
    assert sys.platform == 'darwin' and ctypes.sizeof(ProcBSDInfo) == 136
    lib = ctypes.CDLL('/usr/lib/libproc.dylib', use_errno=True)
    lib.proc_pidinfo.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_uint64, ctypes.c_void_p, ctypes.c_int]
    lib.proc_pidinfo.restype = ctypes.c_int
    value = ProcBSDInfo()
    count = lib.proc_pidinfo(pid, 3, 0, ctypes.byref(value), ctypes.sizeof(value))
    if count == 0 and ctypes.get_errno() == errno.ESRCH:
        return None
    if count != ctypes.sizeof(value) or value.pid != pid:
        raise RuntimeError('Unable to identify owned process: pid=%s bytes=%s errno=%s' % (pid, count, ctypes.get_errno()))
    return {'pid': int(value.pid), 'ppid': int(value.ppid), 'pgid': int(value.pgid),
            'birth': [int(value.start_sec), int(value.start_usec)]}


def same_process(first, second):
    return first is not None and second is not None and all(first[key] == second[key] for key in ('pid', 'pgid', 'birth'))


def group_exists(pgid):
    try:
        os.killpg(pgid, 0)
        return True
    except ProcessLookupError:
        return False


def run_owned(command, cwd, env, timeout=600, identify=process_identity, phase=None):
    phase = phase or PHASE
    started = time.monotonic()
    child, initial, failure = None, None, None
    actions = []
    log = EV / (phase + '.log')
    try:
        with log.open('xb') as stream:
            child = subprocess.Popen(command, cwd=cwd, env=env, stdout=stream,
                                     stderr=subprocess.STDOUT, start_new_session=True)
            initial = identify(child.pid)
            assert initial is not None and initial['pid'] == initial['pgid'] == child.pid and initial['ppid'] == os.getpid()
            save('PROCESS-' + phase + '.json', {'at': utc(), 'phase': phase, 'identity': initial,
                 'runnerPID': os.getpid(), 'command': command, 'timeoutSeconds': timeout})
            child.wait(timeout=max(0.001, timeout - (time.monotonic() - started)))
    except BaseException as error:
        failure = error
    finally:
        if child is not None and child.returncode is None:
            # An unreaped Popen leader remains our child. Only a matching birth/PG
            # permits a group signal; otherwise stop the known leader and leave
            # the wider physical closure explicitly unqualified.
            for sig, grace in [(signal.SIGTERM, 10), (signal.SIGKILL, 10)]:
                try:
                    try:
                        current = identify(child.pid)
                    except BaseException as identity_error:
                        current = None
                        actions.append({'identityReadError': repr(identity_error), 'pid': child.pid})
                    if same_process(initial, current) and current['ppid'] == os.getpid():
                        os.killpg(child.pid, sig)
                        actions.append({'signal': sig.name, 'scope': 'owned-process-group', 'identity': current})
                    else:
                        child.send_signal(sig)
                        actions.append({'signal': sig.name, 'scope': 'unreaped-owned-leader-only', 'groupIdentityUnqualified': True})
                    child.wait(timeout=grace)
                    break
                except ProcessLookupError:
                    try:
                        child.wait(timeout=grace)
                    except subprocess.TimeoutExpired:
                        continue
                    break
                except subprocess.TimeoutExpired:
                    continue
                except BaseException as cleanup_error:
                    actions.append({'cleanupError': repr(cleanup_error), 'signal': sig.name})
                    failure = failure or cleanup_error
        closure = {'at': utc(), 'phase': phase, 'identity': initial,
                   'pid': None if child is None else child.pid,
                   'returncode': None if child is None else child.returncode,
                   'timedOut': isinstance(failure, subprocess.TimeoutExpired),
                   'childReaped': child is not None and child.returncode is not None,
                   'cleanupActions': actions, 'seconds': time.monotonic() - started,
                   'globalPhysicalClosure': 'NOT_CLAIMED; root verifies the host'}
        try:
            closure['ownedGroupStillExists'] = None if child is None else group_exists(child.pid)
            closure['leaderIdentityAfter'] = None if child is None else identify(child.pid)
        except BaseException as closure_error:
            closure['closureError'] = repr(closure_error)
            failure = failure or closure_error
        closure['ownedGroupClosed'] = closure['childReaped'] and closure.get('ownedGroupStillExists') is False
        if log.exists():
            closure['logSHA256'] = sha(log)
        save('OWNED-PHASE-EXIT-' + phase + '.json', closure)
    if failure:
        raise failure
    assert closure['ownedGroupClosed'], 'Owned process group closure was not established'
    return child.returncode, closure


def capacity(forecast, env):
    assert forecast['rootAgentID'] == ROOT_AGENT
    assert forecast['phase'] == 'uikit3-' + PHASE
    assert forecast['workspaceOwnershipConfirmed'] is True and forecast['packageCacheLaneOwnershipConfirmed'] is True
    assert isinstance(forecast['ownershipEvidence'], str) and forecast['ownershipEvidence'].strip()
    assert 0 <= time.time() - forecast['observedAtEpoch'] < 180
    keys = ('ownNeedGiB', 'foreignMarginGiB', 'osMarginGiB', 'ownRAMNeedGiB', 'foreignRAMMarginGiB', 'osRAMMarginGiB')
    for key in keys:
        assert type(forecast[key]) in (int, float) and math.isfinite(forecast[key]) and forecast[key] >= 0
    assert forecast['ownNeedGiB'] > 0 and forecast['ownRAMNeedGiB'] > 0
    assert forecast['osMarginGiB'] >= 1 and forecast['osRAMMarginGiB'] >= 1
    disk = os.statvfs('/System/Volumes/Data')
    free_bytes = disk.f_bavail * disk.f_frsize
    memory_size = int(metadata(['/usr/sbin/sysctl', '-n', 'hw.memsize'], env))
    pressure_level = int(metadata(['/usr/sbin/sysctl', '-n', 'kern.memorystatus_vm_pressure_level'], env))
    memory_report = metadata(['/usr/bin/memory_pressure', '-Q'], env)
    match = re.search(r'System-wide memory free percentage:\s*(\d+)%', memory_report)
    assert match, 'Original memory-pressure availability could not be read'
    available = memory_size * int(match.group(1)) // 100
    disk_required = int(sum(forecast[key] for key in keys[:3]) * 1024 ** 3)
    memory_required = int(sum(forecast[key] for key in keys[3:]) * 1024 ** 3)
    assert pressure_level < 4 and free_bytes >= disk_required and available >= memory_required
    return {'at': utc(), 'freshRootForecast': forecast, 'freeDiskBytes': free_bytes,
            'requiredDiskBytes': disk_required, 'estimatedAvailableMemoryBytes': available,
            'requiredMemoryBytes': memory_required, 'memoryPressureLevel': pressure_level,
            'memoryReport': memory_report, 'continuousMemoryLimitClaim': False}


def allocation():
    return ['--workspace', str(ROOT / 'source'), '--project', 'NotebookEditorSDK',
            '--profile', PROFILE, '--dependency-file', str(BASELINE)]


def phase_path(phase, attempt):
    assert phase in {'resolve', 'build', 'test'} and 1 <= attempt <= 99
    return ROOT / ('native-uikit3-%s-%02d' % (phase, attempt))


def original_environment():
    env = os.environ.copy()
    env['DEVELOPER_DIR'] = '/Applications/Xcode.app/Contents/Developer'
    assert 'NOTEBOOK_UNIFIED_DOCUMENTS_ROOT' not in env
    assert not any(key.startswith(('PINKHA_', 'OTZARIA_')) or key == 'TORAH_INSPECTOR_KIT_ROOT' for key in env)
    assert 'GIT_CONFIG_COUNT' not in env
    # The original four-pin NotebookKit graph has no provider/vendor overrides.
    return env


def verify_source():
    assert sha(ROOT / 'SOURCE-MANIFEST-RICH3.json') == MANIFEST_SHA
    value = source_snapshot(ROOT, MANIFEST)
    assert value['entryCount'] == 435 and not value['mismatches'], value['mismatches']
    assert sha(BASELINE) == sha(PROJECT_LOCK) == LOCK_SHA
    return value


def expected_ledger():
    path = CONTROL / 'EXPECTED-UIKIT3.json'
    assert sha(path) == EXPECTED_SHA
    expected = json.loads(path.read_text())
    assert expected['sourceSHA'] == SOURCE_SHA and expected['count'] == 3
    names = expected['methods']
    assert len(names) == len(set(names)) == 3
    test_path = ROOT / 'source/Packages/NotebookKit/NativeTests/iOS/EditorSDKUIKitHostIdentityTests.swift'
    assert sha(test_path) == expected['testSourceSHA256']
    declared = re.findall(r'^\s*func (test\w+)\(\)', test_path.read_text(), re.MULTILINE)
    assert declared == expected['allDeclaredMethods'] == expected['preservedAcceptedMethods'] + names
    assert len(expected['preservedAcceptedMethods']) == 2
    assert expected['historicalAcceptedResultSHA256'] == '09268129cf111b45c0a3389c8fd867aae54084a339691d08b02f8700815f6121'
    assert expected['target'] == TEST_TARGET and expected['class'] == TEST_CLASS
    return expected


def read_plan(env):
    path = CONTROL / 'STORAGE-PLAN.json'
    plan = json.loads(path.read_text())
    assert plan['workspace'] == str(ROOT / 'source')
    assert plan['project'] == 'NotebookEditorSDK' and plan['profile'] == PROFILE
    assert plan['package_key'] == PACKAGE_KEY and plan['workspace_lock_key'] == WORKSPACE_LOCK_KEY
    assert re.fullmatch(r'[0-9a-f]{24}', plan['job_key'])
    assert plan['derived'] == '/Users/m1/caches/managed/derived/' + plan['job_key']
    assert plan['sources'] == '/Users/m1/caches/managed/sources/' + plan['job_key']
    assert plan['packages'] == '/Users/m1/caches/managed/packages/' + PACKAGE_KEY
    actual = json.loads(metadata([HELPER, 'plan', *allocation()], env))
    assert actual == plan, 'Actual original managed plan must equal the root-frozen plan'
    save('STORAGE-PLAN.json', plan)
    save('PLAN-INPUT.json', {'path': str(path), 'sha256': sha(path)})
    return plan


def prerequisite(phase, attempt, accepted_status):
    folder = phase_path(phase, attempt)
    result_path = folder / 'RESULT.json'
    result = json.loads(result_path.read_text())
    assert result['sourceSHA'] == SOURCE_SHA and result['phase'] == phase
    assert result['status'] == accepted_status
    closure_path = folder / 'PHYSICAL-CLOSURE.json'
    closure = json.loads(closure_path.read_text())
    assert closure['closed'] is True and closure['rootAgentID'] == ROOT_AGENT
    assert closure['sourceSHA'] == SOURCE_SHA and closure['phase'] == phase
    assert closure['resultSHA256'] == sha(result_path)
    return result, {'result': str(result_path), 'resultSHA256': sha(result_path),
                    'physicalClosure': str(closure_path), 'closureSHA256': sha(closure_path)}


def strict_command(plan, forecast, action):
    margin = forecast['foreignMarginGiB'] + forecast['osMarginGiB']
    prefix = [HELPER, 'build', *allocation(), '--need-gib', str(forecast['ownNeedGiB']),
              '--margin-gib', str(margin), '--', '/usr/bin/xcodebuild']
    if action == 'resolve':
        return prefix + ['-resolvePackageDependencies', '-project', str(PROJECT),
                         '-scheme', 'NotebookEditorSDKNativeHost', '-configuration', 'Debug',
                         '-destination', 'generic/platform=iOS Simulator',
                         '-disableAutomaticPackageResolution', '-onlyUsePackageVersionsFromResolvedFile',
                         '-skipPackageUpdates']
    assert action == 'build'
    return prefix + ['-project', str(PROJECT), '-scheme', 'NotebookEditorSDKNativeHost',
                     '-configuration', 'Debug', '-destination', 'generic/platform=iOS Simulator',
                     'ARCHS=arm64', '-jobs', '2', '-disableAutomaticPackageResolution',
                     '-onlyUsePackageVersionsFromResolvedFile', '-skipPackageUpdates',
                     '-parallel-testing-enabled', 'NO', '-resultBundlePath', str(EV / 'Build.xcresult'),
                     'build-for-testing']


def bundle_manifest(app):
    entries = []
    for path in sorted(app.rglob('*')):
        if path.is_symlink():
            entries.append({'path': str(path.relative_to(app)), 'mode': oct(path.lstat().st_mode & 0o777),
                            'symlink': os.readlink(path)})
        elif path.is_file():
            entries.append({'path': str(path.relative_to(app)), 'mode': oct(path.stat().st_mode & 0o777),
                            'bytes': path.stat().st_size, 'sha256': sha(path)})
    assert entries
    return entries


def verify_built_host(plan, env):
    # This is the original iOS6 BFT validation, including unchanged signatures,
    # generated AppIntents, original resource bundles and unmodified descriptor.
    signatures, artifacts = [], []
    products = Path(plan['derived']) / 'Build/Products'
    built = products / 'Debug-iphonesimulator'
    app = built / 'NotebookEditorSDKNativeHost.app'
    framework = app / 'Frameworks/NotebookKit.framework'
    tests = list(app.rglob('NotebookEditorSDKNativeTests.xctest'))
    assert app.is_dir() and framework.is_dir() and len(tests) == 1
    for item in [app, framework, tests[0]]:
        command = ['/usr/bin/codesign', '--verify', '--strict', '--verbose=3', str(item)]
        completed = subprocess.run(command, env=env, capture_output=True, text=True, timeout=30)
        signatures.append({'path': str(item), 'kind': 'strict', 'exitCode': completed.returncode,
                           'stdout': completed.stdout, 'stderr': completed.stderr})
        assert completed.returncode == 0, 'Original strict signature failed'
        info = plistlib.loads((item / 'Info.plist').read_bytes())
        binary = item / info['CFBundleExecutable']
        arch = metadata(['/usr/bin/lipo', '-archs', str(binary)], env)
        assert arch == 'arm64'
        artifacts.append({'path': str(item), 'bundleID': info['CFBundleIdentifier'],
                          'executable': str(binary), 'executableSHA256': sha(binary),
                          'infoSHA256': sha(item / 'Info.plist'), 'architecture': arch})
    completed = subprocess.run(['/usr/bin/codesign', '--verify', '--deep', '--strict', '--verbose=3', str(app)],
                               env=env, capture_output=True, text=True, timeout=30)
    signatures.append({'path': str(app), 'kind': 'deep-strict', 'exitCode': completed.returncode,
                       'stdout': completed.stdout, 'stderr': completed.stderr})
    assert completed.returncode == 0
    generated = built / 'NotebookKit.appintents/Metadata.appintents'
    embedded = framework / 'Metadata.appintents'
    metadata_files = []
    for name in ['extract.actionsdata', 'extract.packagedata']:
        original, copied = generated / name, embedded / name
        assert original.is_file() and copied.is_file() and sha(original) == sha(copied)
        metadata_files.append({'name': name, 'generated': str(original), 'embedded': str(copied),
                               'sha256': sha(original), 'bytes': original.stat().st_size})
    privacy = ROOT / 'source/Packages/NotebookKit/PrivacyInfo.xcprivacy'
    assert sha(framework / 'PrivacyInfo.xcprivacy') == sha(privacy)
    bundles = []
    for name in ['NotebookKit_NotebookKit.bundle', 'SwiftMath_SwiftMath.bundle']:
        bundle = framework / name
        entries = [{'path': str(path.relative_to(bundle)), 'sha256': sha(path), 'bytes': path.stat().st_size}
                   for path in sorted(bundle.rglob('*')) if path.is_file() and not path.is_symlink()]
        assert bundle.is_dir() and entries
        bundles.append({'path': str(bundle), 'files': entries})
    script_sha = sha(ROOT / 'source/Config/notebookkit-resources.sh')
    assert script_sha == 'fa8b698d3df63e2a63b871c5634fcc79e74e87730d6f2ff70e736ff6a7042971'
    resources = {'originalScriptSHA256': script_sha, 'appIntents': metadata_files,
                 'privacySHA256': sha(privacy), 'bundles': bundles}
    descriptors = list(products.glob('*.xctestrun'))
    assert len(descriptors) == 1
    descriptor_path = descriptors[0]
    value = plistlib.loads(descriptor_path.read_bytes())
    targets = [target for config in value.get('TestConfigurations', []) for target in config.get('TestTargets', [])]
    if not targets:
        targets = [target for key, target in value.items()
                   if key != '__xctestrun_metadata__' and isinstance(target, dict) and 'TestBundlePath' in target]
    assert len(targets) == 1
    descriptor = {'path': str(descriptor_path), 'sha256': sha(descriptor_path),
                  'format': value.get('__xctestrun_metadata__'), 'targets': targets, 'modified': False}
    manifest = {'app': str(app), 'sourceSHA': SOURCE_SHA, 'files': bundle_manifest(app)}
    save('APP-BUNDLE-MANIFEST.json', manifest)
    save('SIGNATURES.json', signatures)
    save('FRAMEWORK-RESOURCES.json', resources)
    save('GENERATED-DESCRIPTOR.json', descriptor)
    return {'artifacts': artifacts, 'descriptor': descriptor, 'app': str(app),
            'appBundleManifestSHA256': sha(EV / 'APP-BUNDLE-MANIFEST.json'),
            'signatureCount': len(signatures), 'frameworkResourcesVerified': True}


def case_method(identifier):
    assert isinstance(identifier, str)
    value = identifier.removesuffix('()')
    match = re.fullmatch(r'(?:(?:NotebookEditorSDKNativeTests[./])?EditorSDKUIKitHostIdentityTests/)(test\w+)', value)
    if not match:
        raise ValueError('Unknown or foreign XCTest identity: ' + value)
    return match.group(1)


def qualify_xcresult(summary, tree, log_text, methods):
    """Fail closed on unfamiliar schema; preserve raw output for readback."""
    expected = Counter(methods)
    assert len(expected) == len(methods) == 3 and all(count == 1 for count in expected.values())
    assert summary['passedTests'] == 3 and summary['failedTests'] == summary['skippedTests'] == 0
    if 'totalTestCount' in summary:
        assert summary['totalTestCount'] == 3
    cases = []
    def walk(node):
        if isinstance(node, dict):
            if node.get('nodeType') == 'Test Case':
                identity = node.get('nodeIdentifier') or node.get('testIdentifier')
                cases.append({'identity': identity, 'method': case_method(identity), 'result': node.get('result')})
            for value in node.values():
                if isinstance(value, (list, dict)):
                    walk(value)
        elif isinstance(node, list):
            for child in node:
                walk(child)
    assert isinstance(tree, dict) and isinstance(tree.get('testNodes'), list)
    walk(tree['testNodes'])
    assert Counter(row['method'] for row in cases) == expected
    assert all(row['result'] == 'Passed' for row in cases)
    started, passed, rejected = [], [], []
    pattern = re.compile(r"Test Case '-\[(?:(\w+)\.)?(\w+) (\w+)\]' (started|passed|failed|skipped)")
    observed_lines = []
    for line in log_text.splitlines():
        match = pattern.search(line)
        if not match:
            continue
        module, case_class, method, outcome = match.groups()
        observed_lines.append(line)
        assert module in (None, TEST_TARGET) and case_class == TEST_CLASS
        if outcome == 'started':
            started.append(method)
        elif outcome == 'passed':
            passed.append(method)
        else:
            rejected.append({'method': method, 'outcome': outcome})
    assert not rejected and Counter(started) == expected and Counter(passed) == expected
    return {'exactCaseCount': 3, 'cases': cases, 'startedExactlyOnce': True,
            'passedExactlyOnce': True, 'skipped': 0, 'unexpectedCases': [],
            'testCaseLines': observed_lines}


def test_host_admission(plan, bft, bft_folder, env):
    assert bft['frameworkResourcesVerified'] and bft['signatureCount'] == 4
    app = Path(bft['app'])
    assert app == Path(plan['derived']) / 'Build/Products/Debug-iphonesimulator/NotebookEditorSDKNativeHost.app'
    manifest_path = bft_folder / 'APP-BUNDLE-MANIFEST.json'
    assert sha(manifest_path) == bft['appBundleManifestSHA256']
    manifest = json.loads(manifest_path.read_text())
    assert manifest['sourceSHA'] == SOURCE_SHA and manifest['app'] == str(app)
    assert bundle_manifest(app) == manifest['files']
    descriptor = bft['descriptor']
    descriptor_path = Path(descriptor['path'])
    assert sha(descriptor_path) == descriptor['sha256'] and descriptor['modified'] is False
    products = Path(plan['derived']) / 'Build/Products'
    assert descriptor_path.parent == products
    assert len(descriptor['targets']) == 1
    target = descriptor['targets'][0]
    def expand(value):
        assert isinstance(value, str)
        result = value.replace('__TESTROOT__', str(products)).replace('__TESTHOST__', str(app))
        assert '__' not in result
        return Path(result).resolve()
    assert expand(target['TestHostPath']) == app.resolve()
    test_bundle = expand(target['TestBundlePath'])
    assert test_bundle.is_dir() and test_bundle.is_relative_to(app.resolve())
    assert test_bundle.name == 'NotebookEditorSDKNativeTests.xctest'
    assert not target.get('IsUITestBundle', False)
    info = plistlib.loads((app / 'Info.plist').read_bytes())
    assert (app / info['CFBundleExecutable']).is_file()
    signatures = []
    for item in [app, app / 'Frameworks/NotebookKit.framework', test_bundle]:
        completed = subprocess.run(['/usr/bin/codesign', '--verify', '--strict', str(item)],
                                   env=env, capture_output=True, text=True, timeout=30)
        signatures.append({'path': str(item), 'exitCode': completed.returncode, 'stderr': completed.stderr})
        assert completed.returncode == 0
    save('HOST-ADMISSION.json', {'descriptorSHA256': sha(descriptor_path), 'descriptorModified': False,
                                'appBundleManifestSHA256': sha(manifest_path), 'signatures': signatures})
    return app, descriptor_path, manifest


def simulator_admission(env):
    ownership_path = EV / 'SIMULATOR-OWNERSHIP.json'
    owner = json.loads(ownership_path.read_text())
    assert owner['rootAgentID'] == ROOT_AGENT and owner['sourceSHA'] == SOURCE_SHA
    assert owner['workspaceRoot'] == str(ROOT) and owner['exclusiveDeviceConfirmed'] is True
    assert owner['shutdownOnExit'] is True and 0 <= time.time() - owner['observedAtEpoch'] < 180
    assert isinstance(owner['ownershipEvidence'], str) and owner['ownershipEvidence'].strip()
    assert re.fullmatch(r'[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}', owner['udid'])
    assert owner['runtime'] == 'com.apple.CoreSimulator.SimRuntime.iOS-27-0'
    devices = json.loads(metadata(['/usr/bin/xcrun', 'simctl', 'list', 'devices', '-j'], env))
    matches = [device for runtime, rows in devices['devices'].items() if runtime == owner['runtime']
               for device in rows if device['udid'] == owner['udid']]
    assert len(matches) == 1 and matches[0]['isAvailable'] is True
    selected = matches[0]
    assert selected['name'] == owner['name'] and selected['deviceTypeIdentifier'] == owner['deviceTypeIdentifier']
    assert selected['state'] in {'Booted', 'Shutdown'} and selected['state'] == owner['initialState']
    runtimes = json.loads(metadata(['/usr/bin/xcrun', 'simctl', 'list', 'runtimes', '-j'], env))
    actual_runtime = [entry for entry in runtimes['runtimes'] if entry['identifier'] == owner['runtime']]
    assert len(actual_runtime) == 1 and actual_runtime[0]['isAvailable'] is True
    save('DEVICE-ADMISSION.json', {'ownershipInputSHA256': sha(ownership_path), 'owner': owner,
                                  'actualDevice': selected, 'actualRuntime': actual_runtime[0],
                                  'createdDevice': False, 'oldC525AuthorityInherited': False})
    return owner


def execute_test(plan, bft, bft_folder, expected, env):
    app, descriptor_path, manifest = test_host_admission(plan, bft, bft_folder, env)
    owner = simulator_admission(env)
    simulator = owner['udid']
    result = {'status': 'NOT_RUN', 'executedCases': 0, 'simulator': simulator}
    try:
        if owner['initialState'] == 'Shutdown':
            code, _ = run_owned(['/usr/bin/xcrun', 'simctl', 'boot', simulator],
                                ROOT, env, 60, phase='boot')
            assert code == 0
        code, _ = run_owned(['/usr/bin/xcrun', 'simctl', 'bootstatus', simulator, '-b'],
                            ROOT, env, 180, phase='bootstatus')
        assert code == 0
        command = ['/usr/bin/xcodebuild', 'test-without-building', '-xctestrun', str(descriptor_path),
                   '-destination', 'platform=iOS Simulator,id=' + simulator,
                   '-destination-timeout', '60', '-parallel-testing-enabled', 'NO',
                   '-maximum-concurrent-test-simulator-destinations', '1',
                   '-resultBundlePath', str(EV / 'Tests.xcresult')]
        command += ['-only-testing:%s/%s/%s' % (TEST_TARGET, TEST_CLASS, name) for name in expected['methods']]
        save('TEST-COMMAND.json', {'sourceSHA': SOURCE_SHA, 'command': command, 'exactInvocations': expected['invocations'],
                                   'expectedTests': 3, 'actualSceneGate': 'Original unchanged UIKit fixture assertions'})
        code, closure = run_owned(command, ROOT / 'source', env, 360, phase='test')
        result.update(exitCode=code, ownTestPhaseClosure=closure)
        for kind in ['summary', 'tests']:
            command = ['/usr/bin/xcrun', 'xcresulttool', 'get', 'test-results', kind, '--path', str(EV / 'Tests.xcresult')]
            extract_code, _ = run_owned(command, ROOT, env, 60, phase='extract-' + kind)
            result['extract-' + kind + '-exit'] = extract_code
            raw = (EV / ('extract-' + kind + '.log')).read_bytes()
            (EV / ('XCRESULT-' + kind + '.json')).write_bytes(raw)
        text = (EV / 'test.log').read_text(errors='replace')
        result['executedCases'] = len(re.findall(r"Test Case '-\[.*?\]' started", text))
        if result['executedCases'] == 0:
            result['status'] = 'NOT_RUN'
        else:
            result['status'] = 'NATIVE_RESULT_REQUIRES_READBACK'
        if code == 0 and result['extract-summary-exit'] == result['extract-tests-exit'] == 0:
            summary = json.loads((EV / 'XCRESULT-summary.json').read_text())
            tree = json.loads((EV / 'XCRESULT-tests.json').read_text())
            qualification = qualify_xcresult(summary, tree, text, expected['methods'])
            save('EXACT3-QUALIFICATION.json', qualification)
            result.update(status='NATIVE3_PASS_AWAITING_ROOT_PHYSICAL_CLOSURE', qualification=qualification)
        elif result['executedCases'] > 0:
            result['status'] = 'FAIL'
    finally:
        # Preserve actual partial/zero case execution even if XCTest or shutdown
        # times out. A failed observer/launch never becomes a completed test.
        if (EV / 'test.log').is_file():
            lines = (EV / 'test.log').read_text(errors='replace')
            result['executedCases'] = len(re.findall(r"Test Case '-\[.*?\]' started", lines))
            result['testLogSHA256'] = sha(EV / 'test.log')
            if result['status'] == 'NOT_RUN' and result['executedCases']:
                result['status'] = 'PARTIAL_OR_UNQUALIFIED_EXECUTION'
        save('TEST-OBSERVATION-PRE-CLOSURE.json', result)
        try:
            code, closure = run_owned(['/usr/bin/xcrun', 'simctl', 'shutdown', simulator],
                                      ROOT, env, 60, phase='shutdown')
            result['shutdownExitCode'] = code
            result['shutdownPhaseClosure'] = closure
            assert code == 0, 'Root must resolve incomplete owned simulator shutdown'
        finally:
            save('TEST-OBSERVATION.json', result)
        assert sha(descriptor_path) == bft['descriptor']['sha256']
        assert bundle_manifest(app) == manifest['files']
    return result


def main():
    global PHASE, EV, MANIFEST
    parser = argparse.ArgumentParser()
    parser.add_argument('phase', choices=['resolve', 'build', 'test'])
    parser.add_argument('--attempt', type=int, default=1)
    parser.add_argument('--resolver-attempt', type=int, default=1)
    parser.add_argument('--build-attempt', type=int, default=1)
    args = parser.parse_args()
    PHASE = args.phase
    EV = phase_path(PHASE, args.attempt)
    assert Path(__file__).resolve() == CONTROL / 'run_uikit3.py'
    assert EV.is_dir() and not (EV / 'RESULT.json').exists(), 'Root must stage a distinct immutable attempt'
    lock = (ROOT / 'native-operation.lock').open('a')
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    result = {'schema': 1, 'sourceSHA': SOURCE_SHA, 'providerSHA': PROVIDER_SHA, 'phase': PHASE,
              'attempt': args.attempt, 'startedAt': utc(), 'status': 'FAILED',
              'oldSixAcceptanceClaim': False, 'globalPhysicalClosure': 'NOT_CLAIMED; root postflight required'}
    env = original_environment()
    plan = pins = None
    def interrupted(number, frame):
        raise InterruptedError('Owned UIKit3 phase interrupted: ' + str(number))
    previous = {sig: signal.signal(sig, interrupted) for sig in (signal.SIGTERM, signal.SIGINT)}
    try:
        assert os.getuid() == 501 and metadata(['/bin/launchctl', 'managername'], env) == 'Aqua'
        assert metadata(['/bin/launchctl', 'manageruid'], env) == '501'
        result['hostname'] = metadata(['/bin/hostname'], env)
        result['runnerIdentity'] = process_identity(os.getpid())
        result['xcode'] = metadata(['/usr/bin/xcodebuild', '-version'], env)
        assert result['xcode'] == 'Xcode 27.0\nBuild version 27A266a'
        contract = json.loads((CONTROL / 'CONTRACT.json').read_text())
        assert contract['runnerSHA256'] == sha(__file__) and contract['sourceSHA'] == SOURCE_SHA
        assert sha(ROOT / 'SOURCE-MANIFEST-RICH3.json') == MANIFEST_SHA
        MANIFEST = json.loads((ROOT / 'SOURCE-MANIFEST-RICH3.json').read_text())
        assert MANIFEST['notebookSHA'] == SOURCE_SHA and MANIFEST['providerSHA'] == PROVIDER_SHA
        assert len(MANIFEST['files']) == len({entry['path'] for entry in MANIFEST['files']}) == 435
        save('SOURCE-BEFORE.json', verify_source())
        expected = expected_ledger()
        save('EXPECTED-TESTS.json', expected)
        rows = json.loads(BASELINE.read_text())['pins']
        pins = {row['identity']: row for row in rows}
        assert len(rows) == len(pins) == 4
        save('ORIGINAL-PINS.json', {'lockSHA256': LOCK_SHA, 'pins': rows})
        plan = read_plan(env)
        save('CACHE-BEFORE.json', cache_snapshot(plan, pins, env))
        save('CHECKOUTS-BEFORE.json', checkout_snapshot(plan, pins, env, PHASE != 'resolve'))
        save('ORIGINAL-HELPER.json', {'path': HELPER, 'sha256': sha(HELPER),
                                      'implementationSHA256': sha('/Users/m1/.local/share/mac-storage/mac_storage.py')})
        if PHASE in {'build', 'test'}:
            admission, receipt = prerequisite('resolve', args.resolver_attempt, 'PASS_STRICT_GRAPH')
            assert admission['plan'] == plan
            save('RESOLVER-ADMISSION.json', receipt)
        bft = None
        if PHASE == 'test':
            bft, receipt = prerequisite('build', args.build_attempt, 'PASS_BFT_SIGNATURES_RESOURCES')
            assert bft['plan'] == plan
            save('BFT-ADMISSION.json', receipt)
        forecast = json.loads((EV / 'PHASE-FORECAST.json').read_text())
        assert forecast['hostname'] == result['hostname']
        save('RESOURCE-ADMISSION.json', capacity(forecast, env))
        result['plan'] = plan
        if PHASE in {'resolve', 'build'}:
            command = strict_command(plan, forecast, PHASE)
            result['command'] = command
            save('RUN.json', {'sourceSHA': SOURCE_SHA, 'phase': PHASE, 'command': command,
                              'runnerPID': os.getpid(), 'nativeTestsRun': False, 'startedAt': utc()})
            code, closure = run_owned(command, ROOT / 'source', env, 240 if PHASE == 'resolve' else 900, phase=PHASE)
            result.update(exitCode=code, ownedPhaseClosure=closure)
            assert code == 0
            if PHASE == 'build':
                result.update(verify_built_host(plan, env))
                result['status'] = 'PASS_BFT_SIGNATURES_RESOURCES'
            else:
                result['status'] = 'PASS_STRICT_GRAPH'
        else:
            result.update(execute_test(plan, bft, phase_path('build', args.build_attempt), expected, env))
    except BaseException as error:
        result['error'] = repr(error)
        result['status'] = 'FAILED'
        if PHASE == 'test':
            for name in ['TEST-OBSERVATION.json', 'TEST-OBSERVATION-PRE-CLOSURE.json']:
                path = EV / name
                if path.is_file():
                    result['nativeObservation'] = json.loads(path.read_text())
                    result['executedCases'] = result['nativeObservation']['executedCases']
                    result['testStatus'] = result['nativeObservation']['status']
                    break
            else:
                result['testStatus'] = 'NOT_RUN'
                result['executedCases'] = 0
        (EV / 'EXCEPTION.txt').write_text(traceback.format_exc())
    finally:
        try:
            if MANIFEST is not None:
                save('SOURCE-AFTER.json', verify_source())
            if plan is not None and pins is not None:
                save('CHECKOUTS-AFTER.json', checkout_snapshot(plan, pins, env, True))
                save('CACHE-AFTER.json', cache_snapshot(plan, pins, env))
                assert json.loads((CONTROL / 'STORAGE-PLAN.json').read_text()) == plan
            result['inputsUnchanged'] = MANIFEST is not None and plan is not None and pins is not None
        except BaseException as error:
            result['postflightError'] = repr(error)
            result['status'] = 'FAILED'
        result['endedAt'] = utc()
        save('RESULT.json', result)
        print(json.dumps(result), flush=True)
        for sig, handler in previous.items():
            signal.signal(sig, handler)
        lock.close()
    return 0 if result['status'] in {'PASS_STRICT_GRAPH', 'PASS_BFT_SIGNATURES_RESOURCES',
                                    'NATIVE3_PASS_AWAITING_ROOT_PHYSICAL_CLOSURE'} else 1


if __name__ == '__main__':
    sys.exit(main())
