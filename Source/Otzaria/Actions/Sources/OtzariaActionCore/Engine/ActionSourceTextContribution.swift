import Foundation

/// Native-only input, created after the ORIGINAL reader policy, work grant,
/// capability and deadline checks. It is not Codable or a permission token.
public struct ActionSourceTextContributionInvocation: Sendable {
    public let request: ActionRequest
    public let context: ActionExecutionContext
    public let sectionLocator: ActionTextRef
    public let maximumSegments: Int
    public let portInvocation: ActionPortInvocation
}

/// A domain projection from an actual source read. References come from the
/// returned source, not from model-supplied expected identity. The original Core
/// validates their work/revision and bounds the complete JSON payload.
public struct ActionSourceTextContribution: Sendable {
    public static let resultField = "sourceTextContribution"
    public let references: [ActionTextRef]
    public let payloadJSON: Data

    public init(references: [ActionTextRef], payloadJSON: Data) {
        self.references = references
        self.payloadJSON = payloadJSON
    }
}

extension ActionExecutor {
    /// Adds a native domain projection to the ORIGINAL reader execution path.
    /// The callback cannot run until that exact request has passed the same
    /// permission, budget, ledger, capability, backend and deadline admission.
    /// One invocation never advertises or charges an unrelated discovery action.
    public func executeSourceTextContribution(
        _ request: ActionRequest,
        context: ActionExecutionContext,
        read: @escaping @Sendable (ActionSourceTextContributionInvocation) async throws -> ActionSourceTextContribution
    ) async throws -> ActionResult {
        guard request.action.utf8.elementsEqual("reader.getSection".utf8),
              request.requestedPresentation == .headless else {
            throw ActionContractError.invalid("sourceTextContribution")
        }
        let scope = try ActionSourceTextContributionScope(executor: ObjectIdentifier(self),
            request: request, context: context, read: read)
        return await ActionSourceTextContributionScope.$current.withValue(scope) {
            await execute(request, context: context)
        }
    }
}

/// Task-local binding is exact and consumed for the admitted callback. Nested or
/// concurrent requests cannot inherit its alternate reader or its replay identity.
/// The normal wire entry has no means to create this native scope.
struct ActionSourceTextContributionScope: Sendable {
    @TaskLocal static var current: Self?

    let id: UUID
    private let executor: ObjectIdentifier
    private let request: ActionRequest
    private let requestBytes: Data
    private let context: ActionExecutionContext
    private let read: @Sendable (ActionSourceTextContributionInvocation) async throws -> ActionSourceTextContribution
    private var admittedInvocation: ActionPortInvocation?

    init(executor: ObjectIdentifier, request: ActionRequest, context: ActionExecutionContext,
         read: @escaping @Sendable (ActionSourceTextContributionInvocation) async throws -> ActionSourceTextContribution) throws {
        let bytes = try Self.exactBytes(request)
        guard bytes.count <= 65_536 else { throw ActionContractError.invalid("sourceTextContribution") }
        id = UUID()
        self.executor = executor; self.request = request; requestBytes = bytes
        self.context = context; self.read = read
    }

    func matches(executor: ObjectIdentifier, request: ActionRequest, context: ActionExecutionContext) -> Bool {
        guard admittedInvocation == nil, self.executor == executor, self.context == context,
              self.context.subjectID.utf8.elementsEqual(context.subjectID.utf8),
              self.context.foregroundSceneID.map({ Data($0.utf8) }) == context.foregroundSceneID.map({ Data($0.utf8) }),
              self.context.allowedWorkKeys?.mapValues({ Set($0.map { Data($0.utf8) }) }) ==
                context.allowedWorkKeys?.mapValues({ Set($0.map { Data($0.utf8) }) }),
              (try? Self.exactBytes(request)) == requestBytes else { return false }
        return true
    }

    func invoke(locator: ActionTextRef, limit: Int,
                invocation: ActionPortInvocation) async throws -> ActionSourceTextContribution {
        guard admittedInvocation == nil, invocation.requestId == request.requestId else {
            throw ActionPortError.invalidResponse
        }
        var admitted = self
        admitted.admittedInvocation = invocation
        let input = ActionSourceTextContributionInvocation(request: request, context: context,
            sectionLocator: locator, maximumSegments: limit, portInvocation: invocation)
        return try await Self.$current.withValue(admitted) { try await read(input) }
    }

    private static func exactBytes(_ request: ActionRequest) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(request)
    }
}
