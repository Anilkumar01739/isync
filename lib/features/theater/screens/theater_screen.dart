import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';

class TheaterScreen extends ConsumerStatefulWidget {
  final String roomId;

  const TheaterScreen({super.key, required this.roomId});

  @override
  ConsumerState<TheaterScreen> createState() => _TheaterScreenState();
}

class _TheaterScreenState extends ConsumerState<TheaterScreen> with SingleTickerProviderStateMixin {
  // Video Controllers
  VideoPlayerController? _videoPlayerController;
  YoutubePlayerController? _youtubePlayerController;

  bool _showControls = true;
  Timer? _controlsTimer;

  // Local simulated playback clock for flawless cross-platform sync
  double _currentPositionSeconds = 0.0;
  double _totalDurationSeconds = 180.0;
  bool _isPlaying = true;
  Timer? _playbackClock;

  // Active floating reactions list
  final List<_FloatingReaction> _reactions = [];

  // Chat sheet controller
  final _chatController = TextEditingController();
  bool _isChatOpen = false;
  bool _isParticipantsOpen = false;

  StreamSubscription<CinemaRoom?>? _roomSubscription;
  StreamSubscription<ReactionItem>? _reactionSubscription;

  @override
  void initState() {
    super.initState();
    _startControlsTimer();
    _initRoomAndPlayer();
  }

