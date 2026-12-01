#!/usr/bin/env python3
"""Stage a closed, byte-verified original Reader content oracle for Apple execution.
This never runs an app, fetches a provider, modifies product source, or dispatches a build.
"""
import argparse, hashlib, json, subprocess
from pathlib import Path

BASE = "bd00d8d5812c2c59442c001811986c864efe9939"
CONTEXT = "docs/hq-integration/wave2-20261127/search/native-context/sefaria-native-source-oracle.json"
CONTEXT_SHA = "759e939ff99a27b58e3ddea7505855ff18ca8b80416bf1e12f3d24440cf66890"
RAW = {
    "psalms35-jps1917": ("fdf3636978eb8c561d183939e44ae6ed9d8bb6c5962460f1d8c9aed2f6b2e8e5", 29652),
    "psalms35-rashi": ("786d5916a0f44be048b2660dd6a079709916d8af0688e7a96f23fd27a8c04ea0", 29686),
    "psalms35-koren": ("547b7394d5437541632f0ed6012899e3d0e1f32bddc7b05fae6cbf35cb04eb53", 29143),
}
def sha(data):
    return hashlib.sha256(data).hexdigest()

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", required=True, type=Path)
    ap.add_argument("--retained-raw", required=True, type=Path)
    ap.add_argument("--output", required=True, type=Path)
    args = ap.parse_args()
    repo, out = args.repo.resolve(), args.output.resolve()
    allowed = repo / "Tests/HQ/otz-pro02-native-acceptance-20261201"
    if not out.is_relative_to(allowed) or out == allowed:
        raise SystemExit("Output must be a new subdirectory of the assigned test scope")
    if out.exists():
        raise SystemExit("Refuse to overwrite a previously sealed oracle closure")
    out.mkdir(parents=True)
    source_manifest, fragments, generated, raw_files = {}, [], [], []
    def original(path):
        data = subprocess.check_output(["git", "show", BASE + ":" + path], cwd=repo)
        assert data == (repo / path).read_bytes(), "Baseline source differs: " + path
        source_manifest[path] = {"bytes": len(data), "sha256": sha(data)}
        return data.decode()
    def write(name, text):
        data = text.encode() if isinstance(text, str) else text
        (out / name).write_bytes(data)
        generated.append({"path": name, "bytes": len(data), "sha256": sha(data)})
    def fragment(path, start, end=None):
        text = original(path)
        assert text.count(start) == 1, (path, start)
        a = text.index(start)
        b = text.index(end, a) if end else len(text)
        value = text[a:b]
        fragments.append({"source": path, "byteOffset": len(text[:a].encode()),
                          "bytes": len(value.encode()), "sha256": sha(value.encode()),
                          "start": start, "end": end})
        return value
    for path in [
        "Source/LibraryBackend/LibraryBackendModels.swift",
        "Source/Sefaria/Domain/SefariaModels.swift",
        "Source/Sefaria/Network/SefariaDTOs.swift",
        "Source/Core/TextProcessing/String+Arabic.swift",
        "Source/Features/Reader/Models/ProcessedArabicContent.swift",
    ]:
        write(Path(path).name, original(path))
    renderer = "Source/Core/TextProcessing/ArabicTextRenderer.swift"
    mappings = fragment(renderer, "struct ArabicRenderResult {", "/// ArabicTextRenderer.swift - NEW FILE")
    processing = fragment(renderer, "        private func buildProcessedArabicContent(", "    func applyAnnotations(")
    honorific = fragment(renderer, "struct HonorificReplacementResult {")
    # The only new call bridge exposes an unchanged private original method to this
    # standalone source oracle. It is never compiled into the application.
    bridge = """final class OriginalReaderBodyPipeline {
    func processed(text: String, showHarakat: Bool, isMultiLanguage: Bool) -> ProcessedArabicContent {
        buildProcessedArabicContent(text: text, showHarakat: showHarakat,
                                    isMultiLanguage: isMultiLanguage, isImported: false)
    }
"""
    write("OriginalReaderBodyPipeline.swift", "import Foundation\n" + mappings +
          bridge + processing + "}\n\n" + honorific)
    cleaning = fragment("Source/Core/TextProcessing/String+TextCleaning.swift",
                        "//\n//  String+TextCleaning.swift", "    func replaceKutubCodes(")
    write("OriginalReaderTextCleaning.swift", cleaning + "}\n")
    font = fragment("Source/Core/Configuration/Typhography/ArabicFont.swift",
                    "enum ArabicFont: String, CaseIterable {", "    static func registerSingleFont(")
    preferences = fragment("Source/Core/Configuration/UserDefaults.swift",
                           "    var textViewFontName: String {", "    // MARK: - lineHeight")
    font_key = fragment("Source/Core/Configuration/UserDefaults.swift",
                        '        static let fontName = "textViewFontName"', "        static let backgroundColorLight")
    cleaned = fragment("Source/Features/Reader/Models/ReaderState.swift",
                       "struct CleanedTextResult {", "/// State untuk satu instance viewer")
    write("OriginalReaderBodyDependencies.swift", "import Foundation\n" + font + "}\n\n" +
          "extension UserDefaults {\n" + preferences + "    enum TextViewKeys {\n" + font_key +
          "    }\n}\n\n" + cleaned)
    # Retain the complete original attributed-string publication, though it is not
    # compiled in the content-only closure. Every post-construction mutation is
    # an attribute operation; the native test still measures the full real body.
    attribution = fragment(renderer, "    private func createAttributedString(",
                           "    private func applyAnnotation(")
    write("OriginalAttributedPublication.swift.txt", attribution)
    for path in [
        "Source/UI/iOS/Wrappers/iOSIbarotTextView.swift",
        "Source/Features/Reader/ViewModel/ReaderViewModel.swift",
        "Source/ChavrusaText/Testing/ReaderRenderedHighlightInspector.swift",
        "Source/ChavrusaText/Search/ReaderSearchContextCoordinator.swift",
    ]:
        original(path)  # Bind the original body/focus publication, without replacing it.
    for stem, (digest, size) in RAW.items():
        raw = (args.retained_raw / (stem + ".json")).read_bytes()
        receipt = (args.retained_raw / (stem + "-receipt.json")).read_bytes()
        value = json.loads(receipt)
        assert len(raw) == size and sha(raw) == digest
        assert value["sha256"] == digest and value["bytes"] == size and value["status"] == 200
        assert value["language"] == "en" and "version=english%7C" in value["url"]
        assert "fill_in_missing_segments=0&return_format=text_only" in value["url"]
        for name, data in [(stem + ".json", raw), (stem + "-receipt.json", receipt)]:
            write(name, data)
            raw_files.append({"path": name, "bytes": len(data), "sha256": sha(data)})
    context = (repo / CONTEXT).read_bytes()
    assert sha(context) == CONTEXT_SHA
    write("original-search-context-oracle.json", context)
    driver = allowed / "OriginalReaderEditionOracle.swift"
    write(driver.name, driver.read_bytes())
    manifest = {
        "schema": 1, "status": "STAGED_ORIGINAL_APPLE_CONTENT_ORACLE_NOT_EXECUTED",
        "sourceRevision": BASE, "originalSearchContextSHA256": CONTEXT_SHA,
        "nativeUIExecuted": False, "appleOracleExecuted": False,
        "sourceFiles": source_manifest, "exactFragments": fragments, "closedFiles": generated,
        "rawResponsesAndReceipts": raw_files,
        "extractionBoundary": "Original Reader content-processing methods and source/display range mapping are byte-identical. Only standalone access wrappers are added. Original attributed publication is retained for review. This is not an application or renderer/UI acceptance.",
    }
    data = (json.dumps(manifest, indent=2, sort_keys=True, ensure_ascii=False) + "\n").encode()
    (out / "INPUTS.json").write_bytes(data)
    print(json.dumps({"output": str(out), "manifestSHA256": sha(data),
                      "closedFiles": len(generated), "sourceFiles": len(source_manifest),
                      "nativeUIExecuted": False, "appleOracleExecuted": False}))

if __name__ == "__main__":
    main()
