# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`sqc/maktabah-case-license-ci-guard-20261211`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `sqc/maktabah-case-license-ci-guard-20261211` · **בסיס מסונכרן:** `a34a81ea0a38` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `6,225` · **תיקיות קוד:** `731`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (sqc/maktabah-case-license-ci-guard-20261211)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (49)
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
  Maktabah-iOSUITests/  (50)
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
  Scripts/  (487)
  Source/  (1136)
  Tests/  (1804)
  UPSTREAM_SYNC_2026-10-21_BASELINE.md
  UPSTREAM_SYNC_CHANGE_COVERAGE.md
  UPSTREAM_SYNC_CONFLICT_LEDGER.md
  UPSTREAM_SYNC_DOWNSTREAM_PRESERVATION.md
  UPSTREAM_SYNC_FINAL_REPORT.md
  UPSTREAM_SYNC_V42_FEATURE_PARITY.md
  UPSTREAM_SYNC_VALIDATION_MATRIX.md
  Vendor/  (219)
  ci_scripts/  (1)
  docs/  (2209)
  maktabah_otsaria_phase1.zip
  mkdocs.yml
  tools/  (169)
```

### התפלגות נתיבים (sqc/maktabah-case-license-ci-guard-20261211)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 2087 | `Maktabah-iOSNativeTests/AnnotationFirstSaveAcceptanceTests.swift` · `Maktabah-iOSNativeTests/NotebookAnnotationConsumerTests.swift` |
| מימוש | 1845 | `MiniApps/FileWorkshop/build.py` · `MiniApps/FileWorkshop/source/nativescript/app/bundle.mjs` |
| משאבים ונכסים | 633 | `.gitattributes` · `.gitignore` |
| מסכים וממשק | 547 | `Screenshots/AppMode.gif` · `Scripts/CI/current-hosted-sdk-ownership-review-38d21777.json` |
| שירותים וליבה | 394 | `Scripts/CI/OriginalEditorDistributionAPICheck.swift` · `Scripts/CI/OriginalEditorLocalAnnotationAPICheck.swift` |
| מודלים וחוזים | 319 | `Scripts/CI/cloud-import-identity-apple.inputs.json` · `Scripts/CI/cloud-import-identity-apple.py` |
| תיעוד | 303 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| בנייה וכלים | 97 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
