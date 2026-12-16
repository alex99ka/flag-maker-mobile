# מה נשאר

## עליך

1. **Funnel** (צריך sudo), ב-homelab: `sudo tailscale funnel --bg --https=8443 --set-path=/flag-maker http://127.0.0.1:8030`
2. **Google sign-in** ב-Firebase console › flag-maker-mobile › Authentication › Get started › Google › Enable (מייל תמיכה: alex99ka@gmail.com).
   אחר כך Claude מושך את ה-Web client id לבד.
3. **Windows**: Google Cloud console › flag-maker-mobile › APIs & Services › Credentials › Create OAuth client › Desktop app.
   ואז: `gh variable set GOOGLE_DESKTOP_CLIENT_ID -R alex99ka/flag-maker-mobile -b <id>` ו-`gh secret set GOOGLE_DESKTOP_CLIENT_SECRET -R alex99ka/flag-maker-mobile` (מדביקים).
4. **גיבוי מפתח החתימה ל-Drive**: `C:\Users\User\.keystores\flag-maker-mobile.p12` ו-`flag-maker-mobile\android\key.properties` (הסיסמה רק שם וב-GitHub secrets).
5. **Uptime Kuma**: מוניטור HTTP ל-`https://pi5-home-server-ts.tail4f470e.ts.net:8443/flag-maker/health` (אחרי סעיף 1).

## אצל Claude

1. שלב 2 (השרת): ✅ deployed 16.12 (health: engine 5.13.0, bambu, crm, telegram). Firebase, ריפו ציבורי, מפתח חתימה ו-secrets ✅.
2. שלב 3: האפליקציה — קוד + בדיקות ✅ 16.12 (רשימת בקשות, טופס מ-`/api/schema`, תצוגה חיה, ביטול/חזרה,
   טיוטה במכשיר, פלטה, סיור, מצב מערכת). נשאר: פתיחת הגרסה האחרונה מחכה ל-`latestVersionId` מה-CRM
   (בקשה ב-OPERATION.md 16.12; הצד של האפליקציה מוכן); בדיקה על הטלפון אחרי Firebase.
   חוקי Firestore של `items` מה-app-shell עדיין שם: להסיר כשהאפליקציה תשמור משהו משלה או בשלב 5.
3. שלב 4: קוד + בדיקות ✅ 16.12 (מסך תלת מימד, שליחה עם התקדמות, push לשולח), לא committed. נשאר: deploy של השרת, ובדיקה אמיתית מהטלפון לבקשת בדיקה (3MF נפתח ב-Bambu במחשב).
4. שלב 5: קוד + בדיקות ✅ 16.12, לא committed: בחירת גרסה מה-CRM (מחכה ל-`GET /fm/requests/{rid}/versions` מה-CRM, הפרומפט אצל Alex), שמירה/איפוס ברירת מחדל, הערכת מחיר בתלת מימד (deploy.sh מעתיק rates/spools של Gift Factory ובפעם הראשונה את ברירות המחדל מהמחשב), 2 ווידג'טים, צעד בסיור (since 0.3.0). נשאר: commit, deploy, release 0.3.0 (גם בודק עדכון בתוך האפליקציה מ-0.2.1).
5. מה-app-shell: מסך פתיחה; firebase_core 5 / auth 7. להחזיר ל-app-shell: `/wd"4238"` ב-windows/CMakeLists.txt (firebase_auth נכשל ב-MSVC החדש של GitHub, 16.12).
