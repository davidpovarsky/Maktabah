#!/usr/bin/env python3
"""Original Sefaria installer + ZIP22787, private files and loopback transport.

The product installer is compiled byte-for-byte with only read-only Task getters
appended. One observational HTTP decode event and one bounded update-actor hold
make cancellation at its existing final await reproducible; neither supplies a
response or changes original validation/publication logic. App Group entry points
fail immediately. Original managed admission, lock, lease and child custody apply.
"""
import argparse, base64, fcntl, hashlib, http.server, io, json, os, re, signal
import subprocess, sys, threading, time, traceback, types, urllib.parse, zipfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--repo', required=True)
parser.add_argument('--revision', required=True)
parser.add_argument('--out', required=True)
parser.add_argument('--case', action='append')
args = parser.parse_args()
repo = Path(args.repo).resolve()
out = Path(args.out).resolve()
tests = repo / 'Tests/HQ/sefaria-install-cancellation'
swift = '/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'
zip_donor = Path('/Users/m1/caches/managed/sources/af69cd0419580b35679e570b/checkouts/ZIPFoundation')
zip_revision = '22787ffb59de99e5dc1fbfe80b19c97a904ad48d'
sys.path.insert(0, '/Users/m1/.local/share/mac-storage')
import mac_storage as storage

def sha(data): return hashlib.sha256(data).hexdigest()
def write_json(path, data): path.write_text(json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + '\n')
def git(*argv, cwd=repo):
    return subprocess.check_output(['git', *argv], cwd=cwd, env={**os.environ, 'GIT_NO_LAZY_FETCH': '1'})

assert git('rev-parse', args.revision).decode().strip() == args.revision
assert git('rev-parse', 'HEAD').decode().strip() == args.revision
assert not git('diff', '--name-only', '--', 'Source')
assert not out.exists(), 'immutable prior attempt must not be overwritten'
plan = storage.plan(types.SimpleNamespace(workspace=str(repo), project='Maktabah / Otzaria',
    profile='core-sefaria-cancellation-' + out.name, dependency_file=[]))
lock = (storage.STATE / 'locks' / plan['workspace_lock_key']).open('a')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
peers = storage.leases()
own, margin = 512 * 1024**2, 4 * 1024**3
before = storage.free()
peer_growth = sum(max(0, int(x.get('estimate_incremental_bytes', 0))) for x in peers)
ps = subprocess.check_output(['/bin/ps', '-axo', 'pid,ppid,comm'], text=True)
native = [x for x in ps.splitlines() if x.split() and Path(x.split()[-1]).name in
          ['xcodebuild', 'swiftc', 'swift-frontend', 'clang', 'clang++']]
vm = subprocess.check_output(['/usr/bin/vm_stat'], text=True)
page = int(re.search(r'page size of (\d+) bytes', vm).group(1))
pages = {k: int(v) for k, v in re.findall(r'^(.+?):\s+(\d+)\.', vm, re.M)}
ram = sum(pages.get(k, 0) for k in ['Pages free', 'Pages inactive', 'Pages speculative']) * page
admission = {'time': storage.utc(), 'free_bytes': before, 'required_bytes': own + margin + peer_growth,
    'own_growth_bytes': own, 'OS_margin_bytes': margin, 'peers': peers, 'peer_growth_bytes': peer_growth,
    'reclaimable_RAM_bytes': ram, 'required_RAM_bytes': 1024**3, 'native_processes': native,
    'manager_sha256': sha(Path(storage.__file__).read_bytes()), 'plan': plan}
assert admission['manager_sha256'] == '612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9'
if before < admission['required_bytes'] or ram < 1024**3 or native:
    print(json.dumps({'status': 'HELD_BEFORE_NATIVE', **admission}), flush=True)
    lock.close(); sys.exit(75)
out.mkdir(parents=True)
write_json(out / 'ADMISSION.json', admission)
(out / 'PROCESSES.txt').write_text(ps)
(out / 'VM-STAT.txt').write_text(vm)
lease_path = storage.STATE / 'leases' / (plan['job_key'] + '.json')
assert not lease_path.exists()
lease = {**plan, 'state': 'running', 'pid': os.getpid(), 'started': storage.utc(),
    'estimate_incremental_bytes': own, 'owner': 'agent-b29c2b753ef0482c98d6d982a51a0b32',
    'run': 'chat-5a0d81d1cb9b451da1f37a328f99dfcb',
    'conversation': 'conv-9227dcfc3ed74da0baa2c7a3511287d1', 'evidence': str(out)}
