import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Host-drawn rows, headers and start page. Search, selection, keyboard and
/// accessibility stay with the palette.
@MainActor
public struct CommandPaletteStyle {
    let row: (CommandPaletteItem, Bool) -> AnyView
    let header: (String) -> AnyView
    /// Shown instead of results while the field is empty.
    let start: AnyView
    /// Replaces the magnifier of the search field, so that a host can show it working.
    let searchIcon: AnyView?

    public init(row: @escaping (CommandPaletteItem, Bool) -> AnyView, header: @escaping (String) -> AnyView, start: AnyView,
                searchIcon: AnyView? = nil) {
        self.row = row
        self.header = header
        self.start = start
        self.searchIcon = searchIcon
    }
}

/// The command palette: a search field, the matching commands in sections and a footer with the
/// keys to use.
///
/// - Type to search; matched characters are highlighted.
/// - ↑ and ↓ move the selection (skipping section headers, wrapping at the ends), ↩ runs the
///   selected command, ⎋ closes the palette. A click or tap runs a command too.
/// - With an empty search field, recently run commands are listed first.
///
/// Usually you show it with ``SwiftUI/View/commandPalette(isPresented:commands:recents:shortcut:placeholder:)``.
/// Use the view directly to put it somewhere else, or with
/// ``SwiftUI/View/commandPalette(isPresented:shortcut:palette:)`` to change its parameters.
@MainActor
public struct CommandPaletteView: View {
    private let commands: [Command]
    private let placeholder: String
    private let autofocus: Bool
    private let isActive: Bool
    private let drawsSurface: Bool
    private let showsFooter: Bool
    private let showsEscapeBadge: Bool
    private let queryBinding: Binding<String>?
    private let displaySectionTitle: (String) -> String
    private let emptyMessage: ((String) -> String)?
    private let style: CommandPaletteStyle?
    private let initialSelection: Command.ID?
    private let onDismiss: () -> Void

    @ObservedObject private var recents: RecentCommandsStore
    @State private var query: String
    @State private var selection: CommandPaletteSelection
    #if os(iOS)
    @State private var isSearchFieldFocused = false
    #else
    @FocusState private var isSearchFieldFocused: Bool
    #endif

    /// Creates a palette.
    /// - Parameters:
    ///   - commands: All commands, in the order they are listed when the search field is empty.
    ///   - recents: Where recently run commands are remembered; ``RecentCommandsStore/shared`` when `nil`.
    ///   - placeholder: The search field's placeholder.
    ///   - initialQuery: Text already in the search field, for example to restore a search.
    ///   - initialSelection: The id of the command selected first; the first command when `nil`.
    ///   - autofocus: Puts the cursor in the search field when the palette appears.
    ///   - isActive: Whether a retained palette may focus, receive input, or expose accessibility children.
    ///   - drawsSurface: Uses the original background and shadow; disable only when an outer host owns that surface.
    ///   - displaySectionTitle: Optional presentation of a section title without changing its identity.
    ///   - onDismiss: Called when the palette should close: after ⎋ and before a command runs.
    public init(
        commands: [Command],
        recents: RecentCommandsStore? = nil,
        placeholder: String = "Search for a command…",
        initialQuery: String = "",
        initialSelection: Command.ID? = nil,
        autofocus: Bool = true,
        isActive: Bool = true,
        drawsSurface: Bool = true,
        showsFooter: Bool = true,
        showsEscapeBadge: Bool = true,
        queryBinding: Binding<String>? = nil,
        displaySectionTitle: @escaping (String) -> String = { $0 },
        emptyMessage: ((String) -> String)? = nil,
        style: CommandPaletteStyle? = nil,
        onDismiss: @escaping () -> Void = {}
    ) {
        let store = recents ?? .shared
        self.commands = commands
        self.placeholder = placeholder
        self.autofocus = autofocus
        self.isActive = isActive
        self.drawsSurface = drawsSurface
        self.showsFooter = showsFooter
        self.showsEscapeBadge = showsEscapeBadge
        self.queryBinding = queryBinding
        self.displaySectionTitle = displaySectionTitle
        self.emptyMessage = emptyMessage
        self.style = style
        self.onDismiss = onDismiss
        self._recents = ObservedObject(wrappedValue: store)
        self._query = State(initialValue: queryBinding?.wrappedValue ?? initialQuery)

        // A host with its own style may list thousands of commands and make this view again on
        // every frame of its opening. Its rows are made once, when the view appears.
        let rows = style != nil ? [] : CommandPaletteResults.rows(for: CommandPaletteResults.sections(
            for: queryBinding?.wrappedValue ?? initialQuery, in: commands, recentIDs: store.ids
        ))
        self.initialSelection = initialSelection
        var selection = CommandPaletteSelection(rows: rows)
        if let initialSelection {
            selection.select(commandID: initialSelection)
        }
        self._selection = State(initialValue: selection)
    }

