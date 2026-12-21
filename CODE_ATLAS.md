# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`codex/otzaria-search-upgrade-clean`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `codex/otzaria-search-upgrade-clean` · **בסיס מסונכרן:** `b97eb61dcfec` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `434` · **תיקיות קוד:** `78`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (codex/otzaria-search-upgrade-clean)

```text
  .gitattributes
  .github/  (10)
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
  Scripts/  (11)
  Source/  (327)
  Vendor/  (59)
  ci_scripts/  (1)
  docs/  (5)
  maktabah_otsaria_phase1.zip
  scripts/  (1)
```

### התפלגות נתיבים (codex/otzaria-search-upgrade-clean)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מסכים וממשק | 124 | `Screenshots/AppMode.gif` · `Source/Add-On View/BundledArabicButton.swift` |
| מימוש | 97 | `Scripts/CI/cache-key-inputs.py` · `Scripts/CI/ensure-otzaria-upstream-checkout.sh` |
| שירותים וליבה | 82 | `Source/Managers/Annotations/AnnotationCoordinator.swift` · `Source/Managers/App Config/AppConfig.swift` |
| משאבים ונכסים | 61 | `.gitattributes` · `.gitignore` |
| בנייה וכלים | 23 | `.github/ISSUE_TEMPLATE/bug_report.md` · `.github/ISSUE_TEMPLATE/feature_request.md` |
| תיעוד | 21 | `AGENTS.md` · `CLAUDE.md` |
| מודלים וחוזים | 19 | `Source/Models/Annotations.swift` · `Source/Models/ArchiveErrors.swift` |
| בדיקות | 7 | `Scripts/Tests/test_package_otzaria_search_artifact.py` · `Vendor/OtzariaBootstrapTests/integration.swift` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
