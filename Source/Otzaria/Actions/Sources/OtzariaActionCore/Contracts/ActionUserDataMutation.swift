import Foundation

/// Trusted native call, deliberately absent from the wire action catalog. A
/// transport-provided confirmation string cannot grant this operation.
public struct ActionUserDataMutationRequest: Sendable, Equatable, Codable {
    public enum Operation: String, Sendable, Codable { case createNote, setFavorite }
    public let requestID: UUID
    public let operation: Operation
    public let locator: ActionTextRef
    public let note: String?
    public let selectedText: String?
    public let favorite: Bool?

    public init(requestID: UUID = UUID(), locator: ActionTextRef, note: String, selectedText: String? = nil) {
        self.requestID = requestID; operation = .createNote; self.locator = locator
        self.note = note; self.selectedText = selectedText; favorite = nil
    }

    public init(requestID: UUID = UUID(), locator: ActionTextRef, favorite: Bool) {
        self.requestID = requestID; operation = .setFavorite; self.locator = locator
        note = nil; selectedText = nil; self.favorite = favorite
    }
}

public struct ActionUserDataMutationReceipt: Sendable, Equatable {
    public let requestID: UUID
    public let operation: ActionUserDataMutationRequest.Operation
    public let locator: ActionTextRef
    public let persistentIdentifier: String
    public let replayed: Bool

    public init(requestID: UUID, operation: ActionUserDataMutationRequest.Operation,
                locator: ActionTextRef, persistentIdentifier: String, replayed: Bool) {
        self.requestID = requestID; self.operation = operation; self.locator = locator
        self.persistentIdentifier = persistentIdentifier; self.replayed = replayed
    }
}

/// Preparation may load original source/storage and register original source
/// identities. It does not persist notes or favorites.
/// The returned owner must retain the exact original store/connection lifetime.
public protocol ActionUserDataMutationPort: Sendable {
    func prepare(_ request: ActionUserDataMutationRequest, invocation: ActionPortInvocation) async throws
        -> any ActionUserDataPreparedCommit
}

/// Original store owners implement this synchronous commit boundary. Invoke the
/// supplied check inside the same transaction/serialized file mutation, before
/// any effect. Keep idempotency in that original transaction, not in a side DB.
public protocol ActionUserDataPreparedCommit: Sendable {
    var request: ActionUserDataMutationRequest { get }
    @MainActor func commit(authorizing: @MainActor () throws -> Void) throws -> ActionUserDataMutationReceipt
}
