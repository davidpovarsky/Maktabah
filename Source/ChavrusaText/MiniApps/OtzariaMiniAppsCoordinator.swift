import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Retains a plain-file result without loading the complete attachment into RAM.
/// Hanlin permits attachments of any size; this buffer is not a payload limit.
/// Publication remains atomic, so an incomplete copy never replaces a retained file.
enum OtzariaMiniAppsAttachmentRetention {
    static func copy(from source: URL, to destination: URL) throws {
        guard source.isFileURL, destination.isFileURL else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let input = open(source.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard input >= 0 else { throw posixError() }
        defer { close(input) }
        var before = stat()
        guard fstat(input, &before) == 0 else { throw posixError() }
        guard (before.st_mode & S_IFMT) == S_IFREG, before.st_size >= 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let temporary = destination.deletingLastPathComponent()
            .appendingPathComponent(".miniapps-" + UUID().uuidString + ".tmp")
        let output = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
                          S_IRUSR | S_IWUSR)
        guard output >= 0 else { throw posixError() }
        defer {
            close(output)
            // This name was created exclusively by this copy. A successful
            // rename has already removed it; other retained files are untouched.
            unlink(temporary.path)
        }

        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        var copied: off_t = 0
        while true {
            let count = buffer.withUnsafeMutableBytes { bytes in
                read(input, bytes.baseAddress, bytes.count)
            }
            if count < 0 {
                if errno == EINTR { continue }
                throw posixError()
            }
            if count == 0 { break }
            guard off_t(count) <= before.st_size - copied else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try buffer.withUnsafeBytes { bytes in
                var written = 0
                while written < count {
                    let amount = write(output, bytes.baseAddress!.advanced(by: written), count - written)
                    if amount < 0 {
                        if errno == EINTR { continue }
                        throw posixError()
                    }
                    guard amount > 0 else { throw POSIXError(.EIO) }
                    written += amount
                }
            }
            copied += off_t(count)
        }

        var after = stat()
        guard fstat(input, &after) == 0 else { throw posixError() }
        guard copied == before.st_size, sameSnapshot(before, after) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard fsync(output) == 0 else { throw posixError() }
        guard rename(temporary.path, destination.path) == 0 else { throw posixError() }
    }

    private static func posixError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    private static func sameSnapshot(_ before: stat, _ after: stat) -> Bool {
        guard before.st_dev == after.st_dev, before.st_ino == after.st_ino,
              before.st_size == after.st_size else { return false }
        #if canImport(Darwin)
        return before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec
            && before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec
            && before.st_ctimespec.tv_sec == after.st_ctimespec.tv_sec
            && before.st_ctimespec.tv_nsec == after.st_ctimespec.tv_nsec
        #else
        return before.st_mtim.tv_sec == after.st_mtim.tv_sec
            && before.st_mtim.tv_nsec == after.st_mtim.tv_nsec
            && before.st_ctim.tv_sec == after.st_ctim.tv_sec
            && before.st_ctim.tv_nsec == after.st_ctim.tv_nsec
        #endif
    }
}

/// Suppresses repeated failure UI without making a wrong-library result
/// permanently unreachable. Eligibility here never authorizes a write:
/// the original persistence owner validates the library and receipt again.
struct OtzariaMiniAppsRecoveryFailures {
    private enum Recovery {
        case explicitCallback
        case originalLibrary(String)
    }
    private var failures: [UUID: Recovery] = [:]

    mutating func insert(_ requestID: UUID, retryWhenLibrary: String? = nil) {
        failures[requestID] = retryWhenLibrary.map(Recovery.originalLibrary) ?? .explicitCallback
    }

    mutating func remove(_ requestID: UUID) {
        failures.removeValue(forKey: requestID)
    }

    func suppresses(_ requestID: UUID, currentLibrary: String?) -> Bool {
        guard let recovery = failures[requestID] else { return false }
        switch recovery {
        case .explicitCallback:
            return true
        case .originalLibrary(let expected):
            return currentLibrary != expected
        }
    }
}

#if os(iOS)
import Darwin
import SwiftUI
import UIKit
import HanlinMiniAppsBridge
#if canImport(AnytypeOriginalEditor)
import AnytypeOriginalEditor
#endif

/// Aggregate bytes accepted by the native-file adapter. This mirrors the
/// OriginalEditor SDK maximumExpandedBytes in OriginalAnnotationNativeArchiveLayout.
/// It does not alter TorahAnnotationPayloadLimits.maximumArchiveBytes (1 MiB):
/// original compressed archive and complete payload gates still run at save.
enum OtzariaMiniAppsNativeFileBudget {
    static let maximumBytes = 8 * 1_048_576
}

/// The only MiniApps integration owner in this app. Execution remains in Hanlin MiniApps.
@MainActor
final class OtzariaMiniAppsCoordinator {
    static let shared = OtzariaMiniAppsCoordinator()
    static let sourceAppID = "com.davidpovarsky.chavrusatext"

