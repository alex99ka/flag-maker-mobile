# מה נשאר

## עליך

1. ליצור ריפו פרטי `alex99ka/flag-maker-mobile` ב-GitHub (או לאשר ל-Claude ליצור).
2. פרויקט Firebase (Spark) `flag-maker-mobile`, ו-service account לשרת (Cloud Datastore User + FCM Admin).
   ב-Firestore: `config/access` = `{emails: [<המייל שלך>]}`, `config/app` = `{minVersion: "0.0.0"}`.
3. ב-homelab: `~/docker/flag-maker-mobile/.env` (mode 600) עם `GOOGLE_CLOUD_PROJECT`, `CRM_KEY` (מ-`crm.json`
   במחשב, `%LOCALAPPDATA%\InterviewFlagMaker`), `TELEGRAM_*` (הבוט המשותף). Claude נותן פקודות, לא קורא מפתחות.
4. אישור ל-deploy של השרת (שלב 2) ולמסלול Funnel `:8443/flag-maker`.

## אצל Claude

1. שלב 2 (השרת): קוד + בדיקות ✅ 16.12. נשאר: deploy (באישור), פונטים (ספריית הפונטים + Arial מהמחשב
   ל-`data/`), Uptime Kuma על `/health`, רשומה ב-OPERATION.md, מחיקת `~/bambu-test`.
2. שלב 3: האפליקציה — קוד + בדיקות ✅ 16.12 (רשימת בקשות, טופס מ-`/api/schema`, תצוגה חיה, ביטול/חזרה,
   טיוטה במכשיר, פלטה, סיור, מצב מערכת). נשאר: פתיחת הגרסה האחרונה מחכה ל-`latestVersionId` מה-CRM
   (בקשה ב-OPERATION.md 16.12; הצד של האפליקציה מוכן); בדיקה על הטלפון אחרי Firebase.
   חוקי Firestore של `items` מה-app-shell עדיין שם: להסיר כשהאפליקציה תשמור משהו משלה או בשלב 5.
3. שלב 4: תלת מימד ושליחה, push כשהגרסה עלתה.
4. שלב 5: הדרכה, ווידג'טים, הערכת מחיר (עותק של נתוני Gift Factory), ברירות מחדל.
5. מה-app-shell: אייקון ומסך פתיחה; firebase_core 5 / auth 7.
