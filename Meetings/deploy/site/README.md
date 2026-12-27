# התקנת iTorah Meetings בשרת אחד

כל האתר בתיקייה אחת, עם פקודה אחת להפעלה. מתאים לשרת שמיועד לזה, כי הוא צריך את פתחים 80 ו-443 בכתובת הציבורית שלו.

## מה צריך

- שרת Linux x86-64 עם Docker ו-Compose, וכתובת IPv4 ציבורית. הרשת הפנימית `10.213.77.0/29` צריכה להיות פנויה. אם פתחים 80 או 443 תפוסים בכתובת אחרת של אותו שרת, מוסיפים ל-`.env` את `BIND_IP`.
- שני שמות שמצביעים ישר לשרת, למשל `meet.example.org` ו-`turn.example.org`. בלי תיווך של Cloudflare, כי וידאו לא עובר בו.
- תעודה אחת לשני השמות: `certs/fullchain.pem` ו-`certs/privkey.pem`.
- פתחים פתוחים: TCP 80, 443, 7881. UDP 3478, 7882.

לפני ההתקנה בודקים את `ip route` ואת הרשתות של Docker. אם הטווח תפוס, עוצרים. Docker מסרב ליצור רשת שחופפת לרשת Docker קיימת, וחפיפה לנתיב של השרת עלולה לנתק גישה אליו. אין למחוק רשת קיימת. שינוי טווח דורש גרסה תואמת של החבילה.

בשרת עם NAT נותנים ל־`setup` את הכתובת הציבורית. אם מגדירים `BIND_IP`, משתמשים בכתובת המקומית של השרת. בשחזור מגרסה קודמת הכתובת הפנימית הישנה של TURN מתעדכנת אוטומטית. לפני ההפעלה נבדקת התאמה לכתובת של Compose.

## בנייה (לא בשרת החי)

```sh
deploy/site/release.sh /path/to/new-release
```

## התקנה

```sh
sudo ./meetings setup meet.example.org turn.example.org 203.0.113.10
# אם עדיין אין תעודה, עוצרים כאן ועוברים להוראות ההנפקה למטה
sudo ./meetings up
sudo ./meetings host-code        # קוד מארח חד־פעמי, תקף 24 שעות
```

`setup` יוצר סיסמאות ומפתחות חדשים בתוך השרת. הם לא יוצאים ממנו, ו-`setup` לא דורס התקנה קיימת.

## תעודה ראשונה וחידוש אוטומטי עם Let's Encrypt

בדוגמה תיקיית הגרסה היא `/opt/meetings`. מריצים כ־root אחרי `setup` ולפני `up`. צריך Certbot, ‏OpenSSL ו־`flock`. שני השמות צריכים להגיע לשרת בפתח 80 גם בזמן חידוש. מחליפים את השמות, הכתובת המקומית והדוא״ל בדוגמה.

בלי תעודה האתר עדיין לא עולה. מפעילים לזמן קצר רק שרת קבצים בפתח 80, עם אותה תיקיית `acme` שתשמש את האתר בהמשך.

```bash
cd /opt/meetings
(
  set -eu
  bind=192.0.2.10   # הכתובת המקומית של השרת
  image=$(sed -n 's/.*image: \(nginx:.*\)/\1/p' compose.yaml)
  chmod 755 acme
  id=$(docker run -d --rm -p "$bind:80:80" -v "$PWD/acme:/usr/share/nginx/html:ro" "$image")
  trap 'docker stop "$id" >/dev/null' EXIT
  certbot certonly --webroot -w "$PWD/acme" --cert-name meetings \
    -d meet.example.org -d turn.example.org -m admin@example.org --agree-tos
  ./install-certificate /etc/letsencrypt/live/meetings/{fullchain,privkey}.pem
)
```

רק אחרי הצלחה מריצים `./meetings up` ואז `./meetings check`. התעודה והמפתח נבדקים יחד מול שני השמות ושרשרת האמון, ונשמרים ב־`certs` בהרשאה 600. בהתקנה הראשונה אין הפעלה מחדש.

מוסיפים ל־`crontab -e` של root. בזמן חידוש האתר עצמו מגיש את קובצי האימות. אם Certbot כבר רץ מטעם מערכת ההפעלה, אפשר להשאיר רק את פקודת ההתקנה בשורה הראשונה.

```cron
17 3,15 * * * cd /opt/meetings && certbot renew --cert-name meetings --quiet && ./install-certificate /etc/letsencrypt/live/meetings/fullchain.pem /etc/letsencrypt/live/meetings/privkey.pem
35 2 * * * cd /opt/meetings && ./meetings backup
```

רק אם הקבצים השתנו, ההתקנה מפעילה את `./meetings new-certificate`. אם הטעינה נכשלה, מתקנים את התקלה ומריצים פקודה זו ידנית. בודקים את תוצאות המשימות. במעבר לתיקייה חדשה מעדכנים גם את הנתיב ב־cron ואת תיקיית האימות של Certbot, או שומרים על אותו נתיב קבוע.

## רשתות חסומות

הווידאו מנסה קודם UDP 7882, אחר כך TCP 7881. מי שהרשת שלו חוסמת הכול חוץ מ-443 עובר דרך שרת TURN, באותו פתח 443 של האתר.

בדיקה מחוץ לשרת: `node tests/e2e/network-paths.mjs <קובץ עם קוד מארח> https://meet.example.org direct`. עם `tcp` או `relay` חוסמים קודם את הפתחים האחרים בחומת האש, והבדיקה מוודאת שהווידאו באמת עבר בדרך הזאת.

## גיבוי

```sh
sudo ./meetings backup                    # נשמרים 14 האחרונים בתיקיית backups
sudo ./meetings restore meetings-….tar.gz # בתיקיית התקנה חדשה, במקום setup
```

הגיבוי כולל את ההגדרות, המפתחות ורשימת החשבונות שמותר להם לפתוח חדר. **חדרים, הודעות וקבצים לא נכללים:** הם נמחקים אחרי יממה, וגיבוי היה שומר אותם מעבר לזה. הקובץ סודי. צריך להעתיק אותו גם למקום מחוץ לשרת.

## תחזוקה

- תעודה חדשה: מחליפים את הקבצים ב-`certs` ומריצים `./meetings new-certificate`. שיחות פעילות מתנתקות לרגע ומתחברות שוב.
- גרסה חדשה: `backup`, אחר כך `down`, ואז `restore` ו-`up` בתיקיית הגרסה החדשה. קובצי ההגדרות נשארים כמו שהיו, ולכן שינוי בתבניות (`nginx.conf`, `configure.py`) מעתיקים ביד. חדרים פתוחים נסגרים. חזרה לאחור: `down` בחדשה ו-`up` בישנה.
- `./meetings check` בודק שכל החלקים עונים.

## מגבלות ידועות

- עד 16 חדרים חדשים ביממה בכל האתר, ועד יממה לחדר.
- כניסה עם חשבון iTorah כבויה עד שהיא מחוברת לשרת החשבונות (`server/README.md`).
- חידוש אוטומטי של התעודה והרצה יומית של הגיבוי מוגדרים בשרת עצמו, ולא כאן.
