# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`upstream/main-2026-09-04`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `upstream/main-2026-09-04` · **בסיס מסונכרן:** `9cb10ca055d9` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `314` · **תיקיות קוד:** `43`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (upstream/main-2026-09-04)

```text
  .github/  (8)
  .gitignore
  AGENTS.md
  CLAUDE.md
  CONTRIBUTING.md
  EVIDENCE_ARCHIVE.md
  LICENSE
  Maktabah.xcodeproj/  (7)
  README.md
  SECURITY.md
  Screenshots/  (1)
  Source/  (285)
  ci_scripts/  (1)
  docs/  (4)
```

### התפלגות נתיבים (upstream/main-2026-09-04)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מסכים וממשק | 113 | `Screenshots/AppMode.gif` · `Source/Add-On View/BundledArabicButton.swift` |
| שירותים וליבה | 62 | `Source/Managers/Annotations/AnnotationCoordinator.swift` · `Source/Managers/App Config/AppConfig.swift` |
| משאבים ונכסים | 54 | `.gitignore` · `LICENSE` |
| מימוש | 39 | `Source/Al-Qur'an/QuranNashVC.swift` · `Source/Al-Qur'an/QuranSidebarVC.swift` |
| בנייה וכלים | 18 | `.github/FUNDING.yml` · `.github/ISSUE_TEMPLATE/bug_report.md` |
| מודלים וחוזים | 18 | `Source/Models/AnnotationChangeTypes.swift` · `Source/Models/AnnotationJsonDocument.swift` |
| תיעוד | 10 | `AGENTS.md` · `CLAUDE.md` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
