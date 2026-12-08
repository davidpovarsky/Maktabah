#!/usr/bin/env python3
"""Execute byte-exact original bulk caller and navigation completion.

Explicit model/provider/compiler-resource ports are listed in Boundary.swift.
Original managed admission, lock, lease and owned child closure are retained.
No source installer/provider implementation, UI renderer or native app is replaced.
"""
import argparse, base64, fcntl, hashlib, http.server, io, json, os, re, signal
import subprocess, sys, threading, time, traceback, types, urllib.parse, zipfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--repo', required=True)
parser.add_argument('--revision', required=True)
parser.add_argument('--out', required=True)
parser.add_argument('--case', action='append')
parser.add_argument('--agent-id', required=True)
parser.add_argument('--run-id', required=True)
parser.add_argument('--conversation-id', required=True)
args = parser.parse_args()
repo = Path(args.repo).resolve()
out = Path(args.out).resolve()
tests = repo / 'Tests/HQ/bulk-download-cancellation'
swift = '/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'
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
    profile='core-bulk-caller-' + out.name, dependency_file=[]))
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
# Current dual-Mac routing admits independent compiles from measured disk/RAM.
# Native peers remain observed above and their leased growth remains budgeted.
if before < admission['required_bytes'] or ram < 1024**3:
    print(json.dumps({'status': 'HELD_BEFORE_NATIVE', **admission}), flush=True)
    lock.close(); sys.exit(75)
out.mkdir(parents=True)
write_json(out / 'ADMISSION.json', admission)
(out / 'PROCESSES.txt').write_text(ps)
(out / 'VM-STAT.txt').write_text(vm)
lease_path = storage.STATE / 'leases' / (plan['job_key'] + '.json')
assert not lease_path.exists()
lease = {**plan, 'state': 'running', 'pid': os.getpid(), 'started': storage.utc(),
    'estimate_incremental_bytes': own, 'owner': args.agent_id,
    'run': args.run_id,
    'conversation': args.conversation_id, 'evidence': str(out)}
storage.atomic(lease_path, lease)
print(json.dumps({'status': 'ADMITTED', 'lease': plan['job_key'], 'out': str(out)}), flush=True)
result = {'status': 'PREPARING', 'source_revision': args.revision,
    'full_app_ui': 'NOT_RUN', 'production_endpoint': 'NOT_RUN', 'app_group_migration': 'NOT_RUN',
    'installer_rerun': 'NOT_RUN', 'cancelBulkDownload_notification': 'NOT_RUN',
    'compile': 'NOT_RUN', 'runtime': 'NOT_RUN'}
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