    private struct SceneOwner {
        weak var manager: iOSNavigationManager?
        weak var scene: UIWindowScene?
        weak var workspace: StudyWorkspaceNavigationAdapter?
    }
    private struct EditorOwner {
        let currentText: () -> String?
        let didCommit: (Annotation) -> Void
    }
    static let originalEditorMetadataKey = "otzaria.original-editor.miniapps.v1"
    #if canImport(AnytypeOriginalEditor)
    private struct OriginalEditorOwner {
        weak var model: AnnotationOriginalEditorProductionPresentation?
        var pending: OriginalLiveRequest? = nil
    }

    private struct OriginalLiveRequest {
        let id: UUID
        let durableContextJSON: String
        let liveContext: AnytypeOriginalEditorMiniAppsContext
    }
    private var originalEditors: [UUID: OriginalEditorOwner] = [:]

    func registerOriginalEditor(_ model: AnnotationOriginalEditorProductionPresentation) {
        if originalEditors[model.id]?.model !== model {
            originalEditors[model.id] = .init(model: model)
        }
    }
    func unregisterOriginalEditor(id: UUID) { originalEditors.removeValue(forKey: id) }
    #endif

    private var scenes: [String: SceneOwner] = [:]
    private var editors: [UUID: EditorOwner] = [:]
    private var processing = Set<UUID>()
    private var reportedFailures = OtzariaMiniAppsRecoveryFailures()
    private struct QueuedPresentation {
        let requestID: UUID
        let show: (@escaping () -> Void) -> Bool
    }
    private var presentationQueues: [String: [QueuedPresentation]] = [:]
    private var presentingScenes = Set<String>()
    private var queuedResults = Set<UUID>()

    static var callbackURL: URL {
        #if DEBUG
        URL(string: "maktabah-debug://miniapps-result")!
        #else
        URL(string: "maktabah://miniapps-result")!
        #endif
    }

    func registerEditor(id: UUID, currentText: @escaping () -> String?,
                        didCommit: @escaping (Annotation) -> Void) {
        editors[id] = .init(currentText: currentText, didCommit: didCommit)
    }

    func unregisterEditor(id: UUID) { editors.removeValue(forKey: id) }

    func attach(manager: iOSNavigationManager, scene: UIWindowScene,
                workspace: StudyWorkspaceNavigationAdapter?) {
        scenes[scene.session.persistentIdentifier] = .init(manager: manager, scene: scene, workspace: workspace)
        resume(manager: manager)
    }

    /// Foreground recovery also delivers a result after cold launch or an interrupted callback.
    func resume(manager: iOSNavigationManager) {
        // A cold URL may arrive before a scene's root presenter is in its window.
        // Keep its saved-note/result UI queued until scene attachment or activation.
        for key in Array(presentationQueues.keys) { drainPresentations(key: key) }
        guard let store = try? MiniAppBridgeStore(),
              let results = try? store.pendingResults(sourceAppID: Self.sourceAppID) else { return }
        let currentLibrary = AnnotationRepository.shared.dbURL?
            .standardizedFileURL.resolvingSymlinksInPath().path
        for result in results where !reportedFailures.suppresses(result.requestID, currentLibrary: currentLibrary) {
            consume(result, store: store, fallbackManager: manager)
        }
    }

    private func recordFailure(_ error: Error, requestID: UUID, originalLibrary: String?) {
        switch error {
        case OtzariaMiniAppsError.differentLibrary:
            reportedFailures.insert(requestID, retryWhenLibrary: originalLibrary)
        default:
            reportedFailures.insert(requestID)
        }
    }

    @discardableResult
    func receive(_ url: URL, manager: iOSNavigationManager) -> Bool {
        guard url.scheme == Self.callbackURL.scheme, url.host == Self.callbackURL.host else { return false }
        guard let id = MiniAppBridgeStore.requestID(from: url) else { return true }
        do {
            let store = try MiniAppBridgeStore()
            // A repeated URL for an already acknowledged edit must be a no-op.
            guard let result = try store.pendingResults(sourceAppID: Self.sourceAppID)
                .first(where: { $0.requestID == id }) else { return true }
            reportedFailures.remove(id)
            consume(result, store: store, fallbackManager: manager)
        } catch { show(error: error, sourceView: nil) }
        return true
    }

    func showReader(sourceText: String, range: NSRange, reader: ReaderViewModel, textView: UITextView) {
        do {
            guard LibraryStudyTextRanges.sameBytes(sourceText, reader.contentText), textView.window != nil,
                  let swiftRange = Range(range, in: sourceText) else { throw MiniAppBridgeError.invalidSelection }
            let selectedText = String(sourceText[swiftRange])
            let draft = try reader.makeAnnotationDraft(in: range, mode: .highlight,
                sourceText: sourceText, color: UserDefaults.standard.recentHighlightColors.first ?? .yellow)
            let document = try OtzariaMiniAppsDocument(annotation: draft, draft: "", selection: nil,
                isReaderSelection: true, editorID: nil, title: reader.currentBook?.book ?? "")
            let selection = MiniAppTextSelection(location: range.location, length: range.length, text: selectedText)
            present(document: document, inputText: selectedText, sourceText: sourceText,
                sourceSelection: selection, sourceView: textView)
        } catch { show(error: error, sourceView: textView) }
    }

