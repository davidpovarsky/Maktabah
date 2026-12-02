import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinTorahTools
import OtzariaActionCore
import TorahInspectorCore

/// Both identities come from the original native reader, never from model input.
/// ActionCore grants use book:<numericID>; the shared corpus stable ID may be the
/// original file-path key. They are deliberately not substituted for each other.
public struct OtzariaHanlinTorahReference: Sendable, Equatable {
    public let locator: ActionTextRef
    public let maximumSegments: Int
    public let stableBookID: String

    public init(locator: ActionTextRef, maximumSegments: Int, stableBookID: String) throws {
        guard locator.backend == .otzaria, case .legacyLine(let line) = locator.position, line >= 0,
              (1...100).contains(maximumSegments), !stableBookID.isEmpty, stableBookID.utf8.count <= 4_096 else {
            throw HanlinHostError.invalidArguments
        }
        self.locator = locator; self.maximumSegments = maximumSegments; self.stableBookID = stableBookID
    }
}

/// One original Inspector/reader registry and its immutable native source scope.
/// Registration must have completed before installation. No engine, grant or
/// registry is created here. Source validation alone does not authorize a read.
public struct OtzariaHanlinTorahInstallation: Sendable {
    public let registry: TorahProviderRegistry
    public let workRef: ActionWorkRef
    let validateSource: @MainActor @Sendable () throws -> Void
    let resolveReference: @MainActor @Sendable (String) throws -> OtzariaHanlinTorahReference

    public init(registry: TorahProviderRegistry, workRef: ActionWorkRef,
                validateSource: @escaping @MainActor @Sendable () throws -> Void,
                resolveReference: @escaping @MainActor @Sendable (String) throws -> OtzariaHanlinTorahReference) throws {
        guard workRef.backend == .otzaria, workRef.catalogRevision == nil,
              workRef.workKey.hasPrefix("book:"), let id = Int64(workRef.workKey.dropFirst(5)), id > 0,
              workRef.workKey.utf8.elementsEqual(("book:" + String(id)).utf8) else { throw HanlinHostError.denied }
        self.registry = registry; self.workRef = workRef
        self.validateSource = validateSource; self.resolveReference = resolveReference
    }

    func resolve(_ reference: String) async throws -> OtzariaHanlinTorahReference {
        guard !reference.isEmpty, reference.utf8.count <= 4_096 else { throw HanlinHostError.invalidArguments }
        try await validateSource()
        let resolved = try await resolveReference(reference)
        guard resolved.locator.backend == workRef.backend,
              resolved.locator.workKey.utf8.elementsEqual(workRef.workKey.utf8) else { throw HanlinHostError.denied }
        try await validateSource()
        return resolved
    }
}

struct OtzariaHanlinTorahPlan: Sendable {
    let operation: HanlinTorahOperation
    let canonicalReference: String
    let reference: OtzariaHanlinTorahReference
    let expectedSource: TorahSourceReference?
}

/// Metadata projected from the actual original Core callback and the actual
/// returned source. This is not a permission or a native navigation/effect ACK.
private struct OtzariaHanlinTorahSourceProjection: Codable, Sendable {
    static let field = "otzariaOriginalSource"
    let resultID: UUID
    let backend: ActionBackendID
    let backendGeneration: UInt64
    let locator: ActionTextRef
    let reference: String
    let source: TorahSourceReference
}

extension OtzariaHanlinSourceReceipt {
    static func sharedLocator(from event: HanlinHostResultEvent, session: HanlinHostSession,
                              binding: OtzariaHanlinBinding) throws -> ActionTextRef? {
        guard binding.context == session.context, event.call.session == session,
              event.result.context == session.context else { throw HanlinHostError.staleContext }
        guard event.call.logicalToolID.providerInstanceID.rawValue == "torah.shared",
              let operation = HanlinTorahOperation(rawValue: event.call.logicalToolID.localToolID.rawValue),
              operation == .read || operation == .cite,
              event.result.result.invocationID == event.call.invocationID,
              event.result.result.logicalToolID == event.call.logicalToolID,
              !event.call.providerCallID.isEmpty, event.call.step >= 0,
              binding.availableReadActions.contains("reader.getSection") else { throw HanlinHostError.resultMismatch }
        guard event.result.effectState == .confirmedNoEffect,
              case .completed(let contents) = event.result.result.outcome else { return nil }
        guard let read = binding.readerExecutionContext, read.scopes.contains(.contentRead),
              read.allowedBackends == [.otzaria], read.contentRights.contains(.otzaria),
              let works = read.allowedWorkKeys, works.count == 1, let keys = works[.otzaria], keys.count == 1 else {
            throw HanlinHostError.denied
        }
        guard contents.count == 1, case .text(let text) = contents[0], text.utf8.count <= read.maxResultBytes else {
            throw HanlinHostError.resultMismatch
        }
        let payload = try JSONDecoder().decode(ActionObject.self, from: Data(text.utf8))
        guard let projected = try payload[OtzariaHanlinTorahSourceProjection.field]?.decoded(as: OtzariaHanlinTorahSourceProjection.self),
              let actualSource = try payload["source"]?.decoded(as: TorahSourceReference.self),
              projected.source == actualSource, projected.resultID == event.resultID,
              projected.backend == .otzaria, projected.backend == binding.backend.backend,
              projected.backendGeneration == binding.backend.generation,
              projected.locator.backend == projected.backend,
              keys.first?.utf8.elementsEqual(projected.locator.workKey.utf8) == true,
              actualSource.providerID.utf8.elementsEqual("otzaria".utf8),
              case .legacyLine(let line) = projected.locator.position, line >= 0 else {
            throw HanlinHostError.resultMismatch
        }
        try actualSource.validate()
        let references: [String]
        if operation == .read {
            guard let segments = try payload["segments"]?.decoded(as: [TorahTextSegment].self) else {
                throw HanlinHostError.resultMismatch
            }
            references = segments.map(\.canonicalRef)
        } else {
            guard let segments = try payload["segmentReferences"]?.decoded(as: [String].self) else {
                throw HanlinHostError.resultMismatch
            }
            references = segments
        }
        guard references.contains(where: { $0.utf8.elementsEqual(projected.reference.utf8) }) else {
            throw HanlinHostError.resultMismatch
        }
        return projected.locator
    }
}

