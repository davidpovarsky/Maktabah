# Library and Book Info source integration — 29 November 2026

This branch adopts the existing Library selection and retained Book Info source, based on `f6156008f1095986fefe3b619dd5936df0d72aa5`. All six existing app files matched the accepted proposal preimages exactly. The later Book26 Library publication `839c4da8` retains both actor-isolated witness initializations; no older full-file replacement discards it.

The 240-line native routing extension is placed in downstream `MaktabahNativeLibraryController.swift`. Its function bodies are byte-identical after normalizing one `fileprivate` linkage modifier. Five newly introduced routing-storage properties become internal for access by that same-module extension; no pre-existing field's access changes. The original controller keeps lifecycle callbacks, stored bridge state and its existing UI. Shared base list defaults preserve ordinary callers. The original search/filter, data/index, database and reader implementations are unchanged.

`SOURCE_INTAKE.json` records current upstream identity, ownership, exact hashes, original receipts and required final integration. The reused 35/35 Library and 26/26 Book-Library controls, including preserved negative cases, are component evidence using explicit UIKit/domain boundaries. They are not a new run or native UI result.

The new Apple check parsed all eleven complete source files together on Apple Swift6.4 with the actual iPhoneSimulator27 SDK and iOS target. It passed with no diagnostics. This is syntax verification, not typechecking, AppIntents discovery or native execution.

Wave3 owns shared scene/composition wiring and root owns Xcode membership and the final app build. Private Library query/category scope remains a separate behavior from cached row discovery. Production installation, full package search, reader/performance and final TestFlight acceptance remain open until their real current-source runs pass.