    /// A study fragment supplies its real persisted draft and canonical target.
    /// Selection offsets belong to this document, never to the parent reader.
    func showStudySelection(annotation: Annotation, sourceText: String, range: NSRange,
                            title: String, textView: UITextView) {
        do {
            guard annotation.id == nil, annotation.backendLocator != nil, textView.window != nil,
                  let selectedText = LibraryStudyTextRanges.substring(sourceText, range: range),
                  !selectedText.isEmpty, LibraryStudyTextRanges.sameBytes(selectedText, annotation.context) else {
                throw MiniAppBridgeError.invalidSelection
            }
            let document = try OtzariaMiniAppsDocument(annotation: annotation, draft: "", selection: nil,
                isReaderSelection: true, editorID: nil, title: title)
            let selection = MiniAppTextSelection(location: range.location, length: range.length, text: selectedText)
            present(document: document, inputText: selectedText, sourceText: sourceText,
                sourceSelection: selection, sourceView: textView)
        } catch { show(error: error, sourceView: textView) }
    }

    func showEditor(annotation: Annotation, draft: String, selection: NSRange?,
                    editorID: UUID, textView: UITextView?) {
        do {
            let document = try OtzariaMiniAppsDocument(annotation: annotation, draft: draft,
                selection: selection, isReaderSelection: false, editorID: editorID,
                title: annotation.resolvedBookTitle)
            let input = document.selection.flatMap { $0.length > 0 ? $0.text : nil } ?? ""
            present(document: document, inputText: input, sourceText: draft,
                sourceSelection: document.selection, sourceView: textView)
        } catch { show(error: error, sourceView: textView) }
    }

    #if canImport(AnytypeOriginalEditor)
    func showOriginalEditor(annotation: Annotation, context: AnytypeOriginalEditorMiniAppsContext,
                            liveContext: AnytypeOriginalEditorMiniAppsContext,
                            files: [AnytypeOriginalEditorMiniAppsFile], editorID: UUID, sourceView: UIView) {
        do {
            var range: NSRange?
            if let location = context.documentSelectionLocation, let length = context.selectionLength,
               let selectedText = context.selectedText {
                let candidate = NSRange(location: location, length: length)
                if let swiftRange = Range(candidate, in: context.documentText),
                   context.documentText[swiftRange].utf8.elementsEqual(selectedText.utf8) { range = candidate }
            }
            let document = try OtzariaMiniAppsDocument(annotation: annotation, draft: context.documentText,
                selection: range, isReaderSelection: false, editorID: editorID, title: annotation.resolvedBookTitle)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            let nativeContext = String(decoding: try encoder.encode(context), as: UTF8.self)
            let store = try MiniAppBridgeStore()
            var remaining = OtzariaMiniAppsNativeFileBudget.maximumBytes
            var nativeFileBlocks: [String: String] = [:]
            let fileInputs = try files.map { file -> MiniAppContent in
                guard file.attachment.data.count <= remaining else { throw MiniAppBridgeError.invalidAttachment }
                remaining -= file.attachment.data.count
                let input = try store.writeAttachment(file.attachment.data,
                    name: file.attachment.name, typeIdentifier: file.attachment.typeIdentifier)
                guard let attachmentID = input.attachmentID else { throw MiniAppBridgeError.invalidAttachment }
                nativeFileBlocks[attachmentID.uuidString] = file.blockID
                return input
            }
            let fileContext = String(decoding: try encoder.encode(nativeFileBlocks), as: UTF8.self)
            present(document: document, inputText: context.selectedText ?? "", sourceText: context.documentText,
                sourceSelection: document.selection, sourceView: sourceView, additionalInputs: fileInputs,
                additionalMetadata: [Self.originalEditorMetadataKey: nativeContext,
                    "otzaria.original-editor.files.v1": fileContext], sourceKind: "native-annotation",
                requestedOperation: (context.selectedText?.isEmpty == false) ? .replaceSelection : .insert,
                onEnqueue: { [weak self] requestID in
                    self?.originalEditors[editorID]?.pending = .init(id: requestID,
                        durableContextJSON: nativeContext, liveContext: liveContext)
                })
        } catch { show(error: error, sourceView: sourceView) }
    }
    #endif

