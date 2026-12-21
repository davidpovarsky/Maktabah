# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`fix/maktabah-search-detail-unification`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `fix/maktabah-search-detail-unification` · **בסיס מסונכרן:** `65ecf2972821` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `621` · **תיקיות קוד:** `94`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (fix/maktabah-search-detail-unification)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (20)
  .gitignore
  AGENTS.md
  CLAUDE.md
  CONTRIBUTING.md
  CloudKit/  (1)
  DESIGN_LANGUAGE.md
  EVIDENCE_ARCHIVE.md
  GEMINI.md
  LICENSE
  Maktabah.xcodeproj/  (7)
  PROJECT_AGENT_GUIDANCE.md
  PROJECT_BOARD.md
  README.md
  README_OTZARIA_PHASE1.md
  SECURITY.md
  Screenshots/  (1)
  Scripts/  (28)
  Source/  (423)
  Vendor/  (86)
  ci_scripts/  (1)
  docs/  (14)
  maktabah_otsaria_phase1.zip
  scripts/  (1)
  tools/  (1)
```

### התפלגות נתיבים (fix/maktabah-search-detail-unification)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מימוש | 149 | `Scripts/CI/cache-key-inputs.py` · `Scripts/CI/ensure-otzaria-upstream-checkout.sh` |
| מסכים וממשק | 140 | `Screenshots/AppMode.gif` · `Source/Add-On View/BundledArabicButton.swift` |
| שירותים וליבה | 110 | `Scripts/CI/app-store-connect-provisioning.py` · `Source/LibraryBackend/QualifiedLocatorStore.swift` |
| משאבים ונכסים | 74 | `.gitattributes` · `.gitignore` |
| תיעוד | 51 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| בנייה וכלים | 41 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
| מודלים וחוזים | 33 | `Scripts/CI/verify-cloudkit-production-schema.py` · `Source/LibraryBackend/LegacyIdentityRegistry.swift` |
| בדיקות | 23 | `Scripts/Tests/test_data_profiles.py` · `Scripts/Tests/test_package_otzaria_search_artifact.py` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
