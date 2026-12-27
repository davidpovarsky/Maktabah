#!/usr/bin/env bash
# Run from the repository root. Exercise the production fallback bindings without opening a database.
set -euo pipefail
{
    echo 'import Foundation'
    sed -n '/^enum LibrarySearchMode:/,/^}/p' Source/LibraryBackend/LibraryBackendModels.swift
    cat Source/Core/SearchEngine/{SearchMode,FtsQueryParser}.swift Source/Core/TextProcessing/String+Arabic.swift
    echo 'extension String {'
    sed -n '/    func removingHarakat() -> String {/,/^    }/p' Source/Core/TextProcessing/String+TextCleaning.swift
    echo '}'
    cat <<'SWIFT'
struct Column { let expression = "body" }
let content = Column()
var failures = 0
for (query, expected) in [("שלום", "%שלום%"), ("א_ב", "%א!_ב%"), ("א%ב", "%א!%ב%"),
                          ("a!_%", "%a!!!_!%%"), ("a\\_b", "%a\\!_b%")] {
    let terms = FtsQueryParser.extractKeywords(query: query, mode: .contains)
    precondition(!FtsQueryParser.buildFtsQuery(query: query, mode: .contains).isEmpty)
SWIFT
    sed -n '/        var likeParameters: /,/^        }$/p' Source/Otzaria/App/OtzariaAppContainer.swift
    cat <<'SWIFT'
    if likeParameters as? [String] != [expected] || likeClauses != ["body LIKE ? ESCAPE '!'"] {
        print(query, likeClauses, likeParameters)
        failures += 1
    }
}
print("5 bindings, \(failures) failed")
exit(failures == 0 ? 0 : 1)
SWIFT
} | swift -
