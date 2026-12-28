import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../../core/services/cinema_service.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/screens/login_screen.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _pickingPhoto = false;

  Future<void> _showPhotoOptions(CinemaService service, bool hasPhoto) async {
    HapticFeedback.lightImpact();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: GKColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(CupertinoIcons.photo, color: GKColors.primary),
              title: const Text('Choose profile photo'),
              onTap: () {
                Navigator.pop(ctx);
                _pickProfilePhoto(service);
              },
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(CupertinoIcons.trash, color: GKColors.error),
                title: const Text('Remove photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  service.clearProfilePhoto();
                },
              ),
          ],
        ),
      ),
    );
  }

  String _mimeForExtension(String? ext) {
    switch (ext?.toLowerCase()) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      default:
        return 'image/jpeg';
    }
  }

  Future<void> _pickProfilePhoto(CinemaService service) async {
    if (_pickingPhoto) return;
    setState(() => _pickingPhoto = true);
    try {
      final files = await FilePicker.pickFiles(type: FileType.image);
      if (files.isEmpty) return;
      final file = files.first;

      String photoRef;
      if (kIsWeb) {
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) return;
        final mime = _mimeForExtension(file.extension);
        photoRef = 'data:$mime;base64,${base64Encode(bytes)}';
      } else {
        final path = file.path;
        if (path == null || path.isEmpty) return;
        photoRef = path;
      }

      service.updateProfilePhoto(photoRef);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo updated'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(authUserProvider);
    final service = ref.watch(cinemaServiceProvider);
    final memberSince = DateFormat('dd MMM yyyy');

    return Scaffold(
      backgroundColor: GKColors.background,
      appBar: AppBar(
        title: const Text('Profile'),
        centerTitle: true,
      ),
      body: userAsync.when(
        data: (user) {
          final joinLabel = memberSince.format(user.createdAt);
          final hasPhoto = user.photoUrl.isNotEmpty;

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: GKColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: GKColors.borderSubtle, width: 0.5),
                  ),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _pickingPhoto ? null : () => _showPhotoOptions(service, hasPhoto),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            UserAvatar(name: user.name, photoUrl: user.photoUrl, radius: 40),
                            Positioned(
                              right: 4,
                              bottom: 4,
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: GKColors.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: GKColors.surface, width: 2),
                                ),
                                child: _pickingPhoto
                                    ? const Padding(
                                        padding: EdgeInsets.all(8),
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(CupertinoIcons.camera_fill, size: 16, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tap photo to change',
                        style: TextStyle(fontSize: 12, color: GKColors.textSecondary.withValues(alpha: 0.9)),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        user.name,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: -0.3),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user.email,
                        style: const TextStyle(fontSize: 13, color: GKColors.textSecondary),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'iSync Member ID',
                              style: TextStyle(fontSize: 11, color: GKColors.textSecondary, letterSpacing: 0.6),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    user.isyncMemberId,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      letterSpacing: 1.2,
                                      fontFamily: 'monospace',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                CupertinoButton(
                                  padding: EdgeInsets.zero,
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    Clipboard.setData(ClipboardData(text: user.isyncMemberId));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Member ID copied'),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  },
                                  child: const Icon(CupertinoIcons.doc_on_doc, size: 18, color: GKColors.primary),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(CupertinoIcons.calendar, size: 16, color: GKColors.textSecondary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Member since $joinLabel',
                              style: const TextStyle(fontSize: 13, color: GKColors.textSecondary, fontWeight: FontWeight.w500),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _StatChip(
                        value: '${user.createdRoomsCount}',
                        label: 'Hosted',
                        accent: GKColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatChip(
                        value: '${user.joinedRoomsCount}',
                        label: 'Joined',
                        accent: GKColors.accentGold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: GKColors.error,
                      side: const BorderSide(color: Color(0x44FF453A)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      service.logout();
                      Navigator.of(context).pushAndRemoveUntil(
                        CupertinoPageRoute(builder: (_) => const LoginScreen()),
                        (route) => false,
                      );
                    },
                    child: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CupertinoActivityIndicator(color: GKColors.primary)),
        error: (err, _) => Center(child: Text('Error: $err', style: const TextStyle(color: GKColors.error))),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String value;
  final String label;
  final Color accent;

  const _StatChip({
    required this.value,
    required this.label,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: GKColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GKColors.borderSubtle, width: 0.5),
      ),
      child: Column(
        children: [
          Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: accent)),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 12, color: GKColors.textSecondary)),
        ],
      ),
    );
  }
}