    private func present(document: OtzariaMiniAppsDocument, inputText: String, sourceText: String,
                         sourceSelection: MiniAppTextSelection?, sourceView: UIView?,
                         additionalInputs: [MiniAppContent] = [],
                         additionalMetadata: [String: String] = [:], sourceKind: String? = nil,
                         requestedOperation: MiniAppOperation? = nil, onEnqueue: @escaping (UUID) -> Void = { _ in }) {
        do {
            let store = try MiniAppBridgeStore()
            let scene = sourceView?.window?.windowScene
            let metadata = try document.metadata.merging(additionalMetadata) { original, _ in original }
            let source = MiniAppSourceContext(appID: Self.sourceAppID, displayName: (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Maayanot"),
                documentID: document.annotationUUID, documentTitle: document.title,
                selection: sourceSelection,
                documentText: sourceText, kind: sourceKind ?? (document.isReaderSelection ? "reader" : "annotation"),
                locator: document.locatorJSON, sceneID: scene?.session.persistentIdentifier,
                metadata: metadata)
            let callbacks = MiniAppCallbacks(success: Self.callbackURL, error: Self.callbackURL, cancel: Self.callbackURL)
            let operation: MiniAppOperation = requestedOperation ??
                (!document.isReaderSelection && (document.selection?.length ?? 0) > 0 ? .replaceSelection : .insert)
            guard let presenter = presenter(in: scene, sourceView: sourceView) else { throw OtzariaMiniAppsError.unavailable }
            let picker = MaayanotAddOnsSheet(store: store, source: source,
                inputs: [.init(kind: .text, text: inputText, typeIdentifier: "public.plain-text")] + additionalInputs,
                selectedText: inputText, operation: operation, callbacks: callbacks, onOpen: { [weak self] url in
                    // The sheet dismisses itself before invoking onOpen for a request.
                    if let requestID = MiniAppBridgeStore.requestID(from: url) { onEnqueue(requestID) }
                    UIApplication.shared.open(url, options: [:]) { opened in
                        if !opened {
                            Task { @MainActor in self?.show(error: OtzariaMiniAppsError.unavailable, sourceView: sourceView) }
                        }
                    }
                })
            let controller = UIHostingController(rootView: picker)
            controller.modalPresentationStyle = .pageSheet
            controller.sheetPresentationController?.detents = [.medium(), .large()]
            presenter.present(controller, animated: true)
        } catch { show(error: error, sourceView: sourceView) }
    }

    private func consume(_ result: MiniAppResult, store: MiniAppBridgeStore,
                         fallbackManager: iOSNavigationManager) {
        guard processing.insert(result.requestID).inserted else { return }
        var continuingAsynchronously = false
        var originalLibrary: String?
        defer { if !continuingAsynchronously { processing.remove(result.requestID) } }
        do {
            guard let request = try store.request(id: result.requestID),
                  request.source.appID == Self.sourceAppID else { throw MiniAppBridgeError.wrongSource }
            let sceneOwner = request.source.sceneID.flatMap { scenes[$0] }
            let manager = sceneOwner?.manager ?? fallbackManager
            let scene = sceneOwner?.scene ?? scenes.values.first(where: { $0.manager === manager })?.scene
            if result.status == .cancelled {
                _ = try store.acknowledgeResult(id: result.requestID, sourceAppID: Self.sourceAppID)
                return
            }
            if result.status == .error {
                display(result, store: store, scene: scene)
                return
            }
            if result.operation == .display || result.operation == .custom {
                display(result, store: store, scene: scene)
                return
            }
            let document = try OtzariaMiniAppsDocument.restore(from: request.source)
            originalLibrary = document.profile
            if try OtzariaMiniAppsPersistence.committed(result, document: document) != nil {
                _ = try store.acknowledgeResult(id: result.requestID, sourceAppID: Self.sourceAppID)
                return
            }
            if let contextJSON = request.source.metadata[Self.originalEditorMetadataKey] {
                #if canImport(AnytypeOriginalEditor)
                continuingAsynchronously = true
                receiveOriginal(result, document: document, contextJSON: contextJSON,
                    store: store, manager: manager, scene: scene)
                return
                #else
                throw OtzariaMiniAppsError.unavailable
                #endif
            }
            let editor = document.editorID.flatMap { editors[$0] }.flatMap {
                $0.currentText() == nil ? nil : $0
            }
            if let current = editor?.currentText(), !document.matchesDraftNote(current) {
                throw OtzariaMiniAppsError.changedDocument
            }
            let attachments = try retainAttachments(result, store: store)
            let text = try document.editedText(result, attachmentURLs: attachments)
            let commit = try OtzariaMiniAppsPersistence.apply(result, document: document, text: text)
            if !commit.replayed {
                AnnotationStore.shared.clearAllCaches()
                AnnotationStore.shared.events.send(.treeInvalidated)
                CloudKitSyncManager.shared.upload(annotations: [commit.annotation], trackPending: false)
                ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
                NotificationCenter.default.post(name: .torahInspectorNotesDidChange, object: nil)
            }
            // Acknowledge only after the original annotation transaction and receipt committed.
            _ = try store.acknowledgeResult(id: result.requestID, sourceAppID: Self.sourceAppID)
            if let editor { editor.didCommit(commit.annotation) }
            else { try showSavedNote(commit.annotation, profile: document.profile, requestID: result.requestID, manager: manager, scene: scene) }
        } catch {
            recordFailure(error, requestID: result.requestID, originalLibrary: originalLibrary)
            enqueuePresentation(requestID: result.requestID, scene: nil) { [weak self] finished in
                self?.presentError(error, sourceView: nil, onDismiss: finished) ?? false
            }
        }
    }

    #if canImport(AnytypeOriginalEditor)
    private func receiveOriginal(_ result: MiniAppResult, document: OtzariaMiniAppsDocument,
                                 contextJSON: String, store: MiniAppBridgeStore,
                                 manager: iOSNavigationManager, scene: UIWindowScene?) {
        if let id = document.editorID, let owner = originalEditors[id], let model = owner.model {
            // Only the issuing mount may preserve newer edits outside the captured targets.
            let live = owner.pending.flatMap { pending in
                pending.id == result.requestID && pending.durableContextJSON.utf8.elementsEqual(contextJSON.utf8)
                    ? pending.liveContext : nil
            }
            applyOriginal(result, document: document, contextJSON: contextJSON, liveContext: live,
                store: store, model: model, scene: scene)
            return
        }
        // A cold callback must mount the original native editor against its
        // actual saved row and the current scene's original workspace owner.
        enqueuePresentation(requestID: result.requestID, scene: scene) { [weak self] finished in
            guard let self, let presenter = self.presenter(in: scene) else { return false }
            let owner = scene.flatMap { self.scenes[$0.session.persistentIdentifier] }
                ?? self.scenes.values.first(where: { $0.manager === manager })
            guard let workspace = owner?.workspace else { return false }
            do {
                let annotation = try OtzariaMiniAppsPersistence.savedAnnotation(document: document)
                let model = AnnotationOriginalEditorProductionPresentation(
                    annotation: annotation, inspected: nil, workspace: workspace)
                model.onReady = { [weak self, weak model] in
                    guard let self, let model else { return }
                    self.applyOriginal(result, document: document, contextJSON: contextJSON,
                        store: store, model: model, scene: scene)
                }
                model.onOpenFailure = { [weak self] error in
                    self?.originalFailure(error, requestID: result.requestID, scene: scene)
                }
                let controller = OtzariaMiniAppsResultHost(rootView:
                    AnnotationOriginalEditorProductionView(model: model).interactiveDismissDisabled(true))
                controller.modalPresentationStyle = .fullScreen
                controller.isModalInPresentation = true
                controller.onDismiss = finished
                presenter.present(controller, animated: true)
                return true
            } catch {
                self.processing.remove(result.requestID)
                self.recordFailure(error, requestID: result.requestID, originalLibrary: document.profile)
                return self.presentError(error, sourceView: presenter.view, onDismiss: finished)
            }
        }
    }

    private func applyOriginal(_ result: MiniAppResult, document: OtzariaMiniAppsDocument,
                               contextJSON: String, liveContext: AnytypeOriginalEditorMiniAppsContext? = nil,
                               store: MiniAppBridgeStore, model: AnnotationOriginalEditorProductionPresentation,
                               scene: UIWindowScene?) {
        Task { [weak self, weak model] in
            guard let self else { return }
            defer { self.processing.remove(result.requestID) }
            do {
                guard let model,
                      model.annotation.ckRecordId == document.annotationUUID,
                      model.annotation.id == document.annotationID,
                      let expectedNativeAnnotationUUID = model.mount?.binding.annotationUUID else {
                    throw OtzariaMiniAppsError.missingDocument
                }
                let payload = try self.originalEditorPayload(result, store: store)
                let context = try liveContext ?? JSONDecoder().decode(AnytypeOriginalEditorMiniAppsContext.self,
                    from: Data(contextJSON.utf8))
                let outcome = try await model.applyMiniApps(result, context: context,
                    text: payload.text, attachments: payload.attachments)
                let receipt: AnnotationExchangeCommit
                switch outcome {
                case .committed(let saved): receipt = saved.receipt
                case .completedWithoutOwnership(let committed): receipt = committed
                }
                guard receipt.mutationID == result.requestID,
                      receipt.annotationUUID == expectedNativeAnnotationUUID else {
                    throw MiniAppBridgeError.conflictingResult
                }
                // The native archive and exact result receipt already committed
                // together. UI retirement cannot convert that commit into retry.
                _ = try store.acknowledgeResult(id: result.requestID, sourceAppID: Self.sourceAppID)
                ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
                NotificationCenter.default.post(name: .torahInspectorNotesDidChange, object: nil)
            } catch {
                self.originalFailure(error, requestID: result.requestID, scene: scene)
            }
        }
    }

    /// Keep files as native attachments. Durable copies retain returned bytes if
    /// native import or canonical save fails; the shared result stays pending.
    private func originalEditorPayload(_ result: MiniAppResult, store: MiniAppBridgeStore) throws
        -> (text: String, attachments: [AnytypeOriginalEditorMiniAppsAttachment]) {
        guard !result.items.isEmpty else { throw OtzariaMiniAppsError.noResult }
        var remaining = OtzariaMiniAppsNativeFileBudget.maximumBytes
        var text: [String] = []
        var attachments: [AnytypeOriginalEditorMiniAppsAttachment] = []
        for item in result.items {
            switch item.kind {
            case .file:
                guard let id = item.attachmentID, item.text == nil, item.url == nil else {
                    throw MiniAppBridgeError.invalidAttachment
                }
                let source = try store.attachmentURL(id: id)
                let bytes = try Self.readOriginalAttachment(at: source, maximumBytes: remaining)
                remaining -= bytes.count
                let attachment = try AnytypeOriginalEditorMiniAppsAttachment(data: bytes,
                    name: item.name ?? source.lastPathComponent,
                    typeIdentifier: item.typeIdentifier ?? "public.data")
                _ = try retainAttachment(bytes, id: id, name: attachment.name, requestID: result.requestID)
                attachments.append(attachment)
            case .text, .json:
                guard let value = item.text, item.attachmentID == nil else { throw OtzariaMiniAppsError.noResult }
                text.append(value)
            case .url:
                guard let value = item.url, item.attachmentID == nil else { throw OtzariaMiniAppsError.noResult }
                text.append(value.absoluteString)
            }
        }
        return (text.joined(separator: "\n"), attachments)
    }

    /// Read an immutable bounded snapshot through one no-follow descriptor.
    /// A changed/truncated file fails before any native document mutation.
    private static func readOriginalAttachment(at url: URL, maximumBytes: Int) throws -> Data {
        guard maximumBytes >= 0, maximumBytes <= OtzariaMiniAppsNativeFileBudget.maximumBytes else {
            throw MiniAppBridgeError.invalidAttachment
        }
        let descriptor = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw MiniAppBridgeError.invalidAttachment }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var before = stat()
        guard fstat(descriptor, &before) == 0, (before.st_mode & S_IFMT) == S_IFREG,
              before.st_size >= 0, before.st_size <= maximumBytes else {
            throw MiniAppBridgeError.invalidAttachment
        }
        let bytes = try handle.read(upToCount: maximumBytes + 1) ?? Data()
        var after = stat()
        guard bytes.count <= maximumBytes, bytes.count == before.st_size,
              fstat(descriptor, &after) == 0, before.st_size == after.st_size,
              before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec,
              before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec else {
            throw MiniAppBridgeError.invalidAttachment
        }
        return bytes
    }

