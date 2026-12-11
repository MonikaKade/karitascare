// File generated manually from Firebase MCP SDK config for project `karitascare`.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web - '
        'you can reconfigure this by running the FlutterFire CLI again.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCvva6Ju73d9mQp29QvcuYdV9ntI3UeAjc',
    appId: '1:1051599786265:android:38b4c673f203fdb0c83588',
    messagingSenderId: '1051599786265',
    projectId: 'karitascare',
    storageBucket: 'karitascare.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBhJZlTJg6iRjNdguaygGX37xZbjBH-4E4',
    appId: '1:1051599786265:ios:21d8a77a6d5e3f4ac83588',
    messagingSenderId: '1051599786265',
    projectId: 'karitascare',
    storageBucket: 'karitascare.firebasestorage.app',
    iosBundleId: 'com.karitasweetabula.karitascare',
  );
}
