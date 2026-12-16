# מה נשאר

## עליך

1. **Funnel** (צריך sudo), ב-homelab: `sudo tailscale funnel --bg --https=8443 --set-path=/flag-maker http://127.0.0.1:8030`
2. **Google sign-in** ב-Firebase console › flag-maker-mobile › Authentication › Get started › Google › Enable (מייל תמיכה: alex99ka@gmail.com).
   אחר כך Claude מושך את ה-Web client id לבד.
3. **Windows**: Google Cloud console › flag-maker-mobile › APIs & Services › Credentials › Create OAuth client › Desktop app.
   ואז: `gh variable set GOOGLE_DESKTOP_CLIENT_ID -R alex99ka/flag-maker-mobile -b <id>` ו-`gh secret set GOOGLE_DESKTOP_CLIENT_SECRET -R alex99ka/flag-maker-mobile` (מדביקים).
4. **גיבוי מפתח החתימה ל-Drive**: `C:\Users\User\.keystores\flag-maker-mobile.p12` ו-`flag-maker-mobile\android\key.properties` (הסיסמה רק שם וב-GitHub secrets).
5. **התראות GitHub** על Google API Key (2): Security › Secret scanning › Close as false positive (מפתחות Firebase של הלקוח, ציבוריים מטבעם).
6. **Uptime Kuma**: מוניטור HTTP ל-`https://pi5-home-server-ts.tail4f470e.ts.net:8443/flag-maker/health` (אחרי סעיף 1).
7. החלטה: deploy key לקריאה בלבד מ-interview-flag-maker, כדי ש-CI יריץ את בדיקות השרת (בלי זה הן רצות רק במחשב).

## אצל Claude

1. שלב 2 (השרת): ✅ deployed 16.12 (health: engine 5.13.0, bambu, crm, telegram). Firebase, ריפו ציבורי, מפתח חתימה ו-secrets ✅.
2. שלב 3: האפליקציה — קוד + בדיקות ✅ 16.12 (רשימת בקשות, טופס מ-`/api/schema`, תצוגה חיה, ביטול/חזרה,
   טיוטה במכשיר, פלטה, סיור, מצב מערכת). נשאר: פתיחת הגרסה האחרונה מחכה ל-`latestVersionId` מה-CRM
   (בקשה ב-OPERATION.md 16.12; הצד של האפליקציה מוכן); בדיקה על הטלפון אחרי Firebase.
   חוקי Firestore של `items` מה-app-shell עדיין שם: להסיר כשהאפליקציה תשמור משהו משלה או בשלב 5.
3. שלב 4: תלת מימד ושליחה, push כשהגרסה עלתה.
4. שלב 5: הדרכה, ווידג'טים, הערכת מחיר (עותק של נתוני Gift Factory), ברירות מחדל.
5. מה-app-shell: אייקון ומסך פתיחה; firebase_core 5 / auth 7.