    private func originalFailure(_ error: Error, requestID: UUID, scene: UIWindowScene?) {
        processing.remove(requestID)
        reportedFailures.insert(requestID)
        _ = presentError(error, sourceView: presenter(in: scene)?.view, onDismiss: {})
    }
    #endif

    func hasRetainedFiles(for annotation: Annotation) -> Bool {
        (try? OtzariaMiniAppsPersistence.retainedFiles(for: annotation).isEmpty) == false
    }

    /// The plain note keeps its original text/URL representation. This native
    /// action reopens committed files from the current private Documents root,
    /// so transport ACK and a cold application launch do not remove access.
    func shareRetainedFiles(for annotation: Annotation, sourceView: UIView?) {
        do {
            let references = try OtzariaMiniAppsPersistence.retainedFiles(for: annotation)
            guard !references.isEmpty else { throw OtzariaMiniAppsError.noResult }
            let documents = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                appropriateFor: nil, create: false).resolvingSymlinksInPath()
            let root = documents.appendingPathComponent("MiniApps", isDirectory: true)
            var files: [URL] = []
            for reference in references {
                guard let id = reference.content.attachmentID else { throw MiniAppBridgeError.invalidAttachment }
                let name = reference.content.name.map { URL(fileURLWithPath: $0).lastPathComponent }
                    ?? id.uuidString.lowercased()
                let path = root.appendingPathComponent(reference.requestID.uuidString, isDirectory: true)
                    .appendingPathComponent(id.uuidString + "-" + name)
                let values = try path.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true,
                      path.resolvingSymlinksInPath().path.hasPrefix(root.path + "/") else {
                    throw MiniAppBridgeError.invalidAttachment
                }
                if !files.contains(path) { files.append(path) }
            }
            let scene = sourceView?.window?.windowScene
            guard let presenter = presenter(in: scene, sourceView: sourceView) else {
                throw OtzariaMiniAppsError.unavailable
            }
            let activity = UIActivityViewController(activityItems: files, applicationActivities: nil)
            activity.view.accessibilityIdentifier = "otzaria-note-retained-files-share"
            if let popover = activity.popoverPresentationController {
                popover.sourceView = sourceView ?? presenter.view
                popover.sourceRect = (sourceView ?? presenter.view).bounds
            }
            presenter.present(activity, animated: true)
        } catch { show(error: error, sourceView: sourceView) }
    }

    private func retainAttachments(_ result: MiniAppResult, store: MiniAppBridgeStore) throws -> [UUID: URL] {
        var saved: [UUID: URL] = [:]
        for item in result.items {
            guard let id = item.attachmentID, saved[id] == nil else { continue }
            let source = try store.attachmentURL(id: id)
            let name = item.name.map {
                URL(fileURLWithPath: $0).lastPathComponent
            } ?? source.lastPathComponent
            let destination = try retainedAttachmentURL(id: id, name: name, requestID: result.requestID)
            try OtzariaMiniAppsAttachmentRetention.copy(from: source, to: destination)
            saved[id] = destination
        }
        return saved
    }

    private func retainAttachment(_ bytes: Data, id: UUID, name: String, requestID: UUID) throws -> URL {
        let destination = try retainedAttachmentURL(id: id, name: name, requestID: requestID)
        try bytes.write(to: destination, options: .atomic)
        return destination
    }

    private func retainedAttachmentURL(id: UUID, name: String, requestID: UUID) throws -> URL {
        let folder = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true).appendingPathComponent("MiniApps", isDirectory: true)
            .appendingPathComponent(requestID.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(id.uuidString + "-" + URL(fileURLWithPath: name).lastPathComponent)
    }

    private func enqueuePresentation(requestID: UUID, scene: UIWindowScene?,
                                     show: @escaping (@escaping () -> Void) -> Bool) {
        guard queuedResults.insert(requestID).inserted else { return }
        let target = scene ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })
        let key = target?.session.persistentIdentifier ?? "foreground"
        presentationQueues[key, default: []].append(.init(requestID: requestID, show: show))
        drainPresentations(key: key)
    }

    private func drainPresentations(key: String) {
        guard !presentingScenes.contains(key), let next = presentationQueues[key]?.first else { return }
        presentingScenes.insert(key)
        let shown = next.show { [weak self] in
            guard let self else { return }
            self.queuedResults.remove(next.requestID)
            self.presentingScenes.remove(key)
            Task { @MainActor [weak self] in self?.drainPresentations(key: key) }
        }
        if shown { presentationQueues[key]?.removeFirst() }
        else { presentingScenes.remove(key) }
    }

    private func showSavedNote(_ annotation: Annotation, profile: String, requestID: UUID,
                               manager: iOSNavigationManager, scene: UIWindowScene?) throws {
        let connection = try AnnotationRepository.shared.captureLocalEditorConnection()
        guard connection.databaseURL.standardizedFileURL.resolvingSymlinksInPath().path.utf8
            .elementsEqual(profile.utf8) else { throw OtzariaMiniAppsError.differentLibrary }
        func requireCurrentLibrary() throws {
            try connection.lifetime.requireCurrent()
            let current = try AnnotationRepository.shared.captureLocalEditorConnection()
            guard current.database === connection.database,
                  current.lifetime === connection.lifetime else {
                throw OtzariaMiniAppsError.differentLibrary
            }
        }
        func withCurrentLibrary(_ operation: () throws -> Void) throws {
            // Folder changes disconnect under this same original DB lock.
            // Do not hold the lifetime lock across Store callbacks: they reenter
            // repository state and publish the original cache/sync notifications.
            try connection.database.withSerializedAccess {
                try requireCurrentLibrary()
                try operation()
            }
        }
        enqueuePresentation(requestID: requestID, scene: scene) { [weak self] finished in
            guard let self, let presenter = self.presenter(in: scene) else { return false }
            do {
                try requireCurrentLibrary()
                if let book = manager.openTabs.first(where: { $0.book.id == annotation.bkId })?.book
                    ?? LibraryCatalogStore.shared.getBook([annotation.bkId]).first {
                    manager.openBook(book, options: OpenBookOptions(contentId: annotation.contentId,
                        annotationEvent: ReaderAnnotationEvent(annotation: annotation)))
                }
                try requireCurrentLibrary()
                let editor = iOSAnnotationEditorSheet(annotation: annotation,
                    onSave: { edited in try withCurrentLibrary {
                        try AnnotationStore.shared.updateAnnotation(edited)
                    } },
                    onDelete: { id in try withCurrentLibrary {
                        try AnnotationStore.shared.deleteAnnotation(id: id)
                    } })
                let controller = OtzariaMiniAppsResultHost(rootView: editor)
                controller.onDismiss = finished
                controller.modalPresentationStyle = .pageSheet
                controller.sheetPresentationController?.detents = [.medium(), .large()]
                presenter.present(controller, animated: true)
                return true
            } catch {
                return self.presentError(error, sourceView: presenter.view, onDismiss: finished)
            }
        }
    }

    private func display(_ result: MiniAppResult, store: MiniAppBridgeStore, scene: UIWindowScene?) {
        enqueuePresentation(requestID: result.requestID, scene: scene) { [weak self] finished in
            guard let self, let presenter = self.presenter(in: scene) else { return false }
            let files: [UUID: URL]
            do { files = try self.retainAttachments(result, store: store) }
            catch {
                self.reportedFailures.insert(result.requestID)
                return self.presentError(error, sourceView: presenter.view, onDismiss: finished)
            }
            let items: [Any] = result.items.compactMap { item in
                if let text = item.text { return text }
                if let url = item.url { return url }
                if let id = item.attachmentID { return files[id] }
                return nil
            }
            let acknowledge = {
                _ = try? store.acknowledgeResult(id: result.requestID, sourceAppID: Self.sourceAppID)
            }
            if !files.isEmpty {
                let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
                if let popover = activity.popoverPresentationController {
                    popover.sourceView = presenter.view
                    popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
                }
                activity.completionWithItemsHandler = { [weak activity] _, _, _, _ in
                    acknowledge()
                    if let activity { activity.dismiss(animated: true, completion: finished) }
                    else { finished() }
                }
                presenter.present(activity, animated: true)
            } else {
                let text = result.message ?? result.items.compactMap { $0.text ?? $0.url?.absoluteString }.joined(separator: "\n")
                let alert = UIAlertController(title: MaayanotName.addOns.text,
                    message: text.isEmpty ? String(localized: "Done") : text, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: String(localized: "Done"), style: .default) { [weak alert] _ in
                    acknowledge()
                    if let alert { alert.dismiss(animated: true, completion: finished) }
                    else { finished() }
                })
                presenter.present(alert, animated: true)
            }
            return true
        }
    }

    private func presenter(in scene: UIWindowScene?, sourceView: UIView? = nil) -> UIViewController? {
        var responder: UIResponder? = sourceView
        while let current = responder {
            if let controller = current as? UIViewController { return visiblePresenter(controller) }
            responder = current.next
        }
        let targetScene = scene ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })
        guard let root = targetScene?.windows.first(where: \.isKeyWindow)?.rootViewController
            ?? targetScene?.windows.first?.rootViewController else { return nil }
        return visiblePresenter(root)
    }

    private func visiblePresenter(_ controller: UIViewController) -> UIViewController? {
        let candidate = top(controller)
        guard candidate.viewIfLoaded?.window != nil else { return nil }
        return candidate
    }

    private func top(_ controller: UIViewController) -> UIViewController {
        if let presented = controller.presentedViewController, !presented.isBeingDismissed { return top(presented) }
        return controller
    }

    func show(error: Error, sourceView: UIView?) {
        _ = presentError(error, sourceView: sourceView, onDismiss: {})
    }

    private func presentError(_ error: Error, sourceView: UIView?, onDismiss: @escaping () -> Void) -> Bool {
        guard let presenter = presenter(in: sourceView?.window?.windowScene, sourceView: sourceView) else { return false }
        let alert = UIAlertController(title: MaayanotName.addOns.text,
            message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { [weak alert] _ in
            if let alert { alert.dismiss(animated: true, completion: onDismiss) }
            else { onDismiss() }
        })
        presenter.present(alert, animated: true)
        return true
    }
}

