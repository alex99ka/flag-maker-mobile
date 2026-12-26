# מה נשאר

## עליך

1. **כניסה ב-Windows**: המשתנה `GOOGLE_DESKTOP_CLIENT_ID` ב-GitHub הוא הטקסט `<the Client ID>` ולא מזהה אמיתי.
   Google Cloud console › flag-maker-mobile › APIs & Services › Credentials › לקוח ה-Desktop app, ואז
   `gh variable set GOOGLE_DESKTOP_CLIENT_ID -R alex99ka/flag-maker-mobile -b <id>`, ולבדוק שגם `GOOGLE_DESKTOP_CLIENT_SECRET` אמיתי. נכנס לתוקף בגרסה הבאה.
2. **בדיקה אמיתית מהטלפון**: לוודא שהתעדכן לבד מ-0.2.1 ל-0.3.0, לבחור גרסה מה-CRM, לשלוח לבקשת בדיקה, ולפתוח את ה-3MF ב-Bambu במחשב. אחר כך promote.
3. **גיבוי מפתח החתימה ל-Drive**: `C:\Users\User\.keystores\flag-maker-mobile.p12` ו-`flag-maker-mobile\android\key.properties` (הסיסמה רק שם וב-GitHub secrets).
4. **Uptime Kuma**: מוניטור HTTP ל-`https://pi5-home-server-ts.tail4f470e.ts.net:8443/flag-maker/health`.

## אצל Claude

1. מוכן מקומית מ-26.12, לא committed: Firebase core 5 / auth 7, מסך פתיחה, תיקוני ביטול/חזרה (G-1), הסרת `items` מחוקי Firestore,
   המתנה שקטה כשמכסת GitHub נגמרת. נשאר (באישור): commit, deploy לחוקים ולשרת, גרסה 0.4.0, ובדיקת כניסה והתראה על הטלפון (Firebase חדש).
2. מ-G-2 (המעבר ל-homelab): לוודא ש-`data/` של האפליקציה נכלל בגיבוי של 02:30 (`/opt/homelab` לא קריא ל-`alex`).
3. טוקני FCM הוצאו משימוש לטובת installation ids: להחליף יחד עם app-shell.
4. `home_widget` עוד משתמש ב-Kotlin Gradle Plugin, וגרסת Flutter עתידית תפסיק לתמוך בזה: לעדכן כשתצא גרסה מתאימה.
