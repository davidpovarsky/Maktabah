# OTZ-PRO-02 — Search snippet identity and cancellation

## Scope and source

- Worktree: Google Cloud /mnt/development/projects/otz-pro02-20261201/search
- Branch: codex/otz-pro02-search-20261201
- Base: e4982e89c08ac558dea43d34b2ff733715e50916
- Owner: ChatGPT /root/reader_search, under OTZ-PRO-02.
- Parent conversation reporting ID: conv-8ee4e669cfa2426aafa1bfd16c76c588
- Integration, push, Asana and all Apple execution are owned by /root. Final
  coordinated acceptance and distribution belong to OTZ-PRO-03.

The existing resolver caches by item.id, although snippet construction depends
on keywords, mode and distance. A database/search reset clears that cache but
does not stop an in-flight detached resolution from restoring old output. The
iOS row also keys its task only by item.id and retains its previous local
snippet; that task is attached to the placeholder branch.

## Product changes

1. Original SearchHitResolver now uses one structured identity for cache lookup
   and the original row task. It includes cache generation, source fields,
   original locator components, version/language, exact keyword boundaries,
   mode and distance. Text identity uses UTF-8 bytes and preserves nil versus
   an empty value.
2. The existing cache remains bounded to 1,000 entries. Original content fetch,
   normalization, snippet generation and highlighting stay in their original
   routes. Parent task cancellation reaches the detached resolver task. Cache
   clearing cancels owned pending work, and cancelled or old-generation
   completions cannot return/cache a snippet.
3. The SwiftUI row retains a snippet only for its matching request identity.
   Its task is attached to the row so a prior cached or resolved value cannot
   hide new work. Original cache-generation changes participate in Observation,
   including a reset with unchanged result/query identity.
4. The AppKit cache consumer supplies its existing keyword/mode/distance values.
   Its retained cell task validates the same full request identity before and
   after its await. Its original table, cell, provider and selection owners are
   preserved.

All three edited product files are original Maktabah files; these are the
unavoidable narrow cache and caller-lifetime hooks. No renderer, original
provider, search-page ledger, automatic-pagination guard, PBX membership,
Vendor, workflow, owner signature, or source gate is changed.

## Focused evidence

The source and verification inputs are staged in this directory:

- inputs/INPUTS.json binds original baseline and exact candidate resolver,
  unchanged SearchResultItem, unchanged SearchMode, the exact original locator
  declaration prefix, and explicit test boundaries.
- inputs/run.py compiles and executes the two variants with Apple Swift 6 strict
  concurrency and warnings as errors. Baseline failure is expected only after
  the original executable has run and shown failing assertions.
- ui-inputs/INPUTS.json binds the exact complete SwiftUI SearchResultRow and the
  exact AppKit cell render/resolve methods, plus the real resolver, model/mode,
  locator declarations and original FtsQueryParser.
- ui-inputs/typecheck.py typechecks those source components against the actual
  iOS Simulator 27 and macOS SDK. The enclosing application, typography,
  database and text-helper boundaries are declared substitutes.

### Observed focused execution

- **Linux candidate: 15 PASS / 0 FAIL**, compile and executable exit 0, using
  Swift 6.4.3 on x86_64-unknown-linux-gnu, strict Swift 6 concurrency, warnings
  as errors and one compiler job. Exact results and raw text logs are in
  linux-candidate-20261201/RESULT.json and the accompanying EVIDENCE.json.
  Candidate resolver SHA-256:
  55182790db953b65202ef541627a36c9165dc62c3a4ca7a70bfdbb0a34a16a93.
- **Apple original baseline: 2 PASS / 12 FAIL**, after successful strict
  Swift 6 compilation. The parent's exact result was recovered and verified
  in apple-attempt1/RESULT.json (SHA-256
  e0c76ab6c3cb55be113453857735ced81488e5128e5e03f91ca8a762c03de1c3).
  This Linux run did not repeat that baseline.
- **Apple candidate attempt 1: NOT_COMPILED**. The preserved
  apple-attempt1/candidate-compile.stderr contains five swift-frontend
  posix_spawn errors, Resource temporarily unavailable (35), and no source
  diagnostics. Its SHA-256 is
  ce7d1561ddf87852f6a625ff58656817fd755628d1b8dd117b8acaccc9ba9cec.
  This infrastructure attempt is not a source failure or a candidate pass.
- **Apple candidate execution and SDK component typecheck remain PENDING**
  under the root's coordinated Mac runner. Linux results do not establish
  Apple SDK or full application acceptance.

The initial inputs/run.py and both staged input manifests remain immutable.
retry2/run.py is a separately fingerprinted runner with --variant candidate
--jobs 1 for a bounded retry without repeating valid baseline evidence. It
also records timeout and process-start failures. No test pass is asserted by
staging, syntax, source inspection or git diff --check.

The production and authored test changes pass whitespace checking. Four exact
archived source excerpts retain their original final blank line: the locator
prefix in both Foundation variants and UI common inputs, and the complete
SwiftUI row excerpt. A repository-wide diff check reports those four
new-blank-line-at-EOF warnings. Their bytes and accepted input fingerprints
are intentionally preserved; no whitespace rule or hook is disabled.

The behavioral regression uses real Foundation NSCache, Task/cancellation,
NSAttributedString and production resolver/model logic. Its held content
boundary deliberately returns after cancellation, exposing a late completion.
Text-transform substitutes make the requested inputs observable; these are
not SQLite, full-corpus or real text-rendering benchmarks. UI component
typechecking is not a full application build or a SwiftUI/AppKit runtime test.

## Remaining product acceptance

The integrated application must still verify repeated queries on the same row,
version/source changes, cache reset while a row request is in flight, immediate
clear/research, cancellation and returning to the original query, in the
original iPad/iPhone and macOS UI. Production data, native layout/navigation,
VoiceOver, keyboard behavior and release acceptance remain separate gates.
Historical 79/79 owner/source results remain bound to their original source.
