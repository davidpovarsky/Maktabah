#if os(iOS)
import SwiftUI

extension LibraryStudyLayoutMode {
    /// UI-exposed modes: Book, Parallel, and Mikraot Gedolot (Page layout excluded for now).
    static var exposedStudyModes: [LibraryStudyLayoutMode] {
        [.book, .parallel, .integrated]
    }

    func title(locale: Locale) -> String {
        let name: MaayanotName = switch self {
        case .book: .layoutBook
        case .integrated: .layoutCommentariesBelow
        case .page: .layoutPage
        case .parallel: .layoutParallel
        }
        return name.text(locale: locale)
    }

    var icon: MaayanotIcon {
        switch self {
        case .book: .layoutBook
        case .integrated: .layoutCommentariesBelow
        case .page: .layoutPage
        case .parallel: .layoutParallel
        }
    }
}

@MainActor
extension ReaderViewModel {
    var studyLayoutPreferences: LibraryStudyLayoutPreferences {
        get {
            var value = LibraryStudyLayoutDefaults.shared.resolve(tab: readerState.studyLayout,
                work: studyLayoutWorkIdentity, categoryID: currentBook?.catId)
            // A saved default or the tab's last book may ask for a layout that
            // this book does not have.
            if [.integrated, .page].contains(value.mode), !hasMikraotGedolot { value.mode = .book }
            return value
        }
        set {
            let previous = studyLayoutPreferences
            var value = newValue.normalized(for: studyLayoutWorkIdentity)
            if previous.mode == .book && value.mode != .book {
                // Read a snapshot; saveCurrentState also clears pending search
                // and annotation events and is not a layout mutation API.
                readerState.scrollPosition = fetchScrollPosition?() ?? readerState.scrollPosition
                readerState.selectedRange = fetchSelectedRange?() ?? readerState.selectedRange
                value.entrySourceCharacterIndex = fetchVisibleSourceCharacterIndex?()
            }
            readerState.studyLayout = value
        }
    }

    var studyLayoutAvailable: Bool {
        let backend = BackendCoordinator.shared
        guard currentBook != nil, let work = studyLayoutWorkIdentity,
              work.backend == backend.activeBackendID, !backend.isTransitioning else { return false }
        return backend.activeCapabilities.contains(.reading) && backend.activeCapabilities.contains(.links)
    }

    private var hasMikraotGedolot: Bool {
        LibraryStudyGedolotBooks.contains(studyLayoutWorkIdentity, title: currentBook?.book)
    }

    /// The layouts to offer for the open book.
    var studyLayoutModes: [LibraryStudyLayoutMode] {
        LibraryStudyLayoutMode.exposedStudyModes.filter { $0 != .integrated || hasMikraotGedolot }
    }

    var studyLayoutWorkIdentity: TextLocator? {
        if let locator = currentBook?.backendLocator ?? currentLocator ?? backendSection?.locator { return locator }
        // The original Otzaria reading-unit path deliberately keeps native book
        // and line IDs rather than creating backend surrogate content records.
        guard BackendCoordinator.shared.activeBackendID == .otzaria, let book = currentBook else { return nil }
        return TextLocator(backend: .otzaria, workKey: "book:\(book.id)", position: .legacyLine(currentContentId))
    }

    func setStudyLayoutMode(_ mode: LibraryStudyLayoutMode) {
        guard mode == .book || studyLayoutAvailable, studyLayoutModes.contains(mode) else { return }
        var preferences = studyLayoutPreferences
        guard preferences.mode != mode else { return }
        preferences.mode = mode
        // The study surface owns semantic restoration into the current section.
        // Do not navigate to a stale saved source merely by changing a mode.
        studyLayoutPreferences = preferences
    }

    func setStudyLayoutMode(_ mode: LibraryStudyLayoutMode, for work: TextLocator?) {
        let current = studyLayoutWorkIdentity
        guard current?.backend == work?.backend,
              current?.workKey == work?.workKey else { return }
        setStudyLayoutMode(mode)
    }
}

