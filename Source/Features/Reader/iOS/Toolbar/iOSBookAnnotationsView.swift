//
//  iOSBookAnnotationsView.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 28/05/26.
//

import SwiftUI

struct iOSBookAnnotationsView: View {
    let bookId: Int
    @Bindable var viewModel: BookAnnotationsViewModel
    let onSelect: (Annotation) -> Void
    var onUpdate: ((Annotation) throws -> Void)?
    var onDelete: ((Annotation) throws -> Void)?
    @Environment(\.dismiss) private var dismiss

    @State private var editingAnnotation: Annotation?

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                annotationLists
                    .accessibilityIdentifier("original-book-annotations-list")
                    .accessibilityValue(viewModel.hasLoaded ? "loaded" : "loading")
                    .onAppear {
                        guard let targetId = viewModel.scrollPositionId else { return }
                        proxy.scrollTo(targetId, anchor: .top)
                    }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .searchable(text: $viewModel.searchText, prompt: String(localized: .Annotation.searchAnnotations))
            .navigationTitle(MaayanotName.annotations.text)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: {
                        CloudKitSyncManager.shared.resetChangeToken()
                    }) {
                        Image(systemName: "arrow.counterclockwise.icloud")
                    }
                    .accessibilityLabel(String(localized: "Synchronize Data"))
                    .help(String(localized: "Synchronize Data"))
                }
            }
            .onAppear {
                if !viewModel.hasLoaded || viewModel.bookId != bookId {
                    Task { await viewModel.loadBookAnnotations(bookId: bookId) }
                }
            }
            .sheet(item: $editingAnnotation) { ann in
                iOSAnnotationEditorSheet(
                    annotation: ann,
                    onSave: { updated in
                        try updateAnnotation(updated)
                    },
                    onDelete: { _ in
                        do {
                            guard let onDelete else { throw AnnotationLocalEditorError.noConnection }
                            try onDelete(ann)
                            UINotificationFeedbackGenerator().notificationOccurred(.warning)
                        } catch {
                            UINotificationFeedbackGenerator().notificationOccurred(.error)
                            throw error
                        }
                    }
                )
                #if !MAKTABAH_EXTENSION
                .environment(\.annotationEditorReturnToReader, { dismiss() })
                #endif
            }
        }
    }

    var annotationLists: some View {
        ThemeList(viewModel.filteredAnnotations, id: \.stableId) { ann in
            Button(action: {
                viewModel.scrollPositionId = ann.stableId
                onSelect(ann)
            }) {
                VStack(alignment: .leading, spacing: 4) {
                    // A whole-chapter note has no marked words; no empty line for it.
                    if let quote = ann.quotedText {
                        iOSAutoDirectionLabel(
                            text: quote,
                            font: UIFont(name: ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 18) ?? .preferredFont(forTextStyle: .body),
                            color: .label,
                            lineLimit: 2
                        )
                    }

                    if let note = ann.note, !note.isEmpty {
                        iOSAutoDirectionLabel(text: note)
                    }

                    HStack {
                        Circle()
                            .fill(Color.effectiveAnnotationColor(hex: ann.colorHex, isUnderline: ann.type == .underline, defaultHighlight: .yellow))
                            .frame(width: 12, height: 12)

                        Text(
                            ann.type == .highlight
                                ? String(localized: .Annotation.highlight) : String(localized: "Underline")
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)

                        Spacer()

                        if let place = viewModel.passages[ann.stableId] ?? ann.pageText {
                            Text(verbatim: place)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .accessibilityIdentifier("original-book-annotation-" + String(ann.stableId))
            .contextMenu {
                Button {
                    editingAnnotation = ann
                } label: {
                    Label(String(localized: .Annotation.editAnnotation), systemImage: "pencil")
                }
                .accessibilityIdentifier("original-book-annotation-edit-" + String(ann.stableId))

                Button(role: .destructive) {
                    Task { await deleteAnnotation(ann) }
                } label: {
                    Label(String(localized: "Delete"), systemImage: "trash")
                }
            }
        }
        .listStyle(.plain)
        .background(Color.appBackground)
        .scrollPosition(id: $viewModel.scrollPositionId)
    }

    private func updateAnnotation(_ updated: Annotation) throws {
        do {
            guard let onUpdate else { throw AnnotationLocalEditorError.noConnection }
            try onUpdate(updated)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            throw error
        }
    }

    private func deleteAnnotation(_ annotation: Annotation) async {
        do {
            try onDelete?(annotation)
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

struct iOSAutoDirectionLabel: UIViewRepresentable {
    let text: String
    var font: UIFont = .preferredFont(forTextStyle: .caption1)
    var color: UIColor = .secondaryLabel
    var lineLimit: Int = 3

    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.numberOfLines = lineLimit
        label.lineBreakMode = .byTruncatingTail
        label.backgroundColor = .clear
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return label
    }

    func updateUIView(_ uiView: UILabel, context: Context) {
        uiView.numberOfLines = lineLimit
        let displayNote = text.truncatedForCellDisplay(maxCharacters: 350, maxNewlines: 5)
        uiView.attributedText = NSAttributedString.autoDirectionString(
            displayNote,
            font: font,
            color: color,
            lineBreakMode: .byTruncatingTail
        )
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UILabel, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else {
            return uiView.intrinsicContentSize
        }
        let fittingSize = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(fittingSize.height))
    }
}

#Preview {
    let vm = BookAnnotationsViewModel()
    return iOSBookAnnotationsView(
        bookId: 1,
        viewModel: vm,
        onSelect: { _ in }
    )
}