  void _startControlsTimer() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _isPlaying) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _startControlsTimer();
  }

  Future<void> _initRoomAndPlayer() async {
    final service = ref.read(cinemaServiceProvider);
    final room = service.getRoom(widget.roomId);
    if (room == null) return;

    _totalDurationSeconds = room.video.duration.inSeconds.toDouble();
    if (_totalDurationSeconds <= 0) _totalDurationSeconds = 300.0;
    _currentPositionSeconds = room.playbackPositionSeconds;
    _isPlaying = room.playbackState == PlaybackStatus.playing;

    // Listen to real-time room sync
    _roomSubscription = service.getRoomStream(widget.roomId).listen((updatedRoom) {
      if (updatedRoom == null) return;
      _onRoomSync(updatedRoom);
    });

    // Listen to live reactions
    _reactionSubscription = service.getRoomReactionStream(widget.roomId).listen((reaction) {
      _addFloatingReaction(reaction.emoji, reaction.userName);
    });

    // Initialize player depending on video type
    if (room.video.sourceType == VideoSourceType.youtube && room.video.youtubeVideoId != null) {
      try {
        _youtubePlayerController = YoutubePlayerController(
          params: const YoutubePlayerParams(
            showControls: true,
            showFullscreenButton: true,
            mute: false,
          ),
        );
        _youtubePlayerController!.loadVideoById(videoId: room.video.youtubeVideoId!);
      } catch (_) {
        // Fallback gracefully
      }
    } else {
      // Uploaded video / Network stream
      final url = room.video.videoUrl ?? 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4';
      try {
        _videoPlayerController = VideoPlayerController.networkUrl(Uri.parse(url));
        await _videoPlayerController!.initialize();
        if (_isPlaying) {
          _videoPlayerController!.play();
        }
      } catch (_) {
        // Safe fallback in environments without hardware decoders
      }
    }

    // Playback sync clock loop
    _playbackClock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_isPlaying) {
        setState(() {
          _currentPositionSeconds += 1.0;
          if (_currentPositionSeconds >= _totalDurationSeconds) {
            _currentPositionSeconds = _totalDurationSeconds;
            _isPlaying = false;
          }
        });
      }
    });

    if (mounted) setState(() {});
  }

  void _onRoomSync(CinemaRoom room) {
    if (!mounted) return;
    final currentUser = ref.read(cinemaServiceProvider).currentUser;
    final isHost = room.hostId == currentUser.id;

    // If we are participant, align with host state
    if (!isHost) {
      final shouldPlay = room.playbackState == PlaybackStatus.playing;
      final drift = (_currentPositionSeconds - room.playbackPositionSeconds).abs();

      if (drift > 2.0) {
        _currentPositionSeconds = room.playbackPositionSeconds;
        _videoPlayerController?.seekTo(Duration(seconds: room.playbackPositionSeconds.toInt()));
        _youtubePlayerController?.seekTo(seconds: room.playbackPositionSeconds);
      }

      if (_isPlaying != shouldPlay) {
        setState(() => _isPlaying = shouldPlay);
        if (shouldPlay) {
          _videoPlayerController?.play();
          _youtubePlayerController?.playVideo();
        } else {
          _videoPlayerController?.pause();
          _youtubePlayerController?.pauseVideo();
        }
      }
    }
  }

  void _addFloatingReaction(String emoji, String userName) {
    if (!mounted) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    setState(() {
      _reactions.add(_FloatingReaction(id: id, emoji: emoji, userName: userName));
    });

    // Remove reaction after 2.5 seconds
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (mounted) {
        setState(() {
          _reactions.removeWhere((r) => r.id == id);
        });
      }
    });
  }

  // --- Host Playback Controls ---
  void _togglePlayPause() {
    final service = ref.read(cinemaServiceProvider);
    final room = service.getRoom(widget.roomId);
    final currentUser = service.currentUser;
    if (room == null) return;

    final isHost = room.hostId == currentUser.id;
    if (!isHost) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Playback is controlled by the Host (Anil)'),
          duration: Duration(seconds: 1),
        ),
      );
      return;
    }

    final newPlayingState = !_isPlaying;
    setState(() => _isPlaying = newPlayingState);

    if (newPlayingState) {
      _videoPlayerController?.play();
      _youtubePlayerController?.playVideo();
    } else {
      _videoPlayerController?.pause();
      _youtubePlayerController?.pauseVideo();
    }

    service.updatePlaybackState(
      roomId: widget.roomId,
      playbackState: newPlayingState ? PlaybackStatus.playing : PlaybackStatus.paused,
      positionSeconds: _currentPositionSeconds,
    );
  }

  void _seekRelative(double offsetSeconds) {
    final service = ref.read(cinemaServiceProvider);
    final room = service.getRoom(widget.roomId);
    final currentUser = service.currentUser;
    if (room == null) return;

    final isHost = room.hostId == currentUser.id;
    if (!isHost) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('🔒 Host controls playback position'), duration: Duration(seconds: 1)),
      );
      return;
    }

    final newPos = (_currentPositionSeconds + offsetSeconds).clamp(0.0, _totalDurationSeconds);
    setState(() => _currentPositionSeconds = newPos);

    _videoPlayerController?.seekTo(Duration(seconds: newPos.toInt()));
    _youtubePlayerController?.seekTo(seconds: newPos);

    service.updatePlaybackState(
      roomId: widget.roomId,
      playbackState: _isPlaying ? PlaybackStatus.playing : PlaybackStatus.paused,
      positionSeconds: newPos,
    );
  }

  void _onSliderSeek(double newPos) {
    final service = ref.read(cinemaServiceProvider);
    final room = service.getRoom(widget.roomId);
    final currentUser = service.currentUser;
    if (room == null) return;

    final isHost = room.hostId == currentUser.id;
    if (!isHost) return;

    setState(() => _currentPositionSeconds = newPos);
    _videoPlayerController?.seekTo(Duration(seconds: newPos.toInt()));
    _youtubePlayerController?.seekTo(seconds: newPos);

    service.updatePlaybackState(
      roomId: widget.roomId,
      playbackState: _isPlaying ? PlaybackStatus.playing : PlaybackStatus.paused,
      positionSeconds: newPos,
    );
  }

  void _sendReaction(String emoji) {
    ref.read(cinemaServiceProvider).sendReaction(widget.roomId, emoji);
  }

  void _sendChat() {
    final text = _chatController.text.trim();
    if (text.isEmpty) return;
    ref.read(cinemaServiceProvider).sendChatMessage(widget.roomId, text);
    _chatController.clear();
  }

  String _formatTime(double totalSeconds) {
    final dur = Duration(seconds: totalSeconds.toInt());
    final hours = dur.inHours;
    final minutes = dur.inMinutes.remainder(60);
    final seconds = dur.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    _playbackClock?.cancel();
    _roomSubscription?.cancel();
    _reactionSubscription?.cancel();
    _videoPlayerController?.dispose();
    _youtubePlayerController?.close();
    _chatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(cinemaServiceProvider).getRoom(widget.roomId);
    final currentUser = ref.watch(cinemaServiceProvider).currentUser;
    final isHost = room?.hostId == currentUser.id;

    if (room == null) {
      return const Scaffold(body: Center(child: Text('Room closed')));
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Cinema Video Viewport
            Center(
              child: GestureDetector(
                onTap: _toggleControls,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Video Player Core
                      if (room.video.sourceType == VideoSourceType.youtube && _youtubePlayerController != null)
                        YoutubePlayer(
                          controller: _youtubePlayerController!,
                        )
                      else if (_videoPlayerController != null && _videoPlayerController!.value.isInitialized)
                        VideoPlayer(_videoPlayerController!)
                      else
                        // Cinematic Backdrop with active stream preview
                        Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.network(
                              room.video.thumbnail,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(color: Colors.black),
                            ),
                            Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Colors.black54, Colors.black87],
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                ),
                              ),
                            ),
                            Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryRed.withValues(alpha: 0.9),
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.primaryRed.withValues(alpha: 0.5),
                                          blurRadius: 20,
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      _isPlaying ? Icons.play_arrow_rounded : Icons.pause_rounded,
                                      size: 40,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    room.video.title,
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                  Text(
                                    'Cinematic Sync Streaming',
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                      // Floating Reactions Overlay (PRD Section 16)
                      ..._reactions.map((rx) => _ReactionBubble(reaction: rx)),
                    ],
                  ),
                ),
              ),
            ),

            // Top Bar Overlay
            AnimatedOpacity(
              opacity: _showControls ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 250),
              child: IgnorePointer(
                ignoring: !_showControls,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.black87, Colors.transparent],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              room.roomName,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Code: ${room.roomId} • ${isHost ? "👑 You are Host" : "👤 Synced to Host (${room.hostName})"}',
                              style: TextStyle(
                                color: isHost ? AppColors.accentGold : AppColors.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Chat Toggle
                      IconButton(
                        icon: Icon(
                          _isChatOpen ? Icons.chat_rounded : Icons.chat_bubble_outline_rounded,
                          color: _isChatOpen ? AppColors.primaryRed : Colors.white,
                        ),
                        onPressed: () {
                          setState(() {
                            _isChatOpen = !_isChatOpen;
                            _isParticipantsOpen = false;
                          });
                        },
                      ),
                      // Audience Toggle
                      IconButton(
                        icon: Stack(
                          children: [
                            const Icon(Icons.people_outline_rounded, color: Colors.white),
                            Positioned(
                              top: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: const BoxDecoration(color: AppColors.primaryRed, shape: BoxShape.circle),
                                child: Text(
                                  '${room.memberCount}',
                                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                        onPressed: () {
                          setState(() {
                            _isParticipantsOpen = !_isParticipantsOpen;
                            _isChatOpen = false;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Bottom Player Controls (PRD Section 13 & 14)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedOpacity(
                opacity: _showControls ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 250),
                child: IgnorePointer(
                  ignoring: !_showControls,
                  child: Container(
                    padding: const EdgeInsets.only(left: 20, right: 20, bottom: 20, top: 12),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.transparent, Colors.black87, Colors.black],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Scrubber Slider
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: AppColors.primaryRed,
                            inactiveTrackColor: Colors.white24,
                            thumbColor: AppColors.primaryRed,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                            trackHeight: 3,
                          ),
                          child: Slider(
                            value: _currentPositionSeconds.clamp(0.0, _totalDurationSeconds),
                            max: _totalDurationSeconds,
                            onChanged: isHost ? _onSliderSeek : null,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _formatTime(_currentPositionSeconds),
                                style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                _formatTime(_totalDurationSeconds),
                                style: const TextStyle(color: Colors.white54, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Playback Buttons: ↶ -10s, Play/Pause, ↷ +10s
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 30),
                              onPressed: () => _seekRelative(-10),
                            ),
                            const SizedBox(width: 24),
                            InkWell(
                              onTap: _togglePlayPause,
                              borderRadius: BorderRadius.circular(30),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: const BoxDecoration(
                                  color: AppColors.primaryRed,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 34,
                                ),
                              ),
                            ),
                            const SizedBox(width: 24),
                            IconButton(
                              icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 30),
                              onPressed: () => _seekRelative(10),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Quick Live Reaction Row (PRD Section 16: ❤️, 😂, 😮, 😭, 🔥, 👍, 👎)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final emoji in ['❤️', '🔥', '😂', '😮', '😭', '👍', '👎'])
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: InkWell(
                                    onTap: () => _sendReaction(emoji),
                                    borderRadius: BorderRadius.circular(20),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceElevated.withValues(alpha: 0.8),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: AppColors.borderSubtle),
                                      ),
                                      child: Text(emoji, style: const TextStyle(fontSize: 18)),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // In-Theater Slide-Up Chat Panel (PRD Section 15)
            if (_isChatOpen)
              Positioned(
                top: 70,
                bottom: 12,
                right: 12,
                width: MediaQuery.of(context).size.width > 500 ? 380 : MediaQuery.of(context).size.width - 24,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderSubtle),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.6),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.chat_bubble_rounded, color: AppColors.primaryRed, size: 18),
                                SizedBox(width: 8),
                                Text('Cinema Chat', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              ],
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => setState(() => _isChatOpen = false),
                            ),
                          ],
                        ),
                      ),
                      // Chat Stream
                      Expanded(
                        child: Consumer(
                          builder: (context, ref, _) {
                            final chatAsync = ref.watch(roomChatProvider(widget.roomId));
                            return chatAsync.when(
                              data: (messages) {
                                if (messages.isEmpty) {
                                  return const Center(child: Text('No messages yet. Chat while watching!'));
                                }
                                return ListView.builder(
                                  padding: const EdgeInsets.all(12),
                                  reverse: true,
                                  itemCount: messages.length,
                                  itemBuilder: (context, index) {
                                    final msg = messages[messages.length - 1 - index];
                                    final isMe = msg.senderId == currentUser.id;
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                      child: Column(
                                        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                        children: [
                                          if (!isMe)
                                            Text(
                                              msg.senderName,
                                              style: const TextStyle(fontSize: 10, color: AppColors.accentGold, fontWeight: FontWeight.bold),
                                            ),
                                          Container(
                                            margin: const EdgeInsets.only(top: 2),
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: isMe ? AppColors.primaryRed : AppColors.surfaceElevated,
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Text(msg.message, style: const TextStyle(fontSize: 13, color: Colors.white)),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              },
                              loading: () => const Center(child: CircularProgressIndicator()),
                              error: (_, _) => const SizedBox.shrink(),
                            );
                          },
                        ),
                      ),
                      // Chat input
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _chatController,
                                onSubmitted: (_) => _sendChat(),
                                decoration: InputDecoration(
                                  hintText: 'Type a message...',
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: _sendChat,
                              style: IconButton.styleFrom(backgroundColor: AppColors.primaryRed),
                              icon: const Icon(Icons.send_rounded, size: 16, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // In-Theater Participants Panel (PRD Section 17)
            if (_isParticipantsOpen)
              Positioned(
                top: 70,
                bottom: 12,
                right: 12,
                width: 320,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderSubtle),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 20),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Viewers in Room', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(() => _isParticipantsOpen = false),
                          ),
                        ],
                      ),
                      Text(
                        room.capacity == RoomCapacity.unlimited
                            ? '${room.memberCount} viewers (Unlimited)'
                            : '${room.memberCount} of ${room.capacity.maxCount} viewers',
                        style: const TextStyle(fontSize: 12, color: AppColors.accentGold),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.separated(
                          itemCount: room.members.length,
                          separatorBuilder: (_, _) => const Divider(color: AppColors.borderSubtle),
                          itemBuilder: (context, index) {
                            final member = room.members[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundImage: NetworkImage(member.photoUrl),
                                onBackgroundImageError: (_, _) {},
                                child: Text(member.name[0]),
                              ),
                              title: Text(member.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                              subtitle: Text(member.isHost ? '👑 Host (Master Control)' : '👤 Guest Viewer', style: const TextStyle(fontSize: 11)),
                            );
                          },
                        ),
                      ),
                      if (isHost)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.error,
                            minimumSize: const Size(double.infinity, 44),
                          ),
                          onPressed: () {
                            ref.read(cinemaServiceProvider).leaveRoom(widget.roomId);
                            Navigator.of(context).pop();
                          },
                          icon: const Icon(Icons.stop_circle_outlined, size: 18),
                          label: const Text('End Cinema Screening'),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FloatingReaction {
  final String id;
  final String emoji;
  final String userName;
  _FloatingReaction({required this.id, required this.emoji, required this.userName});
}

class _ReactionBubble extends StatefulWidget {
  final _FloatingReaction reaction;
  const _ReactionBubble({required this.reaction});

  @override
  State<_ReactionBubble> createState() => _ReactionBubbleState();
}

class _ReactionBubbleState extends State<_ReactionBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
    _slideAnimation = Tween<double>(begin: 0.0, end: -140.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _fadeAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0.6, 1.0, curve: Curves.easeIn)),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Positioned(
          bottom: 70 - _slideAnimation.value,
          right: 30,
          child: Opacity(
            opacity: _fadeAnimation.value,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primaryRed.withValues(alpha: 0.5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.reaction.emoji, style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 6),
                  Text(
                    widget.reaction.userName.split(' ').first,
                    style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
