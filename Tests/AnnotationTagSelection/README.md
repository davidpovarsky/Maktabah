# Original macOS annotation tag selection

The original native picker allowed selecting several rows, but copied only the
single `NSTableView.selectedRow` into its token field before filtering the table.
The Apply action then preferred those tokens, so the remaining selected tags
were omitted from both the add and remove callbacks.

The production correction is confined to
`Source/Features/Annotations/macOS/OutlineView/AnnotationTagVC.swift`:
snapshot the valid `selectedRowIndexes`, append each selected tag using the
existing duplicate check, and preserve every existing token. The original
selection delegate, filter/reload, native controls, add/remove submit callbacks,
annotation identities, and store callers are unchanged.

## Source and ownership

- Repository: davidpovarsky/Maktabah.
- Branch: otz/completion-annotation-tag-selection-20261204.
- Frozen parent: `1a0a019ec92a2436a0a10f669061ffa4da81f25d`.
- Parent tree: `aef821c8c376f41c149a33c5eed7c10d432870a3`.
- Original file blob: `04a88bad464cdddf4a9342e09cac5c2c4e86abb1`.
- Corrected file blob: `cb2cf6d5e63f7817674d8288fdbddce11608cf45`.
- Corrected SHA256:
  `9fc3baef82e9215cfd9e255632e2efcfcac5362dad688527cfb399eff2479a16`.

The complete preimage is byte-identical to maintained upstream
bismillah-100/Maktabah at `4203de5fd77beb119e5826e039be1a61325f7be0`;
the actual upstream main ref was read again during this work. This is an
upstream-owned private-handler correction, not a new downstream tagging engine.
An external adapter cannot override this private selection/token path without
replacing the original controller. All bytes outside this method remain exact.

The 2026-12-04 06:25:16 UTC read-only ownership scan covered 153 actual
repositories/worktrees, including remote/config matches, shared Git worktree
links and the non-prefix PRO02 roots. There were 144 clean exact paths; seven
historical object/index read failures and two known FINAL03 absent/empty-index
worktrees were retained as exceptions. No matching cwd process was found.
Current Asana G4/R5/G6 and Heartbeat were read, and root allocated this one file
plus this test directory. Asana claim: 1221157206786434.

The separate AnnotationEditorVC/AnnotationMenu/IbarotTextView failure candidate
was skipped because actual PRO02 editor changes exist. Those files, their
validation, and all original SDK/App/native owner lanes are untouched.

## Actual native component results

| Run | Compiler | Executable | Python wrapper | Passing checks | Failing checks |
| --- | --- | --- | --- | ---: | ---: |
| Final original baseline03 | 0 | 1 | 1 | 80 | 24 |
| Final corrected candidate02 | 0 | 0 | 0 | 104 | 0 |

Twelve scenarios execute both add and remove modes: empty, single,
discontiguous, contiguous, all-row, and pre-existing draft-token selection.
The native table sends the original delegate notification; the original token
field sends its original target/action. The recorder captures the exact
submitted tags, mode and annotation IDs. The test also instantiates the original
registered nib cell, including its original BundledArabicTextField, and checks
the remaining original table rows.

For example, the baseline native selection [0, 2, 4] requested
["אחד", "ثلاثة", "café"] and actually submitted only ["café"].
All-row selection submitted only the last tag. Existing draft tokens survived,
but the other newly selected tags were lost. The corrected controller submits
the complete requested selection in native index order and keeps the original
draft tokens.

Both qualified compiler and executable stderr files are empty. Actual host:
arm64 macOS 27.0, Xcode 27.0 (27A266a), Apple Swift 6.4
(swiftlang-6.4.0.34.1), macOS 27.0 SDK, arm64 macOS 15 target, one compiler job.
The final direct execution durations were 7.75 seconds for baseline03 and 5.99
seconds for candidate02. Their Python wrapper exits were observed as 1 and 0,
respectively, in the retained SentinelX return values.

## What executes and what is a boundary

Six complete original Swift source files execute/compile without substitution:

1. AnnotationTagVC.swift.
2. AppLogger.swift.
3. ReusableFunc+Alerts.swift, including its actual MainActor class declaration.
4. CellIViewIdentifier.swift.
5. BundledArabicTextField.swift.
6. PlatformColor+Hex.swift.