/// The original Core callback supplies this exact immutable admission. The
/// contributor's authority callback cannot be reused outside that operation.
struct OtzariaHanlinTorahAdmission: Sendable {
    @TaskLocal static var current: Self?
    let host: ObjectIdentifier
    let invocation: HanlinHostInvocation
    let binding: OtzariaHanlinBinding
    let input: ActionSourceTextContributionInvocation
    let plan: OtzariaHanlinTorahPlan

    func matches(_ candidate: HanlinHostInvocation, host: ObjectIdentifier,
                 operation: HanlinTorahOperation) -> Bool {
        self.host == host && plan.operation == operation && candidate.session == invocation.session
            && candidate.request == invocation.request && candidate.originalArgumentsJSON == invocation.originalArgumentsJSON
            && candidate.runID == invocation.runID && candidate.step == invocation.step
            && candidate.providerCallID.utf8.elementsEqual(invocation.providerCallID.utf8)
            && candidate.resultID == invocation.resultID && candidate.writeGuarantee == invocation.writeGuarantee
            && candidate.expectedRevision.map({ Data($0.utf8) }) == invocation.expectedRevision.map({ Data($0.utf8) })
            && input.request.requestId == invocation.resultID && input.request.action == "reader.getSection"
            && input.context == binding.readerExecutionContext && input.portInvocation.snapshot == binding.backend
    }
}

/// Domain glue only. The shared contributor executes against the same registry;
/// original host/Core callbacks own all live permission and lifetime decisions.
struct OtzariaHanlinTorahContribution: Sendable {
    let installation: OtzariaHanlinTorahInstallation
    let contributor: HanlinTorahToolContributor

    private struct ReadArguments: Decodable {
        let providerID: String
        let reference: String
        let expectedSource: TorahSourceReference?
    }
    private struct CitationArguments: Decodable {
        let source: TorahSourceReference
        let segmentReferences: [String]?
    }
    private struct ReadProjection: Decodable {
        let source: TorahSourceReference
        let segments: [TorahTextSegment]
    }

    func prepare(_ invocation: HanlinHostInvocation, tool: HanlinHostTool) async throws -> OtzariaHanlinTorahPlan {
        guard let operation = HanlinTorahOperation(rawValue: invocation.request.aliasUsed),
              operation == .read || operation == .cite, contributor.recognizes(invocation),
              invocation.writeGuarantee == .readOnly, invocation.request.origin == .assistantModel,
              invocation.request.grantIDs.isEmpty, invocation.request.appSessionID == nil,
              invocation.request.runtimeSessionID == nil,
              let raw = invocation.originalArgumentsJSON, !raw.isEmpty, raw.count <= 65_536,
              let schema = tool.originalInputSchemaJSON else { throw HanlinHostError.invalidArguments }
        try HanlinHostSchemaValidation(schemaJSON: schema).validate(argumentsJSON: raw)
        try HanlinHostSchemaValidation.requirePortableProjection(originalJSON: raw, projected: invocation.request.arguments)
        let canonical: String
        let expected: TorahSourceReference?
        let references: [String]
        switch operation {
        case .read:
            let input = try JSONDecoder().decode(ReadArguments.self, from: raw)
            guard input.providerID.utf8.elementsEqual("otzaria".utf8) else { throw HanlinHostError.denied }
            canonical = input.reference; expected = input.expectedSource; references = []
        case .cite:
            let input = try JSONDecoder().decode(CitationArguments.self, from: raw)
            canonical = input.source.canonicalRef; expected = input.source; references = input.segmentReferences ?? []
        default: throw HanlinHostError.unknownTool
        }
        let resolved = try await installation.resolve(canonical)
        if let expected {
            guard expected.providerID.utf8.elementsEqual("otzaria".utf8),
                  expected.stableBookID.utf8.elementsEqual(resolved.stableBookID.utf8),
                  expected.canonicalRef.utf8.elementsEqual(canonical.utf8) else { throw HanlinHostError.denied }
        }
        guard references.count <= resolved.maximumSegments else { throw HanlinHostError.invalidArguments }
        // Check every supplied citation target BEFORE the shared registry reads.
        for ref in references {
            let child = try await installation.resolve(ref)
            guard child.stableBookID.utf8.elementsEqual(resolved.stableBookID.utf8), child.maximumSegments == 1,
                  Self.contains(child, in: resolved) else {
                throw HanlinHostError.denied
            }
        }
        return .init(operation: operation, canonicalReference: canonical, reference: resolved, expectedSource: expected)
    }

