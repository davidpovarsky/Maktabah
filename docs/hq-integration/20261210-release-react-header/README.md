# Release React header projection

The original Release Simulator driver omitted the authenticated React header projection already used by Debug and hosted builds. The new regression executes the real Release command-construction block with the real projection helper in a temporary receipt fixture and captures the command instead of invoking a native build. It fails against e1c420 because -xcconfig is absent, then passes with the change. All 27 focused controls pass; the original 22 methods remain present.

The helper now accepts only Debug or Release, with unchanged Debug default behavior. Release uses its observed Release-iphonesimulator products include path. The production driver retains all original command literals, SDK admission and acceptance gates, creates the same source/header/ABI-bound projection before building, and verifies it after the original BFT. Explicit-module scheduling, SDK bytes and original projection authentication are unchanged.

STATE.json is a genuine Xcode 27.2 Release showBuildSettings observation. It used retained, hash-verified seven generated inputs produced at fb8e280c with the e1c420 checkout; the canonical project tree is identical. Current files were preserved and restored with original bytes/inodes, retained custody was unchanged, and CLOSURE.json independently confirms the owned process and workspace lock closed. This is diagnostic evidence only.

No native Release import or application build was run. Release dependencies/products were absent. OBSERVATION.json records this limit; the full original source-bound Release build and product gates remain mandatory. No Debug products were relabeled as Release.
