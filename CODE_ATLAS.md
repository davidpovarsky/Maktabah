# Maktabah · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`feature/hanlin-voice-consumer-hook-20261215`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `feature/hanlin-voice-consumer-hook-20261215` · **בסיס מסונכרן:** `b14e5e60d1b4` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `836` · **תיקיות קוד:** `108`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (feature/hanlin-voice-consumer-hook-20261215)

```text
  .gitattributes
  .github/  (23)
  .gitignore
  .gitmodules
  AGENTS.md
  CLAUDE.md
  CONTRIBUTING.md
  EVIDENCE_ARCHIVE.md
  LICENSE
  Maktabah.xcodeproj/  (7)
  Meetings/  (289)
  PROJECT_AGENT_GUIDANCE.md
  PROJECT_BOARD.md
  README.md
  README_OTZARIA_PHASE1.md
  SECURITY.md
  Screenshots/  (1)
  Scripts/  (19)
  Source/  (380)
  Vendor/  (95)
  ci_scripts/  (1)
  docs/  (6)
  maktabah_otsaria_phase1.zip
  scripts/  (1)
```

### התפלגות נתיבים (feature/hanlin-voice-consumer-hook-20261215)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 220 | `Meetings/tests/contracts/README.md` · `Meetings/tests/contracts/SwiftContractProbe.swift` |
| מימוש | 153 | `Meetings/apps/meetings/app/error.tsx` · `Meetings/apps/meetings/app/layout.tsx` |
| מסכים וממשק | 142 | `Meetings/apps/meetings/components/AccessiblePreJoin.tsx` · `Meetings/apps/meetings/components/MeetingsApp.tsx` |
| שירותים וליבה | 102 | `Meetings/apps/meetings/app/api/meetings/v2/[...path]/route.ts` · `Meetings/packages/communication-web/SourceCapabilityBridge.ts` |
| משאבים ונכסים | 84 | `.gitattributes` · `.gitignore` |
| תיעוד | 67 | `AGENTS.md` · `CLAUDE.md` |
| בנייה וכלים | 41 | `.github/FUNDING.yml` · `.github/ISSUE_TEMPLATE/bug_report.md` |
| מודלים וחוזים | 27 | `Source/Models/AnnotationChangeTypes.swift` · `Source/Models/AnnotationJsonDocument.swift` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Maktabah/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
