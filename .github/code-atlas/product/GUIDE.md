# Maktabah · חברותא ואוצריא

[חזרה למפת המאגר](../../../CODE_ATLAS.md) · [תיקיות מימוש](MODULES.md) · [עץ מלא](TREE.md) · [מפתח נתיבים](paths.md) · [הצהרות נבחרות](symbols.tsv)

**davidpovarsky/Maktabah** · [עץ הגרסה](https://github.com/davidpovarsky/Maktabah/tree/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/) · 28,370 נתיבים

`otz/testflight-8a6813be-20261211` · `a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b`

מקור ההשוואה — [bismillah-100/Maktabah](https://github.com/bismillah-100/Maktabah/tree/4203de5fd77beb119e5826e039be1a61325f7be0) · 4203de5fd77beb119e5826e039be1a61325f7be0

## משימה לדוגמה · פתיחת ספר מתוצאת חיפוש

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| חיפוש | [`Source/ChavrusaText/Search`](https://github.com/davidpovarsky/Maktabah/tree/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Search) | [`Source/ChavrusaText/Search/ReaderSearchContextCoordinator.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Search/ReaderSearchContextCoordinator.swift) [ReaderSearchContextCoordinator](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Search/ReaderSearchContextCoordinator.swift#L41) | ללא התאמה במקור |
| הרכבת נתיב | [`Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift) | ↩ [MaktabahNativeRoutingComposition](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift#L13) | ללא התאמה במקור |
| מצב הסצנה | [`Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneSession.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneSession.swift) | ↩ [MaktabahNativeSceneSession](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneSession.swift#L14) | ללא התאמה במקור |
| ממשק קורא | [`Source/Features/Reader`](https://github.com/davidpovarsky/Maktabah/tree/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Features/Reader) | [`Source/Features/Reader/iOS/iOSReaderView.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Features/Reader/iOS/iOSReaderView.swift) [iOSReaderView](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Features/Reader/iOS/iOSReaderView.swift#L11) | נתיב משותף שהשתנה |
| בדיקות ניתוב | [`Source/ChavrusaText/UIRoutingHost/Testing/MaktabahNativeRoutingAcceptanceProbes.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Testing/MaktabahNativeRoutingAcceptanceProbes.swift) | ↩ [MaktabahNativeActionAcceptanceProbe](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Testing/MaktabahNativeRoutingAcceptanceProbes.swift#L14) | ללא התאמה במקור |

השאירו את תרחישי הבדיקה מחוץ ל־iOSMainView. לשינוי ב־iOSMainView או בקובץ הפרויקט נדרשת בדיקת התאמת חתימות לפני הפצה. בדקו בחירת ספר ופתיחה חוזרת בשני חלונות.

## איפה משלבים שינוי

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| גישור לקורא | [`Source/ChavrusaText/ReaderHost`](https://github.com/davidpovarsky/Maktabah/tree/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/ReaderHost) | [`Source/ChavrusaText/ReaderHost/ChavrusaReaderHost.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/ReaderHost/ChavrusaReaderHost.swift) [ChavrusaReaderHost](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/ReaderHost/ChavrusaReaderHost.swift#L5) | ללא התאמה במקור |
| הערות | [`Source/ChavrusaText/Annotations`](https://github.com/davidpovarsky/Maktabah/tree/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Annotations) | [`Source/ChavrusaText/Annotations/BackendAnnotationBridge.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Annotations/BackendAnnotationBridge.swift) [BackendAnnotationBridge](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Annotations/BackendAnnotationBridge.swift#L102) | ללא התאמה במקור |
| חיבור צ׳אט ושחזור | [`Source/ChavrusaText/HanlinHostAdapter`](https://github.com/davidpovarsky/Maktabah/tree/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/HanlinHostAdapter) | [`Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift) [OtzariaHanlinChatView](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift#L63) | ללא התאמה במקור |
| אחסון משותף | [`Source/Otzaria/Storage/ITorahSharedContainer.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Otzaria/Storage/ITorahSharedContainer.swift) | ↩ [ITorahSharedContainer](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Otzaria/Storage/ITorahSharedContainer.swift#L34) | ללא התאמה במקור |
| תרחישי פתיחה | [`Source/ChavrusaText/Testing/iOSMainViewSmokeAutomation.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Testing/iOSMainViewSmokeAutomation.swift) | ↩ [iOSMainViewSmokeAutomation](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Testing/iOSMainViewSmokeAutomation.swift#L10) | ללא התאמה במקור |
| מקורות חלון ושורש | [`Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeWindowAndRootSources.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeWindowAndRootSources.swift) | ↩ [MaktabahNativeWindowSource](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeWindowAndRootSources.swift#L11) | ללא התאמה במקור |

הטבלה מתארת סדר בדיקה מומלץ. הדוגמאות בתיקיות הן נקודות עיון. התאימו את השינוי למחלקה או לממשק הקיימים לאחר בדיקת הקריאות והבעלות.

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים. קראו את הוראות המאגר והוראות התיקיות החלות על הקובץ. [`AGENTS.md`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/AGENTS.md)
2. השוו את שורות היעד למקור ולהיסטוריה. שמרו את קוד המקור ואת החוזים הקיימים. הרחבה מקומית שייכת לשכבת הפורק. נתיב חדש או שונה אינו הוכחת בעלות.
3. ודאו שהקובץ נכלל ביעד, בחבילה או ברישום הנכון. [`Package.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Package.swift) · [`Maktabah.xcodeproj/project.pbxproj`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Maktabah.xcodeproj/project.pbxproj) · [`Source/Otzaria/Actions/Package.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Otzaria/Actions/Package.swift) · [`Source/Otzaria/UIRouting/Package.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Otzaria/UIRouting/Package.swift) · [`Source/ChavrusaText/UIRoutingHost/Package.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Package.swift) · [`Source/ChavrusaText/Dependencies/CommandPalette/Package.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Dependencies/CommandPalette/Package.swift) · [`Source/ChavrusaText/SystemIntegration/Background/Package.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/SystemIntegration/Background/Package.swift)
4. התחילו בבדיקה הקרובה לפעולה, שחזרו את המקרה המקורי והוסיפו מקרה גבול. [`Source/ChavrusaText/UIRoutingHost/Testing/MaktabahNativeRoutingAcceptanceProbes.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/UIRoutingHost/Testing/MaktabahNativeRoutingAcceptanceProbes.swift) · [`Source/ChavrusaText/Testing/iOSMainViewSmokeAutomation.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Testing/iOSMainViewSmokeAutomation.swift) · [`tools/hq-search-tests.py`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/tools/hq-search-tests.py) · [`tools/test_o2b_native_ux.py`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/tools/test_o2b_native_ux.py) · [`MaktabahTests/SearchTests.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/MaktabahTests/SearchTests.swift)
5. ודאו שההפרש כולל רק את השינוי שלכם. תעדו גרסה, קבצים ובדיקות בפועל.

```sh
git status --short --branch
git rev-parse HEAD
git log -5 --oneline -- "Source/ChavrusaText/Search"
git diff --check
```

## עץ ברמה העליונה

```text
  .agents/  (16)
  .codex/  (7)
  .github/  (47)
  AGENTS.md
  CloudKit/  (1)
  Maktabah-iOSNativeTests/  (9)
  Maktabah-iOSUITests/  (50)
  Maktabah.xcodeproj/  (13)
  MaktabahTests/  (18)
  MiniApps/  (7)
  Package.swift
  Screenshots/  (1)
  Scripts/  (487)
  Source/  (1138)
  Tests/  (1804)
  Vendor/  (219)
  ci_scripts/  (1)
  docs/  (24355)
  tools/  (169)
```

## אינדקס לפי שמות ונתיבים

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בנייה וכלים | 600 | [`mkdocs.yml`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/mkdocs.yml) · [`Package.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Package.swift) |
| בדיקות | 1826 | [`Source/ChavrusaText/Testing/iOSMainViewSmokeAutomation.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Testing/iOSMainViewSmokeAutomation.swift) · [`Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/ProviderProtocols.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/ProviderProtocols.swift) |
| מימוש נוסף | 311 | [`Source/ChavrusaText/ReaderHost/ReaderSidebarPager.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/ReaderHost/ReaderSidebarPager.swift) · [`Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatOwner.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatOwner.swift) |
| שירותים וגישור | 128 | [`Source/ChavrusaText/ReaderHost/ChavrusaReaderHost.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/ReaderHost/ChavrusaReaderHost.swift) · [`Source/ChavrusaText/ReaderHost/iOSTabBarVisibilityHost.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/ReaderHost/iOSTabBarVisibilityHost.swift) |
| מסכים ותצוגה | 157 | [`Source/ChavrusaText/ReaderHost/ReaderOverviewPresentation.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/ReaderHost/ReaderOverviewPresentation.swift) · [`Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift) |
| מודלים וחוזים | 99 | [`Source/ChavrusaText/Annotations/Backfill/AnnotationNativeBackfillModel.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Annotations/Backfill/AnnotationNativeBackfillModel.swift) · [`Source/LibraryBackend/LibraryBackendModels.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/LibraryBackend/LibraryBackendModels.swift) |
| רכיבי ממשק | 29 | [`Source/Features/Widget/MaktabahWidgetBundle.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Features/Widget/MaktabahWidgetBundle.swift) · [`Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift) |
| מצב ובקרים | 112 | [`Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinConversationStore.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinConversationStore.swift) · [`Source/Features/Reader/ViewModel/ReaderViewModel.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Features/Reader/ViewModel/ReaderViewModel.swift) |
| אחסון ונתונים | 65 | [`Source/Otzaria/Storage/ITorahSharedContainer.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Otzaria/Storage/ITorahSharedContainer.swift) · [`Source/Core/Database/ZstdShim.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/Core/Database/ZstdShim.swift) |
| ניווט ופעולות | 54 | [`Source/ChavrusaText/Search/ReaderSearchContextCoordinator.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/Search/ReaderSearchContextCoordinator.swift) · [`Source/ChavrusaText/ReaderHost/ReaderSidebarPageCoordinator.swift`](https://github.com/davidpovarsky/Maktabah/blob/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Source/ChavrusaText/ReaderHost/ReaderSidebarPageCoordinator.swift) |
| תת־מאגר | 3 | [`Vendor/HanlinSDK`](https://github.com/davidpovarsky/Maktabah/tree/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Vendor/HanlinSDK) · [`Vendor/NotebookEditorSDK`](https://github.com/davidpovarsky/Maktabah/tree/a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b/Vendor/NotebookEditorSDK) |

העץ משקף את גרסת המקור שלפני הוספת המדריך. הסיווג האוטומטי הוא כלי איתור. סימוני ההצהרות נלקחו מסריקה טקסטואלית של קובצי מפתח לפי מזהה Git. היקף הבדיקות במדריך הוא המלצה בלבד.
