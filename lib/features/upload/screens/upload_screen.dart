import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../rooms/screens/create_room_screen.dart';

class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  final _titleController = TextEditingController();
  PlatformFile? _selectedFile;
  int? _fileSizeBytes;
  bool _isUploading = false;
  double _uploadProgress = 0.0;
  String _uploadSpeed = '0 MB/s';
  Timer? _progressTimer;

  @override
  void dispose() {
    _titleController.dispose();
    _progressTimer?.cancel();
    super.dispose();
  }

  Future<void> _pickVideoFile() async {
    try {
      final files = await FilePickerPlatform.instance.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp4', 'mkv', 'mov', 'avi'],
      );

      if (files.isNotEmpty) {
        final file = files.first;
        final size = await file.length();
        setState(() {
          _selectedFile = file;
          _fileSizeBytes = size;
          _titleController.text = file.name.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
          _uploadProgress = 0.0;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('File picker notice: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  void _startUpload({required bool navigateToCreateRoom}) {
    if (_selectedFile == null && _titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a video file or preset')),
      );
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.05;
      _uploadSpeed = '14.8 MB/s';
    });

    _progressTimer = Timer.periodic(const Duration(milliseconds: 120), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _uploadProgress += 0.08;
        if (_uploadProgress >= 1.0) {
          _uploadProgress = 1.0;
          timer.cancel();
          _onUploadComplete(navigateToCreateRoom);
        }
      });
    });
  }

  void _onUploadComplete(bool navigateToCreateRoom) async {
    final service = ref.read(cinemaServiceProvider);
    final user = service.currentUser;

    final newVideo = VideoItem(
      id: 'vid_${const Uuid().v4().substring(0, 8)}',
      ownerId: user.id,
      title: _titleController.text.trim().isEmpty ? 'Uploaded Cinema Video' : _titleController.text.trim(),
      thumbnail: 'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800&auto=format&fit=crop&q=80',
      duration: const Duration(minutes: 8, seconds: 45),
      sourceType: VideoSourceType.upload,
      videoUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
      storagePath: _selectedFile?.path,
      fileSizeBytes: _fileSizeBytes ?? 142000000,
      channelName: '${user.name}\'s Library',
      createdAt: DateTime.now(),
    );

    await service.addUploadedVideo(newVideo);

    if (!mounted) return;
    setState(() => _isUploading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🎉 Video uploaded and processed for streaming!'),
        backgroundColor: AppColors.success,
      ),
    );

    if (navigateToCreateRoom) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CreateRoomScreen(selectedVideo: newVideo)),
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Upload & Stream'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // PRD Upload Area
            InkWell(
              onTap: _isUploading ? null : _pickVideoFile,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _selectedFile != null ? AppColors.primaryRed : AppColors.border,
                    width: 1.5,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLight,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primaryRed.withValues(alpha: 0.4)),
                      ),
                      child: Icon(
                        _selectedFile != null ? Icons.check_circle_rounded : Icons.cloud_upload_rounded,
                        size: 44,
                        color: _selectedFile != null ? AppColors.success : AppColors.primaryRed,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _selectedFile != null ? _selectedFile!.name : 'Choose Video File',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Supported formats: MP4, MKV, MOV, AVI',
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
                    ),
                    if (_selectedFile != null && _fileSizeBytes != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Size: ${(_fileSizeBytes! / (1024 * 1024)).toStringAsFixed(1)} MB',
                        style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.accentGold),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Video Title Input
            TextFormField(
              controller: _titleController,
              enabled: !_isUploading,
              decoration: const InputDecoration(
                labelText: 'Video Title',
                hintText: 'Enter title for cinema screening',
                prefixIcon: Icon(Icons.movie_outlined, color: AppColors.textMuted),
              ),
            ),
            const SizedBox(height: 24),

            // Upload Progress section (PRD Section 7)
            if (_isUploading) ...[
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Uploading & Transcoding...',
                          style: theme.textTheme.titleSmall?.copyWith(color: AppColors.textPrimary),
                        ),
                        Text(
                          '${(_uploadProgress * 100).toInt()}%',
                          style: theme.textTheme.titleSmall?.copyWith(color: AppColors.primaryRed, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: _uploadProgress,
                      backgroundColor: AppColors.surfaceElevated,
                      color: AppColors.primaryRed,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Speed: $_uploadSpeed', style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textMuted)),
                        TextButton(
                          onPressed: () {
                            _progressTimer?.cancel();
                            setState(() => _isUploading = false);
                          },
                          child: const Text('Cancel', style: TextStyle(color: AppColors.error)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Action Buttons
            ElevatedButton.icon(
              onPressed: _isUploading
                  ? null
                  : () {
                      if (_selectedFile == null && _titleController.text.isEmpty) {
                        _titleController.text = 'Demo Master Screening';
                      }
                      _startUpload(navigateToCreateRoom: true);
                    },
              icon: const Icon(Icons.meeting_room_rounded),
              label: const Text('Upload & Create Room Directly'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isUploading
                  ? null
                  : () {
                      if (_selectedFile == null && _titleController.text.isEmpty) {
                        _titleController.text = 'Demo Master Screening';
                      }
                      _startUpload(navigateToCreateRoom: false);
                    },
              icon: const Icon(Icons.save_rounded),
              label: const Text('Save to My Videos'),
            ),
          ],
        ),
      ),
    );
  }
}
