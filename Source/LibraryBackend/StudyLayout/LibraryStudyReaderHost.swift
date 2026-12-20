#if os(iOS)
import SwiftUI
#if canImport(iTorahBoardApple) && canImport(UnifiedBoardDocuments) && !MAKTABAH_EXTENSION
import iTorahBoardApple
import iTorahBoardKit
import UnifiedBoardDocuments
#if canImport(iTorah3DApple) && canImport(HanlinAgentCore) && canImport(HanlinPlatformContracts) && canImport(UnifiedSceneDocuments)
import iTorah3DKit
import iTorah3DApple
import HanlinAgentCore
import HanlinPlatformContracts
import UnifiedSceneDocuments

/// Reuse the conversation's registered scene tools and selected board capability.
@MainActor protocol ReaderSceneAccess: ReaderBoardAccess {
    func approveVisualization(_ snapshot: OtzariaReaderStudySnapshot) async throws -> Bool
    func askNavon(_ prompt: String, source: HanlinSceneSource?,
                  attachment: HanlinBoardReference?) async throws -> HanlinBoardReference
    func retainSceneDraft(_ draft: Scene3D)
}
#endif
#endif

#if os(iOS) && canImport(iTorahBoardApple) && canImport(UnifiedBoardDocuments) && !MAKTABAH_EXTENSION
/// Supplied by the active, enrolled account. Reborrow the native service for
/// every operation so that switching accounts cannot revive an old grant.
@MainActor
protocol ReaderBoardAccess: AnyObject, Sendable {
    func boards() async throws -> [UUID: String]
    func createBoard() async throws -> UUID
    func resolve(_ id: UUID) async throws -> BoardDocumentSession
    func mayEdit(_ board: BoardDocument) async throws -> Bool
    func approveCommit(_ board: BoardDocument, assets: [String: Data]) async throws -> Bool
    func assets(_ board: BoardDocument) async throws -> [String: Data]
    func approveSource(_ snapshot: OtzariaReaderStudySnapshot, board: BoardDocument) async throws -> Bool
    func navigate(_ anchor: OtzariaReaderSourceAnchor) async throws
    func retainDraft(_ session: BoardPaperSession)
}

private enum ReaderBoardKey: EnvironmentKey {
    static let defaultValue: (any ReaderBoardAccess)? = nil
}
extension EnvironmentValues {
    var readerBoards: (any ReaderBoardAccess)? {
        get { self[ReaderBoardKey.self] }
        set { self[ReaderBoardKey.self] = newValue }
    }
}

@available(iOS 27, *)
@MainActor
private struct ReaderBoardLayout<Reader: View>: View {
    let reader: ReaderViewModel
    @ViewBuilder let source: () -> Reader
    @Environment(\.readerBoards) private var access
    @Environment(\.layoutDirection) private var direction
    @State private var panel: BoardPaperSession?
    #if canImport(iTorah3DApple) && canImport(HanlinAgentCore) && canImport(HanlinPlatformContracts) && canImport(UnifiedSceneDocuments)
    @State private var scene: Scene3D?
    @State private var canEditScene = false
    @State private var scenePrompt = ""
    #endif
    private var showingContent: Bool {
        #if canImport(iTorah3DApple) && canImport(HanlinAgentCore) && canImport(HanlinPlatformContracts) && canImport(UnifiedSceneDocuments)
        if scene != nil { return true }
        #endif
        return panel != nil
    }
    @State private var revision: BoardDocumentSession.Revision?
    @State private var choices: [UUID: String] = [:]
    @State private var full = false
    @State private var fraction: CGFloat = 0.5
    @State private var busy = false
    @State private var failure = false
    @State private var selecting = false
    @GestureState private var displacement: CGFloat = 0

    var body: some View {
        Group {
            if access == nil {
                source()
            } else {
                mounted
            }
        }
        .onChange(of: access.map { ObjectIdentifier($0) }) { _, _ in
            panel = nil; revision = nil; choices = [:]
            #if canImport(iTorah3DApple) && canImport(HanlinAgentCore) && canImport(HanlinPlatformContracts) && canImport(UnifiedSceneDocuments)
            scene = nil; canEditScene = false; scenePrompt = ""
            #endif
        }
    }

