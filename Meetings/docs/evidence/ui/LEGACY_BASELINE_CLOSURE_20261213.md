# סגירת ממצאי ה־baseline — 13.12.2026

סקירת מקור וראיות של אביגיל, לאחר קבלת build358653. זו אינה ריצה חדשה של מטריצת 108 המקרים, ואינה מוסיפה ספירת PASS.

ה־baseline המקורי: Home Light ‏0/30, Host Light ‏0/12, Prejoin Light ‏0/12, Home Dark ‏30/0, Host Dark ‏12/0, Prejoin Dark ‏0/12 (PASS/FAIL). הסך נשאר **42 PASS / 66 FAIL**. אלה צירופי מסך, שפה, רוחב ומנוע; המשפחות חופפות ואינן 66 פגמים נפרדים.

| משפחה | סגירה ממוקדת | גבול |
|---|---|---|
| טקסט משני במצב בהיר | build149491: תיקון muted, ללא החריגה המקורית במצבים שנבדקו בשלושה מנועים | קבלת הטקסט שנמדד בלבד |
| placeholders | build149491: צבע ו־opacity מפורשים עברו | בדיקה משלימה, לא תוספת למספר מקרי baseline |
| תפריטי התקני מדיה | build149491: שמות נגישים מקומיים | לא קבלת חומרה פיזית |
| תווית שם נראית ב־prejoin | build315923: ‏24/24 | ה־placeholder המקורי סיפק accessible name; הפגם היה תווית נראית וקבועה |
| Join/Create pressed state | build149491: Guest→Host→Guest עם aria-pressed | ממצא ידני נוסף |
| hover של כפתור ההצטרפות | build339531: ‏6/6 מקרים, 12/12 מצבי hover/Tab focus | שתי ריצות התיקון הקודמות נשארו FAIL |

רצף התוצאות נשמר: after149491 ‏24PASS/24FAIL; after315923 ‏18PASS/6FAIL; after333773 ‏0PASS/6FAIL ברמת המקרה; after339531 ‏6PASS/0FAIL. קבלת התווית עצמה הייתה 24/24 ב־315923; הכשלים שנותרו אז היו hover.

המקור המאוחר עדיין מכיל את התיקונים. אין טענה שהמטריצה הורצה מחדש על build358653. בבדיקות המאוחרות נסגרו גם origin proxy, worker PDF, room ended, ביטול/תגובה מאוחרת/focus ואריחי מצלמה כבויה, כל אחד עם receipt נפרד. חמישה שערי study-sync נסגרו בלי שינוי מוצר.

כשלים אחרים נשמרים לפי סיבתם: opt-in למעקב שלא הופעל; locator של הודעה שהכיל גם quote; גלילה לפני הגעת הודעות; helper notes שגוי; ייצוג body בטקסט UTF-8 בעוד arrayBuffer/storage/hash תאמו; ציפיית401/403 או ended200/פעולה410 לא נכונה; headless codec/device limitation; cap429 תקין; track events ללא bytes/video publication; צילום בזמן transition. אין הפיכת raw FAIL ל־PASS בדיעבד.

לא נמצא בסקירה פגם מוצר מוכח פתוח מן המשפחות האלה. עמית אישרה את תמונת המצב בביקורת העצמאית. עדיין נדרשים scopes נפרדים: חדר מלא ב־Firefox/WebKit, Safari/Edge ממותגים, iPhone/iPad/Android פיזיים, VoiceOver/TalkBack, חומרת מדיה, רשת חלשה/ציבורית ואוצריא מלאה. בדיקת SDK↔Web אינה מחליפה אותם.

מקורות: [baseline](baseline-finalbuild94232/REVIEW.md), [149491](after-final149491/REVIEW.md), [315923](after-final315923-label/REVIEW.md), [333773](after-final333773-hover/REVIEW.md), [339531](after-final339531-hover/REVIEW.md), [lifecycle](lifecycle-acceptance.json), [תוכן](content-acceptance.json), [focus/cancel](focus-share-resolution358653.md), [study-sync](study-sync-ui-1797129062529/REVIEW.md).
