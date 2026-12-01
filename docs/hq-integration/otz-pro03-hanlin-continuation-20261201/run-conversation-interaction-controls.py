"""Bounded original-contract and exact downstream interaction controls.

This intentionally does not substitute a Session/engine or claim provider/native
acceptance. Original public API source and producer/consumer ordering are recorded
as static wiring checks; schema and shared turn preparation execute below.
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
inputs = {}

def put(name, raw, source):
    path = package / name; path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(raw)
    inputs[name] = {'sha256': hashlib.sha256(raw).hexdigest(), 'bytes': len(raw), 'source': source}

def original(path):
    return subprocess.check_output(['git', '-C', str(a.sdk_repo), 'show', sdk + ':' + path])

def block(text, declaration):
    start = text.index(declaration); opening = text.index('{', start)
    depth = 1; end = opening + 1
    while depth:
        if text[end] == '{': depth += 1
        elif text[end] == '}': depth -= 1
        end += 1
    return text[start:end]

for module, prefix in [
    ('HanlinPlatformContracts', 'Packages/HanlinPlatform/Sources/HanlinPlatformContracts'),
    ('HanlinHostContracts', 'Packages/HanlinAgentSDK/Sources/HanlinHostContracts'),
]:
    names = subprocess.check_output(['git', '-C', str(a.sdk_repo), 'ls-tree', '-r', '--name-only', sdk, '--', prefix], text=True).splitlines()
    assert names
    for name in names: put('Sources/' + module + '/' + name[len(prefix) + 1:], original(name), sdk + ':' + name)

message_path = 'Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinChatMessage.swift'
put('Sources/HanlinOriginalChatData/HanlinChatMessage.swift', original(message_path), sdk + ':' + message_path)
models_path = 'Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinAISDKModels.swift'
models = original(models_path).decode()
model_members = ['public enum HanlinAISDKMessagePart:', 'public struct HanlinAISDKMessage:']
model_data = 'import Foundation\n' + '\n\n'.join(block(models, member) for member in model_members) + '\n'
put('Sources/HanlinOriginalChatData/OriginalMessageDeclarations.swift', model_data.encode(),
    sdk + ':' + models_path + '; exact message/part declarations only; no Session or engine')

session_path = 'Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift'
session = (repo / session_path).read_text()
projector = block(session, 'struct OtzariaHanlinConversationInteractionSource:')
gate = block(session, 'private var canBeginTurn:')
begin = block(session, 'private func beginTurn(')
prefix_start = begin.index('let userMessage = HanlinChatMessage.user(prompt)')
prefix_end = begin.index('let answerID = UUID()', prefix_start)
preparation = begin[prefix_start:prefix_end]
holder = '''
final class ExtractedConversationTurnBoundary {
    var isConfigured = false, closed = false, storageFailed = false
    var isStreaming = false, isConnecting = false, isNavigating = false
    var operation: Task<Void, Never>?
    var sourceNavigation: Task<Void, Error>?
    var isMutatingHistory = false
    var draft = ""
    var draftCapabilities: [HanlinCapabilityAttachment] = []
    var messageCapabilities: [UUID: [HanlinCapabilityAttachment]] = [:]
    var messages: [HanlinChatMessage] = []
''' + gate + '''
    var mayBegin: Bool { canBeginTurn }
    func prepare(prompt: String, selectedCapabilities: [HanlinCapabilityAttachment],
                 interaction: HanlinHostInteractionRequest?) -> [HanlinAISDKMessage] {
''' + preparation + '''
        return history
    }
}
'''
actual = 'import Foundation\nimport HanlinHostContracts\nimport HanlinPlatformContracts\nimport HanlinOriginalChatData\n' + projector + '\n' + holder
put('Sources/OtzariaHanlinConversationBoundary/ActualMethods.swift', actual.encode(),
    session_path + '; exact complete stateless source, availability property and pre-checkpoint preparation body; explicit state holder')
test_path = 'Tests/HQ/hanlin-host/OtzariaHanlinConversationInteractionTests.swift'
test_source = (repo / test_path).read_text()
put('Tests/OtzariaHanlinConversationInteractionTests/InteractionTests.swift', test_source.encode(), test_path)

api_path = 'Packages/HanlinAgentSDK/Sources/HanlinAgentCore/HanlinAgentSession.swift'
api = original(api_path).decode()
api_blob = subprocess.check_output(['git', '-C', str(a.sdk_repo), 'rev-parse', sdk + ':' + api_path], text=True).strip()
continuation = block(api, 'public func continueInteraction(')
inline = block(api, 'public func admitInlinePresentation(')
consumer_loop = block(begin, 'for try await event in stream {')
completion_callback = block(session, 'session.onRunCompletion =')
action = block(session, 'func performPresentationAction(')
admission = block(session, 'private func admitConversationControls(')
revoke = block(session, 'func revoke()')
checks = {
    'one_original_session_constructor': session.count('HanlinAgentSession(identity:') == 1,
    'stateless_source_injected': 'store: self.store, capabilities: composed, interactions: OtzariaHanlinConversationInteractionSource())' in session,
    'one_original_continuation_call': session.count('agent.continueInteraction(') == 1,
    'original_continuation_signature': all(label in continuation.split('{', 1)[0] for label in ['messages:', 'modelReference:', 'maxSteps:', 'systemPrompt:', 'presentationReference:']),
    'original_sdk_owns_context_before_and_after_projection': continuation.count('try await requireInteraction(request.origin)') == 2,
    'original_sdk_owns_request_replay_guard': 'interactionRequests.insert(request.requestID).inserted' in continuation,
    'original_sdk_appends_user_message_once': 'messages: messages + [.init(role: .user, text: prepared.userMessage)]' in continuation,
    'original_inline_admission_requires_completed_live_run': 'completedLiveRuns.contains(origin.runID)' in inline,
    'producer_completed_callback_required': 'if case .completed = completion.outcome' in completion_callback and 'completedSourceRuns.insert(completion.runID)' in completion_callback,
    'consumer_checks_current_context_and_cancellation': 'try Task.checkCancellation()' in consumer_loop and 'try await self.requireCurrent()' in consumer_loop,
    'admission_after_drained_consumer_and_producer_success': begin.index('try self.admitConversationControls(') > begin.index(consumer_loop) + len(consumer_loop)
        and begin.index('self.completedSourceRuns.remove(sourceRunID) != nil') < begin.index('try self.admitConversationControls('),
    'original_public_inline_admission_used': 'try agent.admitInlinePresentation(origin)' in admission,
    'only_admission_writes_origin_map': session.count('liveConversationInteractions[key] = origin') == 1,
    'live_part_is_checked_again_at_activation': '$0.id == action.partID, $0.isComplete' in action and 'liveConversationInteractions[.init(messageID: action.identity.messageID, partID: action.partID)]' in action,
    'original_live_sdk_admission_before_turn': action.index('try agent.admitInteraction(origin)') < action.index('beginTurn(prompt: prompt, selectedCapabilities: [], interaction: request)'),
    'unsent_attachments_not_passed_to_followup': 'beginTurn(prompt: prompt, selectedCapabilities: [], interaction: request)' in action,
    'failed_continuation_revokes_triggering_origin': 'if let interaction { self.revokeConversationControls(origin: interaction.origin) }' in begin,
    'owner_revocation_clears_interaction_admission': 'revokeConversationControls()' in revoke,
}
assert all(checks.values()), checks
source_proof = {'checks': checks, 'count': len(checks), 'scope': 'Static original API and downstream wiring checks; no runtime Session proof',
    'session_sha256': hashlib.sha256(session.encode()).hexdigest(), 'sdk_sha': sdk, 'sdk_agent_session_blob': api_blob,
    'sdk_agent_session_sha256': hashlib.sha256(api.encode()).hexdigest(),
    'extractions': {name: hashlib.sha256(value.encode()).hexdigest() for name, value in {
        'projector': projector, 'turn_gate': gate, 'turn_preparation': preparation,
        'original_message_declarations': model_data, 'original_continueInteraction': continuation,
        'original_inline_admission': inline,
    }.items()}}
(out / 'static-source-proof.json').write_text(json.dumps(source_proof, indent=2) + '\n')
(out / 'extracted-production-methods.swift').write_text(actual)
(out / 'original-public-api-excerpts.swift').write_text(continuation + '\n\n' + inline + '\n')

manifest = '''// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "HanlinConversationInteractionCheck", targets: [
    .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
    .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
    .target(name: "HanlinOriginalChatData"),
    .target(name: "OtzariaHanlinConversationBoundary", dependencies: ["HanlinHostContracts", "HanlinPlatformContracts", "HanlinOriginalChatData"]),
    .testTarget(name: "OtzariaHanlinConversationInteractionTests", dependencies: ["OtzariaHanlinConversationBoundary", "HanlinHostContracts", "HanlinPlatformContracts", "HanlinOriginalChatData"])
], swiftLanguageModes: [.v6])
'''
put('Package.swift', manifest.encode(), 'Explicit downstream boundary harness; no Session/engine replacement')
(out / 'inputs.json').write_text(json.dumps(inputs, indent=2) + '\n')
env = dict(os.environ); env['PATH'] = str(a.swift.parent) + ':' + env['PATH']
command = [str(a.swift), 'test', '--scratch-path', str(repo / 'build/hanlin-conversation-boundary'), '-j', '1',
    '-Xswiftc', '-strict-concurrency=complete', '--filter', 'OtzariaHanlinConversationInteractionTests/testInteraction']
started = time.time()
with (out / 'swift-test.log').open('w') as log:
    child = subprocess.Popen(command, cwd=package, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
    try: code = child.wait(timeout=600)
    except subprocess.TimeoutExpired:
        os.killpg(child.pid, signal.SIGTERM); child.wait(); code = 124
text = (out / 'swift-test.log').read_text()
expected = sorted(set(re.findall(r'func (testInteraction[A-Za-z0-9_]+)\(', test_source)))
passed = [name for name in expected if any(line.startswith("Test Case 'OtzariaHanlinConversationInteractionTests." + name + "' passed (") for line in text.splitlines())]
valid = code == 0 and len(expected) > 0 and passed == expected and 'Executed ' + str(len(expected)) + ' tests, with 0 failures (0 unexpected)' in text
result = {'status': 'PASS' if valid else 'FAIL', 'exit_code': code, 'elapsed_seconds': time.time() - started,
    'command': command, 'expected_tests': expected, 'passed_tests': passed, 'warnings': text.count('warning:'),
    'log_sha256': hashlib.sha256(text.encode()).hexdigest(), 'session_sha256': source_proof['session_sha256'],
    'original_sdk_sha': sdk, 'static_source_checks': len(checks),
    'boundary': 'Actual original contracts and message declarations; exact downstream stateless projector, turn availability and pre-checkpoint preparation body in explicit state holder. Static original AgentSession API/wiring proof only. No original Session execution, provider/SDK engine, SwiftUI, native UI, production library or physical-device acceptance.'}
(out / 'result.json').write_text(json.dumps(result, indent=2) + '\n')
print(json.dumps(result), flush=True)
raise SystemExit(0 if valid else 1)
