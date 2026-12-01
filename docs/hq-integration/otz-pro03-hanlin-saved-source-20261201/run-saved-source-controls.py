"""Focused actual Core/SDK/adapter controls plus extracted production UI predicates.

The extraction is an explicit boundary test, not native/AgentSession/provider acceptance.
The baseline RED and current GREEN use the same historical catalog fixture. No existing
passing suite is rerun, and results are collected from retained raw output exactly once.
"""
from pathlib import Path
import argparse, hashlib, json, os, re, signal, subprocess, time

p = argparse.ArgumentParser()
p.add_argument('--repo', type=Path, required=True)
p.add_argument('--sdk-repo', type=Path, required=True)
p.add_argument('--swift', type=Path, required=True)
p.add_argument('--artifacts-dir', type=Path, required=True)
a = p.parse_args()
repo = a.repo.resolve(); out = a.artifacts_dir.resolve()
assert not out.exists(), 'Keep each attempt immutable'
out.mkdir(parents=True)
package = out / 'package'
sdk = '9bcdecfc829d446a773a78b249e894e204b1bcaa'
baseline = 'f74f5b1675c61819588a147a09c8af443c04402b'
inputs = {}

def put(name, raw, source):
    path = package / name
    path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(raw)
    inputs[name] = {'sha256': hashlib.sha256(raw).hexdigest(), 'bytes': len(raw), 'source': source}

def original(path):
    return subprocess.check_output(['git', '-C', str(a.sdk_repo), 'show', sdk + ':' + path])

for module, prefix in [
    ('HanlinPlatformContracts', 'Packages/HanlinPlatform/Sources/HanlinPlatformContracts'),
    ('HanlinHostContracts', 'Packages/HanlinAgentSDK/Sources/HanlinHostContracts'),
]:
    names = subprocess.check_output(['git', '-C', str(a.sdk_repo), 'ls-tree', '-r', '--name-only', sdk, '--', prefix], text=True).splitlines()
    assert names
    for name in names:
        put('Sources/' + module + '/' + name[len(prefix) + 1:], original(name), sdk + ':' + name)
path = 'Packages/HanlinAgentSDK/Sources/HanlinAgentCore/HanlinHostDispatcher.swift'
put('Sources/HanlinAgentCore/HanlinHostDispatcher.swift', original(path), sdk + ':' + path)
prefix = repo / 'Source/Otzaria/Actions/Sources/OtzariaActionCore'
for path in sorted(prefix.rglob('*')):
    if path.is_file() and path.suffix in ['.swift', '.json']:
        put('Sources/OtzariaActionCore/' + path.relative_to(prefix).as_posix(), path.read_bytes(), str(path.relative_to(repo)))
adapter = 'Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinHostAdapter.swift'
put('Sources/OtzariaHanlinHostAdapter/OtzariaHanlinHostAdapter.swift', (repo / adapter).read_bytes(), adapter)
tests = 'Tests/HQ/hanlin-host/OtzariaHanlinHostAdapterTests.swift'
test_source = (repo / tests).read_text()
session_path = 'Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift'
session = (repo / session_path).read_text()
old_session = subprocess.check_output(['git', '-C', str(repo), 'show', baseline + ':' + session_path], text=True)
store_path = 'Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinConversationStore.swift'
store = subprocess.check_output(['git', '-C', str(repo), 'show', baseline + ':' + store_path], text=True)

def block(text, declaration):
    start = text.index(declaration)
    opening = text.index('{', start)
    depth = 1; end = opening + 1
    while depth:
        if text[end] == '{': depth += 1
        elif text[end] == '}': depth -= 1
        end += 1
    return text[start:end]

