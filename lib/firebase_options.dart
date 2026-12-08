import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase configuration for the registered ShowShelf Android application and the Web app.
/// iOS and other platforms are intentionally deferred.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      if (_webAppId.isEmpty) {
        throw StateError(
          'FIREBASE_WEB_APP_ID is missing. Register a Web app in the Firebase console, add its appId to tmdb.json '
          'and build with --dart-define-from-file=tmdb.json.',
        );
      }
      return web;
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'ShowShelf Firebase is currently configured for Android only.',
        );
    }
  }

  static const _webAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');

  /// The ShowShelf Firebase Web app. Its appId comes from the build (`--dart-define FIREBASE_WEB_APP_ID=...`),
  /// since it is created in the Firebase console. The other values are the same project's public settings.
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_WEB_API_KEY', defaultValue: 'AIzaSyBEdUBcdPr-tZkHVAWkoNK5sD01KA0L6D4'),
    appId: _webAppId,
    messagingSenderId: '905009635182',
    projectId: 'showshelf-a6ad0',
    authDomain: 'showshelf-a6ad0.firebaseapp.com',
    storageBucket: 'showshelf-a6ad0.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBEdUBcdPr-tZkHVAWkoNK5sD01KA0L6D4',
    appId: '1:905009635182:android:983ee9a39d629a572c6b7f',
    messagingSenderId: '905009635182',
    projectId: 'showshelf-a6ad0',
    storageBucket: 'showshelf-a6ad0.firebasestorage.app',
  );
}
