import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

class CloudStorageResult {
  final bool success;
  final String? downloadUrl;
  final String? storagePath;
  final String? errorMessage;

  const CloudStorageResult({
    required this.success,
    this.downloadUrl,
    this.storagePath,
    this.errorMessage,
  });
}

class CloudStorageService {
  CloudStorageService._internal();
  static final CloudStorageService instance = CloudStorageService._internal();

  FirebaseStorage? get _storage {
    try {
      if (Firebase.apps.isNotEmpty) {
        return FirebaseStorage.instance;
      }
    } catch (e) {
      debugPrint('FirebaseStorage instance error: $e');
    }
    return null;
  }

  /// Ensures user is authenticated (anonymously if needed) for Firebase Storage rules
  Future<void> ensureAuthenticated() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        final auth = FirebaseAuth.instance;
        if (auth.currentUser == null) {
          await auth.signInAnonymously();
          debugPrint('🔐 Signed in anonymously for Cloud Storage access: ${auth.currentUser?.uid}');
        }
      }
    } catch (e) {
      debugPrint('ℹ️ Cloud Storage auth notice: $e');
    }
  }

  /// Automatically resolves Google Drive, Dropbox, or CDN sharing links into direct high-speed streaming links
  static String resolveDirectStreamUrl(String inputUrl) {
    final url = inputUrl.trim();
    if (url.isEmpty) return url;

    // Google Drive: https://drive.google.com/file/d/<id>/view...
    final gDriveMatch = RegExp(r'drive\.google\.com/file/d/([a-zA-Z0-9_-]+)').firstMatch(url);
    if (gDriveMatch != null) {
      final fileId = gDriveMatch.group(1);
      return 'https://drive.google.com/uc?export=download&id=$fileId';
    }

    // Google Drive open?id=<id>
    final gDriveOpenMatch = RegExp(r'drive\.google\.com/open\?id=([a-zA-Z0-9_-]+)').firstMatch(url);
    if (gDriveOpenMatch != null) {
      final fileId = gDriveOpenMatch.group(1);
      return 'https://drive.google.com/uc?export=download&id=$fileId';
    }

    // Dropbox: dl=0 -> raw=1
    if (url.contains('dropbox.com')) {
      if (url.contains('?dl=0')) {
        return url.replaceAll('?dl=0', '?raw=1');
      } else if (url.contains('&dl=0')) {
        return url.replaceAll('&dl=0', '&raw=1');
      } else if (!url.contains('raw=1')) {
        return url.contains('?') ? '$url&raw=1' : '$url?raw=1';
      }
    }

    return url;
  }

  /// Uploads video bytes with optimized edge CDN cache headers and real-time speed/ETA metrics
  Future<CloudStorageResult> uploadVideoBytes({
    required Uint8List bytes,
    required String fileName,
    void Function(double progress, double speedMBps, int etaSeconds)? onProgress,
  }) async {
    try {
      await ensureAuthenticated();

      final storage = _storage;
      if (storage == null) {
        return const CloudStorageResult(
          success: false,
          errorMessage: 'Firebase Storage is not initialized.',
        );
      }

      // Sanitize filename
      final cleanName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final uniquePath = 'cinema_videos/${DateTime.now().millisecondsSinceEpoch}_$cleanName';
      final ref = storage.ref().child(uniquePath);

      // Determine content type
      String contentType = 'video/mp4';
      final lower = cleanName.toLowerCase();
      if (lower.endsWith('.webm')) {
        contentType = 'video/webm';
      } else if (lower.endsWith('.mov')) {
        contentType = 'video/quicktime';
      } else if (lower.endsWith('.mkv')) {
        contentType = 'video/x-matroska';
      } else if (lower.endsWith('.avi')) {
        contentType = 'video/x-msvideo';
      }

      // High-performance metadata: enable long-term CDN caching so all viewers stream at maximum edge speed
      final metadata = SettableMetadata(
        contentType: contentType,
        cacheControl: 'public, max-age=31536000, immutable',
        customMetadata: {
          'uploadedAt': DateTime.now().toIso8601String(),
          'client': 'GK Cinema Fast CDN',
        },
      );

      debugPrint('🚀 Starting Firebase Cloud Storage upload: $uniquePath (${bytes.length} bytes)');
      final uploadTask = ref.putData(bytes, metadata);

      final startTime = DateTime.now();

      // Listen for upload progress and calculate live speed & ETA
      final sub = uploadTask.snapshotEvents.listen((TaskSnapshot snapshot) {
        if (snapshot.totalBytes > 0) {
          final progress = snapshot.bytesTransferred / snapshot.totalBytes;
          final elapsedSeconds = DateTime.now().difference(startTime).inMilliseconds / 1000.0;
          
          double speedMBps = 0.0;
          int etaSeconds = 0;
          if (elapsedSeconds > 0.3 && snapshot.bytesTransferred > 0) {
            final transferredMB = snapshot.bytesTransferred / (1024 * 1024);
            speedMBps = transferredMB / elapsedSeconds;
            final remainingMB = (snapshot.totalBytes - snapshot.bytesTransferred) / (1024 * 1024);
            if (speedMBps > 0) {
              etaSeconds = (remainingMB / speedMBps).round();
            }
          }

          onProgress?.call(progress.clamp(0.0, 1.0), speedMBps, etaSeconds);
        }
      });

      final snapshot = await uploadTask;
      await sub.cancel();

      if (snapshot.state == TaskState.success) {
        final downloadUrl = await ref.getDownloadURL();
        debugPrint('✅ Cloud Storage upload complete! Stream URL: $downloadUrl');
        onProgress?.call(1.0, 0.0, 0);
        return CloudStorageResult(
          success: true,
          downloadUrl: downloadUrl,
          storagePath: uniquePath,
        );
      } else {
        return CloudStorageResult(
          success: false,
          errorMessage: 'Upload task ended with state: ${snapshot.state}',
        );
      }
    } on FirebaseException catch (fe) {
      debugPrint('❌ Firebase Storage Exception: [${fe.code}] ${fe.message}');
      String friendlyMessage = fe.message ?? 'Firebase Storage upload failed';
      if (fe.code == 'unauthorized') {
        friendlyMessage = 'Storage permission denied. Ensure Firebase Storage rules allow authenticated reads/writes.';
      } else if (fe.code == 'canceled') {
        friendlyMessage = 'Upload was canceled.';
      } else if (fe.code == 'quota-exceeded') {
        friendlyMessage = 'Firebase Storage quota exceeded.';
      }
      return CloudStorageResult(
        success: false,
        errorMessage: '[$friendlyMessage]',
      );
    } catch (e) {
      debugPrint('❌ Unexpected Cloud Storage error: $e');
      return CloudStorageResult(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }
}