def boundary(source):
    # Source types and method bodies are byte-for-byte original declarations.
    # Only the enclosing holder and native callback recorder are test fixtures.
    return '\n' + block(store, 'struct OtzariaHanlinSourceLink:') + '''
private final class ExtractedSavedSourceBoundary {
    var closed = false, storageFailed = false, isStreaming = false, isConnecting = false, isNavigating = false
    var operation: Task<Void, Never>?
    var sourceNavigation: Task<Void, Error>?
    var sources: [OtzariaHanlinSourceLink] = []
    var nativeRequests: [OtzariaHanlinSourceLink] = []
''' + block(session, 'private struct LiveSource {') + '\n' + block(session, 'private struct RestoredCatalogSource {') + '''
    private var liveSources: [UUID: LiveSource] = [:]
    private var restoredCatalogSources: [UUID: RestoredCatalogSource] = [:]
    func installSaved(_ link: OtzariaHanlinSourceLink, receipt: OtzariaHanlinRestoredCatalogSource) {
        sources.append(link); restoredCatalogSources[link.id] = .init(link: link, receipt: receipt)
    }
    func installLive(_ link: OtzariaHanlinSourceLink, event: HanlinHostResultEvent) {
        sources.append(link)
        liveSources[link.id] = .init(link: link, event: event,
            origin: .init(session: event.call.session, runID: event.call.runID, messageID: link.messageID, partID: link.id))
    }
    func requestNavigation(_ source: OtzariaHanlinSourceLink) { nativeRequests.append(source) }
''' + block(source, 'func canOpenSource(') + '\n' + block(source, 'func requestNavigation(_ url: URL, messageID: UUID)') + '\n}\n'

boundary_tests = '''
extension OtzariaHanlinHostAdapterTests {
    func testSavedSourceNativeButtonRemainsAvailableWithoutSDK() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let boundary = ExtractedSavedSourceBoundary()
        let link = OtzariaHanlinSourceLink(id: event.resultID, messageID: UUID(), destination: URL(string: "maktabah://action/source-fixture")!)
        boundary.installSaved(link, receipt: try savedSource(event))
        XCTAssertTrue(boundary.canOpenSource(link), "An explicit native catalog button must survive metadata-only reopen without a live SDK")
    }

    func testSavedSourceProseCannotActivateHistoricalCatalog() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let boundary = ExtractedSavedSourceBoundary()
        let link = OtzariaHanlinSourceLink(id: event.resultID, messageID: UUID(), destination: URL(string: "maktabah://action/source-fixture")!)
        boundary.installSaved(link, receipt: try savedSource(event))
        XCTAssertFalse(boundary.requestNavigation(link.destination, messageID: link.messageID))
        XCTAssertTrue(boundary.nativeRequests.isEmpty)
    }

    func testSavedSourceButtonStopsDuringOperationsAndOwnerRevocation() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let boundary = ExtractedSavedSourceBoundary()
        let link = OtzariaHanlinSourceLink(id: event.resultID, messageID: UUID(), destination: URL(string: "maktabah://action/source-fixture")!)
        boundary.installSaved(link, receipt: try savedSource(event))
        XCTAssertFalse(boundary.canOpenSource(.init(id: link.id, messageID: UUID(), destination: link.destination)))
        boundary.isStreaming = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.isStreaming = false
        boundary.isConnecting = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.isConnecting = false
        boundary.isNavigating = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.isNavigating = false
        boundary.storageFailed = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.storageFailed = false
        boundary.operation = Task {}; XCTAssertFalse(boundary.canOpenSource(link)); boundary.operation = nil
        boundary.sourceNavigation = Task {}; XCTAssertFalse(boundary.canOpenSource(link)); boundary.sourceNavigation = nil
        boundary.closed = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.closed = false
        boundary.sources.removeAll(); XCTAssertFalse(boundary.canOpenSource(link))
    }

    func testSavedSourceLiveProseStillRequiresExactMessageAndURL() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let boundary = ExtractedSavedSourceBoundary()
        let link = OtzariaHanlinSourceLink(id: event.resultID, messageID: UUID(), destination: URL(string: "maktabah://action/source-fixture")!)
        boundary.installLive(link, event: event)
        XCTAssertFalse(boundary.requestNavigation(link.destination, messageID: UUID()))
        XCTAssertFalse(boundary.requestNavigation(URL(string: "maktabah://action/forged")!, messageID: link.messageID))
        XCTAssertTrue(boundary.requestNavigation(link.destination, messageID: link.messageID))
        XCTAssertEqual(boundary.nativeRequests, [link])
    }
}
'''

