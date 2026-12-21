# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`otz/pro03-hanlin-application99-20261203`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `otz/pro03-hanlin-application99-20261203` · **בסיס מסונכרן:** `2a2193d3d0d0` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `5,432` · **תיקיות קוד:** `657`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (otz/pro03-hanlin-application99-20261203)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (48)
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
  Maktabah-iOSNativeTests/  (9)
  Maktabah-iOSUITests/  (47)
  Maktabah.xcodeproj/  (13)
  MaktabahTests/  (18)
  MiniApps/  (7)
  PROJECT_AGENT_GUIDANCE.md
  PROJECT_BOARD.md
  Package.swift
  Podfile
  README.md
  README_OTZARIA_PHASE1.md
  SECURITY.md
  SOURCE_TO_PORT_DIFF.md
  Screenshots/  (1)
  Scripts/  (400)
  Source/  (1132)
  Tests/  (1322)
  UPSTREAM_SYNC_2026-10-21_BASELINE.md
  UPSTREAM_SYNC_CHANGE_COVERAGE.md
  UPSTREAM_SYNC_CONFLICT_LEDGER.md
  UPSTREAM_SYNC_DOWNSTREAM_PRESERVATION.md
  UPSTREAM_SYNC_FINAL_REPORT.md
  UPSTREAM_SYNC_V42_FEATURE_PARITY.md
  UPSTREAM_SYNC_VALIDATION_MATRIX.md
  Vendor/  (215)
  ci_scripts/  (1)
  docs/  (1998)
  maktabah_otsaria_phase1.zip
  mkdocs.yml
  scripts/  (4)
  tools/  (164)
```

### התפלגות נתיבים (otz/pro03-hanlin-application99-20261203)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מימוש | 1798 | `MiniApps/FileWorkshop/build.py` · `MiniApps/FileWorkshop/source/nativescript/app/bundle.mjs` |
| בדיקות | 1601 | `Maktabah-iOSNativeTests/AnnotationFirstSaveAcceptanceTests.swift` · `Maktabah-iOSNativeTests/NotebookAnnotationConsumerTests.swift` |
| משאבים ונכסים | 541 | `.gitattributes` · `.gitignore` |
| מסכים וממשק | 523 | `Screenshots/AppMode.gif` · `Scripts/CI/current-hosted-sdk-ownership-review-38d21777.json` |
| מודלים וחוזים | 312 | `Scripts/CI/cloud-import-identity-apple.inputs.json` · `Scripts/CI/cloud-import-identity-apple.py` |
| תיעוד | 281 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| שירותים וליבה | 280 | `Scripts/CI/OriginalEditorDistributionAPICheck.swift` · `Scripts/CI/OriginalEditorLocalAnnotationAPICheck.swift` |
| בנייה וכלים | 96 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
