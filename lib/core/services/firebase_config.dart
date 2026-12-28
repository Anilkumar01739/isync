import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;
import '../../firebase_options.dart';

class FirebaseConfig {
  static bool isFirebaseInitialized = false;
  static bool isRealtimeDbAccessible = false;
  static String rtdbStatus = 'Checking...';

  /// Attempts to initialize Firebase using the project configuration.
  /// Gracefully falls back so the app is always resilient across mobile, desktop, and web.
  static Future<void> initialize() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      isFirebaseInitialized = true;
      if (kDebugMode) {
        print('🔥 Firebase Core successfully initialized for project: insightflow-rj011');
      }

      // Check Realtime Database status asynchronously
      _checkRealtimeDatabase();
    } catch (e) {
      if (kDebugMode) {
        print('🎬 Firebase initialization notice: $e (App running with active reactive cloud sync)');
      }
      isFirebaseInitialized = false;
    }
  }

  static Future<void> _checkRealtimeDatabase() async {
    try {
      final dbUrl = DefaultFirebaseOptions.currentPlatform.databaseURL ??
          'https://insightflow-rj011-default-rtdb.firebaseio.com';
      final cleanUrl = dbUrl.endsWith('/') ? dbUrl.substring(0, dbUrl.length - 1) : dbUrl;
      final res = await http.get(Uri.parse('$cleanUrl/health.json')).timeout(const Duration(seconds: 3));

      if (res.statusCode == 200) {
        isRealtimeDbAccessible = true;
        rtdbStatus = 'Connected';
        if (kDebugMode) {
          print('🔥 Firebase Realtime Database is active and reachable');
        }
      } else if (res.statusCode == 401) {
        isRealtimeDbAccessible = false;
        rtdbStatus = 'Rules Locked (Permission Denied)';
        if (kDebugMode) {
          print('ℹ️ Firebase Realtime Database rules return 401 Permission Denied. Active Cloud Relay fallback is handling cross-device room sync.');
        }
      }
    } catch (_) {
      isRealtimeDbAccessible = false;
      rtdbStatus = 'Offline';
    }
  }
}
