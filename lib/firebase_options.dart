// The Firebase project flag-maker-mobile (16.12.2026). Refresh from
// `firebase.cmd apps:sdkconfig <WEB|ANDROID> <appId> --project <id>` (the web
// config serves Windows too). These values are public by design: they name
// the project, the security rules protect it.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.windows => web,
      _ => throw UnsupportedError('No Firebase config for $defaultTargetPlatform'),
    };
  }

  static const web = FirebaseOptions(
    apiKey: 'AIzaSyAVXP4IIK5EpczDkorwgrSuQAl8pKlUBk8',
    appId: '1:356188703659:web:27139db9ea2885617be0ee',
    messagingSenderId: '356188703659',
    projectId: 'flag-maker-mobile',
    authDomain: 'flag-maker-mobile.firebaseapp.com',
    storageBucket: 'flag-maker-mobile.firebasestorage.app',
  );

  static const android = FirebaseOptions(
    apiKey: 'AIzaSyBgYygmMKfEQyYSeuSLzewgr9qFIRPwMcM',
    appId: '1:356188703659:android:d5a33ec1ecf6f3f97be0ee',
    messagingSenderId: '356188703659',
    projectId: 'flag-maker-mobile',
    storageBucket: 'flag-maker-mobile.firebasestorage.app',
  );
}
