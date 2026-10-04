import 'package:flutter/foundation.dart';

class FirebaseConfig {
  static bool isFirebaseInitialized = false;

  /// Attempts to initialize Firebase if platform configuration exists.
  /// Gracefully catches exceptions so the app always launches smoothly in Hybrid Mode.
  static Future<void> initialize() async {
    try {
      // In production with flutterfire configure, uncomment:
      // await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      // isFirebaseInitialized = true;
      if (kDebugMode) {
        print('🎬 GK Cinema: Running in Hybrid Mode (Active In-Memory Reactive Core + Firebase-ready schemas)');
      }
    } catch (e) {
      if (kDebugMode) {
        print('🎬 Firebase initialization note: $e (Falling back to Hybrid Mode)');
      }
      isFirebaseInitialized = false;
    }
  }
}
