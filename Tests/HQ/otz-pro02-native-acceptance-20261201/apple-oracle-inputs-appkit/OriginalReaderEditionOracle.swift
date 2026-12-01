import Foundation
import CryptoKit
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#else
#error("Generate this source oracle with an original Apple SDK; Linux output is not admitted.")
#endif

private func digest(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
}
private func body(_ text: String) -> [String: Any] {
    ["sha256": digest(Data(text.utf8)), "utf8Bytes": text.utf8.count, "utf16Length": text.utf16.count]
}
private func coordinates(_ range: NSRange) -> [String: Int] {
    ["location": range.location, "length": range.length]
}
private func read(_ root: URL, _ name: String) throws -> Data {
    precondition(!name.contains("/") && !name.contains(".."))
    let url = root.appendingPathComponent(name).standardizedFileURL
    let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
    precondition(values.isRegularFile == true && values.isSymbolicLink == false &&
                 url.path == url.resolvingSymlinksInPath().path && (values.fileSize ?? Int.max) <= 2_000_000)
    return try Data(contentsOf: url)
}
@main
struct OriginalReaderEditionOracle {
    static func main() throws {
        precondition(CommandLine.arguments.count == 3)
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let inputBytes = try read(root, "INPUTS.json")
        let inputs = try JSONSerialization.jsonObject(with: inputBytes) as! [String: Any]
        precondition(inputs["sourceRevision"] as? String == "bd00d8d5812c2c59442c001811986c864efe9939")
        for item in inputs["closedFiles"] as! [[String: Any]] {
            let bytes = try read(root, item["path"] as! String)
            precondition(bytes.count == item["bytes"] as! Int && digest(bytes) == item["sha256"] as! String)
        }
        let contextBytes = try read(root, "original-search-context-oracle.json")
        precondition(digest(contextBytes) == "759e939ff99a27b58e3ddea7505855ff18ca8b80416bf1e12f3d24440cf66890")
        let context = try JSONSerialization.jsonObject(with: contextBytes) as! [String: Any]
        let oldSections = context["sections"] as! [[String: Any]]
        let defaults = UserDefaults.standard
        let originalFont = defaults.object(forKey: "textViewFontName")
        defer {
            if let originalFont { defaults.set(originalFont, forKey: "textViewFontName") }
            else { defaults.removeObject(forKey: "textViewFontName") }
        }
        var sections: [[String: Any]] = []
        for (index, stem) in ["psalms35-jps1917", "psalms35-rashi", "psalms35-koren"].enumerated() {
            let raw = try read(root, stem + ".json")
            let receiptBytes = try read(root, stem + "-receipt.json")
            let receipt = try JSONSerialization.jsonObject(with: receiptBytes) as! [String: Any]
            precondition(receipt["status"] as? Int == 200 && receipt["sha256"] as? String == digest(raw))
            let title = receipt["versionTitle"] as! String
            precondition(oldSections[index]["versionTitle"] as? String == title)
            let dto = try JSONDecoder().decode(SefariaTextsV3DTO.self, from: raw)
            let source = dto.versions.filter { $0.isSource == true }
            let selected = dto.versions.filter { $0.versionTitle == title && $0.language == "en" }
            precondition(source.count == 1 && selected.count == 1 && selected[0].isSource == false)
            let primary = source[0].text!.segmentStrings
            let translated = selected[0].text!.segmentStrings
            let section = SefariaSection(ref: dto.ref, heRef: dto.heRef, sectionRef: dto.sectionRef,
                indexTitle: dto.indexTitle, next: dto.next, prev: dto.prev, versions: dto.versions,
                linksBySegment: [], origin: .remote).asLibrarySection()
            precondition(section.locator.persistenceKey == "sefaria|Psalms|ref:Psalms 35")
            precondition(section.segments.count == 28 && primary.count == 28 && translated.count == 28)
            let oldSegments = oldSections[index]["segments"] as! [[String: Any]]
            for (i, segment) in section.segments.enumerated() {
                precondition(segment.primaryText == primary[i] && segment.translation == translated[i])
                precondition(segment.locator.persistenceKey == "sefaria|Psalms|ref:Psalms 35:\(i + 1)")
                precondition(digest(Data(segment.primaryText.readerPlainText.utf8)) == oldSegments[i]["sourceSHA256"] as? String)
                precondition(digest(Data(segment.translation!.readerPlainText.utf8)) == oldSegments[i]["translationSHA256"] as? String)
            }
            let focus = section.segments[16].locator
            var modes: [String: Any] = [:]
            for mode in [LibraryReaderTextMode.source, .translation, .both] {
                let model = LibraryReaderRenderModel(section: section, preferredMode: mode)
                precondition(model.mode == mode && model.renderedSegments.count == 28)
                let segment = model.renderedSegment(for: focus)!
                let multilingual: Bool
                switch mode {
                case .source: multilingual = model.capabilities.sourceDirection != .rightToLeft
                case .translation: multilingual = model.capabilities.translationDirection != .rightToLeft
                case .both: multilingual = true
                }
                var sealed: Data?
                var record: [String: Any] = [:]
                for font in ["KFGQPC Uthman Taha Naskh", "Al Bayan Plain", "DecoType Naskh"] {
                    defaults.textViewFontName = font
                    for showHarakat in [true, false] {
                        let processed = OriginalReaderBodyPipeline().processed(
                            text: model.text, showHarakat: showHarakat, isMultiLanguage: multilingual)
                        precondition(processed.sourceText == model.text)
                        let render = ArabicRenderResult(sourceText: processed.sourceText,
                            attributedString: NSAttributedString(string: processed.displayText),
                            replacementEvents: processed.replacementEvents, footnoteRanges: processed.footnoteRanges,
                            harakatEvents: processed.harakatEvents, cleaningEvents: processed.cleaningEvents)
                        let displayed = render.displayedRange(forSourceRange: segment.visualRange)
                        precondition(displayed.location >= 0 && displayed.length > 0 &&
                                     NSMaxRange(displayed) <= processed.displayText.utf16.count)
                        record = [
                            "sourceBody": body(model.text), "displayBody": body(processed.displayText),
                            "sourceFocusRange": coordinates(segment.visualRange),
                            "displayFocusRange": coordinates(displayed),
                            "focusLocator": focus.persistenceKey, "isMultiLanguage": multilingual,
                            "displayReferenceInHebrewUI": mode == .translation ? section.displayRef : section.heRef ?? section.displayRef,
                        ]
                        let bytes = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
                        if let sealed { precondition(bytes == sealed, "These sealed Psalms bodies/ranges must be independent of the original font-bracket and harakat preferences") }
                        else { sealed = bytes }
                    }
                }
                modes[mode.rawValue] = record
            }
            sections.append([
                "versionTitle": title, "language": "en",
                "stableID": oldSections[index]["stableID"] as! String,
                "sectionLocator": section.locator.persistenceKey, "segmentCount": section.segments.count,
                "sourceVersionTitle": source[0].versionTitle,
                "sourceVersionLanguage": source[0].language,
                "response": ["path": stem + ".json", "bytes": raw.count, "sha256": digest(raw)],
                "responseReceipt": ["path": stem + "-receipt.json", "bytes": receiptBytes.count, "sha256": digest(receiptBytes)],
                "requestURL": receipt["url"] as! String, "modes": modes,
            ])
        }
        let translationHashes = sections.map {
            (($0["modes"] as! [String: Any])["translation"] as! [String: Any])["displayBody"] as! [String: Any]
        }.map { $0["sha256"] as! String }
        precondition(Set(translationHashes).count == 3)
        let oracle: [String: Any] = [
            "schema": 1, "status": "ORIGINAL_APPLE_READER_CONTENT_ORACLE_ONLY_NOT_UI",
            "uiExecuted": false, "sourceRevision": inputs["sourceRevision"] as! String,
            "originalSearchContextSHA256": digest(contextBytes),
            "inputManifestSHA256": digest(inputBytes),
            "platform": ProcessInfo.processInfo.operatingSystemVersionString,
            "bodyScope": "Complete original content pipeline displayText; actual native UITextView is independently measured by XCTest.",
            "preferenceInvariantVariants": 6, "sections": sections,
        ]
        let data = try JSONSerialization.data(withJSONObject: oracle, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        let output = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
        precondition(!FileManager.default.fileExists(atPath: output.path), "Do not overwrite a sealed oracle")
        try data.write(to: output, options: .withoutOverwriting)
        print("ORIGINAL_READER_ORACLE_BYTES \(data.count) SHA256 \(digest(data)) UI_EXECUTED false")
    }
}