/// An additive native menu inside the original reader's existing More menu.
struct LibraryStudyLayoutMenu: View {
    var viewModel: ReaderViewModel
    @Environment(\.locale) private var locale

    var body: some View {
        if viewModel.studyLayoutAvailable || viewModel.studyLayoutPreferences.mode != .book {
            let work = viewModel.studyLayoutWorkIdentity
            Menu {
                ForEach(viewModel.studyLayoutModes) { mode in
                    Button {
                        viewModel.setStudyLayoutMode(mode, for: work)
                    } label: {
                        Label(mode.title(locale: locale), icon: viewModel.studyLayoutPreferences.mode == mode ? .selected : mode.icon)
                    }
                    .disabled(mode != .book && !viewModel.studyLayoutAvailable)
                    .accessibilityIdentifier("reader-study-layout-\(mode.rawValue)")
                }
                if viewModel.studyLayoutPreferences.mode != .book {
                    Divider()
                    Button {
                        viewModel.studyCommentatorsPresented = true
                    } label: {
                        Label(StudyWorkspaceText(locale: locale)("Commentators…", "בחירת מפרשים…"), icon: .commentators)
                    }
                    .accessibilityIdentifier("reader-study-commentators")
                }
            } label: {
                Label(StudyWorkspaceText(locale: locale)(.studyLayout), icon: .studyLayout)
            }
            .accessibilityIdentifier("reader-study-layout-menu")
        }
    }
}

/// Uses the existing ThemeForm/ThemeSection presentation. Source typography
/// remains in its original controls; only commentary typography is added here.
struct LibraryStudyLayoutOptions: View {
    var viewModel: ReaderViewModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale
    @State private var savedMessage: String?

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private func binding<Value>(_ keyPath: WritableKeyPath<LibraryStudyLayoutPreferences, Value>) -> Binding<Value> {
        let work = viewModel.studyLayoutWorkIdentity
        return Binding(get: { viewModel.studyLayoutPreferences[keyPath: keyPath] }, set: { value in
            let current = viewModel.studyLayoutWorkIdentity
            guard current?.backend == work?.backend,
                  current?.workKey == work?.workKey else { return }
            var preferences = viewModel.studyLayoutPreferences
            preferences[keyPath: keyPath] = value
            viewModel.studyLayoutPreferences = preferences
        })
    }

