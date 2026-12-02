# Otzaria public identity boundary controls

These controls validate the app-owned Action boundary on Linux using the entire
actual ActionBackendCoordinatorFacade source. They are separate from the
original 15 controls and the original provider/SQLite consumer controls owned by
the Menus agent.

## Contract

Public Otzaria Action references use the original `book:<positive original ID>`
format. Original file paths remain private canonical source locators. The
unchanged CatalogActionResolver and public UI route reference guard enforce
this distinction. The unchanged LibraryTextSectionWindow operates on proved
public section and segment identities.

The live bridge obtains a single bulk original book identity snapshot for a
catalog operation. Catalog projection checks the current source catalog,
positive unique original IDs, unique canonical roots, contradictory numeric
canonical aliases and obvious public path collisions. It does not resolve each
book separately. Selected input still requires original supplied, canonical and
numeric resolveBook calls with expectedBookId zero, under source selection,
profile, path and generation fences.

## Executed production code and explicit boundaries

The runner compiles the entire current facade without rewriting it. A single
test-only same-file inspection method calls its private provenSection method to
check metadata that the public source-text DTO intentionally does not expose.
The runner extracts the unchanged private ActionLiveOtzariaWorkIdentity enum,
original provider normalizer, original section mapper and original public route
reference guard. It also compiles original models, the app identity bridge,
Window, reading-unit types, ReaderDestinationResolver, relationship classifier
and linked-source declaration. Every original and generated input is retained
with its exact hash.

The original Core module is reused from the immutable 31-source-input receipt
6a2451006c30ffe256c3ff945f6114b55d6d6e397dbafa8891e61afbc6da3503. Its source and
binary hashes are checked before and after execution. No original Core suite is
run.

DB rows, lookup outcomes, coordinator provider callbacks, resource publication
and readiness evidence are explicitly synthetic. They support controlled
failure injection; they do not prove corpus contents, original SQL behavior,
provider completeness, network readiness or Apple execution. The unused HTML
and Sefaria destination declarations trap if executed. The original mapper
does execute on synthetic original ReadingUnit and LineAnchor values.

Controls exercise the actual Core public resolver, all four source/public APIs,
bulk cost and empty-page behavior, TOC/navigation identity, exact text and
metadata, relationship/commentary projection, search scope/hits, public privacy
guard and the non-Otzaria bypass. Inverses cover selected roundtrip failures,
bulk identity contradictions, both bulk admission boundaries, foreign and
malformed returned section/segment/adjacent locators, source mutation, missing
lookup precedence, revision rejection and cancellation/deadlines. A foreign
segment outside the requested text window must still reject the whole source.

## Evidence and limitations

The historical public-resolver failure is reused, never rerun, from the original
OTZ-PRO03 independent receipt de33118f7c7c53452b771caed1f9d733f5da771bd63b5f67660c8d02a1b70452.
Its actual observation was invalidResponse before any original identity lookup.
Its historical expectation of a private file path is retained verbatim as
diagnostic history; that expectation is inconsistent with the unchanged public
Core/codec contract. The new controls explicitly require numeric public IDs.
Do not describe the new suite as an unchanged replay of that historical oracle.

Actual provider/SQLite tests remain a separate evidence lane. In particular,
the original ActionExecutor currently rejects a genuine mid-section Window
when omitted prefix makes isTruncated true but the returned suffix has fewer
segments than the requested maximum. This facade preserves the original Window
result. Its controls are not evidence that the separate whole-action
truncation contract has passed.

No native App Intents, Shortcuts UI, extension host, SDK or Apple build is run by
this driver. A passing source suite must not be relabeled as native acceptance.

## Running the new focused controls

Use the existing Google Swift toolchain and dependency cache. Each output
directory must be new; failed attempts and their full source inputs remain
retained. The driver supports one exact named control via --only and rejects an
empty/unknown selection.

```text
python3 Tests/HQ/system-integration/otzaria-public-identity/run_controls.py --output <new-absolute-evidence-directory>
```

Publication and Apple allocation remain with the lead agent.
