import Foundation

/// A presentation of one editable projection of a host-owned document. This is an in-memory value,
/// not another document format. The provider owns identity, versioning, metadata, blocks and assets.
public struct NotebookEditorDocument: Sendable, Equatable {
    public let documentID: String
    /// A block ID or another provider-defined projection. Never use a list index as identity.
    public let projectionID: String
    /// Opaque compare-and-swap token. Only the provider interprets it.
    public let revision: String
    public let title: String
    public let source: String
    public let syntax: NoteSyntax
    /// A provider-authorized local asset directory, if the provider materializes attachments.
    public let assetBaseURL: URL?
    /// Untouched host snapshot (including unknown fields). The editor never decodes or serializes it.
    public let opaqueState: Data
    public let capabilities: NotebookEditorCapabilities

    public init(documentID: String, projectionID: String = "document", revision: String,
                title: String, source: String, syntax: NoteSyntax = .markdown,
                assetBaseURL: URL? = nil, opaqueState: Data = Data(),
                capabilities: NotebookEditorCapabilities = .textEditing) {
        self.documentID = documentID
        self.projectionID = projectionID
        self.revision = revision
        self.title = title
        self.source = source
        self.syntax = syntax
        self.assetBaseURL = assetBaseURL
        self.opaqueState = opaqueState
        self.capabilities = capabilities
    }
}

public struct NotebookEditorCapabilities: OptionSet, Sendable, Equatable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let editSource = Self(rawValue: 1 << 0)
    public static let editTitle = Self(rawValue: 1 << 1)
    /// The host has authorized the original editor to materialize files in assetBaseURL.
    public static let importAttachments = Self(rawValue: 1 << 2)
    public static let textEditing: Self = [.editSource, .editTitle]
    public static let readOnly: Self = []
}

/// Only changed, supported fields. A provider must apply this to basedOn's projection and preserve
/// every other block/field. A nil field means no change; an empty string is an intentional edit.
public struct NotebookEditorChanges: Sendable, Equatable {
    public let operationID: UUID
    public let source: String?
    public let title: String?
    public init(operationID: UUID = UUID(), source: String? = nil, title: String? = nil) {
        self.operationID = operationID
        self.source = source
        self.title = title
    }
}

public struct NotebookEditorCreateRequest: Sendable, Equatable {
    /// Reusing a request retries one creation. Providers must make this operation idempotent.
    public let operationID: UUID
    public let title: String
    public let source: String
    public let syntax: NoteSyntax
    public let opaqueContext: Data
    /// The host's stable reserved identity. Honor it or refuse definitively BEFORE dispatch.
    /// Nil retains the legacy immediate-create contract.
    public let reservedDocumentID: String?
    public init(operationID: UUID = UUID(), title: String, source: String = "",
                syntax: NoteSyntax = .markdown, opaqueContext: Data = Data(),
                reservedDocumentID: String? = nil) {
        self.operationID = operationID
        self.title = title
        self.source = source
        self.syntax = syntax
        self.opaqueContext = opaqueContext
        self.reservedDocumentID = reservedDocumentID
    }
}

/// Definitive pre-dispatch/no-write refusals. Never use these for a mutation that may have
/// committed, a post-write readback/registration failure or retired-owner content delivery.
/// A later retry refusal cannot settle an earlier unknown attempt. The session keeps its exact
/// operation until authoritative resolution; providers must distinguish post-write outcomes.
public enum NotebookEditorStorageError: Error, Equatable {
    case conflict(currentRevision: String?)
    case notFound
    case permissionDenied
    case unsupportedProjection
}

/// A host adapter over the existing storage authority. No file format, database, sync loop or
/// conflict policy is supplied by the editor. Implementations may forward to non-main actors.
@MainActor
public protocol NotebookEditorStorage: AnyObject {
    func load(documentID: String) async throws -> NotebookEditorDocument
    func create(request: NotebookEditorCreateRequest) async throws -> NotebookEditorDocument
    /// Atomically compare basedOn.revision, edit only basedOn.projectionID and return its durable
    /// acknowledged snapshot. Preserve opaque/unknown data and make operationID retries idempotent.
    /// Returned source/title must equal the requested values (or the unchanged baseline).
    func save(changes: NotebookEditorChanges, basedOn: NotebookEditorDocument) async throws -> NotebookEditorDocument
}

public enum NotebookEditorError: Error, Equatable {
    case busy
    case noDocument
    case unsavedChanges
    case readOnly
    case invalidSelection
    case invalidStorageResponse
    case unresolvedSave
    case invalidCommittedResolution
    case invalidDraft
    case unresolvedCreation
    case invalidCreationRetry
    case recoveryRequired
    case invalidRecoveryHandoff
    case recoveryDraftChanged
    case closedForRecovery
}