    private var mounted: some View {
        GeometryReader { bounds in
            let split = bounds.size.width >= 680 && !full
            let factor: CGFloat = direction == .rightToLeft ? -1 : 1
            let width = bounds.size.width
            let pane = min(width * 0.7, max(width * 0.3, width * fraction + displacement * factor))
            HStack(spacing: 0) {
                source()
                    .frame(width: !showingContent ? width : (split ? pane : 0))
                    .clipped().accessibilityHidden(showingContent && !split)
                #if canImport(iTorah3DApple) && canImport(HanlinAgentCore) && canImport(HanlinPlatformContracts) && canImport(UnifiedSceneDocuments)
                if let scene, let host = access as? any ReaderSceneAccess {
                    scenePane(scene, host).disabled(busy)
                }
                #endif
                if let panel, let access {
                    if split {
                        Divider().frame(width: 16).contentShape(Rectangle())
                            .gesture(DragGesture(coordinateSpace: .global)
                                .updating($displacement) { value, state, _ in state = value.translation.width }
                                .onEnded { value in
                                    fraction = min(0.7, max(0.3, fraction + factor * value.translation.width / width))
                                })
                            .accessibilityLabel("רוחב המקור")
                            .accessibilityAdjustableAction { action in
                                fraction = min(0.7, max(0.3, fraction + (action == .increment ? 0.05 : -0.05)))
                            }
                    }
                    BoardPaperEditor(session: panel)
                        .disabled(busy)
                        .accessibilityIdentifier("reader-board-editor")
                        .onDisappear {
                            if self.panel === panel, panel.changeCount > 0 { access.retainDraft(panel) }
                        }
                }
            }
        }
        .toolbar {
            if let access {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        #if canImport(iTorah3DApple) && canImport(HanlinAgentCore) && canImport(HanlinPlatformContracts) && canImport(UnifiedSceneDocuments)
                        if let host = access as? any ReaderSceneAccess {
                            if let scene {
                                Button(full ? "לצד המקור" : "מסך מלא") { full.toggle() }
                                if canEditScene {
                                    Button("שמירה") { run { try await saveScene(scene,host) } }
                                }
                                Button("סגירה") {
                                    if scene.document != revision?.board { host.retainSceneDraft(scene) }
                                    self.scene = nil; revision = nil; scenePrompt = ""
                                }
                            } else if let panel {
                                Button("המחשה מהלוח") { run {
                                    if panel.changeCount > 0 { try await save(panel,host) }
                                    guard let board = self.panel?.base, let id = UUID(uuidString: board.id) else {
                                        throw BoardFailure.invalidScope
                                    }
                                    let ref = try HanlinBoardReference(boardID: id,revision: board.revision,
                                                                      selectedIDs: board.elements.map(\.id))
                                    try await askScene(host,"המר את הסקיצה להמחשה תלת־ממדית",nil,ref)
                                } }
                            } else {
                                Button("תמחיש לי את זה") { run { try await illustrate(host) } }
                            }
                        }
                        #endif
                        if let panel {
                            Button(full ? "לצד המקור" : "מסך מלא") { full.toggle() }
                            if panel.editable {
                                Button("הוספת מקור") { run { try await insertSource(panel, access) } }
                                Button("שמירה") { run { try await save(panel, access) } }
                            }
                            ForEach(panel.base.elements, id: \.id) { element in
                                if case .string(let encoded) = element.properties["iTorahSource"],
                                   let data = Data(base64Encoded: encoded),
                                   let anchor = try? JSONDecoder().decode(OtzariaReaderSourceAnchor.self, from: data) {
                                    Button(anchor.canonicalTitle) { run { try await access.navigate(anchor) } }
                                }
                            }
                            Button("סגירה") { panelClose(access) }
                        } else if !showingContent {
                            Button("לוח לצד המקור") { create(access, fullscreen: false) }
                            Button("לוח במסך מלא") { create(access, fullscreen: true) }
                            Button("הלוחות שלי") {
                                run { choices = try await access.boards(); selecting = true }
                            }
                        }
                    } label: { Label("לוח", systemImage: "rectangle.and.pencil.and.ellipsis") }
                    .disabled(busy)
                    .accessibilityIdentifier("reader-board-menu")
                }
            }
        }
        .confirmationDialog("הלוחות שלי", isPresented: $selecting) {
            if let access {
                ForEach(choices.keys.sorted { $0.uuidString < $1.uuidString }, id: \.self) { id in
                    Button(choices[id] ?? id.uuidString) { run { try await open(id, access) } }
                }
            }
        }
        .alert("פעולת הלוח נכשלה", isPresented: $failure) { Button("סגירה") {} }
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do { try await action() } catch { failure = true }
        }
    }

    private func panelClose(_ host: any ReaderBoardAccess) {
        if let panel, panel.changeCount > 0 { host.retainDraft(panel) }
        panel = nil; revision = nil
    }

    private func create(_ host: any ReaderBoardAccess, fullscreen: Bool) {
        run {
            let id = try await host.createBoard()
            try await open(id, host)
            full = fullscreen
        }
    }

    private func open(_ id: UUID, _ host: any ReaderBoardAccess) async throws {
        let store = try await host.resolve(id)
        guard let current = try await store.read(), UUID(uuidString: current.board.id) == id else {
            throw BoardFailure.invalidScope
        }
        #if canImport(iTorah3DApple) && canImport(HanlinAgentCore) && canImport(HanlinPlatformContracts) && canImport(UnifiedSceneDocuments)
        if current.board.elements.first?.kind == "scene3D" {
            guard host is any ReaderSceneAccess else { throw BoardFailure.unsupported }
            try await display(current,host)
            return
        }
        #endif
        let files = try await host.assets(current.board)
        let editable = try await host.mayEdit(current.board)
        guard access === host else { throw BoardFailure.invalidScope }
        panel = try BoardPaperSession(document: current.board, editable: editable, assets: files)
        revision = current
    }

    #if canImport(iTorah3DApple) && canImport(HanlinAgentCore) && canImport(HanlinPlatformContracts) && canImport(UnifiedSceneDocuments)
    private func illustrate(_ host: any ReaderSceneAccess) async throws {
        let capture = try await OtzariaReaderStudyCapture.capturePublishedContent(from: reader)
        let snapshot = try await capture.revalidatedSnapshot()
        guard try await host.approveVisualization(snapshot), access === host else { throw BoardFailure.invalidScope }
        let fresh = try await capture.revalidatedSnapshot()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard fresh.renderedText == snapshot.renderedText,
              try encoder.encode(fresh.anchor) == encoder.encode(snapshot.anchor) else { throw BoardFailure.conflict }
        let source = HanlinSceneSource(anchorID: try encoder.encode(fresh.anchor).base64EncodedString(),
                                       citation: fresh.anchor.canonicalTitle, excerpt: fresh.renderedText)
        try await askScene(host,"תמחיש לי את זה בתלת־ממד",source,nil)
    }

    private func askScene(_ host: any ReaderSceneAccess, _ prompt: String, _ source: HanlinSceneSource?,
                          _ ref: HanlinBoardReference?) async throws {
        guard access === host else { throw BoardFailure.invalidScope }
        let reply = try await host.askNavon(prompt,source: source,attachment: ref)
        let store = try await host.resolve(reply.boardID)
        guard let current = try await store.read(), current.board.revision == reply.revision,
              UUID(uuidString: current.board.id) == reply.boardID else { throw BoardFailure.conflict }
        try await display(current,host)
        scenePrompt = ""
    }

    private func display(_ current: BoardDocumentSession.Revision, _ host: any ReaderBoardAccess) async throws {
        let model = try Scene3D(document: current.board)
        let allowed = try await host.mayEdit(current.board)
        guard access === host else { throw BoardFailure.invalidScope }
        canEditScene = allowed; scene = model; revision = current; panel = nil
    }

    private func saveScene(_ model: Scene3D, _ host: any ReaderSceneAccess) async throws {
        guard let revision, let id = UUID(uuidString: model.document.id), access === host,
              try await host.approveCommit(model.document, assets: [:]) else { throw BoardFailure.invalidScope }
        let store = try await host.resolve(id)
        guard try await host.mayEdit(model.document), access === host else { throw BoardFailure.invalidScope }
        let saved = try await store.saveScene(model,against: revision,operationID: UUID(),serverReadableConsent: true)
        try await display(saved,host)
    }

    @ViewBuilder private func scenePane(_ model: Scene3D, _ host: any ReaderSceneAccess) -> some View {
        let open: (String) -> Void = { _ in
            run {
                guard case .object(let source) = model.metadata["studyAnchor"],
                      case .string(let encoded) = source["id"], let bytes = Data(base64Encoded: encoded),
                      access === host else { throw BoardFailure.invalidScope }
                try await host.navigate(JSONDecoder().decode(OtzariaReaderSourceAnchor.self,from: bytes))
            }
        }
        VStack {
            if canEditScene {
                Torah3DEditor(scene: Binding(get: { scene ?? model },set: { scene = $0 }),onOpenSource: open)
            } else { Torah3DViewer(scene: model,onOpenSource: open) }
            if case .array(let assumptions) = model.metadata["assumptions"] {
                ForEach(assumptions.indices,id: \.self) { i in
                    if case .string(let text) = assumptions[i] { Text("הנחה · \(text)") }
                }
            }
            HStack {
                TextField("נבון",text: $scenePrompt)
                Button("שליחה") { run {
                    guard let id = UUID(uuidString: model.document.id) else { throw BoardFailure.invalidScope }
                    let ref = try HanlinBoardReference(boardID: id,revision: model.document.revision)
                    try await askScene(host,scenePrompt,nil,ref)
                } }.disabled(scenePrompt.isEmpty || model.document != revision?.board)
            }
        }
        .onDisappear { if scene == model && model.document != revision?.board { host.retainSceneDraft(model) } }
    }
    #endif

    private func insertSource(_ editor: BoardPaperSession, _ host: any ReaderBoardAccess) async throws {
        if editor.changeCount > 0 { try await save(editor, host) }
        guard let current = panel, let revision else { throw BoardFailure.conflict }
        let capture = try await OtzariaReaderStudyCapture.capturePublishedContent(from: reader)
        let snapshot = try await capture.revalidatedSnapshot()
        guard try await host.approveSource(snapshot, board: current.base) else { throw BoardFailure.invalidScope }
        let descriptor = try OtzariaStudySourceDescriptor.validatingDTO(snapshot)
        let anchor = try OtzariaStudyCommunicationAdapter.anchor(from: descriptor)
        let encoder = JSONEncoder()
        let item = BoardElement(id: UUID().uuidString.lowercased(), kind: "text", x: 0.07, y: 0.1,
            width: 0.55, height: 0.22, properties: [
                "text": .string(snapshot.renderedText), "direction": .string("rtl"),
                "studyAnchorV2": try JSONDecoder().decode(BoardValue.self, from: encoder.encode(anchor)),
                "iTorahSource": .string(try encoder.encode(snapshot.anchor).base64EncodedString())
            ])
        try await apply(current, host, revision, [item], [], [:], capture)
    }

    private func save(_ editor: BoardPaperSession, _ host: any ReaderBoardAccess) async throws {
        guard let revision else { throw BoardFailure.invalidScope }
        let draft = try await editor.draft()
        let before = Dictionary(uniqueKeysWithValues: editor.base.elements.map { ($0.id,$0) })
        let ids = Set(draft.document.elements.map(\.id))
        let changes = draft.document.elements.filter { before[$0.id] != $0 }
        let removed = editor.base.elements.map(\.id).filter { !ids.contains($0) }
        guard !changes.isEmpty || !removed.isEmpty else { return }
        try await apply(editor, host, revision, changes, removed, draft.assets, nil)
    }

    private func apply(_ editor: BoardPaperSession, _ host: any ReaderBoardAccess,
                       _ original: BoardDocumentSession.Revision, _ changes: [BoardElement],
                       _ removed: [String], _ assets: [String:Data], _ capture: OtzariaReaderStudyCapture?) async throws {
        let board = editor.base
        guard let id = UUID(uuidString: board.id), try await host.approveCommit(board, assets: assets) else {
            throw BoardFailure.invalidScope
        }
        let store = try await host.resolve(id)
        guard try await host.mayEdit(board), access === host, panel === editor else { throw BoardFailure.invalidScope }
        _ = try await capture?.revalidatedSnapshot()
        let op = BoardOperation(operationID: UUID().uuidString, boardID: board.id,
                                expectedRevision: board.revision, upsert: changes, remove: removed)
        _ = try await store.apply(op, against: original, editableKinds: BoardDocument.portableKinds,
                                  serverReadableConsent: true)
        try await open(id, host)
    }
}
#endif