storage.atomic(lease_path, lease)
print(json.dumps({'status': 'ADMITTED', 'lease': plan['job_key'], 'out': str(out)}), flush=True)
result = {'status': 'PREPARING', 'source_revision': args.revision,
    'full_app_ui': 'NOT_RUN', 'production_endpoint': 'NOT_RUN', 'app_group_migration': 'NOT_RUN',
    'zip_revision': zip_revision, 'compile': 'NOT_RUN', 'runtime': 'NOT_RUN'}
child = None
commands = []
started = time.time()

def members(pgid):
    query = subprocess.run(['/bin/ps', '-axo', 'pid=,pgid=,stat='], capture_output=True, text=True)
    if query.returncode: return None
    return [line for line in query.stdout.splitlines()
            if len(line.split()) >= 3 and int(line.split()[1]) == pgid and not line.split()[2].startswith('Z')]

def close_group(proc):
    for sig in [signal.SIGTERM, signal.SIGKILL]:
        if members(proc.pid) == []: break
        try: os.killpg(proc.pid, sig)
        except ProcessLookupError: pass
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline and members(proc.pid) != []: time.sleep(.05)
    # Unknown liveness or surviving writers retain the original live lease + flock.
    while members(proc.pid) != []:
        lease.update(state='running', pid=os.getpid(), child_pid=proc.pid,
            hold_reason='owned process group not yet confirmed absent')
        storage.atomic(lease_path, lease)
        time.sleep(1)
    proc.wait()

def run(argv, label, env=None, timeout=75):
    global child
    previous, pending = {}, []
    for sig in [signal.SIGINT, signal.SIGTERM]:
        previous[sig] = signal.getsignal(sig)
        signal.signal(sig, lambda signum, frame: pending.append(signum))
    log = out / (label + '.log')
    begin = time.time()
    try:
        with log.open('wb') as stream:
            child = subprocess.Popen(argv, cwd=out, stdout=stream, stderr=subprocess.STDOUT,
                env=env, start_new_session=True)
            lease['child_pid'] = child.pid
            storage.atomic(lease_path, lease)
            for sig, handler in previous.items(): signal.signal(sig, handler)
            if pending: raise KeyboardInterrupt('cancelled during child ownership registration')
            code = child.wait(timeout=timeout)
        if members(child.pid) != []: close_group(child)
    except BaseException:
        if child is not None: close_group(child)
        raise
    finally:
        for sig, handler in previous.items(): signal.signal(sig, handler)
        if child is not None and members(child.pid) == []:
            lease['child_pid'] = None
            storage.atomic(lease_path, lease)
            child = None
    commands.append({'argv': argv, 'exit_code': code, 'seconds': time.time() - begin,
        'log': log.name, 'log_sha256': sha(log.read_bytes())})
    write_json(out / 'COMMANDS.json', commands)
    return code

def make_zip(entries):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, 'w', zipfile.ZIP_STORED) as archive:
        for name, content in entries.items():
            info = zipfile.ZipInfo(name, (2000, 1, 1, 0, 0, 0))
            info.external_attr = 0o100644 << 16
            archive.writestr(info, content)
    return stream.getvalue()

