# Original Release Pod and static Expo ownership

## Accepted source candidate

- Application base: f8cde805f40c2c065d925a005a6e69416379b840.
- Code commit: 087208a62c03dffbd200dbeb272e865f4ae2afe4; corrected control successor: 83433ec654f890d9bbed6b6cd2585d86563b2e28, branch otz/release-pod-projection-05536079.
- Helper SHA-256: 85e2062a729f8a1b039c68c8d11fb2aee5630ec363faa65349ab2eab88726293.
- Control source SHA-256: 88ffbd9d646d0bef6eba6d6e0eaf4e001d88aa5dab60943823d7d958c02931a4.
- Only the app-target helper and its new focused control source changed in the code commit. SDK payloads, original manufacturer APIs, native input guards, application source pins and all selected admission files are unchanged.

## Observed failure and correction

Both original prepared hosts stopped at the Release Pod projection comparison after original Pods/SPM preparation and all three app-facing SDK typechecks. The simulator and device routes had byte-identical common Release linker and Swift transformations, the same eight Pod source contracts, and the same complete 13-symbol ExpoAsset public ABI. Their complete ownership evidence correctly differed in the selected platform, admission path/hash, and physical static/owner binary path/size/hash. The old comparator incorrectly demanded equality of those variant witnesses.

The helper now authenticates each variant's full admission receipt and original input file, binds its complete ownership proof to that receipt, source, distribution, configuration and platform, and rechecks both actual binary hashes. It then compares every invariant ABI/source/link/Swift field. Complete individual proofs remain in the generated configuration receipt. The active original Podfile cannot omit ownership. Historical routes without the original static-ownership integration retain their existing behavior.

The original receipt schema remains configuration-specific: Debug uses numeric schema3; Release uses otzaria.original-editor.production-admission/1. No consumer expectation or SDK payload is relabeled.

## Actual validation

1. Forty synthetic physical-file and admission controls pass. They include swapped platform proof, changed source/receipt hashes, altered binary witnesses and actual bytes, missing public accessor, invalid ownership/schema, duplicate static ownership, and drift in common Pod files/revisions/roots/linker/Swift inputs. These controls do not claim Mach-O or product acceptance.
2. The full unchanged original generator reproduces the reported failure on private copies of the genuine generated project and xcconfigs through its original Ruby launcher.
3. The candidate's entire generator passes on those real inputs, preserving all original target/metadata/other-object and exact inverse checks. It validates actual source membership for 143 files across eight Pod targets and retains all three full owner proofs.
4. The original observe_static_asset_owner API runs against all three actual admitted distributions. Genuine arm64 nm output establishes the complete 13-symbol ABI in each owner; static and dynamic binary hashes match the retained admission evidence.
5. Original prepared-root input hashes remain unchanged. All writes are confined to independent private metadata copies; original SDK distributions are read-only references. No app build, signing, Archive, runtime or TestFlight acceptance is claimed here.

The candidate metadata test launcher verifies the original Ruby runtime and complete recorded gem closure while binding the candidate helper as a separate explicit test input. It never changes the original pod-observer receipt or claims that the old observer admits new helper source. The production route must generate a fresh source-bound observer receipt.

Terminal full-generator result: evidence/generator02/RESULT.json, SHA-256 890be6e18082a14f0e08e9e21c2806be681677e5cca50df076a278d1228ce431.
Generated configuration receipt SHA-256: 7cbe1c9218ec062e79381f7a8db974471d1936ffca83abe9dd6bfb97982dfd7b.
Actual job: job_db7e0f0db532, finished 2026-12-09 16:02:30 UTC.
Code publication/readback: job_9b2c2a5283af, 2026-12-09 16:03:35 UTC.

## Retained unsuccessful attempts

- Initial sparse worktree setup set patterns before populating its index. The missing helper was detected before any candidate write; exact HEAD materialization completed initialization.
- First synthetic fixture used a noncanonical /var temporary path where the original file_record contract resolves /private/var. Its 9 passes/29 failures are retained and not treated as valid qualification. The fixture was corrected to canonical filesystem identity; the production helper was not relaxed.
- The first complete candidate replay rejected the genuine Release admission schema because that candidate incorrectly expected Debug's schema3 for all configurations. The candidate was corrected to the original producer's explicit Release schema. Two refusal controls were added; the second whole-generator replay passed. Both attempts and logs remain available.

## Reproduction and remaining gate

RAW-EVIDENCE.tar.gz contains complete regular-file test evidence and metadata inputs. RAW-MANIFEST.json authenticates every archived file by size, mode and SHA-256. The private replay directories reference the unchanged genuine SDK/Pods through read-only symlinks; these external trees are not duplicated or represented as archive contents. Their paths and signed/input identities remain in the original admission and inventory evidence.

The preserved replay drivers require the original prepared host input closure and original Ruby/gem runtime. They are diagnostic test drivers, not replacements for the production preparation pipeline. BUILD must run the supported original route on the independently accepted, combined final source and complete native/product gates. Product owns the sole integration carrier. No unrelated future-wave work is included.

## Independent review and corrected refusal harness

ROOT independently reviewed the complete helper, original manufacturer/source contract, actual original generator inputs and output, raw forty-case evidence, and the candidate-context test launcher. Review is accepted for this source/generator scope; product and native release acceptance remain separate.

That review found a flaw in the first refusal harness: a harness-generated missing-refusal exception could itself include and match the expected regex. Commit83433 fixes classification by capturing only an exception thrown by the tested operation, then classifying it outside that rescue. A deliberate no-throw/refusal case must now produce FAIL with actual_exception=false before the suite runs. The final forty cases comprise two valid routes and thirty-eight observed original refusals, all passing; the explicit harness self-check is additional. None of the prior observed_refusal values contained the harness-generated sentinel, and all superseded evidence remains preserved.

Final control receipt: behavior-controls04-result.json SHA-256 e2ca26778d5e87eae44490d270817576fc4302978bf6ec4b58b09da49f825072.
Independent review SHA-256: 36462fbec1ebee53ca281b0ef2df124f83bf53e0b34852691c4bb70b9b96b809.
The helper remained byte-identical85e2062a, so the successful complete generator run was reused without repeating it.

REFUSAL-HARNESS-CORRECTION.tar.gz and its manifest contain the corrected source/control result, the deliberate self-check, prior-message audit, superseded test source and peer receipt. These supersede the first pack's control-source identity. The first raw archive remains immutable as the original sequence of evidence.
