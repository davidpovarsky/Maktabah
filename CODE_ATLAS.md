# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`codex/otzaria-release-completion-20261129`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `codex/otzaria-release-completion-20261129` · **בסיס מסונכרן:** `d1da43ebe5dd` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `2,945` · **תיקיות קוד:** `452`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (codex/otzaria-release-completion-20261129)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (46)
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
  Maktabah-iOSUITests/  (39)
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
  Scripts/  (325)
  Source/  (957)
  Tests/  (201)
  UPSTREAM_SYNC_2026-10-21_BASELINE.md
  UPSTREAM_SYNC_CHANGE_COVERAGE.md
  UPSTREAM_SYNC_CONFLICT_LEDGER.md
  UPSTREAM_SYNC_DOWNSTREAM_PRESERVATION.md
  UPSTREAM_SYNC_FINAL_REPORT.md
  UPSTREAM_SYNC_V42_FEATURE_PARITY.md
  UPSTREAM_SYNC_VALIDATION_MATRIX.md
  Vendor/  (201)
  ci_scripts/  (1)
  docs/  (927)
  maktabah_otsaria_phase1.zip
  mkdocs.yml
  scripts/  (1)
  tools/  (160)
```

### התפלגות נתיבים (codex/otzaria-release-completion-20261129)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מימוש | 957 | `MiniApps/FileWorkshop/build.py` · `MiniApps/FileWorkshop/source/nativescript/app/bundle.mjs` |
| מסכים וממשק | 474 | `Screenshots/AppMode.gif` · `Scripts/CI/current-hosted-sdk-ownership-review-65bc46aa.json` |
| בדיקות | 458 | `Maktabah-iOSNativeTests/OriginalAnnotationBatchNativeAcceptanceTests.swift` · `Maktabah-iOSUITests/BackendTransitionAcceptanceTests.swift` |
| משאבים ונכסים | 398 | `.gitattributes` · `.gitignore` |
| שירותים וליבה | 212 | `Scripts/CI/OriginalEditorDistributionAPICheck.swift` · `Scripts/CI/OriginalEditorLocalAnnotationAPICheck.swift` |
| תיעוד | 210 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| מודלים וחוזים | 155 | `Scripts/CI/cloud-import-identity-apple.inputs.json` · `Scripts/CI/cloud-import-identity-apple.py` |
| בנייה וכלים | 81 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