source_paths = [
    'Source/Features/Library/ViewModel/Extensions/BulkActionLibrary.swift',
    'Source/Features/Library/ViewModel/LibraryViewModel.swift',
    'Source/Core/ViewModels/Base/ViewModelBase.swift',
    'Source/LibraryBackend/LibraryBackendProtocols.swift',
    'Source/LibraryBackend/LibraryBackendModels.swift',
    'Source/LibraryBackend/BackendCoordinator.swift',
    'Source/UI/iOS/Managers/iOSNavigationManager.swift',
    'Source/UI/iOS/Views/iOSMainView.swift',
    'Source/UI/macOS/Modal+Overlay/ProgressBooksDownload.swift',
    'Source/Otzaria/Compatibility/OtzariaLibraryPolicy.swift',
    'Source/Otzaria/Compatibility/OtzariaBackendActivation.swift',
    'Source/Features/Library/Models/Library.xcstrings',
]
case_names = [
    'provider-url-cancellation', 'caller-url-cancellation', 'bridged-url-cancellation',
    'structured-cancellation', 'offline-error', 'foreign-domain-same-code',
    'corrupt-library', 'success', 'success-after-caller-cancellation',
    'error-after-caller-cancellation',
]
try:
    source, bindings, extracts = {}, [], []
    capture = out / 'source-capture'
    capture.mkdir()
    for path in source_paths:
        data = git('show', args.revision + ':' + path)
        target = capture / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        physical = repo / path
        if physical.exists(): assert physical.read_bytes() == data, path
        source[path] = data.decode('utf-8')
        bindings.append({'path': path, 'revision': args.revision,
            'bytes': len(data), 'sha256': sha(data),
            'git_blob': git('rev-parse', args.revision + ':' + path).decode().strip()})

    def span(path, start, stop=None, balanced=False):
        text = source[path]
        assert text.count(start) == 1, (path, start)
        begin = text.index(start)
        if balanced:
            brace = text.index('{', begin)
            depth = 1; end = brace + 1
            while depth:
                if text[end] == '{': depth += 1
                if text[end] == '}': depth -= 1
                end += 1
        else:
            assert stop is not None
            end = text.index(stop, begin)
        selected = text[begin:end]
        extracts.append({'source_path': path, 'source_sha256': sha(text.encode()),
            'start_line': text[:begin].count('\n') + 1,
            'end_line': text[:end].count('\n') + 1,
            'start_byte': len(text[:begin].encode()), 'end_byte': len(text[:end].encode()),
            'extract_bytes': len(selected.encode()), 'extract_sha256': sha(selected.encode()),
            'start_marker': start, 'stop_marker': stop, 'balanced_declaration': balanced})
        return selected

    bulk = span(source_paths[0], '    func startBulkDownload(', '\n    private func runBulkDownload(')
    navigation = span(source_paths[6], '    private func handleBulkIntegration(', '\n    private func handleSingleIntegration(')
    alert = span(source_paths[6], '    struct AlertMessage:', balanced=True)
    progress = span(source_paths[8], '@Observable\n@MainActor\nfinal class BundleArchiveDownloadProgressState:',
        '    static func makeConfirmation(')
    protocol = span(source_paths[3], 'protocol OfflineWorkProviding:', balanced=True)
    progress_model = span(source_paths[3], 'struct OfflineInstallProgress:', balanced=True)
    error = span(source_paths[4], 'enum LibraryBackendError:', balanced=True)
    assert '@MainActor\nopen class ViewModelBase' in source[source_paths[2]]
    assert 'final class LibraryViewModel: ViewModelBase' in source[source_paths[1]]
    assert '@MainActor\nfinal class BackendCoordinator' in source[source_paths[5]]
    assert '.alert(item: $navigationManager.alertMessage)' in source[source_paths[7]]
    catalog = json.loads(source[source_paths[11]])['strings']
    assert 'Download Book' in catalog and 'beginDownloading' in catalog
    generated = out / 'compiled'
    generated.mkdir()
    (generated / 'OriginalContracts.swift').write_text('import Foundation\n' + '\n\n'.join([protocol, progress_model, error]) + '\n')
    (generated / 'OriginalProgress.swift').write_text('import Foundation\nimport Observation\n' + progress + '}\n')
    (generated / 'OtzariaLibraryPolicy.swift').write_text(source[source_paths[9]])
    shell = '''import Foundation
// MainActor isolation is inherited from the original ViewModelBase. Only the
// unrelated stored model and side-effect endpoints are explicit fixture ports.
@MainActor
final class LibraryViewModel {
    var selectedDownloadBooks: [BooksData]
    var isBulkDownloading = false
    var bulkDownloadTask: Task<Void, Never>?
    var selectionMode = true
    var selectionExitCount = 0
    var displayUpdateCount = 0
    init(books: [BooksData]) { selectedDownloadBooks = books }
    func exitSelectionMode() { selectionExitCount += 1; selectionMode = false }
    func updateDisplayedCategories() { displayUpdateCount += 1 }
    func runBulkDownload(books: [BooksData], progressState: BundleArchiveDownloadProgressState,
                         onFinished: @escaping (String?) -> Void) async {
        preconditionFailure("Legacy providerless route is outside this control")
    }
}
extension LibraryViewModel {
'''
    (generated / 'OriginalCaller.swift').write_text(shell + bulk + '\n}\n')
    nav_shell = '''import Foundation
@MainActor
final class iOSNavigationManager {
    let libraryViewModel: LibraryViewModel
    var activeIntegrationStates: [BundleArchiveDownloadProgressState] = []
    var alertMessage: AlertMessage?
    init(model: LibraryViewModel) { libraryViewModel = model }
    func begin(state: BundleArchiveDownloadProgressState) { handleBulkIntegration(state: state) }
'''
    (generated / 'OriginalNavigation.swift').write_text(nav_shell + alert + '\n' + navigation + '\n}\n')
    for name in ['Boundary.swift', 'CallerControls.swift']:
        (generated / name).write_bytes((tests / name).read_bytes())
    write_json(out / 'SOURCE-BINDINGS.json', bindings)
    write_json(out / 'EXTRACT-BINDINGS.json', extracts)
    compiled = [{'path': str(p.relative_to(out)), 'bytes': p.stat().st_size, 'sha256': sha(p.read_bytes())}
        for p in sorted(generated.glob('*.swift'))]
    write_json(out / 'COMPILED-INPUTS.json', compiled)
    (out / 'run_controls.py').write_bytes(Path(__file__).read_bytes())
    assert run([swift, '--version'], 'swift-version') == 0
    binary = out / 'CallerControls'
    code = run([swift, '-swift-version', '6', '-strict-concurrency=complete', '-warnings-as-errors',
        '-parse-as-library', '-module-cache-path', str(out / 'module-cache'),
        *[str(p) for p in sorted(generated.glob('*.swift'))], '-o', str(binary)], 'compile', timeout=75)
    result['compile'] = 'PASS' if code == 0 else 'FAIL'
    if code: raise RuntimeError('Original caller control compilation failed; retain raw log')
    selected = args.case or case_names
    assert selected and set(selected).issubset(case_names)
    cases = []
    for name in selected:
        case = out / 'cases' / name
        case.mkdir(parents=True)
        code = run([str(binary), name, str(case / 'RESULT.json')], 'case-' + name, timeout=15)
        receipt = case / 'RESULT.json'
        data = json.loads(receipt.read_bytes()) if receipt.exists() else {'status': 'ERROR', 'checks': []}
        data.update(exit_code=code, receipt_sha256=sha(receipt.read_bytes()) if receipt.exists() else None)
        cases.append(data)
        print(json.dumps({'case': name, 'status': data['status'], 'assertions': len(data['checks'])}), flush=True)
    result.update(runtime='EXECUTED', cases=cases, selected=len(cases),
        accepted=sum(x['status'] == 'PASS' for x in cases),
        assertions=sum(len(x['checks']) for x in cases),
        source_bindings_sha256=sha((out / 'SOURCE-BINDINGS.json').read_bytes()),
        extract_bindings_sha256=sha((out / 'EXTRACT-BINDINGS.json').read_bytes()),
        compiled_inputs_sha256=sha((out / 'COMPILED-INPUTS.json').read_bytes()))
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