/// Programmatic Save/Cancel and interactive sheet dismissal both release the
/// per-scene result queue after the actual original editor has disappeared.
private final class OtzariaMiniAppsResultHost<Content: View>: UIHostingController<Content> {
    var onDismiss: (() -> Void)?
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if presentingViewController == nil || isBeingDismissed {
            let completion = onDismiss
            onDismiss = nil
            completion?()
        }
    }
}

/// The original Settings navigation embeds the exact shared preferences UI.
/// It does not manufacture a source request just to edit the catalog.
@MainActor
struct OtzariaMiniAppsPreferences: View {
    @State private var model: MaayanotAddOnsModel?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let model {
                MaayanotAddOnsSettingsList(model: model)
            } else {
                ThemeView {
                    if let errorMessage {
                        ContentUnavailableView {
                            Label(MaayanotName.addOns.text, systemImage: "square.grid.2x2")
                        } description: { Text(errorMessage) }
                    } else {
                        ProgressView()
                    }
                }
                .navigationTitle(MaayanotName.addOns.text)
            }
        }
        .task {
            guard model == nil, errorMessage == nil else { return }
            do { model = MaayanotAddOnsModel(store: try MiniAppBridgeStore()) }
            catch { errorMessage = error.localizedDescription }
        }
    }
}

struct OtzariaMiniAppsSceneRegistration: UIViewRepresentable {
    @Environment(\.exact9401Workspace) private var workspace
    let manager: iOSNavigationManager
    func makeUIView(context: Context) -> RegistrationView {
        let view = RegistrationView()
        view.manager = manager
        view.workspace = workspace
        return view
    }
    func updateUIView(_ view: RegistrationView, context: Context) {
        view.manager = manager
        view.workspace = workspace
        view.register()
    }
    final class RegistrationView: UIView {
        weak var manager: iOSNavigationManager?
        weak var workspace: StudyWorkspaceNavigationAdapter?
        override func didMoveToWindow() { super.didMoveToWindow(); register() }
        func register() {
            guard let manager, let scene = window?.windowScene else { return }
            Task { @MainActor [weak workspace] in
                OtzariaMiniAppsCoordinator.shared.attach(manager: manager, scene: scene, workspace: workspace)
            }
        }
    }
}
#endif