manifest = '''// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "HanlinSavedSourceCheck", platforms: [.iOS("27.0"), .macOS(.v26)], targets: [
    .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
    .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
    .target(name: "HanlinAgentCore", dependencies: ["HanlinHostContracts", "HanlinPlatformContracts"]),
    .target(name: "OtzariaActionCore", resources: [.process("Resources")]),
    .target(name: "OtzariaHanlinHostAdapter", dependencies: ["HanlinHostContracts", "HanlinPlatformContracts", "OtzariaActionCore"]),
    .testTarget(name: "OtzariaHanlinHostAdapterTests", dependencies: ["HanlinAgentCore", "OtzariaHanlinHostAdapter", "HanlinHostContracts", "HanlinPlatformContracts", "OtzariaActionCore"])
], swiftLanguageModes: [.v6])
'''
put('Package.swift', manifest.encode(), 'Explicit downstream boundary harness; no engine substitutions')
(out / 'baseline-predicates.swift').write_text(boundary(old_session))
(out / 'current-predicates.swift').write_text(boundary(session))
(out / 'boundary-tests.swift').write_text(boundary_tests)
extractions = {name: hashlib.sha256(content.encode()).hexdigest() for name, content in {
    'baseline_chat_session': old_session, 'current_chat_session': session,
    'original_source_link_owner': store, 'baseline_predicates': boundary(old_session),
    'current_predicates': boundary(session), 'boundary_tests': boundary_tests,
}.items()}
(out / 'extractions.json').write_text(json.dumps(extractions, indent=2) + '\n')
env = dict(os.environ); env['PATH'] = str(a.swift.parent) + ':' + env['PATH']
base_command = [str(a.swift), 'test', '--scratch-path', str(repo / 'build/hh'), '-j', '1', '-Xswiftc', '-strict-concurrency=complete']

def run(phase, source, selector, expected):
    extra = boundary(source) + boundary_tests
    put('Tests/OtzariaHanlinHostAdapterTests/AdapterTests.swift', (test_source + extra).encode(), tests + '; exact source extraction; explicit boundary fixtures')
    (out / (phase + '-inputs.json')).write_text(json.dumps(inputs, indent=2) + '\n')
    command = base_command + ['--filter', 'OtzariaHanlinHostAdapterTests/' + selector]
    started = time.time()
    with (out / (phase + '.log')).open('w') as log:
        child = subprocess.Popen(command, cwd=package, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        try: code = child.wait(timeout=600)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid, signal.SIGTERM); child.wait(); code = 124
    text = (out / (phase + '.log')).read_text()
    passed = [name for name in expected if any(line.startswith("Test Case 'OtzariaHanlinHostAdapterTests." + name + "' passed (") for line in text.splitlines())]
    failed = [name for name in expected if any(line.startswith("Test Case 'OtzariaHanlinHostAdapterTests." + name + "' failed (") for line in text.splitlines())]
    result = {'phase': phase, 'exit_code': code, 'elapsed_seconds': time.time() - started,
        'command': command, 'expected_tests': expected, 'passed_tests': passed, 'failed_tests': failed,
        'warnings': text.count('warning:'), 'log_sha256': hashlib.sha256(text.encode()).hexdigest()}
    if phase == 'red':
        result['verified'] = code == 1 and failed == expected and 'XCTAssertTrue failed - An explicit native catalog button' in text
    else:
        result['verified'] = code == 0 and passed == expected and 'Executed ' + str(len(expected)) + ' tests, with 0 failures (0 unexpected)' in text
    (out / (phase + '-result.json')).write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result), flush=True)
    return result

try:
    red = run('red', old_session, 'testSavedSourceNativeButtonRemainsAvailableWithoutSDK', ['testSavedSourceNativeButtonRemainsAvailableWithoutSDK'])
    if not red['verified']: raise RuntimeError('Expected baseline RED was not reached; inspect retained log before changing anything')
    expected = sorted(set(re.findall(r'func (testSavedSource[A-Za-z0-9_]+)\(', test_source + boundary_tests)))
    green = run('green', session, 'testSavedSource', expected)
    result = {'status': 'PASS' if green['verified'] else 'FAIL', 'baseline_sha': baseline, 'hanlin_sha': sdk,
        'red': red, 'green': green, 'extractions': extractions,
        'boundary': 'Actual original SDK contracts, HostDispatcher, ActionCore and downstream adapter. Exact ChatSession availability/prose methods extracted into explicit state holders; public SDK metadata receipt fixtures. No AgentSession lifecycle, SwiftUI/native app, provider or physical-device acceptance.'}
except Exception as error:
    result = {'status': 'FAIL', 'error': str(error), 'baseline_sha': baseline, 'hanlin_sha': sdk}
(out / 'result.json').write_text(json.dumps(result, indent=2) + '\n')
print(json.dumps(result), flush=True)
raise SystemExit(0 if result['status'] == 'PASS' else 1)
