# R4 source assembly and focused evidence

Product source: `29d99ad414f53a3c5e7a276f6992066d3d2426fa`.
Direct R3 parent: `591f6bdf4995890ecaef78c80feda2c19e9f5048`.
Cumulative R4 reference: `903b53ba936dff2b9db677769d34e930d426cd72`.

This separate evidence commit does not change any application, extension,
provider, dependency, project, or test source. The product commit adds the R4
Spotlight surfaces to the R1–R3 branch; it does not introduce R5 write actions or
the Share target. The shared compiler corrections `4c3aea0f6` and `38ea83e3`
are inherited from the direct R3 parent.

## Actual verification

`source-assembly.json` records the successful source audit at the clean product
commit, including Git object IDs and SHA-256 values. It verifies all 23 copied
R4 module/identity/owner files against the cumulative implementation, the exact
three native target source/resource sets, the original membership inheritance,
six new strings in all four app languages, and each narrow original app hook.

| Target | Swift source files | Swift importer | Scope |
| --- | ---: | --- | --- |
| MaktabahSystemIntents | 144 | objc | Existing R2; definition unchanged |
| MaktabahAction | 159 | objc | Existing R3; definition unchanged |
| MaktabahSpotlightPreview | 155 | objc | R4; 141 common sources plus 14 original/shared preview sources |

The only common source added by R4 is `LibraryCatalogCategoryIdentity.swift`.
The original app's Debug and Release configurations are byte-identical to R3
and retain `objcxx`. Original engines, Pod adapters, CLI source producers,
per-request cancellation, R3 UI, the text renderer, theme and font resources
remain inherited. The new target does not compile the app-only index writer or
receiving-scene router, and it has no business AppIntent declarations.

The unchanged project generator ran successfully with:

```
py -3.12 -X utf8 Scripts/CI/system-integration-targets.py --root C:\Users\DAVID\Code\Maktabah-system-stage4-20261130
```

`source-assembly-audit.py` is the retained one-time read-only audit script, not a
new CI or release gate. It was run against the clean product commit, after the
original generator and the independently executed component inputs were placed
in the owned `build/system-stage4` directory. Its exact hash is in the receipt.
It intentionally does not admit a changed or dirty checkout as that same source.

## Actual Mac component execution

`projection-29d99ad41/RESULT.json` and its adjacent inventory and console output
record **14 passing component groups** in **3.396 seconds** on Xcode 27.0
(27A266a), Apple Swift 6.4. The original runner was:

```
python3 Tests/HQ/system-integration/spotlight/run.py
```

The runner compiled the actual original models, catalog projector, SQLite
projection owner and index reconciler. Its explicit OS boundary is a recording
index sink. The controls cover work deduplication, full category identities,
source isolation, complete-snapshot deletion, bounded preview reads, incremental
metadata changes, system-purge recovery, failed-batch recovery and serialized
index submissions.

All eight executed input files were exported as raw Git blob bytes from the
product commit. Both SHA-256 and Git object IDs were verified after transfer,
and hashes were checked again after execution. A preceding Windows `git archive`
export converted line endings to CRLF; the strict final hash comparison caught
that conversion. The retained final run uses canonical bytes, and its receipt
records this correction. No application source was altered to satisfy a check.

Canonical component receipt SHA-256:
`9a7dec136bc685074186018ab5f05c046337244698f15e1da4a74b4a5b1d8899`.

The existing **11-group routing component** receipt remains separately bound to
`714644899ed92b33ac7ad3cc9bccee890b820504`. All six of its component input hashes
match this R4 product exactly. That component result is reused without claiming
a new execution. The historical SDK/declaration-boundary result is not promoted
to a current integrated app, provider, or receiving-window result.

## Remaining native acceptance

`nativeTestsExecuted` is **0**. This evidence does not establish app or extension
linking, a loaded production corpus, a real Spotlight index, system-hosted
long-press Quick Look, work/category activity delivery to an actual receiving
window, original-provider runtime, language/RTL UI, signing, archive validation,
or TestFlight processing. Those remain separate gates on genuine built products.
The four English/Hebrew menu selectors retain their existing exact locale scope;
their source inclusion does not provide Spotlight or full Hebrew TOC coverage.

No heavy Mac build, simulator mutation, signing change, certificate creation or
disk cleanup was performed for this source-isolation checkpoint.
