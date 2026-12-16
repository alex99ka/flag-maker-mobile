// Push notifications for the web app (the iPad, added to its Home Screen).
// Firebase shows a message that arrives while the app is closed. The config
// is the web app's own, the same values as lib/firebase_options.dart (web);
// the SDK version matches FlutterFire's.
importScripts("https://www.gstatic.com/firebasejs/12.19.0/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/12.19.0/firebase-messaging-compat.js");

firebase.initializeApp({
  apiKey: "AIzaSyAVXP4IIK5EpczDkorwgrSuQAl8pKlUBk8",
  appId: "1:356188703659:web:27139db9ea2885617be0ee",
  messagingSenderId: "356188703659",
  projectId: "flag-maker-mobile",
  authDomain: "flag-maker-mobile.firebaseapp.com",
  storageBucket: "flag-maker-mobile.firebasestorage.app",
});
firebase.messaging();