    var body: some View {
        let work = viewModel.studyLayoutWorkIdentity
        ThemeSection(text(.studyLayout)) {
            Picker(selection: Binding(
                get: { viewModel.studyLayoutPreferences.mode },
                set: { viewModel.setStudyLayoutMode($0, for: work) }
            )) {
                ForEach(viewModel.studyLayoutModes) { mode in
                    Label(mode.title(locale: locale), icon: mode.icon).tag(mode)
                }
            } label: {
                Text(text("Layout", "פריסה"))
            } currentValueLabel: {
                // The word alone: with its icon, the largest text sizes cut the word.
                Text(viewModel.studyLayoutPreferences.mode.title(locale: locale))
            }
            .accessibilityIdentifier("reader-study-layout-picker")

            Picker(text("Commentary Columns", "עמודות מפרשים"), selection: binding(\.columns)) {
                Text(text("Automatic", "אוטומטי")).tag(0)
                ForEach(1...3, id: \.self) { count in Text(count.formatted()).tag(count) }
            }
            .accessibilityIdentifier("reader-study-columns")

            Picker(text("Commentary Font", "גופן המפרשים"), selection: binding(\.commentaryFontName)) {
                Text(text("Automatic", "אוטומטי")).tag(String?.none)
                ForEach(HebrewFont.allCases) { font in
                    Text(HebrewFont.title(for: font.rawValue, hebrew: locale.language.languageCode?.identifier == "he"))
                        .tag(String?.some(font.rawValue))
                }
            }
            .accessibilityIdentifier("reader-study-commentary-face")

            Stepper(value: Binding(get: { viewModel.studyLayoutPreferences.commentarySize },
                                   set: { binding(\.commentaryFontSize).wrappedValue = $0 }), in: 12...48, step: 1) {
                Text(text("Commentary Size", "גודל המפרשים") + ": " + Int(viewModel.studyLayoutPreferences.commentarySize).formatted())
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.75)
            }
            .accessibilityIdentifier("reader-study-commentary-font")

            Toggle(text("Follow the Source", "סנכרון למקור"), isOn: binding(\.syncEnabled))
                .accessibilityIdentifier("reader-study-sync")

            LabeledContent(text("Side Column Width", "רוחב עמודת צד")) {
                Slider(value: binding(\.sideFraction), in: 0.16...0.34, step: 0.01)
                    .accessibilityLabel(text("Side Column Width", "רוחב עמודת צד"))
                    .accessibilityValue(Int(viewModel.studyLayoutPreferences.sideFraction * 100).formatted() + "%")
                    .accessibilityIdentifier("reader-study-side-width")
            }

            Menu(text("Save Defaults", "שמירת ברירות מחדל")) {
                if let work = viewModel.studyLayoutWorkIdentity {
                    Button(text("For This Book", "לספר הזה")) {
                        guard let current = viewModel.studyLayoutWorkIdentity,
                              current.backend == work.backend,
                              current.workKey == work.workKey else { return }
                        let saved = LibraryStudyLayoutDefaults.shared.saveWork(viewModel.studyLayoutPreferences, work: work)
                        savedMessage = saved ? text("Defaults saved for this book.", "ברירות המחדל נשמרו לספר הזה.")
                            : text("Layout defaults could not be saved. Existing preferences were preserved.",
                                   "לא ניתן לשמור את ברירות המחדל. ההעדפות הקיימות נשמרו.")
                    }
                    if let category = viewModel.currentBook?.catId {
                        Button(text("Layout and Size for This Category", "פריסה וגודל לקטגוריה הזאת")) {
                            guard let current = viewModel.studyLayoutWorkIdentity,
                                  current.backend == work.backend,
                                  current.workKey == work.workKey,
                                  viewModel.currentBook?.catId == category else { return }
                            let saved = LibraryStudyLayoutDefaults.shared.saveCategory(viewModel.studyLayoutPreferences,
                                backend: work.backend, categoryID: category)
                            savedMessage = saved ? text("Layout defaults saved for this category.", "ברירות המחדל של הפריסה נשמרו לקטגוריה הזאת.")
                                : text("Layout defaults could not be saved. Existing preferences were preserved.",
                                       "לא ניתן לשמור את ברירות המחדל. ההעדפות הקיימות נשמרו.")
                        }
                    }
                }
                Button(text("Layout and Size for All Books", "פריסה וגודל לכל הספרים")) {
                    let current = viewModel.studyLayoutWorkIdentity
                    guard current?.backend == work?.backend,
                          current?.workKey == work?.workKey else { return }
                    let saved = LibraryStudyLayoutDefaults.shared.saveGlobal(viewModel.studyLayoutPreferences)
                    savedMessage = saved ? text("General layout defaults saved.", "ברירות המחדל הכלליות של הפריסה נשמרו.")
                        : text("Layout defaults could not be saved. Existing preferences were preserved.",
                               "לא ניתן לשמור את ברירות המחדל. ההעדפות הקיימות נשמרו.")
                }
            }
            .accessibilityIdentifier("reader-study-save-defaults")

            Button(text("Restore Saved Defaults", "שחזור ברירות המחדל השמורות")) {
                let current = viewModel.studyLayoutWorkIdentity
                guard current?.backend == work?.backend,
                      current?.workKey == work?.workKey else { return }
                viewModel.studyLayoutPreferences = LibraryStudyLayoutDefaults.shared.resolve(
                    work: viewModel.studyLayoutWorkIdentity, categoryID: viewModel.currentBook?.catId)
                savedMessage = nil
            }
            .accessibilityIdentifier("reader-study-restore-defaults")

            if let savedMessage {
                Text(savedMessage).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
#endif
