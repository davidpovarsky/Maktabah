# iTorah Meetings — מסירת הנדסה וקבלה, 13.12.2026

## מצב המסירה

בוצעו פיתוח, בנייה, בדיקות ופרסום מקור בפועל במסגרת Maktabah ו־iTorahCommunicationKit המקוריים. המסירה נמצאת ב־[PR137](https://github.com/davidpovarsky/Maktabah/pull/137), טיוטה על בסיס PR130. זו מסירת מועמד שנבדק ב־private-staging. **המוצר המלא טרם התקבל להפצה ציבורית או בתוך אפליקציית אוצריא.**

מקור המוצר האחרון שנבנה ונבדק: **46df31dbb738a7fd2bafabb385d1a755e51ba41b**. ראיות ה־SDK↔Web הסופיות פורסמו בנפרד ב־**732ffd1849b0a832c48d4c45427ae7cc0292a805**. קוד האריזה, notices, מסמכי המסירה וראיות מאוחרות אינם שינוי בממשק שנבנה. כל קבלה קשורה ל־source/build המפורטים בה.

השחזור שימר את producer90eb26c9, consumer86588c64, PR126 ו־PR130. מקור Meet הרשמי נשמר כ־submodule נקי ומקובע ב־489508e43b4a8fb6bce1137b48cd029e20d940b8. הרחבות iTorah נפרדות. נעשה שימוש ברכיבי המדיה וב־LiveKitRoom הרשמיים, ובכלי KeyboardShortcuts/useLowCPUOptimizer מתוך Meet. אין טענה שכל PageClient המקורי הורכב ללא שינוי: סמכות החדרים וההפעלה המפורשת של מדיה מסופקות בשכבת iTorah.

## מה נוסף ונבדק

### חדרים ושיחה

השרת ממשיך את broker ההזמנות המקורי ומוסיף מצב חדר מתמשך, אורח והמתנה, תפקידי host/co-host/presenter/member, החלפת מציג, סיום, הסרה וחידוש מצב. שמות משתתפים נלקחים מהרשומה הקנונית ונכללים במענק המדיה. הממשק משתמש ב־SDK וברכיבי LiveKit להפעלת מדיה, מכשירים, גלריה, דובר ואיכות חיבור. מצלמה ומיקרופון דורשים פעולה מפורשת; הקלטה כבויה.

קבלת הרשאות staging אינה מפעילה חשבונות לקוח קנוניים. הסרת משתתף וסיום חדר באמצעות RoomService נבדקו; ביטול מתמשך של JWT שכבר הונפק נשאר שער פתוח. אין ניסיון לשחזר עקיפת הרשאה כתנאי למסירה.

### תוכן ולימוד

StudyAnchor v2 שומר תאימות ל־v1 ומגדיר מקור, מהדורה, גרסה/hash, מיקום ובחירה, רצף ו־presenter epoch. Swift ו־TypeScript משתמשים בחוזה משותף. resolver מעדיף מקור מקומי זהה, דורש mapping מדויק כאשר המהדורה שונה, ובוחר מקור מורשה או העברה מאושרת לפי חוזה ה־host.

בירור היכולות ב־LiveKit RPC מתייחס למקור שנבחר בלבד ובהסכמה; אין שיתוף רשימת ספרים או קבצים. בהוכחת Swift↔Web נפתח קובץ StudyAnchor.swift אמיתי שכבר היה מקומי, ללא העברת התוכן. זו אינה הוכחה לפתיחת ספר אמיתי דרך מנוע אוצריא.

הקורא באתר מציג טקסט UTF-8, PDF.js ותמונות אמיתיות. נבדקו upload, ביטול, retry, בדיקת hash, מטמון, מצטרף מאוחר, ניווט וחיפוש PDF, מקור מתוך צ׳אט, בחירת טקסט, קריאה עצמאית וחזרה למציג. בגל הקבלה המאוחר נבדקו גם גלילה, מצביע והחלפה מפורשת של מקור/לשונית. שינוי לשונית פרטי אינו משדר לחדר.

### צ׳אט והערות

ההיסטוריה נשמרת ב־API/SQLite; Text Streams משמשים לחיווי שינוי ולא כמאגר הודעות. קיימים טקסט, תשובה/ציטוט, עריכה ומחיקה, תגובות, pins, קבצים/תמונות, כרטיסי מקורות, חיפוש, טעינה מדורגת, unread/typing, טיוטות, retry ובידוד audience למסרים פרטיים. בקרי הצ׳אט וה־transport הנייטיביים קומפלו ונבדקו, ובדיקת SDK↔Web הוכיחה חילופי הודעות, reply, מקור ועריכה.

הערות משותפות נשמרות בנפרד מספר המקור עם version check. **עורך מסמך שיתופי מלא ומתאם Unified Documents SDK אינם ממומשים במסירה זו.** רכיב MeetingChatPanel קיים וקומפל; קבלה חזותית של SwiftUI בתוך האפליקציה אינה כלולה בצילומי האתר.

### ממשק ונגישות

נבנו זרימות בית/יצירה/הצטרפות, prejoin, המתנה, חדר ולימוד, הגדרות, משתתפים, צ׳אט, מקורות וקבצים, סיום ושגיאות. המקור במרכז, מדיה ופאנלים סביבו, עם עברית/אנגלית, RTL/LTR ו־Light/Dark.

ממצאי ניגודיות, placeholders, תוויות התקנים ושם, pressed state ו־hover נסגרו בקבלות ממוקדות. תיקוני ביטול Share, תגובה מאוחרת, החזרת focus ואריחי מצלמה כבויה עברו על build358653. ה־baseline המקורי היה 42 PASS / 66 FAIL בצירופי מסכים, ולא 66 פגמים נפרדים. אין טענה שהורצה מחדש מטריצה של 108 PASS.

## הראיות ומה הן מוכיחות

| תחום | תוצאה בפועל | גבול |
|---|---|---|
| שרת | 50/50 בבדיקה המשולבת לאחר displayName; suite המקור נבדקה בנפרד | private-staging, לא זהות production |
| חוזי TS | 99/99, כולל reducer/bridge ו־vectors משותפים | אינם מתאם קטלוג אמיתי |
| Swift SDK | 50 PASS ו־4 SKIP; אחרי תיקון capture, 14 בדיקות chat ממוקדות עברו | 14 אינן תוספת אוטומטית ל־50; אין full-app/device |
| SDK↔Web סופי | 7 צעדי דפדפן + XCTest אחד, 10.674s, אפס page errors, zero local-source transfers | מקור46df31d, Mac web yOSIiR_Cr5JoZ-zJ5pMiO; SFU1.13.11 |
| UI אחרון | 4 תרחישי focus/cancel/tiles; 12 מצבי צבע שהתייצבו | scopes נפרדים, לא 16 תרחישי מוצר |
| Study sync | 5/5; גלילה, מצביע, source tabs, opt-out/return, no echo | שני Chromium contexts, tabID עצמאי לא נבדק |
| קבצים/קורא | 9 שערי תוכן עברו | PDF קטן בן 2 עמודים; לא baseline לקבצים גדולים |
| lifecycle | 6 שערים עברו | מדיה/רשת מבוקרות, לא רשת סלולרית אמיתית |
| מדיה | 2/5 משתתפים עברו; ריצת 10 מאוחרת עברה 90 נתיבי שמע ו־90 וידאו | חלון forwarding של כ־5s; FAIL10 המקורי נשמר, אין causal diagnosis |
| אריזה | assembly/verify/execution-copy/cleanup עברו | אתר בלבד, private; publicDeploymentApproved=false |

קבלת 10 המשתתפים מדדה max join של 1,108ms, reconnect+restore של 4,812ms, ו־SFU peak RSS של 213,600KiB. אלה תצפיות loopback קצרות; אין מדידת סוללה, עלות שימוש, קיבולת ממושכת או SLO ציבורי מוסכם.

ראיות עיקריות:

- [מפת הדרישות המלאה והפערים](REQUIREMENTS_STATUS_20261213.md)
- [שרת50](../tests/server/evidence/integrated-display-name-1797126181.json) ו־[חוזים99](evidence/contracts/integrated-final-source.json)
- [SDK↔Web סופי](../tests/native-web/evidence/20261213-final-ui/README.md)
- [Focus/Share/tiles](evidence/ui/focus-share-ui-1797127460486/result.json) ו־[צבעים](evidence/ui/room-control-contrast-1797127750243/result.json)
- [גלילה/מצביע/לשוניות](evidence/ui/study-sync-ui-1797129062529/REVIEW.md)
- [תוכן](evidence/ui/content-acceptance.json), [lifecycle](evidence/ui/lifecycle-acceptance.json), [מדיה ומגבלותיה](../tests/server/media-acceptance-summary.md)

## חבילת האתר, תחזוקה ו־Rollback

החבילה על build358653 מכילה 2,139 קבצים רגילים, 26 symlinks ו־90,783,062 בתים. manifest SHA76e296d9fc596f75a50ff1526746ff81f97a7aca30657c3287812c56c2af3a1a. היא נשמרת מקומית תחת הנתיב הפרטי המתועד בראיות, ולא הופצה.

הניסיון הראשון שירת 42 תגובות HTTP והוכיח 41 גופי קבצים ו־16 גופנים, אבל נשאר FAIL לאחר ש־Next הוסיף cache לתיקיית החבילה. התיקון אינו מוחק את הראיה או מחליש את verifier: Node רץ בעותק פרטי בעל inodes נפרדים. כל 2,448 רשומות web הושוו לחבילה הקודמת, ורק כך התקבל reuse של בדיקות הקבצים. בהרצה החדשה בוצעו שלוש בקשות בלבד. כל רשומות המקור נשארו זהות; שבע תוספות cache מדויקות נשמרו בעותק בלבד.

ה־manifest המקורי שומר NOT RUN, והקבלה המאוחרת נמצאת ב־receipt חיצוני הקשור ל־hash שלו. מדובר באימות שלמות, לא חתימה דיגיטלית. אין שינוי DNS, Firewall, reverse proxy או שירות production. חבילת web אינה כוללת מצב פרטי או את ה־broker.

[כלי האריזה והוראות](../deploy/CANDIDATE.md), [הקבלה](evidence/packaging/final358653-notices2/REVIEW.md), ו־[הוראות הפעלה/backup/restore/rollback](../deploy/README.md). בדיקת snapshot→restore קטנה עם WAL עברה בנפרד; rollback של שירות ציבורי לא בוצע. החלטות הרשאה שניתנו לאחר snapshot חייבות להיבדק מחדש דרך הבעלים הקנוני.

## שערים שנשארו פתוחים

1. **iTorah Services:** issuer, account/tenant membership, הזמנת אורח/consent, session ו־revocation קנוניים. התלות1221368123156115 פתוחה; production סגור במכוון.
2. **מנועי התוכן והקורא:** stable book/edition/hash, זכויות, mapping ו־provider/exporter אמיתיים. מקרים של אוצריא↔אוצריא, ספר חסר ושתי מהדורות אמיתיות טרם התקבלו.
3. **יכולות תוכן שטרם מומשו:** UI מלא למפרשים, מקור/תרגום, צורת דף מבנית ועורך מסמך משותף. נדרש חוזה הבעלים, בלי לשכפל מנוע/עורך.
4. **האפליקציה המקורית:** קליטה אצל אריאל/מיה ואיתן/Codex, שמירת הקורא וה־UI, והשלמת חתימה/TestFlight אצל בעל ההפצה. גרסת אוצריא הפעילה אינה תלויה במועמד זה.
5. **רשת ומכשירים:** Internet/TURN, iPhone/iPad/Android פיזיים, Safari ו־Edge ממותגים, VoiceOver/TalkBack, רשת חלשה ומדידות ממושכות. Firefox/WebKit מלאים בחדר הם קבלה נפרדת ממסכי הכניסה.
6. **רישוי:** 182 גופי notices נשמרו. שתי חבילות sharp/libvips מחייבות השלמת transitive/per-file/corresponding-source; client-only attribution פתוח. שלוש הרשומות נכללות בחבילה. אין אישור הפצה ציבורית.
7. **CI קיים:** Jules PR Review נכשל ב־Set up job משום שה־Action bismillah-100/jules-pr-reviewer אינו זמין. לא רץ review או test של המוצר. ה־workflow זהה לבסיס ולא הושבת/הוחלף בשירות אחר.

ב־13.12.2026 02:27 UTC, HTTPS מאומת החזיר 404 באתר meetings, 200 בבריאות /meetings עם private-staging, ו־200 ב־RTC root. אלה בדיקות GET בלבד. [קבלת הנתיבים](evidence/infrastructure/public-probes-1797128821.json).

ב־02:37 UTC נקראו שוב תיבות הבעלים והתלות. לא נמצאה בהן מסירת חוזה/ACK חדשה ל־Meetings מאז בקשות התיאום; הערת תיאום משאבים ל־VReader אצל איתן אינה אישור קליטה שלנו. נשמרת הבעלות המקורית. לא נוצרים חשבון חלופי, build מתחרה או פעילות מתוזמנת מחוץ לשיחה.

## המשך מתואם

המקור, קבלות הבנייה, failures המקוריים, התיקונים והראיות המאוחרות נמצאים באותו מאגר. PR137 נשאר draft. קבלת SDK/component אינה סוגרת קבלת app/device. יש לקלוט את חוזי הבעלים, לממש את המתאמים המקוריים ואז להריץ רק את השערים שטרם התקבלו או שהקלטים שלהם השתנו. הפצה תתקיים אחרי קבלת כל השערים הרלוונטיים, במסגרת הנתיב והבעלים המקוריים.
