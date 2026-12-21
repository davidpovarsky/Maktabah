# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`feature/itorah-communication-staging-20261209`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `feature/itorah-communication-staging-20261209` · **בסיס מסונכרן:** `a1e483603ad4` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `528` · **תיקיות קוד:** `86`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (feature/itorah-communication-staging-20261209)

```text
  .gitattributes
  .github/  (23)
  .gitignore
  AGENTS.md
  CLAUDE.md
  CONTRIBUTING.md
  EVIDENCE_ARCHIVE.md
  LICENSE
  Maktabah.xcodeproj/  (7)
  PROJECT_AGENT_GUIDANCE.md
  PROJECT_BOARD.md
  README.md
  README_OTZARIA_PHASE1.md
  SECURITY.md
  Screenshots/  (1)
  Scripts/  (19)
  Source/  (380)
  Vendor/  (77)
  ci_scripts/  (1)
  docs/  (6)
  maktabah_otsaria_phase1.zip
  scripts/  (1)
```

### התפלגות נתיבים (feature/itorah-communication-staging-20261209)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מסכים וממשק | 137 | `Screenshots/AppMode.gif` · `Source/Add-On View/BundledArabicButton.swift` |
| מימוש | 124 | `Scripts/CI/cache-key-inputs.py` · `Scripts/CI/ensure-otzaria-upstream-checkout.sh` |
| שירותים וליבה | 98 | `Source/Managers/Annotations/AnnotationCoordinator.swift` · `Source/Managers/App Config/AppConfig.swift` |
| משאבים ונכסים | 65 | `.gitattributes` · `.gitignore` |
| בנייה וכלים | 38 | `.github/FUNDING.yml` · `.github/ISSUE_TEMPLATE/bug_report.md` |
| תיעוד | 26 | `AGENTS.md` · `CLAUDE.md` |
| מודלים וחוזים | 26 | `Source/Models/AnnotationChangeTypes.swift` · `Source/Models/AnnotationJsonDocument.swift` |
| בדיקות | 14 | `Scripts/Tests/test_data_profiles.py` · `Scripts/Tests/test_package_otzaria_search_artifact.py` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
