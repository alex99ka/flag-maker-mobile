import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException, HttpException;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_info.dart';

/// Every failure the app shows says what failed, why, and what to do, in
/// Hebrew, with a code that tells the builder which failure it was.
///
/// Letters: N connection · A account · G Google sign-in · D data (Firestore)
/// · U updates · S the home server · P the device · X unexpected.
/// This app: M the flag (the engine refused or failed) · B Bambu and the CRM,
/// behind the server. The server sends M/B/S codes with its own Hebrew message.
/// A new app adds its own letters (Y for an invoicing API, C for AI…) and a
/// line per code in test/errors_test.dart. Never bare numbers: they read as
/// HTTP statuses.
class AppError implements Exception {
  const AppError(this.code, this.why, this.todo);

  final String code;
  final String why;
  final String todo;

  @override
  String toString() => 'AppError($code)';
}

abstract final class Errors {
  static const noConnection = AppError(
      'N1', 'אין חיבור לאינטרנט', 'בודקים את החיבור ומנסים שוב');
  static const tooSlow = AppError(
      'N2', 'השרת לא ענה בזמן', 'מנסים שוב בעוד רגע. אם זה חוזר, החיבור איטי');

  static const notAllowed = AppError('A1', 'החשבון הזה לא מורשה באפליקציה',
      'נכנסים עם חשבון מורשה, או מבקשים מהמנהל להוסיף אותו');
  static const signedOut = AppError('A2', 'הכניסה פגה',
      'נכנסים שוב. הנתונים במקומם');
  static const accountDisabled =
      AppError('A3', 'החשבון הושבת', 'צריך להפעיל אותו מחדש ב-Firebase');
  static const tooManyTries =
      AppError('A4', 'יותר מדי ניסיונות כניסה', 'מחכים כמה דקות ומנסים שוב');

  static const googleCancelled =
      AppError('G1', 'הכניסה עם Google בוטלה', 'לוחצים שוב על "כניסה עם Google"');
  static const googleNotSetUp = AppError('G2', 'הכניסה עם Google לא מוגדרת בגרסה הזו',
      'צריך לבנות את האפליקציה עם מזהה הלקוח של Google. שולחים את הקוד');
  static const googleFailed =
      AppError('G3', 'Google החזיר שגיאה', 'מנסים שוב. אם זה חוזר, שולחים את הקוד');

  static const noPermission = AppError('D1', 'אין הרשאה לנתונים',
      'יוצאים ונכנסים שוב. אם זה חוזר, כללי ההרשאה ב-Firebase דורשים בדיקה');
  static const dataUnavailable = AppError('D2', 'מסד הנתונים לא זמין כרגע',
      'מנסים שוב בעוד כמה דקות. השינויים נשמרים במכשיר עד אז');
  static const quotaExceeded = AppError('D3', 'נגמרה המכסה היומית החינמית',
      'זה מתאפס בחצות (שעון ארה"ב). עד אז אפשר רק לקרוא מהמכשיר');

  static const updateCheckFailed = AppError('U1', 'לא הצלחתי לבדוק עדכונים',
      'בודקים את החיבור ומנסים שוב מההגדרות');
  static const updateCorrupt = AppError('U2', 'קובץ העדכון שהורד לא תקין',
      'מנסים שוב. קובץ שלא תואם למה שפורסם לא מותקן');
  static const updateNotAllowed = AppError('U3', 'אנדרואיד לא מרשה להתקין עדכונים',
      'מאשרים "התקנה מהאפליקציה הזו" במסך שנפתח, וחוזרים');
  static const updateTooOld = AppError('U4', 'הגרסה הזו ישנה מדי',
      'מעדכנים כדי להמשיך. הנתונים נשמרים');

  static const serverDown = AppError('S1', 'השרת בבית לא עונה',
      'מנסים שוב בעוד כמה דקות. אם זה נמשך, צריך לבדוק שהשרת דלוק');
  static const serverBug =
      AppError('S2', 'תקלה בשרת', 'מנסים שוב. אם זה חוזר, שולחים את הקוד');
  static const rateLimited =
      AppError('S3', 'יותר מדי בקשות לשרת', 'מחכים רגע ומנסים שוב');

  static const flagRefused = AppError('M1', 'אי אפשר לבנות את הדגל בהגדרות האלה',
      'משנים את ההגדרה שבהודעה');
  static const buildFailed = AppError('M2', 'בניית התלת מימד נכשלה',
      'מנסים שוב. אם זה חוזר, שולחים את הקוד');
  static const buildGone =
      AppError('M3', 'הבנייה לא נמצאה בשרת', 'בונים שוב (בנייה נשמרת יום)');
  static const cannotSend = AppError('M4', 'אי אפשר לשלוח את הבנייה הזו',
      'בונים שוב ושולחים');
  static const bambuFailed = AppError('B1', 'Bambu בשרת לא הכין את הפרויקט',
      'מנסים שוב. אם זה חוזר, שולחים את הקוד');
  static const crmFailed = AppError('B2', 'ה-CRM לא קיבל את הבקשה',
      'בודקים שה-CRM עובד ומנסים שוב');

