# Maktabah · חברותא ואוצריא

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`codex/maayanot-integration-20261222`)

- **מאגר:** `davidpovarsky/Maktabah` · **ענף:** `codex/maayanot-integration-20261222` · **בסיס מסונכרן:** `e6026a75ee00` · **תאריך סנכרון:** `2026-12-25`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `6,792` · **תיקיות קוד:** `839`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (codex/maayanot-integration-20261222)

```text
  .agents/  (16)
  .codex/  (7)
  .gitattributes
  .github/  (50)
  .gitignore
  .gitmodules
  .swiftformat
  .swiftlint.yml
  AGENTS.md
  CLAUDE.md
  CODE_ATLAS.md
  CONTRIBUTING.md
  CloudKit/  (1)
  DESIGN_LANGUAGE.md
  EVIDENCE_ARCHIVE.md
  GEMINI.md
  LICENSE
  Maktabah-iOSNativeTests/  (48)
  Maktabah-iOSUITests/  (53)
  Maktabah.xcodeproj/  (13)
  MaktabahTests/  (27)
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
  Scripts/  (495)
  Source/  (1187)
  Tests/  (1887)
  UPSTREAM_SYNC_2026-10-21_BASELINE.md
  UPSTREAM_SYNC_CHANGE_COVERAGE.md
  UPSTREAM_SYNC_CONFLICT_LEDGER.md
  UPSTREAM_SYNC_DOWNSTREAM_PRESERVATION.md
  UPSTREAM_SYNC_FINAL_REPORT.md
  UPSTREAM_SYNC_V42_FEATURE_PARITY.md
  UPSTREAM_SYNC_VALIDATION_MATRIX.md
  Vendor/  (256)
  ci_scripts/  (1)
  docs/  (2539)
  maktabah_otsaria_phase1.zip
  mkdocs.yml
  tools/  (174)
```

### התפלגות נתיבים (codex/maayanot-integration-20261222)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 2236 | `Maktabah-iOSNativeTests/ActionCatalogProjectionCacheTests.swift` · `Maktabah-iOSNativeTests/AnnotationFirstSaveAcceptanceTests.swift` |
| מימוש | 2044 | `MiniApps/FileWorkshop/build.py` · `MiniApps/FileWorkshop/source/nativescript/app/bundle.mjs` |
| משאבים ונכסים | 676 | `.gitattributes` · `.gitignore` |
| מסכים וממשק | 613 | `Screenshots/AppMode.gif` · `Scripts/CI/current-hosted-sdk-ownership-review-38d21777.json` |
| שירותים וליבה | 451 | `Scripts/CI/OriginalEditorDistributionAPICheck.swift` · `Scripts/CI/OriginalEditorLocalAnnotationAPICheck.swift` |
| מודלים וחוזים | 350 | `Scripts/CI/cloud-import-identity-apple.inputs.json` · `Scripts/CI/cloud-import-identity-apple.py` |
| תיעוד | 323 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| בנייה וכלים | 99 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

[תיקיות מימוש](.github/code-atlas/MODULES.md) · [עץ מלא](.github/code-atlas/TREE.txt) · [מפתח נתיבים](.github/code-atlas/paths.tsv) · [הצהרות נבחרות](.github/code-atlas/symbols.tsv)

**בחירת גרסה** · המדריך להלן מתייחס לענף ברירת המחדל `dev`. לפני עריכה השוו את ענף העבודה ואת מזהה הגרסה. המפה מתעדת את מבנה הפרויקט ואינה מעניקה הרשאות כתיבה.

מדריכים נוספים למבנים אחרים באותו מאגר

- [`otz/testflight-8a6813be-20261211` · a367cbc450](.github/code-atlas/product/GUIDE.md)
- [`otz/integration-sync-20261211` · 4e3ea1b747](.github/code-atlas/registry/GUIDE.md)

**davidpovarsky/Maktabah** · [עץ הגרסה](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/) · 511 נתיבים

`dev` · `0fb345999ded39a2d68e91e348d449bd06b2408c`

