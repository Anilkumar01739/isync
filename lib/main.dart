import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/constants/app_theme.dart';
import 'core/services/cinema_service.dart';
import 'core/services/firebase_config.dart';
import 'features/splash/screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Set system bar styles for cinema immersion
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.black,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Initialize Firebase (or Hybrid fallback)
  await FirebaseConfig.initialize();
  await CinemaService.instance.ensureReady();

  // Extract initial room parameter from URL if opened via invite link
  String? initialRoomId;
  try {
    final uri = Uri.base;
    if (uri.queryParameters.containsKey('room') &&
        uri.queryParameters['room']!.trim().isNotEmpty) {
      initialRoomId = uri.queryParameters['room']!.trim();
    } else if (uri.hasFragment && uri.fragment.contains('room=')) {
      final match = RegExp(r'[?&]room=([A-Za-z0-9_-]+)', caseSensitive: false)
          .firstMatch(uri.fragment);
      if (match != null) {
        initialRoomId = match.group(1);
      }
    }
  } catch (_) {}

  runApp(
    ProviderScope(
      child: ISyncApp(initialRoomId: initialRoomId),
    ),
  );
}

class ISyncApp extends StatelessWidget {
  final String? initialRoomId;

  const ISyncApp({super.key, this.initialRoomId});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'iSync',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: SplashScreen(initialRoomId: initialRoomId),
    );
  }
}

typedef GKCinemaApp = ISyncApp;
