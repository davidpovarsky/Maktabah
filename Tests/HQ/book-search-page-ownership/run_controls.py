#!/usr/bin/env python3
"""Source-bound narrow Apple controls. No package resolution or app build."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from types import SimpleNamespace

PARSER = argparse.ArgumentParser()
PARSER.add_argument('--repo', required=True)
PARSER.add_argument('--revision', required=True)
PARSER.add_argument('--out', required=True)
PARSER.add_argument('--only-case')
ARGS = PARSER.parse_args()
REPO = Path(ARGS.repo).resolve()
OUT = Path(ARGS.out).resolve()
TESTS = REPO / 'Tests/HQ/book-search-page-ownership'
SWIFT = '/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'
sys.path.insert(0, '/Users/m1/.local/share/mac-storage')
import mac_storage as manager


def digest(data):
    return hashlib.sha256(data).hexdigest()


def git(*args):
    return subprocess.check_output(['git', *args], cwd=REPO)


def declaration(source, marker):
    if source.count(marker) != 1:
        raise ValueError('declaration must occur exactly once: ' + marker)
    start = source.index(marker)
    brace = source.index('{', start)
    depth = 0
    for i in range(brace, len(source)):
        if source[i] == '{':
            depth += 1
        elif source[i] == '}':
            depth -= 1
            if depth == 0:
                return source[start:i + 1] + '\n'
    raise ValueError('unterminated declaration: ' + marker)


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + '\n')


plan = manager.plan(SimpleNamespace(workspace=str(REPO), project='Maktabah-Otzaria',
    profile='core-book-page-ownership-native-' + OUT.name, dependency_file=[]))
lock = (manager.STATE / 'locks' / plan['workspace_lock_key']).open('a')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
peers = manager.leases()
before = manager.free()
need = 512 * 1024 * 1024
margin = 4 * manager.GIB
peer_reserved = sum(int(p.get('estimate_incremental_bytes', 0)) for p in peers)
admission = {'manager': str(Path(manager.__file__).resolve()),
    'manager_sha256': digest(Path(manager.__file__).read_bytes()),
    'available_bytes': before, 'estimate_incremental_bytes': need, 'margin_bytes': margin,
    'peer_reserved_bytes': peer_reserved, 'required_bytes': need + margin + peer_reserved,
    'peers': [{k: p.get(k) for k in ['job_key', 'workspace', 'pid', 'child_pid',
        'estimate_incremental_bytes', 'state']} for p in peers], 'plan': plan}
if before < admission['required_bytes']:
    print(json.dumps({'status': 'CAPACITY_REFUSED', **admission}), flush=True)
    sys.exit(75)
if OUT.exists():
    raise RuntimeError('refuse to overwrite immutable prior control attempt')
OUT.mkdir(parents=True)
write_json(OUT / 'ADMISSION.json', admission)
lease_path = manager.STATE / 'leases' / (plan['job_key'] + '.json')
lease = {**plan, 'state': 'running', 'pid': os.getpid(), 'started': manager.utc(),
    'estimate_incremental_bytes': need, 'before_bytes': before, 'ephemeral': False,
    'owner': 'agent-b29c2b753ef0482c98d6d982a51a0b32',
    'run': 'chat-5a0d81d1cb9b451da1f37a328f99dfcb',
    'conversation': 'conv-9227dcfc3ed74da0baa2c7a3511287d1', 'evidence': str(OUT)}
manager.atomic(lease_path, lease)
print(json.dumps({'status': 'ADMITTED', 'out': str(OUT), 'lease': str(lease_path),
    'required_bytes': admission['required_bytes'], 'free_bytes': before}), flush=True)
started = time.time()
result = {'status': 'PREPARING', 'source_revision': ARGS.revision, 'full_app_ui': 'NOT_RUN',
    'native_provider_execution': 'NOT_RUN', 'runtime': 'NOT_RUN', 'compile': 'NOT_RUN',
    'raw_evidence': str(OUT), 'selected_case': ARGS.only_case}
exit_code = 125
child = None
try:
    full = OUT / 'source-original'
    generated = OUT / 'compiled'
    full.mkdir(); generated.mkdir()
    bindings = []
    sources = {}

    def source(path):
        if path in sources:
            return sources[path]
        raw = git('show', ARGS.revision + ':' + path)
        target = full / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
        bindings.append({'path': path, 'git_blob': git('rev-parse', ARGS.revision + ':' + path).decode().strip(),
            'sha256': digest(raw), 'bytes': len(raw), 'capture': str(target.relative_to(OUT)),
            'kind': 'complete original file'})
        sources[path] = raw.decode()
        return sources[path]

    def excerpt(path, marker):
        text = declaration(source(path), marker)
        bindings.append({'path': path, 'marker': marker,
            'sha256': digest(text.encode()), 'bytes': len(text.encode()),
            'kind': 'verbatim original declaration'})
        return text

    originals = ['Source/Features/Search/ViewModel/SearchViewModel.swift',
        'Source/Features/Search/ViewModel/Extensions/Search+Execution.swift',
        'Source/Core/SearchEngine/SearchMode.swift',
        'Source/ChavrusaText/SearchContinuation/OriginalSearchPageLedger.swift']
    for path in originals:
        (generated / Path(path).name).write_text(source(path))
    models = 'Source/LibraryBackend/LibraryBackendModels.swift'
    chunks = [excerpt(models, marker) for marker in [
        'enum LibrarySearchMode:', 'enum LibrarySearchMatchMode:', 'enum LibrarySearchSortOrder:',
        'struct LibrarySearchOptions:', 'struct LibrarySearchHit:', 'struct LibrarySearchPage:',
        'public struct BackendPaginationState:', 'enum LibraryBackendError:', 'struct LibrarySearchRequest:']]
    (generated / 'OriginalModels.swift').write_text('import Foundation\n\n' + '\n'.join(chunks))
    coordinator_path = 'Source/LibraryBackend/BackendCoordinator.swift'
    methods = [excerpt(coordinator_path, marker) for marker in [
        'func search(_ request: LibrarySearchRequest)', 'private func validate(_ requestGeneration:',
        'private func perform<T: Sendable>', 'func withExclusiveResourceUpdate<Result>']]
    adapter = 'Source/LibraryBackend/MaktabahBackendAdapter.swift'
    scope = [excerpt(adapter, marker) for marker in [
        'static func genericSearchScope(', 'nonisolated static var usesGenericModels:']]
    boundary_raw = (TESTS / 'Boundary.swift').read_bytes()
    boundary = boundary_raw.decode().replace('// ORIGINAL_COORDINATOR_METHODS', '\n\n'.join(methods))
    boundary = boundary.replace('// ORIGINAL_SCOPE_AND_MODEL_SWITCH', '\n\n'.join(scope))
    (generated / 'Boundary.swift').write_text(boundary)
    (generated / 'Cases.swift').write_bytes((TESTS / 'Cases.swift').read_bytes())
    for path in ['Source/Features/Reader/iOS/Toolbar/iOSBookSearchView.swift',
                 'Source/Features/Reader/iOS/Toolbar/iOSReaderBottomToolbarView.swift',
                 'Source/Otzaria/Features/Settings/OtzariaLibraryUpdateView.swift',
                 'Source/Features/Search/ViewModel/Extensions/Search+Observers.swift']:
        source(path)
    write_json(OUT / 'SOURCE_BINDINGS.json', {'revision': ARGS.revision, 'bindings': bindings,
        'ports': ['provider rows and scheduling', 'library catalogue fixture', 'row DTO mapping',
            'native scanner disabled', 'UI notifications absent'],
        'complete_product_files': originals,
        'controls': [{'path': p.name, 'sha256': digest(p.read_bytes()), 'bytes': p.stat().st_size}
            for p in sorted(TESTS.glob('*')) if p.is_file()],
        'compiled': [{'path': p.name, 'sha256': digest(p.read_bytes()), 'bytes': p.stat().st_size}
            for p in sorted(generated.glob('*.swift'))]})
    module_cache = OUT / 'module-cache'
    module_cache.mkdir()
    command = [SWIFT, '-swift-version', '6', '-strict-concurrency=complete', '-warnings-as-errors',
        '-parse-as-library', '-module-cache-path', str(module_cache),
        *map(str, sorted(generated.glob('*.swift'))), '-o', str(OUT / 'controls')]
    write_json(OUT / 'COMMAND.json', command)
    result['compiler'] = subprocess.check_output([SWIFT, '--version'], text=True).strip()
    result['sdk'] = subprocess.check_output(['/usr/bin/xcrun', '--show-sdk-path'], text=True).strip()
    with (OUT / 'compile.stdout.log').open('wb') as stdout, (OUT / 'compile.stderr.log').open('wb') as stderr:
        child = subprocess.Popen(command, stdout=stdout, stderr=stderr, cwd=REPO)
        lease['child_pid'] = child.pid; manager.atomic(lease_path, lease)
        compile_rc = child.wait(timeout=150)
    result['compile_exit_code'] = compile_rc
    result['compile'] = 'PASS' if compile_rc == 0 else 'FAIL'
    if compile_rc:
        result['status'] = 'COMPILE_FAILED'; exit_code = compile_rc
    else:
        with (OUT / 'runtime.stdout.json').open('wb') as stdout, (OUT / 'runtime.stderr.log').open('wb') as stderr:
            runtime_env = os.environ.copy()
            runtime_env.pop('OTZ_BOOK_PAGE_CASE', None)
            if ARGS.only_case:
                runtime_env['OTZ_BOOK_PAGE_CASE'] = ARGS.only_case
            child = subprocess.Popen([str(OUT / 'controls')], stdout=stdout, stderr=stderr, cwd=REPO, env=runtime_env)
            lease['child_pid'] = child.pid; manager.atomic(lease_path, lease)
            runtime_rc = child.wait(timeout=60)
        result['runtime_exit_code'] = runtime_rc
        result['runtime'] = 'PASS' if runtime_rc == 0 else 'FAIL'
        result['controls'] = json.loads((OUT / 'runtime.stdout.json').read_text())
        result['status'] = 'PASS' if runtime_rc == 0 else 'RUNTIME_FAILED'
        exit_code = runtime_rc
except BaseException as exc:
    result['status'] = 'HARNESS_FAILED'; result['error'] = repr(exc)
    if child is not None and child.poll() is None:
        child.terminate(); child.wait(timeout=20)
    raise
finally:
    result['duration_seconds'] = round(time.time() - started, 3)
    result['free_after_bytes'] = manager.free()
    write_json(OUT / 'RESULT.json', result)
    lease.update(state='finished', finished=manager.utc(), exit_code=exit_code,
        after_bytes=manager.free())
    manager.atomic(lease_path, lease)
    manager.log({'action': 'core-book-page-controls-finished', **lease})
    lock.close()
    print(json.dumps({k: result.get(k) for k in ['status', 'source_revision', 'compile',
        'runtime', 'duration_seconds', 'free_after_bytes', 'error']}), flush=True)
sys.exit(exit_code)
