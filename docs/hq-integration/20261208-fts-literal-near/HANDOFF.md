# Literal NEAR terms in the original FTS parser

## Outcome

The original shared FTS parser removed the English word "near" even when the query did not contain a valid proximity operator. On the actual native SQLite FTS5 fixture, "near" became an empty query in every search mode, and "near east" searched only "east". The recognized function form also included its numeric distance in the reader's highlight terms.

This change keeps ordinary and operand words as literals. The existing explicit-NEAR parser now returns its original operand spelling together with the same formatted MATCH query, so the existing reader keyword extraction can distinguish operands from the parsed operator/distance. It uses the same recognized grammar and exact captured ranges. Arabic-Indic digit conversion preserves UTF-16 width; highlight spelling is read from the original input, while the original word/distance extraction retains its existing numeric normalization.

Only Source/Core/SearchEngine/FtsQueryParser.swift changes production behavior. Its grammar regular expressions, original extractWordsAndDistance helper, distance minimum, query modes, escaping, Arabic normalizer/stemmer and database schema remain unchanged. PRODUCT-INVERSE.json reconstructs the exact parent source from the patch.

## Ownership and current integration

- Parent source: 1664e991347ab81c3b468c3039eccb44581e2df7.
- Branch: otz/fts-literal-near-492f9042.
- Owned Mac2 root: /Users/m1/builds/otz-fts-literal-near-492f9042.
- Source task: https://app.asana.com/0/0/1220546245946205 .
- Owner: /root/rn_expo_producer, conversation conv-492f9042dcb94bc081e99d97a1aba144.
- Root owns release intake; this is an isolated next-wave candidate.

The parser is upstream-owned. Its exact initial bytes equal upstream bismillah-100/Maktabah 4203de5fd77beb119e5826e039be1a61325f7be0. All local refs show only the existing 6ed7e7ac parser fix and its original move; the recovered live task/ledger had no owner or ready literal-NEAR fix. Root expressly assigned this narrowly reproducible original data/search correctness fix. The existing source-bound approval mechanism remains root's responsibility; no signature or approval record was changed.

Actual HEAD source tracing confirms use by SearchEngine.startSearch, reader TextStorage, search/saved-result highlighting, and OtzariaAppContainer's original SQLite fallback. This does not replace the Otzaria or Zayit engines or create another parser.

## Actual native results

The same 21-case harness, same runner, same original dependencies and same real SQLite engine were used before and after:

| Version | Compile | Native cases |
|---|---:|---:|
| Original parser | 0 | 7 PASS / 14 FAIL |
| Corrected parser | 0 | 21 PASS / 0 FAIL / 0 SKIP |

The native environment was Apple Swift 6.4.2, Swift 6 strict concurrency, Xcode 27.2 macOS SDK, arm64 macOS and SQLite 3.54.0. Both Swift compile logs and both original C control compile logs are empty.

The suite verifies actual FTS5 document IDs and original reader keywords for literal "near" in all four modes; phrase/all/any/proximity combinations; trailing, uppercase and compatibility-form literals; function and infix proximity forms; Arabic-Indic operator distances; literal "near" operands within proximity syntax; Hebrew and Arabic normalization; an unrelated English prefix word; and empty input.

The 21-row corpus and expected document IDs were independently authored in the harness. SQLite FTS5 is real and executes the production parser's output through the existing SQLiteDatabase class. The complete production parser, SearchMode and Arabic normalizer/stemmer compile directly. The only declaration projections are the exact original LibrarySearchMode enum and removingHarakat method; their complete original source-file hashes and the generated declaration bytes are retained. No parser, tokenizer, SQLite, normalization or stemmer double is used. The original unrelated Zstd compiler boundary remains fail-on-call and unexecuted.

No production library database was opened. No application, iPhone/iPad UI, installed full corpus, full native-engine acceptance or TestFlight qualification is claimed.

## Source and execution binding

- Original parser SHA-256: d258becbeb7578a43319fa1df1dbdff927cd51882eec5c2ad656f539449774d3.
- Corrected parser SHA-256: e6eb718586e44745bfd8778557b92c7180e6bf6822415c497ad696877e9347d1.
- Identical harness SHA-256: 97c2b0db13160c3813fe4f52850368a4ac08716f8e80135cf8fb5890dc636b22.
- Identical original-runner extension SHA-256: 52406878895cb68af9eb3a66c655cd11bdbb81315c36b4d176d7714c867df0bf.
- Baseline actual RESULT SHA-256: 9b24c4171ebd90791c3545128a678f34e1f13c544586af89f1cf6c3cd339a832.
- Candidate actual RESULT SHA-256: 5fdd329733a3071d70ff745703f9d138acdcc1a98b943d107859b87447fd35c9.

Baseline job_69d6b27694e0 observed the actual native child exit 1 after successful compilation. Candidate job_cfdd530abd3d observed native child exit 0. Both used the existing original OwnedChild supervisor, SHA-256 8f71bb440245c9e65cdeb58424ed9992665e1772aeb66701e9a1c091e2b139ad. All owned child process groups were terminal. Supervisor observation exit 0 is distinct from the actual test result.

Tests ran on the parent checkout with the recorded uncommitted parser/test inputs. This evidence does not relabel the execution source as a later publication commit. Commit intake verifies that its source blobs equal those exact tested inputs.

## Evidence and reproduction

The baseline and candidate directories contain the original supervisor records, original runner output, raw test result, native stdout and compile logs. SOURCE-BINDING.json records the exact comparison and original declaration inputs. RAW-NATIVE.tar.gz retains the corresponding owned fixture databases, actual native executables and all raw phase files; its inventory and checksum are in RAW-NATIVE.json.

Use the existing runner on this exact source:

    DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer \
      python3 tools/hq-sqlite-acceptance.py --suite fts-literal-near \
      --artifacts-dir <new-owned-directory>

The default original suite and prior text-binding suite retain their existing source sets and behavior. No unrelated accepted test suite was repeated.

The initial test-lane setup assertion failed before any compiler or product mutation; that setup result is retained separately and is not a native failure or acceptance result.
