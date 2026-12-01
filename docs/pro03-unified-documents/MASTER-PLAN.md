תוכנית האב המאושרת — 01.12.2026
מטרה: אוצריא, Notebook ו־Pinkha צורכות תשתית מסמכים משותפת אחת, עם עורכים מקוריים מודולריים הניתנים להטמעה ולהחלפה, שימור מקור תורני מדויק, סנכרון בטוח ובניות מאומתות.

בעלות:
PRO-01 — Notebook; חילוץ העורך המקורי כ-SDK; Apple Notes ו-NotesSyncKit; בדיקות רכיבי המסלול שלו.
PRO-02 — Unified Documents SDK וחוזה מגורס; מנוע האחסון הקיים; Pinkha/Anytype והעורך המקורי שלה; בדיקות אחסון/זהות/רכיבים.
PRO-03 — אוצריא; בחירת העורך והטמעה; Annotation Exchange ומקורות; מנהל האינטגרציה, הבדיקות המשותפות, המיזוגים וההפצה היחיד במבצע זה.
אין להעביר בעלות על משאבים קיימים בשתיקה. מסלול אוצריא system R1–R6 במשימה1221006210489998 ובעלי משאבי SDK קיימים נשמרים ומקבלים הודעת תיאום.

מקורות מחייבים:
Notebook1220973323922384,1220997607355509.
Pinkha/Notebook P1:1221023840458267 — ניסוי ללא E2EE נשאר מבודד.
אוצריא1220545194715722,1220942263716015; מערכת1221006210489998.
Google /mnt/development/projects/evidence/notebook-quota-handoff-20261201/ — נקראו README.md,state.json,notebook-release.md,notebook-shared-storage.md,notebook-store-performance.md באמצעות sudo מורשה, ללא הרחבת הרשאות.
בסיס Notebook נמסר1.5.2/2026120102 source1e6abbf; שינוי ביצועיםba65eb1 חייב קבלה ממוקדת על ראיותיו החדשות.
P1 pins: Notebook654bf64c; Pinkhac94c5db5; nativefe2c7b8f; native-networkec3aba18. אלה קבלות רכיב בלבד.

חוזה משותף:
PRO-02 הוא בעל חוזה Unified Documents; PRO-03 ו-PRO-01 מאשרים קלט/פלט. להקפיא גרסה מפורשת לפני חיבור בינארי: document identity scoped to account/workspace, revision/CAS, authorisation, rich content/opaque payload preservation, attachments, semantic Torah anchor, links/tags/folders/relations, query/history, draft checkpoint and editor capability negotiation.
אין להמציא מנוע נוסף או להעתיק SDK בין מוצרים. העורך שומר דרך ממשק האחסון הקיים. הפניות קבצים/כתובות הן תחבורה, לא זהות המסמך או המקור.
API של עורך מוטמע חייב לפתוח את העורך המקורי, לקבל document/session/source ומצב חלון, להחזיר שמירה/טיוטה/ביטול/מקור, ולשמר תוכן לא נתמך ללא אובדן. שינוי שובר מחייב גרסה ותיעוד מעבר.

ענפים:
PRO-01 ו-PRO-02 מוסרים ענפי רכיב ייעודיים עם SHA מלא; לא משנים worktree של עמית.
PRO-03 משתמש בענף integration/pro03-unified-documents-20261201 ובענפי otzaria/pro03-* לאחר אימות בסיס, בעלות והוראות.
הניסוי ללא E2EE נשאר תחת experiment/* ובנתיב/חשבון נתוני ניסוי. אין מיזוג לייצור או העברת נתונים קיימים לפני קבלה מלאה ואישור מעבר מתאים.
מסירת כל רכיב: SHA מלא/עץ, diff paths, lockfile/toolchain, commands, test receipts, logs, failures and remaining gates. ACK מתועד ב-Asana ובמסמך משותף; אין הנחה שניתן לקרוא שיחות אחרות.

שלבים ותנאי קבלה:
G0 — שחזור מסירה, תהליכים ובעלות; אין דריסת קוד/טיוטות/תוצרי בנייה פעילים.
G1 — חוזה SDK מגורס, שני SDK עורכים מקוריים ופרוטוקול מקור/טיוטה מוסכמים; צרכנים מתחברים לחוזה זהה.
G2 — אוצריא: ברירת מחדל בהגדרות, בחירה לפי הערה ולפי סוג מסמך; סימון טקסט פותח עורך נבחר; מעבר עורך שומר טיוטה ומזהה; צד/חלון/מסך מלא; iPad/iPhone והתאמת גודל.
G3 — התאמת Annotation Exchange הקיים (SQLite/ledger/outbox/revision/CAS/consent) בלי החלפת DB, שינוי IDs, פגיעה ב-CloudKit או קישורי Anytype קיימים. הצטרפות של הערה קיימת מפורשת, הדרגתית והפיכה.
G4 — קישור דו-כיווני למקור: ספר/פרק/עמוד/פסקה/טווח/מילים/מזהים סמנטיים; פתיחת המקום המדויק מתוך כל עורך; שיוך מסמך קיים למקור באוצריא.
G5 — חיפוש, תגיות/תיקיות/אובייקטים/קשרים, היסטוריה, Markdown/AsciiDoc, rich text/טבלאות/תמונות/קבצים, Hanlin MiniApps המקורי ו-NotesSyncKit המקורי; יכולות חסרות נשמרות בלי המרה הרסנית.
G6 — מטריצת שלוש אפליקציות מלאות: יצירה בכל אפליקציה ועריכה בשתיים האחרות; אותו ID בין שלושת העורכים; שימור תוכן/מקורות/metadata/קשרים; CAS/התנגשויות/offline/reconnect; סגירה/פתיחה; מניעת כפילות ואובדן; חשבון אחר מסורב; local/encrypted legacy נשמר; עומס; עברית/RTL/LTR/כהה/נגישות/גדלי חלון. בדיקות UI אמיתיות וצילומי מסך מ-builds.
G7 — קבלה ושחרור: מקור ותלויות קפואים, archive/sign/export IPA, upload, ASC VALID והקבוצה בפועל. לכל אפליקציה סטטוס נפרד; SDK PASS אינו קבלת אפליקציה. מדריכי SDK עם צריכה מגורסת והוראות AGENTS.md בשלושת המאגרים.
G8 — שער פיזי: אין מכשיר פיזי נגיש לפי המסירה; לבצע את כל האפשרי ולתעד תרחישים פיזיים כ-BLOCKED_EXTERNAL בלבד. אין סגירה מדומה.

בעלות על בדיקות:
בעלי רכיבים מריצים רק בדיקות שהשתנו. PRO-03 לבדו מריץ אינטראקציות חדשות, UI משותף ושערי הפצה. ראיה קודמת ממוחזרת רק על מקור/תלויות/תצורה/כלים תואמים, עם נימוק. סטטוסים: REUSED/PASSED/FAILED/BLOCKED/NOT_RUN; כשל קודם נשמר.
Google לפיתוח; Scaleway Mac ל-Apple; Development Archive לראיות/תוצרים לפי המדיניות. אין ניקוי מתחרה.
Heartbeat: conversation conv-7ba26ad237ae4ea2a3d404a853f073cb; reporter PRO-03; run Otzaria chat-25eb55fb2d39404084987ff0b0fe285c.
תיקיית תיאום: /mnt/development/projects/evidence/unified-documents-pro-20261201/ (מסירה חדשה; אין לשנות את המסירה הקודמת).
