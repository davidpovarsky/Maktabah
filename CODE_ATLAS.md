# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`codex/upstream-main-sync-2026-09-04`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `codex/upstream-main-sync-2026-09-04` · **בסיס מסונכרן:** `6d3a288580bf` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `443` · **תיקיות קוד:** `79`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (codex/upstream-main-sync-2026-09-04)

```text
  .gitattributes
  .github/  (11)
  .gitignore
  AGENTS.md
  CLAUDE.md
  CONTRIBUTING.md
  EVIDENCE_ARCHIVE.md
  LICENSE
  Maktabah.xcodeproj/  (7)
  PROJECT_BOARD.md
  README.md
  README_OTZARIA_PHASE1.md
  SECURITY.md
  Screenshots/  (1)
  Scripts/  (12)
  Source/  (331)
  Vendor/  (62)
  ci_scripts/  (1)
  docs/  (5)
  maktabah_otsaria_phase1.zip
  scripts/  (1)
```

### התפלגות נתיבים (codex/upstream-main-sync-2026-09-04)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מסכים וממשק | 125 | `Screenshots/AppMode.gif` · `Source/Add-On View/BundledArabicButton.swift` |
| מימוש | 102 | `Scripts/CI/cache-key-inputs.py` · `Scripts/CI/ensure-otzaria-upstream-checkout.sh` |
| שירותים וליבה | 82 | `Source/Managers/Annotations/AnnotationCoordinator.swift` · `Source/Managers/App Config/AppConfig.swift` |
| משאבים ונכסים | 61 | `.gitattributes` · `.gitignore` |
| בנייה וכלים | 24 | `.github/ISSUE_TEMPLATE/bug_report.md` · `.github/ISSUE_TEMPLATE/feature_request.md` |
| תיעוד | 22 | `AGENTS.md` · `CLAUDE.md` |
| מודלים וחוזים | 19 | `Source/Models/Annotations.swift` · `Source/Models/ArchiveErrors.swift` |
| בדיקות | 8 | `Scripts/Tests/test_package_otzaria_search_artifact.py` · `Vendor/OtzariaBootstrapTests/integration.swift` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