    func execute(_ invocation: HanlinHostInvocation, binding: OtzariaHanlinBinding,
                 input: ActionSourceTextContributionInvocation, plan: OtzariaHanlinTorahPlan,
                 host: ObjectIdentifier) async throws -> ActionSourceTextContribution {
        let admitted = OtzariaHanlinTorahAdmission(host: host, invocation: invocation, binding: binding, input: input, plan: plan)
        return try await OtzariaHanlinTorahAdmission.$current.withValue(admitted) {
            let result = await contributor.execute(invocation)
            guard result.context == invocation.session.context,
                  result.result.invocationID == invocation.request.id,
                  result.result.logicalToolID == invocation.request.logicalToolID,
                  result.effectState == .confirmedNoEffect,
                  case .completed(let contents) = result.result.outcome,
                  contents.count == 1, case .text(let json) = contents[0] else { throw ActionPortError.unavailable }
            guard json.utf8.count <= input.context.maxResultBytes else { throw ActionPortError.invalidResponse }
            let source: TorahSourceReference
            let refs: [String]
            switch plan.operation {
            case .read:
                let projected = try JSONDecoder().decode(ReadProjection.self, from: Data(json.utf8))
                source = projected.source; refs = projected.segments.map(\.canonicalRef)
            case .cite:
                let citation = try JSONDecoder().decode(TorahCitation.self, from: Data(json.utf8))
                source = citation.source; refs = citation.segmentReferences
            default: throw ActionPortError.invalidResponse
            }
            guard source.providerID.utf8.elementsEqual("otzaria".utf8),
                  source.stableBookID.utf8.elementsEqual(plan.reference.stableBookID.utf8),
                  source.canonicalRef.utf8.elementsEqual(plan.canonicalReference.utf8),
                  !refs.isEmpty, refs.count <= input.maximumSegments else { throw ActionPortError.invalidResponse }
            // The same registry has already compared every supplied expected
            // source field, including its supported unresolved-generation case.
            var locators: [ActionTextRef] = []
            for ref in refs {
                let actual = try await installation.resolve(ref)
                guard actual.maximumSegments == 1,
                      actual.stableBookID.utf8.elementsEqual(source.stableBookID.utf8),
                      Self.contains(actual, in: plan.reference) else { throw ActionPortError.invalidResponse }
                locators.append(actual.locator)
            }
            try Task.checkCancellation()
            guard let first = locators.first, let firstReference = refs.first else { throw ActionPortError.invalidResponse }
            let projection = OtzariaHanlinTorahSourceProjection(resultID: input.request.requestId,
                backend: input.portInvocation.snapshot.backend, backendGeneration: input.portInvocation.snapshot.generation,
                locator: first, reference: firstReference, source: source)
            var output = try JSONDecoder().decode(ActionObject.self, from: Data(json.utf8))
            guard output[OtzariaHanlinTorahSourceProjection.field] == nil else { throw ActionPortError.invalidResponse }
            output[OtzariaHanlinTorahSourceProjection.field] = try .encoded(projection)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            let projectedJSON = try encoder.encode(output)
            let projected = HanlinHostExecutionResult(result: .init(invocationID: result.result.invocationID,
                logicalToolID: result.result.logicalToolID,
                outcome: .completed([.text(String(decoding: projectedJSON, as: UTF8.self))]),
                startedAt: result.result.startedAt, completedAt: result.result.completedAt),
                effectState: result.effectState, context: result.context, reconciliationReference: result.reconciliationReference)
            // Core validates these same actual locators and the entire bounded
            // callback result before this source projection can be published.
            return .init(references: locators, payloadJSON: try encoder.encode(projected))
        }
    }

    private static func contains(_ point: OtzariaHanlinTorahReference,
                                 in source: OtzariaHanlinTorahReference) -> Bool {
        guard case .legacyLine(let first) = source.locator.position,
              case .legacyLine(let line) = point.locator.position, line >= first else { return false }
        return line - first < Int64(source.maximumSegments)
    }
}
