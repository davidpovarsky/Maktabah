# קליטת חוזי Reader ו־Unified Documents — 13.12.2026

## תוצאת הקליטה והיקפה

**מפת המקור התקבלה ואומתה בקריאה בלבד. מתאם קורא אמיתי ל־Meetings, exporter מורשה ועורך שיתופי טרם התקבלו.** המסירה מבהירה היכן נמצאים נתיבי הקורא והמסמכים המקוריים ומה צריך לחבר אליהם. היא אינה הופכת קבלת SDK↔Web לקבלת אפליקציית אוצריא, corpus אמיתי, מכשיר פיזי או הפצה.

הבדיקה בוצעה בידי אביגיל · Meetings Web עבור אורלי, לאחר סיום קבלת האתר וה־hygiene של build410485. לא שונה קוד מוצר, native, upstream, תלות או build; לא הופעלו בדיקות, חדרים או מכשירים; לא בוצע Git ולא נשלחה הודעה לבעלי התחומים. אורלי מחזיקה ב־ACK ובתיאום הבעלים.

המקור הוא שתי מסירות ב[משימת התוכנית הקיימת](https://app.asana.com/0/1219602719070493/1221441993432924):

| מסירה | זמן Asana המדויק | בעלים ותוכן |
|---|---|---|
| Story `1221443018587856` | 2026-12-13T03:44:00.059Z — 05:44:00 Asia/Hebron | רעות מטעם אריאל: מפת Reader, Source Anchor, פתיחה, בחירה וגבולות exporter |
| Story `1221443159149866` | 2026-12-13T03:52:58.199Z — 05:52:58 Asia/Hebron | מיה: חיבור CommunicationKit, source metadata, consent ו־Unified Documents |

שתי המסירות נקראו במלואן, ולא רק תקציר המשימה. טענות ריצה/התקדמות של הבעלים נשמרות כטענות מסירה; לא הורצו מחדש ולא הועלו לדרגת קבלה עצמאית כאן.

## מקורות קבועים ומה אומת

מפת רעות מפרידה בין Reader product `3b6f6051ee515c215afccb0bf22b55b0ead8a8d3`, תיעוד `775a99657a3bafd277db535cf0a4a1eb4c9093d2` ומקור ההפצה שנבדק על ידה `d6de9d1925533d11f1415f16d62af4cf42889778`. קריאת commit API מאשרת שהורה של 3b6 הוא `61ef2a4e1e7f235116618cf432e9756ec60ccea4`, ושהורה של 775 הוא 3b6. אין בכך טענה ש־3b6 נקלט למועמד ההפצה d6de.

מסמך Apple parse ב־775 מגביל את קבלתו ל־plist/רישום מקורות; הוא אינו טוען לקומפילציית native או app/UI. מסירת Meetings שהבעלים קראו היא `9bd53ea62b62cceaa1cb2f1ce55b95e26538dd29`; היא נשמרת כאן כנקודת הייחוס שלהם. בניית האתר החדשה 410485 שייכת למקור `a789ec61873b3dd610510779d64c23de2fc6526f` ולקבלה נפרדת, ואינה משמשת ראיה להרכבת קוד הקורא. [S09, S10, S21]

נשלפו דרך GitHub הקבצים המקובעים בטבלה להלן. לכל קובץ חושב מחדש Git blob SHA-1 בפורמט `blob <byte count>\0<bytes>`, והושווה לערך שהוחזר מ־GitHub; **21 מתוך 21 קבצים ייחודיים תואמים**. S16 נקרא נוסף לכך בשני commits מקובעים נוספים ונמצא זהה בבתים; אין כאן 23 בדיקות מוצר. SHA-256 חושב מאותם בתים מלאים, בלי שינוי שורות או Unicode. זו בדיקת שלמות מקור, ולא ריצת בדיקה של האפליקציה.

## מפת הזהות והייצוג

| רכיב נדרש | מקור קיים ומאומת | גבול החיבור ל־Meetings |
|---|---|---|
| מנוע | `BackendID`: `otzaria`, `sefaria`, `sefariaEmbedded` | להשתמש בזהות backend המקורית; שם תצוגה כגון Zayit אינו מיפוי engine מאושר. [S02] |
| ספר | `TextLocator(backend, workKey, position)`; `workKey` נוצר מ־`filePath` במאגר כאשר קיים, ורק אחרת `book:<id>` | אין להמיר כל מפתח למספר, להשוות לפי כותרת או לשדר קטלוג פרטי. הבחירה היא מקור אחד בלבד. [S02, S11] |
| פתרון ספר | `OtzariaMaktabahBridge.fetchBook(byId:)`, `resolveBook(stableKey:expectedBookId:)` | resolver המקורי דורש תוצאה יחידה ובדיקת expected ID; עמימות נכשלת. אין להקים registry מקביל. [S11] |
| מיקום | `TextPosition.legacyLine(Int)` או `canonicalRef(String)`; persistenceKey כולל backend/workKey ומיקום | legacyLine הוא lineIndex מקומי; אינו `line.id` הגלובלי. שחזור לאחר שינוי corpus דורש את עוגן המקור. [S01, S02] |
| מהדורה/בחירת גרסה | `LibraryTextVersionSelection(title, language)`, `LibraryTextVersionIntent.preserve/providerDefault/exact`; `TextVersionMetadata` | **sourceName ≠ editionID**. כותרת, source URL או בחירת גרסה לבדם אינם חוזה מזהה מהדורה אוניברסלי ל־StudySharedSource. [S02, S03, S05] |
| גרסת מקור | Source Anchor מחזיק repository/profile/version/release/archive digest ומצב/גרסת הקריאה | נדרש exporter מוסכם ל־`sourceVersion`; לא נבחר כאן alias או פורמט wire חדש. [S01, S05] |
| hash | `lineTextSHA256` של שורת המקור; `displayedTextSHA256` של UTF-8 המרונדר המדויק | archive hash אינו hash של טקסט; annotation snapshot אינו revision של ספר; hash של ציטוט אינו hash של הייצוג המלא שעליו מחושבים offsets. [S01, S07] |
| בחירה/הדגשה | NSRange ו־mapping של המקטעים ל־UTF-16 בקורא המקורי | חייבים אותו ייצוג ואותם בתים, או מיפוי מפורש מאומת. אין להעביר offsets לרינדור אחר או למהדורה אחרת. [S02, S07, S18] |
| זכויות | metadata יכול להכיל `license`/sourceURL; ההסכמה החיה והסמכות נפרדות | מזהה, URL, digest, טיוטה או consent מקומי אינם הרשאת שיתוף או writer קנוני. [S02, S08, S09] |

### מה Source Anchor מבטיח בפועל

`OtzariaReaderSourceAnchor` מכיל schemaVersion 1; פרטי corpus; bookID, canonicalTitle, sourceName, lineID המקורי, locator, unitMode, textVersion ושני hashes שונים. `observe()` קושר את הקריאה למקור managed המקורי, לפרופיל הפעיל, ל־manifest ולזהות הקובץ. תצפית לא יציבה, לרבות journal/WAL שאינו ריק, מסורבת. [S01]

`capture(observation:bookID:locator:renderedLocator:text:version:mode:)` נקרא לאחר שהספק והרינדור המקוריים הצליחו. הוא בודק את תוקף התצפית ואת התאמת הספר/שורת הקריאה. `resolve(_:savedLocator:bookID:bookLocator:version:)` בודק זהות corpus/profile/book, line ID יחד עם book ID, mode/version ו־hash שורת המקור, ומחזיר lineIndex עדכני. `requireCurrent(_:)` מונע שימוש בתצפית שהתיישנה. בדיקת הטקסט המרונדר השלם מתבצעת גם בנתיב השחזור המקורי באמצעות `verifiesDisplayedText`. [S01, S14]

אלה אבני הבניין לשחזור אותה שורה מאומתת לאחר עדכון corpus. הן אינן טבלת התאמת מהדורות עם טקסט שונה, ואינן exporter של StudySharedSource.

### UTF-16, ניקוד וטקסט מרונדר

`LibraryReaderRenderModel` נמצא בפועל בתוך **LibraryBackendModels.swift**, לא בקובץ נפרד בשם המחלקה. הוא משתמש בטקסט לאחר `readerPlainText`, מוסיף בקרי BiDi מסוג U+202A/U+202B ו־U+202C, מפריד מקור/תרגום ושורות מקטעים, ומחזיק full/visual ranges ב־UTF-16. גם אם אותו משפט נראה זהה, הטקסט המרונדר עשוי לכלול בתים וטווחים אחרים. [S02]

`OtzariaSourceAnchorBridge.match(_:against:variant:)` בודק זהות מקור, בוחר במפורש range עם או בלי ניקוד, מאמת גבולות UTF-16 שאינם מפצלים surrogate pair, ומשווה את UTF-8 של הקטע הנבחר לבתי הציטוט המקוריים. הוא אינו מחפש את ההופעה הראשונה של הציטוט ואינו מסתפק בשוויון Unicode קנוני. התוצאה היא התאמת מקור זמנית, לא lease או הרשאה. [S07]

לכן exporter ל־Meetings צריך להגדיר יחד את ייצוג הטקסט, גרסת ה־exporter, `contentHash`, `locationID` וה־selection. אם מעבירים excerpt, `payloadHash` יכול לאמת את בתי ההעברה; הוא אינו מחליף את זהות המקור שאליו הטווח מתייחס. אין לשכתב את hash המקור כדי להכשיר offsets של רינדור שונה. גבולות האורך של StudySharedSource מחייבים גם מיפוי lossless מוסכם, ולא קיטוע של workKey ארוך. [S05–S07]

## נקודות חיבור קיימות

| תחום | API/נתיב מאומת | תנאי שימוש |
|---|---|---|
| פתיחה ולשוניות | `iOSNavigationManager.openBook(_:options:)` וה־overload המקורי; `selectTab(id:)`, `closeTab(id:)`, `persistCurrentSession(immediate:)`; `OpenBookOptions.textVersionIntent` | לשמור על ה־reader/tab המקוריים ועל כוונת גרסה מפורשת. [S12, S13] |
| טעינת מקור | `loadBackendContent(_:continuing:)` עבור `LibraryReaderDestination(sectionLocator, focusLocator)`; `restoreSavedContent` | coordinator/generation/cancellation/publication fence קיימים; אין לפתוח מקור דרך נתיב עוקף. [S14] |
| פעולות נייטיביות | `ActionUICommandSink.open(_:)` על MainActor, `ActionOpenReaderCommand` עם scene/invocation/navigationAuthorization | `acknowledged` שונה מ־`queued` ומ־`requiresForeground`; enqueue אינו קבלת ניווט. [S15] |
| התאמה לממשק | `MaktabahNativeReaderBinding.appDestination(_:)`; binding של inspector ושל note draft | אימות יעד/scene, מקור, locator, textMode ובחירה חוזר סמוך ל־apply. ה־version fence המלא אינו מוכח מה־Inspector binding הזה לבדו; ראו ממצא SOURCE להלן. טיוטת annotation משתמשת ב־`makeAnnotationDraft` המקורי. [S16] |
| state פרטי | `ReaderState` מחזיק locator, SourceAnchor, גרסה, scrollPosition, selectedRange ו־studyLayout | בסיס לשמירת מצב מקומי; אין לשלוח את כל ReaderState או להפוך שדות אישיים למשותפים. [S18] |
| שיחה ושיתוף | `StudySharingTransport(room:roomID:service:resolver:supportedContentTypes:)`; `onResolvedSource`, `onClearSharedContent` | אותו `CommunicationSession.room`, מעל ניווט הקורא; stop מנתק את מתאם השיתוף בלבד. [S09, S17] |
| סמכות API | `StudyCanonicalAPIClient(brokerURL:sessionProvider:)` | provider קיים של meeting-session; media JWT אינו account credential. ה־API הקנוני מאמת membership, room, presenter, epoch וזכויות. [S09, S17] |
| זמינות מקור | `StudyContentEngineLookup.availability(for:)`, `StudyLocalContent`, `StudyExactEditionMapping` | שאילתת מקור נבחר בלבד; exact local או mapping מוכח. ל־selection נדרשים fromSelection ו־mappedSelection מאומתים. [S06] |

**הפער המוכח ב־LinkedSource נשאר אצל רעות.** ב־d6de, `openTorahInspectorLocationInNewTab(_:)` אכן מנסה להמיר workKey ל־Int ולכן filePath קנוני אינו נפתח באותו מסלול. המפה מזהה את `resolveBook` המקורי כנתיב התיקון, ומוסרת שרעות מחזיקה בתיקון צר בלעדי. לא שונה הקובץ ולא נוצר תיקון מתחרה; מצב הפרסום/הקבלה המאוחר יותר שייך לבעלים. [S04, S11; story1221443018587856]

### ממצא SOURCE נוסף ב־Inspector/Note Draft

לאחר קריאת המפה בוצעה קריאה ממוקדת של אותו path ב־**שלוש נקודות מקור בלבד**:

| snapshot | Git blob | יחס הבתים |
|---|---|---|
| [Reader3b6](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneBindings.swift) | `023ff5dcc028b22f5a647cad80af60f5182229cd` | 42,595 בתים, SHA-256 `761343a03db65b0a18ee4f0d3bede584390f0f25874b3394615c62e3b40add30` |
| [d6de שנמסר כמקור ההפצה שנבדק](https://github.com/davidpovarsky/Maktabah/blob/d6de9d1925533d11f1415f16d62af4cf42889778/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneBindings.swift) | אותו blob | תוכן מלא זהה ל־S16 |
| [PR138/source3b9](https://github.com/davidpovarsky/Maktabah/blob/3b9b45798795ccfcaac4bb50532a5d9752b01105/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneBindings.swift) | אותו blob | תוכן מלא זהה ל־S16 ול־d6de |

**ממצא 1 — הגבלת workKey ב־binding.** ב־`MaktabahNativeInspectorBinding.currentReader(in:)` מופיע הקוד המדויק הבא:

```swift
if let anchor = reader.otzariaSelectedLineAnchor,
   section.backend != .otzaria || section.workKey != "book:\(anchor.bookId)" { return nil }
if section.backend == .otzaria {
    guard let book = reader.currentBook, section.workKey == "book:\(book.id)" else { return nil }
}
```

לכן, כאשר `section.workKey` הוא filePath הקנוני שה־backend יכול לספק, התנאי הזה מסרב לו במקום לפתור את זהות הספר דרך הנתיב המקורי. `MaktabahNativeNoteDraftBinding` משתמש באותו currentReader/sourceGuard, ולכן נקודת החיבור הזו רלוונטית גם לטיוטת הערה. זו הוכחת תנאי מתוך המקור; **לא הורצה פעולת Native ולא נטען כאן Native PASS או FAIL**. אין לייחס את הממצא ל־commit אחר או למכשיר פעיל שלא נבדק.

זהו מועמד לשינוי מקור צר שיכול להשתמש בזהות/פתרון הספר המקוריים, בלי ליצור edition/exporter/writer. הוא נמצא בבעלות Reader/native של אריאל/מיה; אורלי קיבלה את הממצא ומרכזת את המסירה. לא שונה binding אצל Meetings ולא נלקחה בעלות על תיקון רעות ב־LinkedSource.

**ממצא 2 — דיוק בטענת version fence.** במפה נזכרת קיבוע גרסה של inspector. בקובץ הזה נשמרים `textMode`, destination, contentID, locator, lineAnchor ו־selectedRange; לא נמצא בו שדה snapshot או השוואה מפורשת של `selectedTextVersion`. ה־validate המדויק הוא:

```swift
guard manager.activeTabId == tabID, Self.currentReader(in: manager) === reader,
      reader.currentDestination == destination, reader.currentContentId == contentID,
      reader.currentReaderTextMode == textMode,
      reader.selectedSegmentLocator == selectedLocator, reader.otzariaSelectedLineAnchor == lineAnchor,
      reader.readerState.selectedRange == selectedRange else {
    throw UIRouteError(.staleState, "native_inspector_reader_changed")
}
```

`currentReaderTextMode` אינו `LibraryTextVersionSelection`. אין להסיק מה־binding הזה לבדו version fence שלם. ייתכנו fences נוספים בנתיב הקריאה/הפעולות המקורי, והם דורשים אימות בעלים נפרד; לא נטען שכל הנתיב חסר הגנה או שהתרחשה דריסת גרסה. לפיכך טבלת ה־API בדוח מתארת את textMode שנמצא בפועל, ולא מכריזה על קבלת גרסה.

### follow/unfollow אינו עדיין מתאם host

`StudyShareSyncState` כבר כולל following כבוי בתחילה, `setFollowing`, `setPrivateAnchor`, shared/visible anchors, presenter epoch ו־replay/no-echo. שינוי grant מתקבל רק מהסמכות הקנונית. `clearSharedStatePreservingPrivateAnchor` מסיר מקור משותף בלי לדרוס anchor פרטי כאשר אין מעקב. [S05]

זהו state של SDK. המסירה אינה כוללת host adapter שמצלם את מצב הקורא הפרטי לפני follow ומחזיר אותו דרך הקורא המקורי ב־unfollow. `setFollowing(false)` לבדו אינו הוכחה לשחזור tab/scroll/version/selection המקוריים. יש לחבר זאת תחת בעלות Reader/native ולבדוק על המקורות האמיתיים, תוך שמירת callback/scene/generation והפרדה בין highlight משותף זמני לבין כתיבת annotation. [S05, S16, S18; story1221443018587856]

## מסמכים, מקור ו־consent

שני ה־blobs שמיה מסרה נשלפו ב־d6de ואומתו מחדש בדיוק:

- `OtzariaSourceAnchorBridge.swift` — **191273f81f8353066d2700c35d788ee9fb507e32**. `exportSource(from: AnnotationExchangeSourceWitness)`, `importEnvelope(_:)` ו־`match(_:against:variant:)` קיימים. originalMetadata והבתים המקוריים נשמרים; metadata חסר/לא נתמך נשאר לא־פתיר במקום להמציא זהות. digest של annotation הוא snapshot של הרשומה, לא revision ספר. [S07]
- `AnnotationExchangeUnifiedDocumentsModels.swift` — **21038a9fa73157d2254d6900038f84b5d9c82deb**. scope כולל profile/namespace/annotation ואת scope ה־SDK המקורי. consent הוא החלטה חיה שאינה Decodable וקשורה לתוכן/metadata/retention. `selectsSharedAuthority` מחזיר **false**. כוונה שנשמרה או receipt של preparation אינם סמכות לכתיבה משותפת. [S08]

מקורות G5 נבדקו כנקודות היסטוריות קבועות: `453ff50c2dd4ca4f16291128907d617da3cb274b` ו־`3b34cfda06e20e205699d17b757c7bb133e34fd4`. קוד ה־review המקורי ב־3b34 משתמש ב־managed workspace המקורי, borrower רשום, ביטול/revoke ו־drain; הוא יוצר Notebook session לקריאה בלבד ומסרב ל־create/save. אין בכך shared writer. [S19, S20]

README המקורי מציין את anytype-swift `b849ee4f42dac6a8c0ff6202f88f8ed46d8bb599` ואת notebook-hebrew `7162a75e0c8d5783959aac69b7e049fea2c61165` כתלויות קוהרנטיות נדרשות. המסירה החדשה מזכירה בנוסף 0.1.6, 3130 ו־9ce. האחרונים אינם full revision/artifact receipts שנקלטו במשימה זו; לא נטען כאן שנבדק או הופעל bundle native חדש. גם דיווח מיה על העתקת 435 קובצי SDK והכנת בדיקת iOS הוא דיווח בעלים, ולא קבלה חדשה שביצענו. [S20; story1221443159149866]

החוסרים המפורשים נשארים: חבילת native קוהרנטית מקורית; writer אטומי של מסמך יחד עם קישור מקור; enforcement קנוני של shared authority; receipt עמיד הקשור ל־operation של היעד, לרבות Pinkha. export/checkpoint/retention או staging מקומי אינם Save עמיד. עורך שיתופי מלא ומתאם Unified Documents אינם ממומשים ב־PR137; אין להחליפם בעורך, מערכת חשבונות, history או document store מקבילים. [S08–S10, S19, S20; story1221443159149866]

## תלות ובעלות לאחר הקליטה

| עבודה/חוזה | בעלות פעילה כפי שנמסרה | מה עדיין נדרש |
|---|---|---|
| Reader/Core, Source Anchor וקבלה מקצה לקצה | אריאל — `agent-e05932c2d32d4525bb21bfab0958aed7` | מקור קלוט, exporter/provider ותיאום host adapter; אין שינוי בעלות |
| תיקון LinkedSource בלבד | רעות — `agent-990c0444b34b44ecadac47683823483d` | מסירת תיקון וקבלה שלה; לא לשכפל |
| document/annotation/native UX | מיה — `agent-65fd71f2fada479eba99a2d312831a30`; הדר בצוותה | זכויות, consent, writer/receipt והעורך המקורי; זהות agent של הדר לא נמסרה כאן |
| CommunicationKit ו־Meetings | אורלי והצוות הקיים | התאמת החוזים שנמסרו; אין יצירת edition/exporter/authority בהסקה |
| חשבון/meeting-session/history/הרשאה | בעלי iTorah Services הקיימים, תלות `1221368123156115` | provider והאכיפה הקנוניים; metadata של מקור אינו אישור |
| אינטגרציה, Run40, build, חתימה והפצה | איתן/Codex המקוריים | קליטה וקבלת אפליקציה/מכשירים/הפצה; הגרסה הקיימת אינה ממתינה ל־Meetings |

מזהי רעות ומיה מאומתים בטקסט המסירות; מזהה אריאל העדכני נמסר מאורלי בהקצאת הקליטה. אין טענה שכל שלושת הבעלים סיפקו כבר את החוזים החסרים או אישרו מיזוג/הפצה.

## האם המסירה מאפשרת שינוי קוד עצמאי כעת?

**לא זוהה שינוי מוצר עצמאי בתחום Meetings שאפשר להשלים מתוך המפה בלבד בלי להמציא את החוזים החסרים.** כן נמצא מועמד קוד צר נוסף ב־Inspector binding: התאמת בדיקת workKey לנתיב הזהות המקורי. הוא אינו דורש edition/exporter/writer חדשים, אך הוא שינוי בקוד Reader/native שבבעלות אריאל/מיה ואורלי כבר העבירה אותו לתיאום. LinkedSource דרך resolveBook נמצא בבעלות רעות. שמירת private snapshot וחיבור פעולות Reader שייכים אף הם ל־host המקורי; אין להחליפם בפתיחת WebView או בהחלת NSRange שרירותי.

המסירה כן מאפשרת להפסיק לחפש API חלופי: נתיבי resolver, source witness, original action sink ו־consent ידועים ומקובעים. הצעד המשותף הבא צריך לקבל מהבעלים exporter מוסכם שמספק מזהי edition/version וייצוג טקסט, זכויות מקור, provider מקומי למקור הנבחר ו־reader snapshot/restore. חיבור מסמך ניתן לעריכה דורש בנפרד writer/receipt המקוריים. רק לאחר מכן אפשר לבצע את קבלת שני הספרים/המהדורות האמיתיים, מקור חסר ו־Native↔Web↔Native. קבלת קובץ StudyAnchor.swift המקומי וקבלת שני קובצי הרישיון באתר נשארות בתחומן; הן אינן סוגרות קבלת corpus.

לא נוסף scaffold שמעמיד מזהים חסרים כתקפים, לא נוצר חוזה wire חדש ולא הורחבה סמכות. שינוי כזה לא היה סוגר את הדרישה המוצרית ואף היה מטשטש את הגבול שהבעלים מסרו.

## מלאי המקור שאומת

כל הנתיבים הם במאגר davidpovarsky/Maktabah. קישור כל שורה מכיל את commit הייחוס המדויק; `Git blob` הוא ערך שהוחזר וגם חושב מחדש. `SHA-256` הוא גיבוב הבתים המלאים.

| ID | קובץ ו־commit מקובע | Git blob | bytes | SHA-256 |
|---|---|---|---:|---|
| S01 | [Source/Otzaria/Reading/OtzariaReaderSourceAnchor.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/Otzaria/Reading/OtzariaReaderSourceAnchor.swift) | `0feb8a1c2f8fff6d74982364afb6fdb2db564b9b` | 12755 | `d2f14158383a70393bf9d3381f4fb896225dc1497352204a749c7473a7f5d703` |
| S02 | [Source/LibraryBackend/LibraryBackendModels.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/LibraryBackend/LibraryBackendModels.swift) | `3c121c137f133fbeae5ef9548e2ad369a84273ff` | 32908 | `d2e5aef2cc193706a70512b0bd5dcb046ea5b33bee62f3ff54b3e702773ee0e5` |
| S03 | [Source/LibraryBackend/LibraryBackendProtocols.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/LibraryBackend/LibraryBackendProtocols.swift) | `78f7a23925fb5f5e733c94ec2d81ab462bfc2503` | 9146 | `0e17542e293abc2d73a773ff68b3aa40fcb7d669b05cf0cda8be51571146c07d` |
| S04 | [Source/Otzaria/Reading/iOSNavigationManager+OtzariaLinkedSource.swift](https://github.com/davidpovarsky/Maktabah/blob/d6de9d1925533d11f1415f16d62af4cf42889778/Source/Otzaria/Reading/iOSNavigationManager%2BOtzariaLinkedSource.swift) | `26fed7db27d9e7a2adc884e266111b9835542b31` | 5149 | `b7c90a0c3820f16cb406c9a758deaccba365377a6ce0ff4429ca27c218c04b1a` |
| S05 | [Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/StudyShareContract.swift](https://github.com/davidpovarsky/Maktabah/blob/9bd53ea62b62cceaa1cb2f1ce55b95e26538dd29/Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/StudyShareContract.swift) | `b42853896912f243535917cc62f170aa1981b300` | 17141 | `24c79ba5c6de350d71bd1a5be9f06400b06b3b2b07ad0c4a5f0cc982ec3d4352` |
| S06 | [Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/ContentAvailability.swift](https://github.com/davidpovarsky/Maktabah/blob/9bd53ea62b62cceaa1cb2f1ce55b95e26538dd29/Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/ContentAvailability.swift) | `680bbb860fb6c27120e65c8e635e00bb87354bf7` | 8626 | `dbcbbc1eb0c47a5a975dbe878ca806bd649b1b8ed9338efae7dcf62c61a5e7f5` |
| S07 | [Source/ChavrusaText/Annotations/UnifiedDocuments/OtzariaSourceAnchorBridge.swift](https://github.com/davidpovarsky/Maktabah/blob/d6de9d1925533d11f1415f16d62af4cf42889778/Source/ChavrusaText/Annotations/UnifiedDocuments/OtzariaSourceAnchorBridge.swift) | `191273f81f8353066d2700c35d788ee9fb507e32` | 17141 | `9e3c33e45dcf3d72b8cfceecb9f416e04f30b795a887288f366a7eba20069c64` |
| S08 | [Source/ChavrusaText/Annotations/UnifiedDocuments/AnnotationExchangeUnifiedDocumentsModels.swift](https://github.com/davidpovarsky/Maktabah/blob/d6de9d1925533d11f1415f16d62af4cf42889778/Source/ChavrusaText/Annotations/UnifiedDocuments/AnnotationExchangeUnifiedDocumentsModels.swift) | `21038a9fa73157d2254d6900038f84b5d9c82deb` | 7881 | `dfcaa981b7990a646ac4905b9d35869b527a93bddba83eae45beba7ab79789f8` |
| S09 | [Meetings/adapters/otzaria/native-integration.md](https://github.com/davidpovarsky/Maktabah/blob/9bd53ea62b62cceaa1cb2f1ce55b95e26538dd29/Meetings/adapters/otzaria/native-integration.md) | `44d94e6cceff80e1bbd34cec9ad063b2343c3caa` | 9162 | `c791899fa8b965eb28680f736964b0d5f2e94eb5bf439e90f39ff6d8f901732a` |
| S10 | [Meetings/docs/ENGINEERING_HANDOFF_20261213.md](https://github.com/davidpovarsky/Maktabah/blob/9bd53ea62b62cceaa1cb2f1ce55b95e26538dd29/Meetings/docs/ENGINEERING_HANDOFF_20261213.md) | `4d8700cc6aad9d41b06286234a63e7d58d22fb45` | 12986 | `40f9f60dd21c2bf55246d2b3168d0c6b9efd17ab582d2a30ad1c5cc85bc0b302` |
| S11 | [Source/Otzaria/App/OtzariaAppContainer.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/Otzaria/App/OtzariaAppContainer.swift) | `593448c565430f402d52fe110c42f74ee9939483` | 51946 | `e3d154fa6f62f20639b7f9cb06418212404cd0962c55c1049daecba9db171e3b` |
| S12 | [Source/UI/iOS/Managers/iOSNavigationManager.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/UI/iOS/Managers/iOSNavigationManager.swift) | `e8e0a494d7659c5c79983ad8b48d3886fc640464` | 59622 | `c146beb8848fe2555db35598e23ad8fdae4d104d54d4512c885a47fe01371ef8` |
| S13 | [Source/Features/Reader/Models/OpenBookOptions.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/Features/Reader/Models/OpenBookOptions.swift) | `e78fd9453aab6bb2777707dfbfe65bcc4714359e` | 1369 | `cb3e605c15b862ce71034d991549c974e210096fb9bf9509f351fec09ebf8e51` |
| S14 | [Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/Features/Reader/ViewModel/Extensions/Reader%2BContent.swift) | `d444a9083745c1393f4586ee9a6c6f8ba9dbe88b` | 31969 | `bfc54dbf8002900c98bc5b3d3dcec4da64764fa4d1f024caebfbdfc938f6d48f` |
| S15 | [Source/Otzaria/Actions/Sources/OtzariaActionCore/Ports/ActionPorts.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/Otzaria/Actions/Sources/OtzariaActionCore/Ports/ActionPorts.swift) | `492dc6bab27718f7cdd0ea7c5d8294919dff2da5` | 8189 | `4c7a3843c97e454bae79579eab2bdd3a4c364d312d669435c69f81e8d79b2e15` |
| S16 | [Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneBindings.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneBindings.swift) | `023ff5dcc028b22f5a647cad80af60f5182229cd` | 42595 | `761343a03db65b0a18ee4f0d3bede584390f0f25874b3394615c62e3b40add30` |
| S17 | [Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/StudySharingTransport.swift](https://github.com/davidpovarsky/Maktabah/blob/9bd53ea62b62cceaa1cb2f1ce55b95e26538dd29/Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/StudySharingTransport.swift) | `1dae5f18a0b568583b8639b3791f6e0e29afbbda` | 29300 | `fc634a1ae492ae102c08ed4512ab48569f04cbc7dbf4d39ae00ddae165b9fdcf` |
| S18 | [Source/Features/Reader/Models/ReaderState.swift](https://github.com/davidpovarsky/Maktabah/blob/3b6f6051ee515c215afccb0bf22b55b0ead8a8d3/Source/Features/Reader/Models/ReaderState.swift) | `87f48ec47f63a87f22f743fc5bc5ef3be2449278` | 8306 | `45158628b07a8a76a4487a6e8f923f8d74eea2d4ed9d848e0450646a41044809` |
| S19 | [Source/ChavrusaText/Annotations/UnifiedDocuments/OtzariaNotebookUnifiedDocuments.swift](https://github.com/davidpovarsky/Maktabah/blob/3b34cfda06e20e205699d17b757c7bb133e34fd4/Source/ChavrusaText/Annotations/UnifiedDocuments/OtzariaNotebookUnifiedDocuments.swift) | `00281928ca2fe52ef8914347d8c6fbb21f4efbfc` | 14839 | `e043f52f9737cf7f9c73380ea1071642f86f2134605b63b646b1fdeac0898a17` |
| S20 | [docs/hq-integration/20261209-notebook-scoped-borrow/README.md](https://github.com/davidpovarsky/Maktabah/blob/453ff50c2dd4ca4f16291128907d617da3cb274b/docs/hq-integration/20261209-notebook-scoped-borrow/README.md) | `3a8cf7e9436e906fb25b0ab1efb437e0de041ad4` | 6458 | `8f1ca17ab8d348011ee74e1255c1bcb7448b67604a94002b36c359b1846b455c` |
| S21 | [docs/hq-integration/20261212-ariel-source-anchor/apple-parse-3b6f6051/README.md](https://github.com/davidpovarsky/Maktabah/blob/775a99657a3bafd277db535cf0a4a1eb4c9093d2/docs/hq-integration/20261212-ariel-source-anchor/apple-parse-3b6f6051/README.md) | `2ac328cf8d960640624c2f8cce6ab047a18dcc98` | 1044 | `3cb221be1a26072d7d53c5586b2fedbe8a2e26892fd49b4cb16c7f0b2e3f3638` |

## גבול מסירת הראיות

הקובץ הזה הוא **קבלת מפת מקור ובעלות בלבד**. לא נוסף PASS לבדיקות SDK, Reader, Native, Physical, Safari, עורך משותף או TestFlight. לא שונו הראיות הקודמות, מכסת החדרים, שירותי staging או המקור שנבנה. כשלי Firefox והקבלות המצומצמות של האתר נשארים בדוח המנועים הנפרד.

קריאת tree רחב אחת ב־GitHub נכשלה ב־transport; שתי שאילתות code search בענף ברירת המחדל לא החזירו תוצאה. אף אחת מהן אינה משמשת הוכחת היעדר. הנתיבים הדרושים נבדקו דרך קבצים ו־directories מקובעים; LibraryReaderRenderModel אומת בתוך S02. החוסרים המנויים נשענים על המסירות ועל החוזים שנקראו, לא על תוצאת חיפוש ריקה.

Recorded at: 2026-12-13T04:07:39.818545+00:00 (UTC).

Original Asana comment text SHA-256 (UTF-8, without reformatting):

- Story `1221443018587856`, created_at `2026-12-13T03:44:00.059Z`: `5f33b3bfec4f518a9129008dcd00c2ac1d1ba46840c0855d15fdfd055bc7c209`.
- Story `1221443159149866`, created_at `2026-12-13T03:52:58.199Z`: `04a1f93c6321f00f6caec97216e79b17ccc05f73d00499d62913c0e13e758a73`.

Additional S16 d6de/PR138 source readback recorded at: 2026-12-13T04:10:07.406008+00:00 (UTC). Draft3fa71 superseded by this corrected source finding; no product change or new Native acceptance.
