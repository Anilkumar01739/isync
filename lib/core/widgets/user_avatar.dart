import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../models/models.dart';

/// Avatar for the signed-in user or a room member (network, local file, or base64).
class UserAvatar extends StatelessWidget {
  final String name;
  final String photoUrl;
  final double radius;

  const UserAvatar({
    super.key,
    required this.name,
    required this.photoUrl,
    this.radius = 20,
  });

  String get _initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'I';
    return trimmed[0].toUpperCase();
  }

  static ImageProvider? imageProvider(String rawPhotoUrl) {
    final url = UserModel.sanitizePhotoUrl(rawPhotoUrl);
    if (url.isEmpty) return null;

    if (url.startsWith('data:image')) {
      final comma = url.indexOf(',');
      if (comma < 0) return null;
      try {
        final bytes = base64Decode(url.substring(comma + 1));
        return MemoryImage(bytes);
      } catch (_) {
        return null;
      }
    }

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return NetworkImage(url);
    }

    if (!kIsWeb) {
      try {
        final file = File(url);
        if (file.existsSync()) return FileImage(file);
      } catch (_) {}
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final provider = imageProvider(photoUrl);
    return CircleAvatar(
      radius: radius,
      backgroundColor: GKColors.surfaceElevated,
      backgroundImage: provider,
      onBackgroundImageError: provider != null ? (_, _) {} : null,
      child: provider == null
          ? Text(
              _initial,
              style: TextStyle(
                fontSize: radius * 0.7,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            )
          : null,
    );
  }
}