    public var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            results
            if showsFooter {
                Divider()
                footer
            }
        }
        .frame(maxWidth: 640)
        .modifier(CommandPaletteSurface(isEnabled: drawsSurface))
        .allowsHitTesting(isActive)
        .accessibilityHidden(!isActive)
        .task(id: isActive) {
            // A morph host retains this view while collapsed. Cancelled opens
            // must not reclaim keyboard focus after a rapid close.
            guard isActive else { isSearchFieldFocused = false; return }
            guard autofocus else { return }
            await Task.yield()
            guard !Task.isCancelled else { return }
            isSearchFieldFocused = true
        }
        .onAppear {
            guard style != nil, selection.rows.isEmpty else { return }
            selection.update(rows: makeRows())
            if let initialSelection { selection.select(commandID: initialSelection) }
        }
        .onChange(of: queryBinding?.wrappedValue) { _, value in
            if let value, value != query { query = value }
        }
        .onChange(of: query) { _, _ in
            if queryBinding?.wrappedValue != query { queryBinding?.wrappedValue = query }
            // A new search selects its best match.
            selection.update(rows: makeRows())
        }
        .onChange(of: commands) { _, _ in
            selection.update(rows: makeRows(), keepingSelection: true)
        }
        .onChange(of: recents.ids) { _, _ in
            selection.update(rows: makeRows(), keepingSelection: true)
        }
        #if os(macOS)
        .onExitCommand { if isActive { onDismiss() } }
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Command palette"))
    }

    // MARK: - Search field

    private var searchField: some View {
        HStack(spacing: 10) {
            if let icon = style?.searchIcon {
                icon
            } else {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            #if os(iOS)
            PaletteSearchTextField(text: $query, placeholder: placeholder,
                wantsFocus: isActive && isSearchFieldFocused,
                onFocusChange: { focused in
                    if isSearchFieldFocused != focused { isSearchFieldFocused = focused }
                },
                onSubmit: runSelection, onEscape: onDismiss,
                onUp: { selection.moveUp() }, onDown: { selection.moveDown() })
            #else
            TextField(placeholder, text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 20))
                .focused($isSearchFieldFocused)
                .autocorrectionDisabled()
                .onSubmit(runSelection)
                .onKeyPress(.downArrow) {
                    selection.moveDown()
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    selection.moveUp()
                    return .handled
                }
                .onKeyPress(.escape) {
                    onDismiss()
                    return .handled
                }
            #endif

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear search"))
            }

            Button(action: onDismiss) {
                if showsEscapeBadge {
                    KeyCap(label: "esc")
                } else {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                }
            }
            .buttonStyle(.plain)
            #if os(iOS)
            // The focused UIKit field owns Escape. Keep the scene shortcut
            // available when focus leaves that field, without two owners.
            .keyboardShortcut(isActive && !isSearchFieldFocused ? KeyboardShortcut.cancelAction : nil)
            #else
            .keyboardShortcut(isActive ? KeyboardShortcut.cancelAction : nil)
            #endif
            .accessibilityLabel(Text("Close command palette"))
            .accessibilityIdentifier("command-palette-close")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
    }

    // MARK: - Results

    @ViewBuilder
    private var results: some View {
        if let style, query.allSatisfy(\.isWhitespace) {
            style.start
        } else if selection.rows.isEmpty {
            emptyState
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(selection.rows) { row in
                            switch row {
                            case .header(_, let title):
                                if let style { style.header(displaySectionTitle(title)) }
                                else { SectionHeaderView(title: displaySectionTitle(title)) }
                            case .command(let item):
                                Button {
                                    run(item)
                                } label: {
                                    if let style { style.row(item, item.id == selection.selectedRowID) }
                                    else { CommandRowView(item: item, isSelected: item.id == selection.selectedRowID) }
                                }
                                .buttonStyle(.plain)
                                .id(item.id)
                                .accessibilityIdentifier("command-palette-row-" + item.id)
                                .accessibilityAddTraits(item.id == selection.selectedRowID ? .isSelected : [])
                                .accessibilityRemoveTraits(item.command.role == .status ? .isButton : [])
                            }
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: style == nil ? 420 : .infinity)
                .onChange(of: selection.selectedRowID) { _, id in
                    guard let id else { return }
                    proxy.scrollTo(id)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.tertiary)
            Group {
                if let emptyMessage { Text(verbatim: emptyMessage(query)) }
                else { Text("No commands match “\(query)”") }
            }
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 14) {
            hint(["↑", "↓"], "Navigate")
            hint(["↩"], "Run")
            hint(["esc"], "Close")
            Spacer()
            Text(countLabel)
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private func hint(_ keys: [String], _ label: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            ForEach(keys, id: \.self) { KeyCap(label: $0) }
            Text(label)
                .foregroundStyle(.secondary)
        }
    }

    private var countLabel: String {
        let count = Set(selection.rows.compactMap { $0.item?.command.id }).count
        return String(localized: "\(count) commands", comment: "Number of distinct commands shown in the command palette.")
    }

    // MARK: - Actions

    private func makeRows() -> [CommandPaletteRow] {
        // The start page stands in place of the list.
        if style != nil, query.allSatisfy(\.isWhitespace) { return [] }
        return CommandPaletteResults.rows(for: CommandPaletteResults.sections(
            for: query, in: commands, recentIDs: recents.ids
        ))
    }

    private func runSelection() {
        guard isActive else { return }
        // The start page shows no selection, so Return must not open one.
        guard style == nil || !query.allSatisfy(\.isWhitespace) else { return }
        guard let item = selection.selectedItem else { return }
        run(item)
    }

    /// Remembers the command, closes the palette, then runs the command.
    private func run(_ item: CommandPaletteItem) {
        guard isActive else { return }
        // Metadata equality can retain a row whose action has since changed.
        guard let command = commands.first(where: { $0.id == item.command.id }), command.role != .status else { return }
        guard command.role == .run else { command.action(); return }
        recents.record(command)
        onDismiss()
        command.action()
    }
}


