# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`codex/otzaria-miniapps-bridge-20261123`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `codex/otzaria-miniapps-bridge-20261123` · **בסיס מסונכרן:** `bd8bb2d3a024` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `2,232` · **תיקיות קוד:** `287`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (codex/otzaria-miniapps-bridge-20261123)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (43)
  .gitignore
  .gitmodules
  .swiftformat
  .swiftlint.yml
  AGENTS.md
  CLAUDE.md
  CONTRIBUTING.md
  CloudKit/  (1)
  DESIGN_LANGUAGE.md
  EVIDENCE_ARCHIVE.md
  GEMINI.md
  LICENSE
  Maktabah-iOSNativeTests/  (1)
  Maktabah-iOSUITests/  (24)
  Maktabah.xcodeproj/  (9)
  MaktabahTests/  (17)
  MiniApps/  (7)
  PROJECT_AGENT_GUIDANCE.md
  PROJECT_BOARD.md
  Podfile
  README.md
  README_OTZARIA_PHASE1.md
  SECURITY.md
  SOURCE_TO_PORT_DIFF.md
  Screenshots/  (1)
  Scripts/  (216)
  Source/  (835)
  Tests/  (166)
  UPSTREAM_SYNC_2026-10-21_BASELINE.md
  UPSTREAM_SYNC_CHANGE_COVERAGE.md
  UPSTREAM_SYNC_CONFLICT_LEDGER.md
  UPSTREAM_SYNC_DOWNSTREAM_PRESERVATION.md
  UPSTREAM_SYNC_FINAL_REPORT.md
  UPSTREAM_SYNC_V42_FEATURE_PARITY.md
  UPSTREAM_SYNC_VALIDATION_MATRIX.md
  Vendor/  (198)
  ci_scripts/  (1)
  docs/  (528)
  maktabah_otsaria_phase1.zip
  mkdocs.yml
  scripts/  (1)
  tools/  (133)
```

### התפלגות נתיבים (codex/otzaria-miniapps-bridge-20261123)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מימוש | 632 | `MiniApps/FileWorkshop/build.py` · `MiniApps/FileWorkshop/source/nativescript/app/bundle.mjs` |
| בדיקות | 388 | `Maktabah-iOSNativeTests/OriginalAnnotationBatchNativeAcceptanceTests.swift` · `Maktabah-iOSUITests/BackendTransitionAcceptanceTests.swift` |
| מסכים וממשק | 334 | `Screenshots/AppMode.gif` · `Scripts/run-chavrusa-component-tests.sh` |
| משאבים ונכסים | 312 | `.gitattributes` · `.gitignore` |
| תיעוד | 200 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| שירותים וליבה | 169 | `Scripts/CI/OriginalEditorDistributionAPICheck.swift` · `Scripts/CI/OriginalEditorLocalAnnotationAPICheck.swift` |
| מודלים וחוזים | 119 | `Scripts/CI/cloud-import-identity-apple.inputs.json` · `Scripts/CI/cloud-import-identity-apple.py` |
| בנייה וכלים | 78 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
