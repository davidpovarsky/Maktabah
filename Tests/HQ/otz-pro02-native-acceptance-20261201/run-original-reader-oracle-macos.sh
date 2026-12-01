#!/bin/bash
set -euo pipefail
# Root/PRO03 executes this on the coordinated original Apple build host.
# No Simulator, app launch, signing identity, toolchain selection, or provider fetch.
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "An original Apple macOS SDK/runtime is required." >&2
  exit 2
fi
if [[ $# -ne 2 ]]; then
  echo "usage: $0 CLOSED_INPUT_DIRECTORY NEW_OUTPUT_DIRECTORY" >&2
  exit 2
fi
input_dir="$(cd "$1" && pwd)"
output_dir="$2"
if [[ -e "$output_dir" ]]; then
  echo "Refuse to overwrite prior oracle execution evidence." >&2
  exit 2
fi
mkdir -p "$output_dir"
output_dir="$(cd "$output_dir" && pwd)"
sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
target_arch="$(uname -m)"
xcrun swiftc --version > "$output_dir/swift-version.txt" 2>&1
xcrun --sdk macosx --show-sdk-version > "$output_dir/sdk-version.txt"
sources=(
  "$input_dir/LibraryBackendModels.swift"
  "$input_dir/SefariaModels.swift"
  "$input_dir/SefariaDTOs.swift"
  "$input_dir/String+Arabic.swift"
  "$input_dir/ProcessedArabicContent.swift"
  "$input_dir/OriginalReaderBodyPipeline.swift"
  "$input_dir/OriginalReaderTextCleaning.swift"
  "$input_dir/OriginalReaderBodyDependencies.swift"
  "$input_dir/OriginalReaderEditionOracle.swift"
)
command=(xcrun swiftc -swift-version 6 -strict-concurrency=complete
  -parse-as-library -enable-bare-slash-regex -sdk "$sdk_path"
  -target "${target_arch}-apple-macosx15.0" "${sources[@]}"
  -o "$output_dir/original-reader-edition-oracle")
printf '%q ' "${command[@]}" > "$output_dir/compile-command.txt"
printf '\n' >> "$output_dir/compile-command.txt"
"${command[@]}" > "$output_dir/compile.log" 2>&1
"$output_dir/original-reader-edition-oracle" "$input_dir" \
  "$output_dir/original-reader-editions-oracle.json" > "$output_dir/run.log" 2>&1
# The UI runner receives the newly sealed oracle beside the unchanged closed
# inputs/response receipts. Do not replace any historical preview/default oracle.
shasum -a 256 "$output_dir/original-reader-edition-oracle" \
  "$output_dir/original-reader-editions-oracle.json" > "$output_dir/SHA256SUMS"
cat "$output_dir/run.log"
