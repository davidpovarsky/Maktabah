#!/usr/bin/env bash
set -euo pipefail

output="${TMPDIR:-/tmp}/stabilization-tests"
swiftc \
  Source/LibraryBackend/LibraryBackendModels.swift \
  Source/LibraryBackend/LibraryBackendProtocols.swift \
  Source/Sefaria/Domain/SefariaModels.swift \
  Source/Sefaria/Domain/SefariaNavigationParser.swift \
  Source/ChavrusaText/Localization/ChavrusaTextLocalizationResolver.swift \
  Source/ChavrusaText/Localization/TalmudHebrewAddressFormatter.swift \
  Source/LibraryBackend/LibraryPresentationPolicy+Display.swift \
  Source/Sefaria/Offline/SefariaExportModels.swift \
  Source/Sefaria/Network/SefariaDTOs.swift \
  Vendor/StabilizationTests/StabilizationTests.swift \
  -o "$output"
"$output" "$@"