  static const noBiometrics = AppError('P1', 'אין טביעת אצבע מוגדרת בטלפון',
      'מגדירים טביעת אצבע בהגדרות הטלפון וחוזרים');
  static const notificationsBlocked = AppError('P2', 'ההתראות חסומות',
      'מאשרים התראות לאפליקציה בהגדרות המכשיר');
  static const notificationsNeedHomeScreen = AppError('P3',
      'באייפד התראות עובדות רק מהאפליקציה שבמסך הבית',
      'בספארי: שיתוף › הוספה למסך הבית, ופותחים משם');

  /// Every code, for the test that keeps them unique.
  static const all = <AppError>[
    noConnection, tooSlow, notAllowed, signedOut, accountDisabled,
    tooManyTries, googleCancelled, googleNotSetUp, googleFailed, noPermission,
    dataUnavailable, quotaExceeded, updateCheckFailed, updateCorrupt,
    updateNotAllowed, updateTooOld, serverDown, serverBug, rateLimited,
    flagRefused, buildFailed, buildGone, cannotSend, bambuFailed, crmFailed,
    noBiometrics, notificationsBlocked, notificationsNeedHomeScreen,
  ];
}

/// Thrown by the server client; the status and message pick the code.
class ServerException implements Exception {
  const ServerException(this.status, this.message);
  final int status;
  final String message;

  /// The server's own error: `{"detail": {"code": "M1", "message": "..."}}`.
  ({String code, String message})? get detail {
    try {
      final d = (jsonDecode(message) as Map)['detail'];
      if (d is Map && d['code'] is String) {
        return (code: d['code'] as String, message: '${d['message'] ?? ''}');
      }
    } catch (_) {}
    return null;
  }

  @override
  String toString() => 'ServerException($status, $message)';
}

AppError classify(Object e) => switch (e) {
      AppError() => e,
      ServerException(detail: final d?) => fromServer(d.code, d.message),
      TimeoutException() => Errors.tooSlow,
      SocketException() || HttpException() => Errors.noConnection,
      FirebaseAuthException(code: 'network-request-failed') =>
        Errors.noConnection,
      FirebaseAuthException(code: 'user-disabled') => Errors.accountDisabled,
      FirebaseAuthException(code: 'too-many-requests') => Errors.tooManyTries,
      FirebaseAuthException(
        code: 'user-token-expired' || 'requires-recent-login' || 'user-not-found'
      ) =>
        Errors.signedOut,
      FirebaseException(code: 'permission-denied') => Errors.noPermission,
      FirebaseException(code: 'unavailable') => Errors.dataUnavailable,
      FirebaseException(code: 'resource-exhausted') => Errors.quotaExceeded,
      ServerException(status: 401 || 403) => Errors.notAllowed,
      ServerException(status: 502 || 503) => Errors.serverDown,
      ServerException(status: 504) => Errors.tooSlow,
      ServerException() => Errors.serverBug,
      _ => _unexpected(e),
    };

AppError _unexpected(Object e) {
  final detail = '$e';
  return AppError(
    'X1',
    'תקלה לא צפויה (${detail.length > 100 ? '${detail.substring(0, 100)}…' : detail})',
    'מנסים שוב. אם זה חוזר, שולחים דיווח מההגדרות',
  );
}

/// "[failed]: why. What to do. (קוד G1)", for a SnackBar or under a field.
String errorText(Object e, [String? failed]) {
  final error = classify(e);
  return '${failed == null ? '' : '$failed: '}${error.why}. ${error.todo}. '
      '(קוד ${error.code})';
}

/// A failure in a SnackBar that stays long enough to read. "העתקה" copies the
/// code, the technical cause and the version, for the builder.
void showError(ScaffoldMessengerState messenger, Object e, [String? failed]) {
  final error = classify(e);
  recordError(error.code, e);
  messenger.showSnackBar(
    SnackBar(
      persist: false,
      duration: const Duration(seconds: 10),
      content: Text(errorText(error, failed)),
      action: SnackBarAction(
        label: 'העתקה',
        onPressed: () => Clipboard.setData(ClipboardData(
          text: 'קוד ${error.code}: ${failed ?? error.why}\nפרטים: $e\n'
              'גרסה ${AppInfo.versionLabel} · ${DateTime.now().toString().substring(0, 16)}',
        )),
      ),
    ),
  );
}

const _errorsKey = 'recent_errors';

/// Keeps the last 20 errors (shown or uncaught), across restarts, so the
/// problem report carries them instead of them vanishing.
Future<void> recordError(String code, Object error, [StackTrace? stack]) async {
  final where = '$stack'
      .split('\n')
      .firstWhere((l) => l.contains('package:flag_maker_mobile/'), orElse: () => '');
  var line = '${DateTime.now().toString().substring(0, 16)} $code $error ${where.trim()}';
  if (line.length > 300) line = line.substring(0, 300);
  try {
    final prefs = await SharedPreferences.getInstance();
    final kept = prefs.getStringList(_errorsKey) ?? [];
    await prefs.setStringList(_errorsKey, [line, ...kept.take(19)]);
  } catch (_) {} // nowhere to keep it
}

Future<List<String>> recentErrors() async {
  try {
    return (await SharedPreferences.getInstance()).getStringList(_errorsKey) ??
        [];
  } catch (_) {
    return [];
  }
}

/// The catalog's entry for a server code (also a build's state.code), with the server's more specific
/// message as the reason (e.g. which setting the engine refused).
AppError fromServer(String code, String message) {
  final known = Errors.all.where((e) => e.code == code).firstOrNull ?? Errors.serverBug;
  return AppError(known.code, message.isEmpty ? known.why : message, known.todo);
}