/// Additive content composition inside the original iOSReaderView. Navigation,
/// Inspector, toolbars, search and ordinary Book mode keep their existing owner.
struct LibraryStudyReaderHost<Original: View>: View {
    let viewModel: ReaderViewModel
    @ViewBuilder let original: () -> Original
    @Environment(iOSNavigationManager.self) private var navigation
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.layoutDirection) private var direction
    @Environment(\.locale) private var locale
    @State private var model = LibraryStudyLayoutController()
    @State private var retry = 0
    @State private var meetingVisible = false

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var preferences: LibraryStudyLayoutPreferences { viewModel.studyLayoutPreferences }
    private var selected: [String] { model.selectedGroupIDs(preferences) }
    private var belowSourceGroups: [String] {
        let right = preferences.rightGroupID.flatMap { selected.contains($0) ? $0 : nil } ?? selected.first
        let left = preferences.leftGroupID.flatMap { selected.contains($0) ? $0 : nil }
            ?? selected.first(where: { $0 != right })
        return selected.filter { $0 != right && $0 != left }
    }
    private var loadKey: String {
        "\(preferences.mode == .book)|\(LibraryStudyLayoutController.key(for: viewModel))|\(retry)"
    }

    var body: some View {
        #if canImport(iTorahBoardApple) && canImport(UnifiedBoardDocuments) && !MAKTABAH_EXTENSION
        if #available(iOS 27, *) {
            ReaderBoardLayout(reader: viewModel) { studyContent }
        } else {
            studyContent
        }
        #else
        studyContent
        #endif
    }

    private var studyContent: some View {
        Group {
            if preferences.mode == .book || !viewModel.studyLayoutAvailable {
                original()
            } else {
                GeometryReader { geometry in
                    let effective = effectiveMode(width: geometry.size.width)
                    let sourceIsCurrent = model.isCurrent(viewModel)
                    VStack(spacing: 0) {
                        if sourceIsCurrent {
                            contextBar(effective: effective)
                            Divider()
                        }
                        if !sourceIsCurrent || (model.isLoading && model.blocks.isEmpty) {
                            ProgressView(text("Loading text…", "טעינת הטקסט…"))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else if let error = model.error {
                            ContentUnavailableView {
                                Label(text("Text unavailable", "הטקסט אינו זמין"), systemImage: "book.closed")
                            } description: { Text(error) } actions: {
                                Button(text("Retry", "ניסיון נוסף")) { [sourceKey = loadKey] in
                                    guard isCurrent(sourceKey: sourceKey) else { return }
                                    reload()
                                }
                                Button(text("Return to Book", "חזרה לספר")) { [sourceKey = loadKey] in
                                    guard isCurrent(sourceKey: sourceKey) else { return }
                                    viewModel.setStudyLayoutMode(.book)
                                }
                            }
                        } else {
                            layout(effective, width: geometry.size.width)
                        }
                    }
                }
                .background(TextViewState.shared.backgroundColor.color)
                .accessibilityIdentifier("reader-study-surface-\(preferences.mode.rawValue)")
            }
        }
        #if canImport(iTorahCommunicationKit) && !MAKTABAH_EXTENSION
        .toolbar {
            ToolbarItem(placement:.secondaryAction) {
                Button { meetingVisible = true } label: {
                    Label(text("Study together", "חברותא"),systemImage:"person.2")
                }
            }
        }
        .sheet(isPresented:$meetingVisible) {
            OtzariaMeetingReaderPanel(meeting:navigation.readerMeeting,reader:viewModel)
        }
        #endif
        .task(id: loadKey) {
            guard preferences.mode != .book, viewModel.studyLayoutAvailable else { return }
            await model.load(viewModel)
        }
        .onChange(of: preferences.mode) { old, new in
            if old != .book, new == .book { model.restoreOriginalReader(viewModel) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .libraryBackendDataDidReload)) { _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: .activeLibraryBackendDidChange)) { _ in reload() }
    }

    private func effectiveMode(width: CGFloat) -> LibraryStudyLayoutMode {
        if dynamicType.isAccessibilitySize { return .integrated }
        let minimumSide = max(210, preferences.commentaryFontSize * 11)
        if preferences.mode == .page, width < minimumSide * 2 + 362 { return .integrated }
        if preferences.mode == .parallel, width < minimumSide + 326 { return .integrated }
        return preferences.mode
    }

    @ViewBuilder
    private func layout(_ mode: LibraryStudyLayoutMode, width: CGFloat) -> some View {
        switch mode {
        case .book: original()
        case .integrated:
            sourcePane(integrated: true, width: width)
        case .page:
            let minimumSide = max(210, preferences.commentaryFontSize * 11)
            let sideWidth = min((width - 362) / 2, max(minimumSide, width * preferences.sideFraction))
            HStack(spacing: 0) {
                commentaryPane(side: .left, width: sideWidth)
                    .frame(width: sideWidth).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(1)
                LibraryStudyPaneDivider(totalWidth: width, sign: 1, fraction: sideFraction)
                sourcePane(integrated: true, width: width - sideWidth * 2 - 32, groups: belowSourceGroups)
                    .frame(maxWidth: .infinity).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(3)
                LibraryStudyPaneDivider(totalWidth: width, sign: -1, fraction: sideFraction)
                commentaryPane(side: .right, width: sideWidth)
                    .frame(width: sideWidth).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(2)
            }
            .environment(\.layoutDirection, .leftToRight)
        case .parallel:
            let minimumSide = max(210, preferences.commentaryFontSize * 11)
            let commentaryWidth = min(width - 326, max(minimumSide, width * preferences.sideFraction * 2))
            HStack(spacing: 0) {
                commentaryPane(side: .all, width: commentaryWidth)
                    .frame(width: commentaryWidth).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(1)
                LibraryStudyPaneDivider(totalWidth: width * 2, sign: 1, fraction: sideFraction)
                sourcePane(integrated: false, width: width - commentaryWidth - 16)
                    .frame(maxWidth: .infinity).environment(\.layoutDirection, direction)
                    .accessibilitySortPriority(2)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func sourcePane(integrated: Bool, width: CGFloat, groups: [String]? = nil) -> some View {
        LibraryStudySourcePane(model: model, reader: viewModel, integrated: integrated,
            width: width, selectedGroups: groups ?? selected,
            sourceIsCurrent: { [sourceKey = loadKey] in isCurrent(sourceKey: sourceKey) },
            onOpen: { [sourceKey = loadKey] locator in
                open(locator, sourceKey: sourceKey)
            })
    }

    private func commentaryPane(side: LibraryStudyCommentaryPane.Side, width: CGFloat) -> some View {
        LibraryStudyCommentaryPane(model: model, reader: viewModel, side: side,
            selectedGroups: selected,
            sourceIsCurrent: { [sourceKey = loadKey] in isCurrent(sourceKey: sourceKey) },
            onOpen: { [sourceKey = loadKey] locator in
                open(locator, sourceKey: sourceKey)
            })
    }

    private var sideFraction: Binding<Double> {
        let sourceKey = loadKey
        return Binding(get: { preferences.sideFraction }, set: { value in
            guard isCurrent(sourceKey: sourceKey) else { return }
            var next = preferences; next.sideFraction = value; viewModel.studyLayoutPreferences = next
        })
    }

    private func contextBar(effective: LibraryStudyLayoutMode) -> some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(model.groups) { group in
                    Toggle(isOn: Binding(get: { selected.contains(group.id) }, set: { [sourceKey = loadKey] enabled in
                        guard isCurrent(sourceKey: sourceKey),
                              model.groups.contains(where: { $0.id == group.id }) else { return }
                        var next = preferences
                        var ids = selected.filter { $0 != group.id }
                        if enabled { ids.append(group.id) }
                        next.selectedGroupIDs = ids
                        viewModel.studyLayoutPreferences = next
                    })) {
                        Text(group.title + " (\(group.count))")
                    }
                    .accessibilityIdentifier("study-commentary-choice-\(group.id)")
                }
                if !model.groups.isEmpty {
                    Divider()
                    if selected.count > 1 {
                        Menu(text("Commentary Order", "סדר המפרשים")) {
                            ForEach(Array(selected.enumerated()), id: \.element) { index, id in
                                Menu(model.groups.first(where: { $0.id == id })?.title ?? id) {
                                    Button(text("Move Earlier", "הקדמה בסדר")) { [sourceKey = loadKey] in moveGroup(id, by: -1, sourceKey: sourceKey) }
                                        .disabled(index == 0)
                                    Button(text("Move Later", "דחייה בסדר")) { [sourceKey = loadKey] in moveGroup(id, by: 1, sourceKey: sourceKey) }
                                        .disabled(index == selected.count - 1)
                                }
                            }
                        }
                    }
                    Button(text("Default Commentaries", "מפרשי ברירת המחדל")) { [sourceKey = loadKey] in
                        guard isCurrent(sourceKey: sourceKey) else { return }
                        var next = preferences; next.selectedGroupIDs = nil; viewModel.studyLayoutPreferences = next
                    }
                    Button(text("Clear Selection", "ניקוי הבחירה")) { [sourceKey = loadKey] in
                        guard isCurrent(sourceKey: sourceKey) else { return }
                        var next = preferences; next.selectedGroupIDs = []; viewModel.studyLayoutPreferences = next
                    }
                }
            } label: {
                Label(text("Commentaries", "מפרשים") + " (\(selected.count))", systemImage: "text.book.closed")
            }
            .accessibilityIdentifier("study-commentary-selection")
            .disabled(model.groups.isEmpty)
            if model.isLoadingLinks { ProgressView().controlSize(.mini) }
            Spacer(minLength: 0)
            if effective != preferences.mode {
                Text(text("Adapted to available width", "פריסה מותאמת לרוחב המסך"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if model.linksError != nil {
                Button { [sourceKey = loadKey] in
                    guard isCurrent(sourceKey: sourceKey) else { return }
                    reload()
                } label: { Label(text("Retry", "ניסיון נוסף"), systemImage: "arrow.clockwise") }
            }
        }
        .font(.callout)
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private func reload() { model.retry(); retry += 1 }
    private func moveGroup(_ id: String, by delta: Int, sourceKey: String) {
        guard isCurrent(sourceKey: sourceKey) else { return }
        var groups = selected
        guard let index = groups.firstIndex(of: id), groups.indices.contains(index + delta) else { return }
        groups.swapAt(index, index + delta)
        var next = preferences; next.selectedGroupIDs = groups; viewModel.studyLayoutPreferences = next
    }
    /// Retained controls belong to the same task identity as their source.
    /// Retry changes that identity even when the canonical reader source is equal.
    private func isCurrent(sourceKey: String) -> Bool {
        sourceKey == loadKey && preferences.mode != .book
            && viewModel.studyLayoutAvailable && model.isCurrent(viewModel)
    }
    private func open(_ locator: TextLocator, sourceKey: String) {
        guard isCurrent(sourceKey: sourceKey) else { return }
        navigation.openTorahInspectorLocationInNewTab(locator)
    }
}
#endif