מקור ההשוואה — [bismillah-100/Maktabah](https://github.com/bismillah-100/Maktabah/tree/4203de5fd77beb119e5826e039be1a61325f7be0) · 4203de5fd77beb119e5826e039be1a61325f7be0

## משימה לדוגמה · מעבר מחיפוש לקריאה

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| חיפוש | [`Source/Otzaria/Search`](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Search) | [`Source/Otzaria/Search/OtzariaSearchMode.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Search/OtzariaSearchMode.swift)  | ללא התאמה במקור |
| ניווט | [`Source/Otzaria/Navigation`](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Navigation) | [`Source/Otzaria/Navigation/OtzariaNavigationAdapter.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Navigation/OtzariaNavigationAdapter.swift)  | ללא התאמה במקור |
| קריאה | [`Source/Otzaria/Reading`](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Reading) | [`Source/Otzaria/Reading/OtzariaLineAnchor.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Reading/OtzariaLineAnchor.swift)  | ללא התאמה במקור |
| אחסון | [`Source/Otzaria/Storage`](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Storage) | [`Source/Otzaria/Storage/ITorahSharedContainer.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Storage/ITorahSharedContainer.swift)  | ללא התאמה במקור |

העדיפו הרחבה תחת Source/Otzaria. לשכבות ChavrusaText ובדיקות הניתוב קראו את מדריך ענף הפיתוח המתאים.

## איפה משלבים שינוי

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| מודל | [`Source/Otzaria/Domain`](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Domain) | [`Source/Otzaria/Domain/OtzariaModels.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Domain/OtzariaModels.swift)  | ללא התאמה במקור |
| נתונים | [`Source/Otzaria/Data`](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Data) | [`Source/Otzaria/Data/OtzariaSchema.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/Data/OtzariaSchema.swift)  | ללא התאמה במקור |
| רכיבים | [`Source/Otzaria/SharedUI`](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/SharedUI) | [`Source/Otzaria/SharedUI/OtzariaStateViews.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Otzaria/SharedUI/OtzariaStateViews.swift)  | ללא התאמה במקור |
| קורא מקורי | [`Source/Reader`](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Reader) | [`Source/Reader/BookInfo.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Reader/BookInfo.swift)  | תוכן מקור בנתיב אחר |
| מודלים מקוריים | [`Source/Models`](https://github.com/davidpovarsky/Maktabah/tree/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Models) | [`Source/Models/Quran.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Models/Quran.swift)  | ללא התאמה במקור |

הטבלה מתארת סדר בדיקה מומלץ. הדוגמאות בתיקיות הן נקודות עיון. התאימו את השינוי למחלקה או לממשק הקיימים לאחר בדיקת הקריאות והבעלות.

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים. קראו את הוראות המאגר והוראות התיקיות החלות על הקובץ. [`AGENTS.md`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/AGENTS.md)
2. השוו את שורות היעד למקור ולהיסטוריה. שמרו את קוד המקור ואת החוזים הקיימים. הרחבה מקומית שייכת לשכבת הפורק. נתיב חדש או שונה אינו הוכחת בעלות.
3. ודאו שהקובץ נכלל ביעד, בחבילה או ברישום הנכון. [`Maktabah.xcodeproj/project.pbxproj`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Maktabah.xcodeproj/project.pbxproj)
4. התחילו בבדיקה הקרובה לפעולה, שחזרו את המקרה המקורי והוסיפו מקרה גבול. [`Scripts/Tests/test_data_profiles.py`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Scripts/Tests/test_data_profiles.py) · [`Scripts/Tests/test_shared_storage.py`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Scripts/Tests/test_shared_storage.py) · [`Scripts/Tests/test_package_otzaria_search_artifact.py`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Scripts/Tests/test_package_otzaria_search_artifact.py)
5. ודאו שההפרש כולל רק את השינוי שלכם. תעדו גרסה, קבצים ובדיקות בפועל.

```sh
git status --short --branch
git rev-parse HEAD
git log -5 --oneline -- "Source/Otzaria/Search"
git diff --check
```

## עץ ברמה העליונה

```text
  .github/  (22)
  AGENTS.md
  Maktabah.xcodeproj/  (7)
  Screenshots/  (1)
  Scripts/  (19)
  Source/  (379)
  Vendor/  (63)
  ci_scripts/  (1)
  docs/  (7)
  scripts/  (1)
```

## אינדקס לפי שמות ונתיבים

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בנייה וכלים | 49 | [`Source/Info.plist`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Info.plist) · [`.github/FUNDING.yml`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/.github/FUNDING.yml) |
| בדיקות | 3 | [`Scripts/Tests/test_data_profiles.py`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Scripts/Tests/test_data_profiles.py) · [`Scripts/Tests/test_shared_storage.py`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Scripts/Tests/test_shared_storage.py) |
| רכיבי ממשק | 8 | [`Source/Add-On View/BundledArabicButton.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Add-On%20View/BundledArabicButton.swift) · [`Source/iOS/Theme/ThemeComponents.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/iOS/Theme/ThemeComponents.swift) |
| מימוש נוסף | 111 | [`Source/XIB/IbarotTextVC.xib`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/XIB/IbarotTextVC.xib) · [`Source/Reader/BookInfo.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Reader/BookInfo.swift) |
| מסכים ותצוגה | 80 | [`Source/View/SplitVC.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/View/SplitVC.swift) · [`Source/View/Toolbar.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/View/Toolbar.swift) |
| ניווט ופעולות | 2 | [`Source/Reader/Navigation.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Reader/Navigation.swift) · [`Source/Managers/Annotations/AnnotationCoordinator.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Managers/Annotations/AnnotationCoordinator.swift) |
| שירותים וגישור | 21 | [`Source/ZayitSearch/ZayitSearchReaderNavigationAdapter.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/ZayitSearch/ZayitSearchReaderNavigationAdapter.swift) · [`Source/Managers/Database/ResultsHandler.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Managers/Database/ResultsHandler.swift) |
| אחסון ונתונים | 34 | [`Source/Managers/String/TextStorage.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Managers/String/TextStorage.swift) · [`Source/Managers/Library/BookPageCache.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Managers/Library/BookPageCache.swift) |
| מצב ובקרים | 31 | [`Source/Models/ReaderState.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Models/ReaderState.swift) · [`Source/View/WindowController.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/View/WindowController.swift) |
| מודלים וחוזים | 29 | [`Source/Models/Quran.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Models/Quran.swift) · [`Source/Models/Narrator.swift`](https://github.com/davidpovarsky/Maktabah/blob/0fb345999ded39a2d68e91e348d449bd06b2408c/Source/Models/Narrator.swift) |

העץ משקף את גרסת המקור שלפני הוספת המדריך. הסיווג האוטומטי הוא כלי איתור. סימוני ההצהרות נלקחו מסריקה טקסטואלית של קובצי מפתח לפי מזהה Git. היקף הבדיקות במדריך הוא המלצה בלבד.

### מהדורת המשנה ופרטי המקור

- `Source/LibraryBackend/LibraryBackendProtocols.swift` — בחירת המהדורה לפי מזהה החיבור. `LibraryBackendModels.swift` ו־`BackendCoordinator.swift` מספקים את פרטי המקור והרישיון.
- `Scripts/build-mishnah.py` יוצר את `Source/LibraryBackend/Mishnah.bundledata` לקריאה ביישום ובהרחבות. הטעינה לפי מראה מקום נמצאת ב־`Source/Sefaria/Domain/SefariaModels.swift`.
