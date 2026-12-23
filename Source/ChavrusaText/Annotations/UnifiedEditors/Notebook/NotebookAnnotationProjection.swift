#if os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
import Foundation
import NotebookKit

/// An exact source projection into the existing annotation envelope. The body
/// identifiers are Notebook's original NoteSyntax raw values; the bytes are
/// ordinary UTF-8 Markdown/AsciiDoc, without a second document serialization.
enum NotebookAnnotationProjection {
    static let projectionID = "annotation-note"
    static let formatVersion: Int64 = 1

    static var supportedFormats: Set<AnnotationLocalEditorBodyFormat> {
        get throws {
            Set(try NoteSyntax.allCases.map {
                try AnnotationLocalEditorBodyFormat(identifier: $0.rawValue, version: formatVersion)
            })
        }
    }

    static func source(in snapshot: AnnotationLocalEditorSnapshot) throws -> (String, NoteSyntax) {
        guard snapshot.source.exists, snapshot.source.annotationUUID == snapshot.annotationUUID else {
            throw NotebookEditorStorageError.notFound
        }
        guard let document = snapshot.document else {
            let source = snapshot.annotation.note ?? ""
            try validate(source)
            return (source, .markdown)
        }
        guard case .supported(let envelope, _) = document,
              envelope.annotationUUID == snapshot.annotationUUID,
              envelope.deletionState == .active,
              envelope.source == snapshot.source.metadata,
              snapshot.version?.sourceDigest == snapshot.source.digest,
              snapshot.version?.destinationsJSON == "[]" else {
            throw NotebookEditorStorageError.unsupportedProjection
        }
        guard let body = envelope.richBody else {
            let source = snapshot.annotation.note ?? ""
            try validate(source)
            return (source, .markdown)
        }
        guard body.formatVersion == formatVersion,
              let syntax = NoteSyntax(rawValue: body.format),
              let source = String(data: body.bytes, encoding: .utf8) else {
            // In particular, an Anytype archive is never replaced by its
            // secondary plain preview. The original opaque body stays intact.
            throw NotebookEditorStorageError.unsupportedProjection
        }
        try validate(source)
        return (source, syntax)
    }

    static func document(from snapshot: AnnotationLocalEditorSnapshot,
                         title: String? = nil) throws -> NotebookEditorDocument {
        let (source, syntax) = try source(in: snapshot)
        return NotebookEditorDocument(documentID: snapshot.annotationUUID.uuidString,
            projectionID: projectionID, revision: revision(snapshot),
            title: title ?? snapshot.annotation.resolvedBookTitle, source: source, syntax: syntax,
            assetBaseURL: nil,
            opaqueState: snapshot.document?.originalBytes ?? snapshot.source.canonicalBytes,
            capabilities: [.editSource])
    }

    static func revision(_ snapshot: AnnotationLocalEditorSnapshot) -> String {
        if let version = snapshot.version {
            return revision(number: snapshot.revision, payloadDigest: version.payloadDigest)
        }
        return "plain:\(snapshot.revision):\(snapshot.source.digest)"
    }

    static func revision(number: Int64, payloadDigest: String) -> String {
        "body:\(number):\(payloadDigest)"
    }

    static func body(source: String, syntax: NoteSyntax) throws -> TorahAnnotationEnvelope.RichBody {
        try validate(source)
        return .init(format: syntax.rawValue, formatVersion: formatVersion, bytes: Data(source.utf8))
    }

    static func preview(of source: String, syntax: NoteSyntax = .markdown) -> String {
        // The canonical complete source remains in richBody. Respect the
        // original 8 KiB secondary-preview budget without splitting UTF-8.
        var prefix = Data(readableText(of: source, syntax: syntax).utf8.prefix(8_192))
        while String(data: prefix, encoding: .utf8) == nil { prefix.removeLast() }
        return String(data: prefix, encoding: .utf8) ?? ""
    }

    /// True when the text says the same with no formatting at all, so the note
    /// can stay an ordinary one that the note sheet edits.
    static func isPlain(_ source: String, syntax: NoteSyntax) -> Bool {
        MarkdownParser.parse(source, syntax: syntax).lines.allSatisfy { line in
            switch line.kind {
            case .blank, .paragraph: line.spans.allSatisfy { $0.markers.isEmpty }
            default: false
            }
        }
    }

    /// The words as they read in the note. The lists, the study panel, search and
    /// sharing show this text, so it carries no Markdown marks.
    static func readableText(of source: String, syntax: NoteSyntax) -> String {
        guard !isPlain(source, syntax: syntax) else { return source }
        let string = source as NSString
        var lines: [String] = []
        for line in MarkdownParser.parse(source, syntax: syntax).lines {
            switch line.kind {
            case .fence, .mathDelimiter, .tableDelimiter, .frontmatterDelimiter, .frontmatter,
                 .thematicBreak, .markup, .comment:
                continue
            case .code, .math:
                lines.append(string.substring(with: line.range))
            case .tableHeader, .tableRow:
                lines.append(words(of: line, in: string).split(separator: "|")
                    .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    .joined(separator: " · "))
            case .listItem(let item):
                let mark = if item.isTask { item.mark.isClosed ? "☑ " : "☐ " }
                    else if case .ordered(let number, _) = item.marker { "\(number). " }
                    else { "• " }
                lines.append(String(repeating: "  ", count: max(0, item.level)) + mark + words(of: line, in: string))
            default:
                lines.append(words(of: line, in: string))
            }
        }
        let text = lines.joined(separator: "\n")
        // Marks alone, such as a single rule, would leave an apparently empty note.
        return text.contains { !$0.isWhitespace } ? text : source
    }

    private static func words(of line: MarkdownLine, in string: NSString) -> String {
        var hidden = IndexSet()
        for marker in line.spans.flatMap(\.markers) where marker.length > 0 {
            hidden.insert(integersIn: marker.location..<(marker.location + marker.length))
        }
        var kept = IndexSet(integersIn: line.content.location..<(line.content.location + line.content.length))
        kept.subtract(hidden)
        return kept.rangeView.map {
            string.substring(with: NSRange(location: $0.lowerBound, length: $0.count))
        }.joined()
    }

    /// Formatting this editor cannot read (an Anytype body, or a newer version's).
    static func isForeign(_ snapshot: AnnotationLocalEditorSnapshot) -> Bool {
        guard let document = snapshot.document else { return false }
        guard case .supported(let envelope, _) = document else { return true }
        return envelope.richBody != nil && documentType(in: snapshot) == nil
    }

    static func validate(_ source: String) throws {
        guard source.utf8.count <= TorahAnnotationPayloadLimits.maximumBodyBytes,
              !source.utf8.contains(0) else {
            throw NotebookEditorStorageError.unsupportedProjection
        }
    }

    static func documentType(in snapshot: AnnotationLocalEditorSnapshot) -> String? {
        guard case .supported(let envelope, _)? = snapshot.document,
              let body = envelope.richBody, body.formatVersion == formatVersion,
              let syntax = NoteSyntax(rawValue: body.format) else { return nil }
        return syntax == .markdown ? "text/markdown" : "text/asciidoc"
    }
}
#endif