private struct CommandPaletteSurface: ViewModifier {
    let isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .paletteBackground(cornerRadius: 22)
                .shadow(color: .black.opacity(0.22), radius: 30, y: 14)
        } else {
            content
        }
    }
}

#if os(iOS)
/// The palette's actual text input owns keyboard commands, rather than relying
/// on an ancestor hosting controller while text input has keyboard focus.
@MainActor
private struct PaletteSearchTextField: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let wantsFocus: Bool
    let onFocusChange: (Bool) -> Void
    let onSubmit: () -> Void
    let onEscape: () -> Void
    let onUp: () -> Void
    let onDown: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PaletteTextField {
        let field = PaletteTextField()
        field.borderStyle = .none
        field.backgroundColor = .clear
        field.font = .systemFont(ofSize: 20)
        field.textColor = .label
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.returnKeyType = .go
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: PaletteTextField, context: Context) {
        context.coordinator.parent = self
        if field.text != text, field.markedTextRange == nil { field.text = text }
        field.placeholder = placeholder
        field.accessibilityLabel = placeholder
        field.textAlignment = context.environment.layoutDirection == .rightToLeft ? .right : .left
        field.semanticContentAttribute = context.environment.layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        field.onEscape = onEscape
        field.onUp = onUp
        field.onDown = onDown
        field.wantsFocus = wantsFocus
        field.reconcileFocus()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PaletteTextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? max(0, uiView.intrinsicContentSize.width), height: uiView.intrinsicContentSize.height)
    }

    static func dismantleUIView(_ field: PaletteTextField, coordinator: Coordinator) {
        #if DEBUG
        field.recordEscapeObservation(.dismantleBefore)
        #endif
        field.delegate = nil
        field.onEscape = nil
        field.onUp = nil
        field.onDown = nil
        field.resignFirstResponder()
        #if DEBUG
        field.recordEscapeObservation(.dismantleAfter)
        #endif
    }

    @MainActor final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: PaletteSearchTextField
        init(_ parent: PaletteSearchTextField) { self.parent = parent }

        @objc func editingChanged(_ field: UITextField) {
            let value = field.text ?? ""
            if parent.text != value { parent.text = value }
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            #if DEBUG
            (textField as? PaletteTextField)?.recordEscapeObservation(.focusBegin)
            #endif
            parent.onFocusChange(true)
        }
        func textFieldDidEndEditing(_ textField: UITextField) {
            #if DEBUG
            (textField as? PaletteTextField)?.recordEscapeObservation(.focusEnd)
            #endif
            parent.onFocusChange(false)
        }
        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            return false
        }
    }
}

