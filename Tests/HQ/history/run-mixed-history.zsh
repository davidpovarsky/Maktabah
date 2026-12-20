#!/bin/zsh
# Build the real template members extracted by the retained History regression.
# A cold catalog port returns nil so the production numeric lookup executes.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
h=$(mktemp -d "${TMPDIR:-/tmp}/history-proof.XXXXXX")
echo "History evidence directory: $h"
mkdir -p "$h"/{acceptance/original,baseline,tests}
git archive HEAD Source/Features/History/ViewModel Source/Features/History/iOS/iOSHistoryView.swift | tar xf - -C "$h"
git archive b83e0a07003381e4c917147df06d5f2b422b4d2c Source/Features/History/ViewModel | tar xf - -C "$h/baseline"
git archive HEAD Source/LibraryBackend/MaktabahBackendAdapter.swift Source/Core/TextProcessing/String+TextCleaning.swift Source/Core/ViewModels/Base/ViewModelBase.swift | tar xf - -C "$h/acceptance/original"
git show HEAD:Tests/HQ/history/QualifiedFavoriteRetention/assemble_fixture.py >"$h/tests/assemble_fixture.py"
git show HEAD:Tests/HQ/history/QualifiedFavoriteRetention/FixturePorts.swift | sed 's/fatalError("Unused Otzaria bridge; no engine or deleted-source assertion")/return nil \/\/ Exercise original numeric manager fallback after a cold bridge miss./' >"$h/tests/FixturePorts.swift"
cat >>"$h/tests/assemble_fixture.py" <<'PYTHON'
# Exercise the exact candidate method and visible branch predicates.
import re
ui = (root / 'Source/Features/History/iOS/iOSHistoryView.swift').read_text()
assert 'let lastId = viewModel.historyContentID(for: book)' in ui
branch = re.search(r'if (!filteredFavorites\.isEmpty) \{.*?\} else if ([^\n]+?) \{\s*HistoryEmptyState\(',ui,re.S)
assert branch
with (root / 'acceptance/generated/candidate/OriginalHistoryMembers.swift').open('a') as out:
    out.write('extension HistoryViewModel {\n' + member(vm, '    func historyContentID(for book: BooksData)') + '\n}\n')
    out.write('func empty(_ filteredHistory: [Int], _ filteredFavorites: [Int]) -> Bool {\n')
    out.write('if ' + branch[1] + ' { return false } else if ' + branch[2] + ' { return true }; return false\n}\n')
PYTHON
python3 "$h/tests/assemble_fixture.py"
git show HEAD:Tests/HQ/history/MixedHistory.swift >"$h/tests/MixedHistory.swift"
for label in baseline candidate; do
flags=()
if [[ "$label" == candidate ]]; then flags=(-D CANDIDATE); fi
swiftc "${flags[@]}" -parse-as-library -swift-version 6 Source/LibraryBackend/{QualifiedLocatorStore,LibraryBackendModels}.swift Source/ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataFileLease.swift Source/Core/TextProcessing/{String+Arabic,StringInterner}.swift Source/Features/History/Models/ReadingEntry.swift Source/Features/Library/Models/BooksData.swift Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift "$h/acceptance/generated/$label/OriginalHistoryMembers.swift" "$h/tests/FixturePorts.swift" "$h/tests/MixedHistory.swift" -o "$h/$label-check" >"$h/$label.compile" 2>&1 || { head -16 "$h/$label.compile" |cut -c1-195; exit 1; }
"$h/$label-check" "--$label" >"$h/$label.log" 2>&1 || { head -18 "$h/$label.log"; exit 1; }
cat "$h/$label.log"
done
