# Study selection lifetime repair

Base: 2b12e74c0886ec939f812652ec38699ed3a73004
Branch: codex/otz-pro02-study-lifetime-20261201
Owner: built-in OTZ-PRO-02 Study worker; parent owns integration, publication and Apple execution.

## Exclusive scope

Only Source/LibraryBackend/StudyLayout/Actions/LibraryStudyAnnotatedText.swift is a product edit. It is a downstream addition originating at d476c7d6f71a7131aabbfd6f9f3948f4d4d3e688.
Tests are confined to Tests/HQ/otz-pro02-study-lifetime-20261201. Evidence is confined to this documentation directory. Original ignored build evidence is retained.

## Reproduced source gap and bounded repair

Readiness is currently a reversible Boolean test. Same locator/content/text after A-to-B-to-A can make an earlier captured selection current again. Capture the original loaded ReaderContentRequestToken once when backend publication is qualified, and never rebind an earlier lifetime to a later publication. Keep a lifetime instance for harmless rerenders; use a new instance for real source changes and retirement.

UIKit annotation-menu callbacks in the original LibraryStudyTextBlock coordinator use its current parent callbacks. Bind that existing representable's transient view identity to the lifetime instance and capture the immutable instance in callbacks. This prevents a retained old menu from acquiring a new parent publication, without editing the renderer.

## Explicit cross-branch dependency

The concurrent reader_search edition patch supplies frozen ReaderViewModel APIs:
- loadedBackendContentToken: ReaderContentRequestToken?
- hasCurrentBackendContent: Bool

Readiness is owned by the original Reader publication and binds actual book/section, selected and loaded tuple, retained raw body and active original token. Integrate that patch before this one. No alternate token issuer, durable field, source identifier or annotation envelope is introduced.

## Proof and boundaries

Compile the exact original and candidate Lifetime class bodies against the actual original Reader content coordinator/token types. A narrow test facade supplies the Reader publication boundary; it is not a substitute reader or installed-app acceptance. Compare same-text edition replacement, A-to-B-to-A, pending/failed loads, source-mode publication, independent reader owners, legitimate current selection, retirement and harmless repeated reads. Keep raw baseline and candidate outcomes, commands and source hashes.

Do not rerun the historical 79/79 gate, planner suite or previous Study timing run. No Mac/native app execution or push from this worker. Root owns Apple delta typing and original UIKit interaction acceptance.

## Rollback

Revert the single downstream product-file edit. No data or persisted schema changes are involved.