try:
    original = out / 'original-source'; original.mkdir()
    compiled = out / 'compiled'; compiled.mkdir()
    modules = out / 'modules'; modules.mkdir()
    module_cache = out / 'module-cache'; module_cache.mkdir()
    bindings, sources = [], {}
    def source(path):
        if path in sources: return sources[path]
        raw = git('show', args.revision + ':' + path)
        dest = original / path; dest.parent.mkdir(parents=True, exist_ok=True); dest.write_bytes(raw)
        bindings.append({'path': path, 'source_revision': args.revision, 'bytes': len(raw), 'sha256': sha(raw),
            'git_blob': git('rev-parse', args.revision + ':' + path).decode().strip(),
            'capture': str(dest.relative_to(out)), 'kind': 'complete original source'})
        sources[path] = raw.decode()
        return sources[path]
    whole = ['Downloads/SefariaPackageManager.swift', 'Downloads/SefariaPackagePolicy.swift',
        'Downloads/SefariaBundleDownloadService.swift', 'Downloads/SefariaUpdateManager.swift',
        'Network/SefariaHTTPClient.swift', 'Network/SefariaNetworkConfiguration.swift',
        'Offline/SefariaOfflinePaths.swift', 'Offline/SefariaArchiveValidator.swift']
    for relative in whole:
        path = 'Source/Sefaria/' + relative
        text = source(path)
        if relative.endswith('SefariaPackageManager.swift'):
            text += (tests / 'ManagerObservation.swift').read_text()
        elif relative.endswith('SefariaUpdateManager.swift'):
            text += (tests / 'UpdateObservation.swift').read_text()
        elif relative.endswith('SefariaHTTPClient.swift'):
            old = 'do { return try decoder.decode(type, from: data) }'
            new = 'do { let value = try decoder.decode(type, from: data); HQEvents.decoded(request.url); return value }'
            assert text.count(old) == 1
            text = text.replace(old, new)
            write_json(out / 'HTTP-OBSERVATION.json', {'original': old, 'fixture_observation': new,
                'purpose': 'record successful original decode before update actor resumes; no response/return/error substitution'})
        (compiled / Path(relative).name).write_text(text)
    models = source('Source/Sefaria/Offline/SefariaExportModels.swift').splitlines(keepends=True)
    assert models[145].startswith('struct SefariaOfflineMetadataDTO:')
    (compiled / 'SefariaExportContractAndState.swift').write_text(''.join(models[:144]))
    protocols = source('Source/LibraryBackend/LibraryBackendProtocols.swift').splitlines(keepends=True)
    errors = source('Source/LibraryBackend/LibraryBackendModels.swift').splitlines(keepends=True)
    assert protocols[122].startswith('protocol OfflineLibraryProviding:')
    assert protocols[200].startswith('struct OfflinePackage:')
    assert errors[888].startswith('enum LibraryBackendError:')
    (compiled / 'OriginalOfflineContracts.swift').write_text('import Foundation\n' +
        ''.join(protocols[122:145]) + ''.join(protocols[200:240]) + ''.join(errors[888:926]))
    write_json(out / 'EXCERPTS.json', [
        {'path': 'Source/Sefaria/Offline/SefariaExportModels.swift', 'lines': [1, 144]},
        {'path': 'Source/LibraryBackend/LibraryBackendProtocols.swift', 'lines': [123, 145]},
        {'path': 'Source/LibraryBackend/LibraryBackendProtocols.swift', 'lines': [201, 240]},
        {'path': 'Source/LibraryBackend/LibraryBackendModels.swift', 'lines': [889, 926]}])
    background = source('Source/ChavrusaText/SystemIntegration/Background/Core/BackgroundSharedStorage.swift')
    background_path = original / 'Source/ChavrusaText/SystemIntegration/Background/Core/BackgroundSharedStorage.swift'
    for name in ['Boundary.swift', 'CancellationControls.swift']:
        (compiled / name).write_bytes((tests / name).read_bytes())
    for path in sorted(tests.iterdir()):
        if path.is_file():
            raw = path.read_bytes()
            copy = out / 'harness' / path.name; copy.parent.mkdir(exist_ok=True); copy.write_bytes(raw)
            bindings.append({'path': str(path.relative_to(repo)), 'kind': 'authored control harness',
                'bytes': len(raw), 'sha256': sha(raw), 'capture': str(copy.relative_to(out))})
    resolved = json.loads(source('Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'))
    assert next(p for p in resolved['pins'] if p['identity'] == 'zipfoundation')['state']['revision'] == zip_revision
    zip_files = git('ls-tree', '-r', '--name-only', zip_revision, '--', 'Sources', 'Package.swift', 'LICENSE', cwd=zip_donor).decode().splitlines()
    zip_root = original / 'ZIPFoundation-22787'
    for relative in zip_files:
        raw = git('show', zip_revision + ':' + relative, cwd=zip_donor)
        dest = zip_root / relative; dest.parent.mkdir(parents=True, exist_ok=True); dest.write_bytes(raw)
        bindings.append({'path': relative, 'kind': 'original pinned ZIPFoundation dependency', 'revision': zip_revision,
            'bytes': len(raw), 'sha256': sha(raw), 'git_blob': git('rev-parse', zip_revision + ':' + relative, cwd=zip_donor).decode().strip(),
            'capture': str(dest.relative_to(out))})
    write_json(out / 'SOURCE-BINDINGS.json', bindings)
    write_json(out / 'COMPILED-INPUTS.json', [{'path': str(p.relative_to(out)), 'bytes': p.stat().st_size,
        'sha256': sha(p.read_bytes())} for p in sorted(compiled.glob('*.swift'))])
    strict = ['-swift-version', '6', '-strict-concurrency=complete', '-warnings-as-errors']
    common = ['-module-cache-path', str(module_cache)]
    code = run([swift, '-swift-version', '5', '-parse-as-library', '-emit-library', '-emit-module',
        '-module-name', 'ZIPFoundation', '-emit-module-path', str(modules / 'ZIPFoundation.swiftmodule'),
        *common, *map(str, sorted((zip_root / 'Sources/ZIPFoundation').glob('*.swift'))),
        '-o', str(modules / 'libZIPFoundation.dylib')], 'compile-zip')
    if code: raise RuntimeError('original ZIPFoundation compile failed')
    code = run([swift, *strict, '-parse-as-library', '-emit-library', '-emit-module',
        '-module-name', 'MaktabahBackgroundCore', '-emit-module-path', str(modules / 'MaktabahBackgroundCore.swiftmodule'),
        *common, str(background_path), '-o', str(modules / 'libMaktabahBackgroundCore.dylib')], 'compile-background')
    if code: raise RuntimeError('original BackgroundSharedStorage compile failed')
    executable = out / 'CancellationControls'
    code = run([swift, *strict, '-parse-as-library', *common, '-I', str(modules), '-L', str(modules),
        '-lZIPFoundation', '-lMaktabahBackgroundCore', '-Xlinker', '-rpath', '-Xlinker', str(modules),
        *map(str, sorted(compiled.glob('*.swift'))), '-o', str(executable)], 'compile-controls')
    if code: raise RuntimeError('original installer/control compile failed')
    result['compile'] = 'PASS'
    result['executable_sha256'] = sha(executable.read_bytes())
    fixtures = out / 'fixtures'; fixtures.mkdir()
    book_bytes = {}
    for version, title in [('old', 'ExistingWork'), ('new', 'ExistingWork'), ('new', 'NewWork')]:
        raw = make_zip({title + '_index.json': json.dumps({'title': title, 'fixture': version}).encode()})
        book_bytes[(version, title)] = raw
        (fixtures / (version + '-' + title + '.zip')).write_bytes(raw)
    selected = args.case or [prefix + '-' + kind for prefix in ['normal', 'precancel', 'waiting']
        for kind in ['package', 'work', 'update']] + ['snapshot-package', 'snapshot-work',
        'successor-work', 'latecancel-package', 'latecancel-work']
    case_results = []
    for name in selected:
        scenario, kind = name.split('-')
        case = out / 'cases' / name; case.mkdir(parents=True)
        events = case / 'events'; events.mkdir()
        requests, request_lock = [], threading.Lock()
        count = {'all': 0, 'makeBundle': 0}
        def mark(event): (events / event).write_text(str(time.time()))
        def wait(event):
            deadline = time.monotonic() + 9
            while not (events / event).exists():
                if time.monotonic() >= deadline: raise TimeoutError(event)
                time.sleep(.001)
        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a): pass
            def do_POST(self): self.do_GET()
            def do_GET(self):
                try:
                    target = urllib.parse.urlparse(self.path)
                    body = self.rfile.read(int(self.headers.get('Content-Length', '0')))
                    with request_lock:
                        count['all'] += 1
                        ordinal = count['all']
                        if target.path == '/makeBundle': count['makeBundle'] += 1
                        bundle_ordinal = count['makeBundle']
                        requests.append({'path': self.path, 'method': self.command, 'body': body.decode(), 'time': time.time()})
                        write_json(case / 'HTTP-REQUESTS.json', requests)
                    if ordinal == 1 and scenario in ['waiting', 'successor', 'latecancel']:
                        mark('first-request-held'); wait('release-first-request')
                    if target.path.endswith('/last_updated.json') and scenario == 'snapshot':
                        mark('snapshot-request-held'); wait('release-snapshot-response')
                    if target.path == '/makeBundle' and bundle_ordinal == 2 and scenario == 'successor':
                        mark('successor-request-held'); wait('release-successor-request')
                    title = 'ExistingWork' if kind == 'update' else 'NewWork'
                    payload = make_zip({title + '.zip': book_bytes[('new', title)]})
                    if target.path.endswith('/packages.json'):
                        value = [{'en': 'FixturePackage', 'he': 'בדיקה', 'parent': None, 'size': len(payload),
                            'indexes': [title], 'color': None}]
                    elif target.path.endswith('/last_updated.json'):
                        value = {'schema_version': '7', 'titles': {'ExistingWork': 'new', 'NewWork': 'new'}}
                    elif target.path == '/packageData':
                        assert urllib.parse.parse_qs(target.query) == {'package': ['FixturePackage'], 'schema_version': ['7']}
                        value = ['/fixture-bundle.zip']
                    elif target.path == '/makeBundle':
                        assert urllib.parse.parse_qs(target.query) == {'schema_version': ['7']}
                        assert self.command == 'POST' and json.loads(body) == {'books': [title]}
                        value = {'bundleArray': ['/fixture-bundle.zip'], 'downloadSize': len(payload)}
                    elif target.path == '/fixture-bundle.zip': value = None
                    else: raise AssertionError('unexpected original route: ' + self.path)
                    raw = payload if value is None else json.dumps(value).encode()
                    self.send_response(200)
                    self.send_header('Content-Type', 'application/zip' if value is None else 'application/json')
                    self.send_header('Content-Length', str(len(raw)))
                    self.end_headers(); self.wfile.write(raw)
                except (BrokenPipeError, ConnectionResetError): pass
                except BaseException:
                    (case / ('HTTP-ERROR-' + str(time.time_ns()) + '.txt')).write_text(traceback.format_exc())
        server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        server.daemon_threads = True
        thread = threading.Thread(target=server.serve_forever, daemon=True); thread.start()
        try:
            code = run([str(executable), name, str(case / 'store'), str(fixtures), str(server.server_port)],
                'case-' + name, env={**os.environ, 'HQ_EVENTS': str(events)}, timeout=25)
        finally:
            server.shutdown(); server.server_close(); thread.join(timeout=2)
        receipt = events / 'RESULT.json'
        data = json.loads(receipt.read_bytes()) if receipt.exists() else {'status': 'ERROR', 'checks': []}
        if scenario == 'precancel':
            data['checks'].append({'name': 'pre-cancelled invocation emits no HTTP requests',
                'status': 'PASS' if not requests else 'FAIL'})
            if requests: data['status'] = 'FAIL'
        errors = list(case.glob('HTTP-ERROR-*'))
        data['checks'].append({'name': 'original HTTP route/query/body accepted by fixture contract',
            'status': 'PASS' if not errors else 'FAIL'})
        if errors: data['status'] = 'FAIL'
        data.update(name=name, exit_code=code, http_requests=len(requests),
            swift_receipt_sha256=sha(receipt.read_bytes()) if receipt.exists() else None)
        write_json(case / 'ACCEPTANCE.json', data)
        case_results.append(data)
        print(json.dumps({'name': name, 'status': data['status'], 'checks': len(data['checks']),
            'first_outcome': data.get('first_outcome')}), flush=True)
    result.update(runtime='EXECUTED', cases=case_results,
        accepted=sum(x['status'] == 'PASS' for x in case_results), selected=len(selected),
        assertions=sum(len(x['checks']) for x in case_results),
        source_bindings_sha256=sha((out / 'SOURCE-BINDINGS.json').read_bytes()))
    result['status'] = 'PASS' if result['accepted'] == result['selected'] else 'FAIL'
except BaseException as error:
    result.update(status='ERROR', error=str(error), traceback=traceback.format_exc())
    if child is not None: close_group(child)
finally:
    result.update(seconds=time.time() - started, commands=commands, finished=storage.utc())
    write_json(out / 'RESULT.json', result)
    lease.update(state='finished', child_pid=None, estimate_incremental_bytes=0,
        finished=storage.utc(), after_bytes=storage.free(), result_sha256=sha((out / 'RESULT.json').read_bytes()))
    storage.atomic(lease_path, lease)
    write_json(out / 'LEASE-CLOSED.json', lease)
    lock.close()
    print(json.dumps({k: result.get(k) for k in ['status', 'compile', 'runtime', 'selected', 'accepted', 'assertions', 'error']}), flush=True)
sys.exit(0 if result['status'] == 'PASS' else 1)
