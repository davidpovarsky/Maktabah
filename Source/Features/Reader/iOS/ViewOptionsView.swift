import SwiftUI
import UniformTypeIdentifiers

struct ViewOptionsView: View {
    @Environment(\.dismiss) private var dismiss

    var readerViewModel: ReaderViewModel? = nil

    var state = TextViewState.shared
    var userFontManager = UserFontManager.shared
    
    @State private var isImportingFont = false
    @State private var showImportError = false
    @State private var importErrorMessage = ""
    @State private var fontToDelete: String = ""

    var fontOptions: [String] {
        HebrewFont.allCases.map(\.rawValue) + ArabicFont.allCases.map(\.rawValue) + userFontManager.userFontNames
    }
    let lineHeights = [1.0, 1.1, 1.2, 1.3, 1.4, 1.5]

    /// Binding for CoreGraphics to Double/Float conversion
    private var fontSizeBinding: Binding<CGFloat> {
        Binding<CGFloat>(
            get: { state.fontSize },
            set: { state.changeFontSize(by: $0 - state.fontSize) }
        )
    }

    private var fontNameBinding: Binding<String> {
        Binding<String>(
            get: { state.fontName },
            set: { state.setFont($0) }
        )
    }

    private var lineHeightBinding: Binding<Double> {
        Binding<Double>(
            get: { state.lineHeight },
            set: { state.setLineHeight($0) }
        )
    }

    private var showHarakatBinding: Binding<Bool> {
        Binding<Bool>(
            get: { state.showHarakat },
            set: { if state.showHarakat != $0 { state.toggleHarakat() } }
        )
    }

    private var clickableAnnotationBinding: Binding<Bool> {
        Binding<Bool>(
            get: { state.clickableAnnotation },
            set: { state.setClickableAnnotation($0) }
        )
    }

    private var readerTextModeBinding: Binding<LibraryReaderTextMode> {
        Binding(
            get: { readerViewModel?.currentReaderTextMode ?? state.readerTextMode },
            set: { mode in
                if let readerViewModel {
                    readerViewModel.setReaderTextMode(mode)
                } else {
                    state.setReaderTextMode(mode)
                }
            }
        )
    }

    private func readerModeTitle(_ mode: LibraryReaderTextMode) -> String {
        switch mode {
        case .source: String(localized: "Source")
        case .translation: String(localized: "Translation")
        case .both: String(localized: "Both")
        }
    }

    private func readerModeSymbol(_ mode: LibraryReaderTextMode) -> String {
        switch mode {
        case .source: "doc.text"
        case .translation: "globe"
        case .both: "rectangle.split.2x1"
        }
    }

    private var enhancedUnderlineBinding: Binding<Bool> {
        Binding<Bool>(
            get: { state.enhancedUnderline },
            set: { state.setEnhancedUnderline($0) }
        )
    }
    var body: some View {
        NavigationStack {
            ThemeForm {
                if let readerViewModel, readerViewModel.studyLayoutAvailable {
                    LibraryStudyLayoutOptions(viewModel: readerViewModel)
                }

                ThemeSection("Typography") {
                    Picker("Font", systemImage: "textformat", selection: fontNameBinding) {
                        ForEach(fontOptions, id: \.self) { font in
                            Text(HebrewFont.title(for: font, hebrew: LibraryPresentationPolicy.prefersHebrew())).tag(font)
                        }
                    }

                    VStack(alignment: .leading) {
                        Label("Font Size: \(Int(state.fontSize))", systemImage: "textformat.size")
                        HStack {
                            Text("A").font(.system(size: 12))
                            Slider(value: fontSizeBinding, in: 14 ... 48, step: 2)
                            Text("A").font(.system(size: 24))
                        }
                    }

                    Picker("Line Height", systemImage: "arrow.up.and.down.text.horizontal", selection: lineHeightBinding) {
                        ForEach(lineHeights, id: \.self) { height in
                            Text(String(format: "%.1f", height)).tag(height)
                        }
                    }
                }

                ThemeSection("Fonts") {
                    Button("Import Font...", systemImage: "square.and.arrow.down.on.square") {
                        isImportingFont = true
                    }

                    if !userFontManager.userFontNames.isEmpty {
                        Picker("Delete Font", systemImage: "minus.circle", selection: $fontToDelete) {
                            Text("Select Font...").tag("")
                            ForEach(userFontManager.userFontNames, id: \.self) { font in
                                Text(font).tag(font)
                            }
                        }

                        if !fontToDelete.isEmpty {
                            Button(role: .destructive, action: {
                                let previousFontName = state.fontName
                                if previousFontName == fontToDelete {
                                    state.setFont(HebrewFont.source.rawValue)
                                }
                                switch userFontManager.deleteFont(named: fontToDelete) {
                                case .success:
                                    fontToDelete = ""
                                case .failure(let error):
                                    if previousFontName == fontToDelete {
                                        state.setFont(previousFontName)
                                    }
                                    importErrorMessage = error.localizedDescription
                                    showImportError = true
                                }
                            }) {
                                HStack {
                                    Image(systemName: "trash")
                                    Text("Delete \(fontToDelete)")
                                }
                            }
                        }
                    }
                }

                ThemeSection("Display") {
                    if let modes = readerViewModel?.availableReaderTextModes, !modes.isEmpty {
                        Picker(selection: readerTextModeBinding) {
                            ForEach(modes) { mode in
                                Label(readerModeTitle(mode), systemImage: readerModeSymbol(mode)).tag(mode)
                                    .accessibilityIdentifier("reader-text-mode-\(mode.rawValue)")
                            }
                        } label: {
                            Label("Text", systemImage: "character.book.closed.fill")
                        } currentValueLabel: {
                            // The word alone: the row sets a choice's icon against its word.
                            Text(readerModeTitle(readerTextModeBinding.wrappedValue))
                        }
                        .accessibilityIdentifier("reader-text-mode")
                    }
                    Toggle("Show Harakat", systemImage: "textformat.abc.dottedunderline", isOn: showHarakatBinding)
                    Toggle("Clickable Annotations", systemImage: "hand.tap", isOn: clickableAnnotationBinding)
                    Toggle("Enhanced Underline", systemImage: "underline", isOn: enhancedUnderlineBinding)
                }

                ThemeSection("Background") {
                    HStack(spacing: 20) {
                        ForEach(BackgroundColor.allCases) { item in
                            let isSelected = state.backgroundColorIndex == item.rawValue
                            Circle()
                                .fill(item.color)
                                .frame(width: 30, height: 30)
                                .overlay(
                                    Circle()
                                        .stroke(isSelected ? Color.blue : Color.secondary,
                                                lineWidth: isSelected ? 3 : 1)
                                )
                                .onTapGesture {
                                    state.setBackgroundColor(item)
                                }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            .navigationTitle("View Options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                    .accessibilityIdentifier("reader-options-close")
                }
            }
        }
        .preferredColorScheme(state.isDarkMode ? .dark : .light)
        .fileImporter(
            isPresented: $isImportingFont,
            allowedContentTypes: [.font],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                do {
                    let fontName = try userFontManager.importFont(from: url)
                    state.setFont(fontName)
                } catch {
                    importErrorMessage = error.localizedDescription
                    showImportError = true
                }
            case .failure(let error):
                importErrorMessage = error.localizedDescription
                showImportError = true
            }
        }
        .alert("Error", isPresented: $showImportError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(importErrorMessage)
        }
    }
}
