#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Production routing must not acquire a list of named commentaries.
if find Source -name '*.swift' ! -path '*/Tests/*' -exec awk '
    /^[^\/]*"[A-Za-z][^"]* on [A-Z][^"]*"/ { print FILENAME ":" FNR, $0 }
' {} + | grep .; then
    echo "Found a hard-coded commentary title in production" >&2
    exit 1
fi
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
# Compile the original cleaner and reader edit path without Apple UI imports.
{
    echo 'import Foundation'
    echo 'extension String {'
    echo 'private var replacementL: String { " ﴿" }; private var replacementR: String { "﴾ " }'
    sed -n '/^    func cleanedText() -> String {/,/^    }/p' Source/Core/TextProcessing/String+TextCleaning.swift
    echo '}'
    sed -n '/^struct LibraryStudyAnnotationScope:/,/^}/p' Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift
    echo 'extension CommentaryGlobalSearch {'
    sed -n '/^        func textVersionIntent(for book:/,/^        }/p' Source/ZayitSearch/UnifiedSearchSessionController.swift
    echo '}'
    echo 'extension CommentaryEditReader {'
    sed -n '/^    func searchTextVersion(/,/^    }/p' Source/Features/Reader/ViewModel/Extensions/Reader+iOS.swift
    sed -n '/^    func updateAnnotation(_ annotation: Annotation) throws {/,/^}/p' Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift
} > "$scratch/ReaderMethods.swift"
unzip -p Source/LibraryBackend/DefaultEditions.bundledata DefaultEditions.json > "$scratch/DefaultEditions.json"
swiftc -D SEFARIA_COMMENTARY_TESTS -swift-version 6 -j 6 \
    Source/LibraryBackend/{LibraryBackendModels,LibraryBackendProtocols,LibraryPresentationPolicy+Display}.swift \
    Source/ChavrusaText/Localization/{ChavrusaTextLocalizationResolver,TalmudHebrewAddressFormatter}.swift \
    Source/ChavrusaText/Navigation/{ReaderDestinationResolver,ReaderBackendPagingCoordinator}.swift \
    Source/Sefaria/Domain/{SefariaModels,SefariaNavigationParser}.swift \
    Source/Sefaria/Network/SefariaDTOs.swift Source/Sefaria/Offline/SefariaExportModels.swift \
    Source/SefariaEmbedded/Bridge/{SefariaJSRPCBridge,SefariaRPCModels,SefariaOriginalTextReadControl}.swift \
    Source/SefariaEmbedded/Adapters/SefariaEmbeddedTextAdapter.swift \
    Tests/HQ/sefaria-mobile-navigation/Boundary.swift \
    Source/Features/Reader/Models/ReaderState.swift Source/Core/TextProcessing/String+Arabic.swift \
    Source/Features/Annotations/Models/{Annotation,AnnotationEvent}.swift Source/LibraryBackend/Annotations/Annotation+LibraryResolution.swift \
    "$scratch/ReaderMethods.swift" tools/test_sefaria_reader_boundary.swift \
    tools/test_sefaria_commentary.swift -o "$scratch/test"
"$scratch/test"
