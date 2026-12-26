# מה נשאר

## עליך

1. **כניסה ב-Windows**: המשתנה `GOOGLE_DESKTOP_CLIENT_ID` ב-GitHub הוא הטקסט `<the Client ID>` ולא מזהה אמיתי.
   Google Cloud console › flag-maker-mobile › APIs & Services › Credentials › לקוח ה-Desktop app, ואז
   `gh variable set GOOGLE_DESKTOP_CLIENT_ID -R alex99ka/flag-maker-mobile -b <id>`, ולבדוק שגם `GOOGLE_DESKTOP_CLIENT_SECRET` אמיתי. נכנס לתוקף בגרסה הבאה.
2. **בדיקה אמיתית מהטלפון**: לוודא שהתעדכן לבד ל-0.4.0, שהכניסה והתראות עובדות (Firebase חדש), לבחור גרסה מה-CRM, לשלוח לבקשת בדיקה, ולפתוח את ה-3MF ב-Bambu במחשב. אחר כך promote.
3. **גיבוי מפתח החתימה ל-Drive**: `C:\Users\User\.keystores\flag-maker-mobile.p12` ו-`flag-maker-mobile\android\key.properties` (הסיסמה רק שם וב-GitHub secrets).
4. **Uptime Kuma**: מוניטור HTTP ל-`https://pi5-home-server-ts.tail4f470e.ts.net:8443/flag-maker/health`.

## אצל Claude

1. ✅ 0.4.0 יצאה 26.12 (prerelease; חוקים ושרת deployed). חזרה לשרת הקודם: image `flag-maker-mobile-api:0.3.0` ב-homelab.
2. מ-G-2 (המעבר ל-homelab): לוודא ש-`data/` של האפליקציה נכלל בגיבוי של 02:30 (`/opt/homelab` לא קריא ל-`alex`).
3. טוקני FCM הוצאו משימוש לטובת installation ids: להחליף יחד עם app-shell.
4. `home_widget` עוד משתמש ב-Kotlin Gradle Plugin, וגרסת Flutter עתידית תפסיק לתמוך בזה: לעדכן כשתצא גרסה מתאימה.
