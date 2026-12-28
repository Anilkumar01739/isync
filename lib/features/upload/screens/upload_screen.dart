import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../../core/services/media/stream_url_resolver.dart';
import '../../rooms/screens/room_created_screen.dart';

class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  final _titleController = TextEditingController();
  final _urlController = TextEditingController();
  String? _detectedDriveId;
  bool _isGoogleDrive = false;
  bool _isStarting = false;

  @override
  void initState() {
    super.initState();
    _urlController.addListener(_onUrlChanged);
  }

  void _onUrlChanged() {
    final text = _urlController.text.trim();
    final driveId = StreamUrlResolver.extractGoogleDriveId(text);
    final isDrive = StreamUrlResolver.isGoogleDriveUrl(text) || driveId != null;

    setState(() {
      _detectedDriveId = driveId;
      _isGoogleDrive = isDrive;
      if (_titleController.text.trim().isEmpty) {
        if (isDrive) {
          _titleController.text = 'Cinema Screening';
        } else if (text.contains('/')) {
          final lastPart = text.split('/').last.split('?').first;
          if (lastPart.isNotEmpty && lastPart.contains('.')) {
            _titleController.text = lastPart.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _urlController.removeListener(_onUrlChanged);
    _titleController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    HapticFeedback.lightImpact();
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.isNotEmpty) {
      _urlController.text = data.text!.trim();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Link pasted!'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _startCinemaParty() async {
    final rawUrl = _urlController.text.trim();
    if (rawUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please paste a Google Drive link or video URL'),
          backgroundColor: GKColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isStarting = true);
    HapticFeedback.lightImpact();

    try {
      final service = ref.read(cinemaServiceProvider);
      final user = service.currentUser;

      final driveId = StreamUrlResolver.extractGoogleDriveId(rawUrl);
      final isDrive = driveId != null || StreamUrlResolver.isGoogleDriveUrl(rawUrl);

      final ytId = StreamUrlResolver.extractYouTubeId(rawUrl);
      final isYouTube = ytId != null || StreamUrlResolver.isYouTubeUrl(rawUrl);

      final String resolvedUrl;
      final VideoSourceType sourceType;
      final String thumbnail;
      final String title;
      final String? storagePath;

      if (isYouTube && ytId != null) {
        resolvedUrl = 'https://www.youtube.com/watch?v=$ytId';
        sourceType = VideoSourceType.youtube;
        thumbnail = StreamUrlResolver.getYouTubeThumbnail(ytId);
        title = _titleController.text.trim().isNotEmpty
            ? _titleController.text.trim()
            : 'YouTube Watch Party';
        storagePath = ytId;
      } else if (isDrive && driveId != null) {
        resolvedUrl = StreamUrlResolver.getGoogleDriveDirectStreamUrl(driveId);
        sourceType = VideoSourceType.googleDrive;
        thumbnail = 'https://images.unsplash.com/photo-1578632767115-351597cf2477?w=600&auto=format&fit=crop&q=80';
        title = _titleController.text.trim().isNotEmpty
            ? _titleController.text.trim()
            : 'Google Drive Movie';
        storagePath = driveId;
      } else {
        resolvedUrl = StreamUrlResolver.resolvePlayableUrl(rawUrl);
        sourceType = VideoSourceType.stream;
        thumbnail = 'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=600&auto=format&fit=crop&q=80';
        title = _titleController.text.trim().isNotEmpty
            ? _titleController.text.trim()
            : 'Cinema Stream';
        storagePath = null;
      }

      final newVideo = VideoItem(
        id: 'vid_${const Uuid().v4().substring(0, 8)}',
        ownerId: user.id,
        title: title,
        thumbnail: thumbnail,
        duration: const Duration(minutes: 120),
        sourceType: sourceType,
        videoUrl: resolvedUrl,
        storagePath: storagePath,
        fileSizeBytes: 0,
        channelName: user.name.isNotEmpty ? '${user.name}\'s Library' : 'My Cinema Library',
        createdAt: DateTime.now(),
      );

      // Save video to user's library
      await service.addUploadedVideo(newVideo);

      // Create cinema room directly
      final room = await service.createRoom(
        roomName: title.toLowerCase().contains('party') ? title : '$title Watch Party',
        video: newVideo,
        capacity: RoomCapacity.unlimited,
      );

      if (!mounted) return;
      HapticFeedback.heavyImpact();

      // Open room created screen
      Navigator.of(context).pushReplacement(
        CupertinoPageRoute(builder: (_) => RoomCreatedScreen(room: room)),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start party: $e'), backgroundColor: GKColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GKColors.background,
      appBar: AppBar(
        title: const Text('Host Cinema Party'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.chevron_back, color: GKColors.primary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Party / Movie Title
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'PARTY TITLE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: GKColors.textSecondary,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: GKColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: GKColors.borderSubtle, width: 0.8),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: TextField(
                  controller: _titleController,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                  decoration: const InputDecoration(
                    hintText: 'e.g. Inception, Avatar, Marvel Watch Party',
                    hintStyle: TextStyle(color: GKColors.textSecondary, fontSize: 14),
                    prefixIcon: Icon(CupertinoIcons.film, color: GKColors.primary, size: 20),
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // 2. Google Drive Link Input
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'GOOGLE DRIVE VIDEO LINK',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: GKColors.textSecondary,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: GKColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _isGoogleDrive ? const Color(0xFF34A853) : GKColors.borderSubtle,
                    width: _isGoogleDrive ? 1.5 : 0.8,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _isGoogleDrive ? CupertinoIcons.cloud_fill : CupertinoIcons.link,
                          color: _isGoogleDrive ? const Color(0xFF34A853) : GKColors.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _urlController,
                            style: const TextStyle(color: Colors.white, fontSize: 14),
                            decoration: const InputDecoration(
                              hintText: 'Paste Google Drive link (drive.google.com/...)',
                              hintStyle: TextStyle(color: GKColors.textSecondary, fontSize: 13),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: GKColors.primary,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          ),
                          onPressed: _pasteFromClipboard,
                          icon: const Icon(CupertinoIcons.doc_on_clipboard, size: 16),
                          label: const Text('Paste', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                      ],
                    ),

                    if (_isGoogleDrive) ...[
                      const Divider(color: Colors.white12, height: 16),
                      Row(
                        children: [
                          const Icon(CupertinoIcons.checkmark_seal_fill, color: Color(0xFF34A853), size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _detectedDriveId != null
                                  ? 'Google Drive ID: $_detectedDriveId'
                                  : 'Google Drive Video Ready',
                              style: const TextStyle(
                                color: Color(0xFF34A853),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 36),

              // 3. Primary Action Button: Start Cinema Party
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GKColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: _isStarting ? null : _startCinemaParty,
                  icon: _isStarting
                      ? const CupertinoActivityIndicator(color: Colors.white)
                      : const Icon(CupertinoIcons.play_circle_fill, size: 22),
                  label: Text(
                    _isStarting ? 'Starting Screening...' : 'Start Cinema Party',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