@MainActor
private final class PaletteTextField: UITextField {
    var onEscape: (() -> Void)?
    var onUp: (() -> Void)?
    var onDown: (() -> Void)?
    var wantsFocus = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        #if DEBUG
        recordEscapeObservation(.attached)
        #endif
        reconcileFocus()
    }

    func reconcileFocus() {
        #if DEBUG
        recordEscapeObservation(.focusBefore)
        #endif
        guard window != nil else { return }
        if wantsFocus, !isFirstResponder { becomeFirstResponder() }
        else if !wantsFocus, isFirstResponder { resignFirstResponder() }
        #if DEBUG
        recordEscapeObservation(.focusAfter)
        #endif
    }

    override var keyCommands: [UIKeyCommand]? {
        #if DEBUG
        recordEscapeObservation(.keyCommands)
        #endif
        // Native calibration verifies dispatch of these field-owned arrow
        // commands while the SwiftUI cancel shortcut leaves the palette
        // visible. Register Escape on the same first responder, using a
        // palette-specific selector and priority over text/focus handling.
        let commands = [
            UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(dismissPaletteFromEscape(_:))),
            UIKeyCommand(input: UIKeyCommand.inputUpArrow, modifierFlags: [], action: #selector(up(_:))),
            UIKeyCommand(input: UIKeyCommand.inputDownArrow, modifierFlags: [], action: #selector(down(_:)))
        ]
        for command in commands { command.wantsPriorityOverSystemBehavior = true }
        return commands + (super.keyCommands ?? [])
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(dismissPaletteFromEscape(_:)) {
            #if DEBUG
            recordEscapeObservation(.canEscape,
                accepted: isFirstResponder && window?.isKeyWindow == true && onEscape != nil)
            #endif
            return isFirstResponder && window?.isKeyWindow == true && onEscape != nil
        }
        if action == #selector(up(_:)) || action == #selector(down(_:)) {
            return isFirstResponder && window != nil
        }
        return super.canPerformAction(action, withSender: sender)
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let remaining = presses.filter { $0.key?.keyCode != .keyboardEscape }
        #if DEBUG
        recordEscapeObservation(.presses, accepted: remaining.count != presses.count)
        #endif
        if remaining.count != presses.count { dismissFromKeyboard() }
        if !remaining.isEmpty { super.pressesBegan(Set(remaining), with: event) }
    }

    override func insertText(_ text: String) {
        // Accept Escape delivered directly through UIKeyInput or presses,
        // without inserting the control character in the query.
        #if DEBUG
        if text == "\u{1b}" { recordEscapeObservation(.insertEscape) }
        #endif
        if text == "\u{1b}" { dismissFromKeyboard() }
        else { super.insertText(text) }
    }

    private func dismissFromKeyboard() {
        #if DEBUG
        recordEscapeObservation(.dismissEnter)
        #endif
        guard isFirstResponder else { return }
        #if DEBUG
        recordEscapeObservation(.dismissAdmitted)
        #endif
        resignFirstResponder()
        #if DEBUG
        recordEscapeObservation(.dismissResigned)
        #endif
        onEscape?()
        #if DEBUG
        recordEscapeObservation(.dismissReturned)
        #endif
    }

    @objc private func dismissPaletteFromEscape(_ command: UIKeyCommand) {
        #if DEBUG
        recordEscapeObservation(.commandEscape)
        #endif
        dismissFromKeyboard()
    }
    @objc private func up(_ command: UIKeyCommand) { onUp?() }
    @objc private func down(_ command: UIKeyCommand) { onDown?() }

    #if DEBUG
    fileprivate enum EscapeObservationStage: String {
        case attached = "field.attached"
        case focusBefore = "field.focus.before"
        case focusAfter = "field.focus.after"
        case focusBegin = "field.didBegin"
        case focusEnd = "field.didEnd"
        case dismantleBefore = "field.dismantle.before"
        case dismantleAfter = "field.dismantle.after"
        case keyCommands = "key.commands"
        case canEscape = "key.can.escape"
        case presses = "key.presses"
        case insertEscape = "key.insert.escape"
        case commandEscape = "key.command.escape"
        case dismissEnter = "dismiss.enter"
        case dismissAdmitted = "dismiss.admitted"
        case dismissResigned = "dismiss.resigned"
        case dismissReturned = "dismiss.returned"
    }

    /// Disposable fixture observations only. The host consumes this notification
    /// through its existing persistent logger; no query or typed key is recorded.
    fileprivate func recordEscapeObservation(_ stage: EscapeObservationStage, accepted: Bool? = nil) {
        guard ProcessInfo.processInfo.environment["OTZARIA_DATA_PROFILE"] == "miniTest10",
              ProcessInfo.processInfo.arguments.contains("-CommandPaletteEscapeTraceEnabled"),
              UserDefaults.standard.bool(forKey: "CommandPaletteEscapeTraceEnabled"),
              let namespace = UserDefaults.standard.string(forKey: "studyWorkspaceTestingNamespace"),
              UUID(uuidString: namespace) != nil else { return }
        var fields: [String: Any] = [
            "stage": stage.rawValue,
            "firstResponder": isFirstResponder,
            "windowAttached": window != nil,
            "keyWindow": window?.isKeyWindow == true,
            "sceneForeground": window?.windowScene?.activationState == .foregroundActive,
            "hasCallback": onEscape != nil,
            "wantsFocus": wantsFocus
        ]
        if let accepted { fields["accepted"] = accepted }
        if stage == .insertEscape || stage == .commandEscape || (stage == .presses && accepted == true) {
            fields["escapeKeyCode"] = Int(UIKeyboardHIDUsage.keyboardEscape.rawValue)
        }
        NotificationCenter.default.post(
            name: Notification.Name("ChavrusaCommandPaletteEscapeObservation"),
            object: nil, userInfo: fields)
    }
    #endif
}

#endif