The actual original Tag.xib and Annotation.xcstrings are compiled using the
installed ibtool and xcstringstool. The latter also generates the real Swift
localization symbols. The original native nib cell is instantiated at runtime.

Three small ancillary members are byte-exact extractions from their original
files: ReusableFunc.bundledArabicFont, ReusableFunc.registerNib, and
String.localized. Their original bodies are compiled in extensions of the
actual original helper class/String. Their source paths and exact member hashes
are in each manifest. No selection, token, filter, submission, or layout method
is extracted or copied.

The in-memory submit recorder is the sole persistence boundary. The component
contains no AnnotationStore, repository, database, import, network operation or
SDK. A minimal own resource bundle supplies normal Bundle.main/nib/catalog
lookup; it is not a build of the original application target. No application
window, pointer automation, physical device, whole-editor acceptance or
persistent add/remove result is claimed. The original production mount
AnVC+TagPopover was traced read-only.

The first baseline01 was provisional: a declared helper class shell omitted
the original MainActor annotation and emitted an isolation warning. The
complete original helper source was then added and the unchanged source/cases
were rerun as baseline02. The provisional warning, result, manifest and exact
runner are preserved; baseline01 is excluded from the qualified comparison.

Independent review then found that the Python runner recorded runtime failures
but did not propagate their nonzero exit. The runner now propagates that exit
and rejects missing CASES.json or a report with failed checks. The unchanged
production and Swift cases were exercised again as baseline03/candidate02;
WRAPPER-EXITS.json retains actual outer process exits 1 and 0. The prior
baseline02/candidate01 native results remain valid and preserved, but are not
the final wrapper-exit proof. The absent-report guard was source-reviewed;
no fabricated missing-report native result is claimed.

## Exact comparison and receipts

`evidence/FINAL-PAIR-COMPARISON.json` checks identical input paths, runner,
toolchain, original helper members, generated Swift symbols and compiled
resource outputs. Of eleven manifested inputs, only AnnotationTagVC differs.
The same Cases.swift bytes are used throughout:
`00d0f404bec745a9e1cad379e7256097a94496b0e4fb261e8f2573f6194adeda`.

- Baseline03 RESULT SHA256:
  `b75cb93461a133dfbdaf28ddb85bbacff2835316f1fad0d8791a87e24246b690`.
- Candidate02 RESULT SHA256:
  `ef1623a25ee114c9bd5f77a9232d6db9f71dfe05918e6135068abff61cc55fa8`.
- Qualified runner SHA256:
  `8a822b4a4a474b34068572ac25075ebbc0c0a89aec982e9d727822424a0d7e94`.
- Pair comparison SHA256:
  `f63c631e3e3cf7f3c05f4be1afd81f807fa4a3283d71266c6fdb4958fa5ad61c`.

Original Mac receipts are retained at
`/Users/m1/validation/otz-completion-annotation-tag-selection-29cba681`.
The verified Google copy is
`/mnt/development/projects/evidence/otz-completion-annotation-tag-selection-29cba681`.
The source revision in the pre-commit manifests is the frozen parent; the
manifested input hashes identify the tested corrected bytes exactly.

## Reproduction

Run only when the corresponding native slot is actually available. Use a new
private output path; the runner refuses to overwrite an existing result.
A checkout must contain the original source/resource paths listed by run.py.

~~~sh
python3 Tests/AnnotationTagSelection/run.py \
  --source-root /absolute/path/to/isolated/checkout \
  --output-root /absolute/path/to/new/private/result \
  --source-sha "$(git rev-parse HEAD)" \
  --phase candidate
~~~

To reproduce the original baseline, use the parent source file with the same
qualified runner and Cases.swift, and set phase to baseline. A baseline
executable exit of 1 records the expected original assertions; its compiler
still must exit 0. The runner records each exit separately and never converts a
failing assertion into a PASS.

Rollback consists of reverting the one production method. No data, schema,
resource, callback contract, project membership or dependency migration is
involved. Broader G4/G6 and original application acceptance remain open.
