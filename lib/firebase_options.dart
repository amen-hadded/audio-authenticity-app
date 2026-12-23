// Valeurs fictives : lancer `flutterfire configure` pour générer les vôtres.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
///
/// Example:
/// ```dart
/// import 'firebase_options.dart';
/// // ...
/// await Firebase.initializeApp(
///   options: DefaultFirebaseOptions.currentPlatform,
/// );
/// ```
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'A_REMPLACER',
    appId: 'A_REMPLACER',
    messagingSenderId: 'A_REMPLACER',
    projectId: 'A_REMPLACER',
    authDomain: 'A_REMPLACER',
    storageBucket: 'A_REMPLACER',
    measurementId: 'A_REMPLACER',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'A_REMPLACER',
    appId: 'A_REMPLACER',
    messagingSenderId: 'A_REMPLACER',
    projectId: 'A_REMPLACER',
    storageBucket: 'A_REMPLACER',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'A_REMPLACER',
    appId: 'A_REMPLACER',
    messagingSenderId: 'A_REMPLACER',
    projectId: 'A_REMPLACER',
    storageBucket: 'A_REMPLACER',
    iosBundleId: 'A_REMPLACER',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'A_REMPLACER',
    appId: 'A_REMPLACER',
    messagingSenderId: 'A_REMPLACER',
    projectId: 'A_REMPLACER',
    storageBucket: 'A_REMPLACER',
    iosBundleId: 'A_REMPLACER',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'A_REMPLACER',
    appId: 'A_REMPLACER',
    messagingSenderId: 'A_REMPLACER',
    projectId: 'A_REMPLACER',
    authDomain: 'A_REMPLACER',
    storageBucket: 'A_REMPLACER',
    measurementId: 'A_REMPLACER',
  );
}
