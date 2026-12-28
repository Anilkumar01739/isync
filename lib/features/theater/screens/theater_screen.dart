import 'dart:ui';
import 'dart:async';
import 'dart:math';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/models.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../../core/services/media/video_controller_factory.dart';
import '../../../core/services/media/stream_url_resolver.dart';
import '../../../core/services/media/gdrive_player_widget.dart'
    show updateGDriveSync;
import '../../../core/services/media/gdrive_stream_resolver.dart';
import '../../../core/services/media/youtube_embed_player.dart';
import '../../../core/services/youtube_search_service.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../youtube/screens/youtube_party_screen.dart';
import '../widgets/theater_floating_overlays.dart';
import '../widgets/theater_stage_view.dart';

const _kTheaterReactionEmojis = [
  '❤️',
  '🔥',
  '🍿',
  '😂',
  '🎉',
  '👏',
  '😮',
  '🤯',
  '💀',
  '😭',
  '🤣',
  '⭐',
  '👀',
  '🙌',
  '💯',
  '😍',
  '🤔',
  '😱',
  '🥳',
  '🫡',
  '👎',
  '😴',
];

const _kFunnyComments = [
  'Plot twist incoming! 🍿',
  'Bhai ye scene OP hai!',
  'Ruk jao — samjha nahi!',
  'Volume badhao yaar 🔊',
  'Host thoda lag kar raha 😅',
  'Ek aur baar chalao!',
  'Rona aa gaya 😭',
  'Kya scene hai yaar!',
  'POPCORN refuel time 🍿',
  'Spoiler mat dena!',
  'Best part ab aayega',
  'Meri taraf se 10/10',
];

class TheaterScreen extends ConsumerStatefulWidget {
  final String roomId;

  const TheaterScreen({super.key, required this.roomId});

  @override
  ConsumerState<TheaterScreen> createState() => _TheaterScreenState();
}

class _TheaterScreenState extends ConsumerState<TheaterScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static final ButtonStyle _compactTheaterIconButtonStyle =
      IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        padding: const EdgeInsets.all(8),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      );

  // Video Controllers
  VideoPlayerController? _videoPlayerController;
  YouTubeEmbedController? _youtubeEmbedController;

  bool _showControls = true;
  Timer? _controlsTimer;

  // Local simulated playback clock for flawless cross-platform sync
  double _currentPositionSeconds = 0.0;
  double _totalDurationSeconds = 180.0;
  bool _isPlaying = false;
  Timer? _playbackClock;
  int _hostSyncTick = 0;
  String? _lastAttemptedUrl;
  bool _urlLoadFailed = false;
  bool _isAutoFallbackActive = false;
  bool _isGoogleDrive = false;
  bool _isYouTube = false;
  String? _youTubeVideoId;
  String? _gDriveId;
  String? _gDrivePreviewUrl;
  String? _lastGDriveRemoteSyncToken;

  // Active floating reactions list
  final List<FloatingReaction> _reactions = [];
  final List<FloatingChatMessage> _floatingMessages = [];
  Timer? _botReactionTimer;

  bool _isParticipantsOpen = false;
  bool _isChatOpen = false;
  final _chatController = TextEditingController();
  ChatMessage? _replyingTo;

  StreamSubscription<CinemaRoom?>? _roomSubscription;
  StreamSubscription<ReactionItem>? _reactionSubscription;
  StreamSubscription<List<ChatMessage>>? _chatSubscription;
  int _lastKnownChatCount = 0;

  // Shared Playback Control State (Available to Host & All Participants)
  bool _isUserScrubbing = false;
  double _scrubValue = 0.0;
  DateTime? _lastLocalActionTime;
  DateTime? _lastSeekTime;
  String? _syncToastText;
  Timer? _toastTimer;
  double _lastAppliedRoomPosition = -1;
  DateTime? _lastAppliedRoomUpdatedAt;
  double? _lastHostPublishedPosition;
  bool _isManualLandscape = false;
  PlaybackStatus? _lastRemotePlaybackStatus;
  bool _isExitingScreen = false;
  CinemaRoom? _lastKnownRoom;

  /// Show timeline + transport chrome for any active in-room player.
  bool get _showTransportDeck =>
      (_isYouTube && _youtubeEmbedController != null) ||
      (_isGoogleDrive && _gDriveId != null) ||
      (_videoPlayerController != null &&
          _videoPlayerController!.value.isInitialized);

  bool _isCurrentUserHost() {
    final room = ref.read(cinemaServiceProvider).getRoom(widget.roomId);
    final user = ref.read(cinemaServiceProvider).currentUser;
    return room != null && room.hostId == user.id;
  }

  Future<void> _publishRoomPlayback({
    required PlaybackStatus playbackState,
    required double positionSeconds,
  }) async {
    await ref
        .read(cinemaServiceProvider)
        .updatePlaybackState(
          roomId: widget.roomId,
          playbackState: playbackState,
          positionSeconds: positionSeconds,
        );
  }

  void _toggleLandscape() {
    HapticFeedback.mediumImpact();
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    if (isLandscape || _isManualLandscape) {
      _isManualLandscape = false;
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } else {
      _isManualLandscape = true;
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    setState(() => _showControls = true);
    _startControlsTimer();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startControlsTimer();
    _initRoomAndPlayer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isPlaying && mounted) {
      // Wait briefly for Android WebView/surface to re-attach after switching apps.
      Future.delayed(const Duration(milliseconds: 350), () {
        if (!mounted || !_isPlaying) return;
        if (_isYouTube && _youtubeEmbedController != null) {
          _youtubeEmbedController!.play();
        } else {
          unawaited(_resumePlaybackIfNeeded());
        }
      });
    }
  }

  DateTime _lastControlsToggleTime = DateTime.fromMillisecondsSinceEpoch(0);

  void _startControlsTimer() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 10), () {
      if (mounted &&
          _isPlaying &&
          !_isUserScrubbing &&
          !_isParticipantsOpen &&
          !_isChatOpen &&
          !_showTransportDeck) {
        setState(() => _showControls = false);
      }
    });
  }

  /// Tap shows the top bar and timeline. Tap again hides both.
  double get _chromeOverlayOpacity => _showControls ? 1.0 : 0.0;

  bool get _chromeOverlayIgnorePointers => !_showControls;

  void _onUserActivity() {
    if (!_showControls) {
      setState(() => _showControls = true);
    }
    _startControlsTimer();
  }

  void _toggleControls() {
    final now = DateTime.now();
    if (now.difference(_lastControlsToggleTime).inMilliseconds < 250) {
      return;
    }
    _lastControlsToggleTime = now;
    HapticFeedback.selectionClick();

    if (_isChatOpen || _isParticipantsOpen) {
      setState(() {
        _isChatOpen = false;
        _isParticipantsOpen = false;
        _showControls = true;
      });
      _startControlsTimer();
      return;
    }

    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _startControlsTimer();
    } else {
      _controlsTimer?.cancel();
    }
  }

  void _showFeedbackToast(String text) {
    _toastTimer?.cancel();
    setState(() => _syncToastText = text);
    _toastTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _syncToastText = null);
    });
  }

  String _formatTime(double sec) {
    if (sec.isNaN || sec.isInfinite || sec < 0) return '00:00';
    final totalSec = sec.toInt();
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _togglePlayPause() {
    final nextState = !_isPlaying;
    _lastLocalActionTime = DateTime.now();
    setState(() {
      _isPlaying = nextState;
    });

    if (_isYouTube && _youtubeEmbedController != null) {
      if (nextState) {
        _youtubeEmbedController!.play();
      } else {
        _youtubeEmbedController!.pause();
      }
    } else if (_videoPlayerController != null &&
        _videoPlayerController!.value.isInitialized) {
      if (nextState) {
        _videoPlayerController!.play().catchError((_) {
          _videoPlayerController!.setVolume(0.0);
          return _videoPlayerController!.play();
        });
      } else {
        _videoPlayerController!.pause();
      }
    } else if (_isGoogleDrive && _gDriveId != null) {
      updateGDriveSync(
        driveId: _gDriveId!,
        isPlaying: nextState,
        positionSeconds: _currentPositionSeconds,
      );
    }

    // No popup text for play/pause - clean seamless playback toggle
    _onUserActivity();

    _publishRoomPlayback(
      playbackState: nextState ? PlaybackStatus.playing : PlaybackStatus.paused,
      positionSeconds: _currentPositionSeconds,
    );
  }

  Future<void> _resumePlaybackIfNeeded() async {
    if (!_isPlaying) return;
    final controller = _videoPlayerController;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying || controller.value.isBuffering) return;
    try {
      await controller.play();
    } catch (_) {
      try {
        await controller.setVolume(0.0);
        await controller.play();
      } catch (_) {}
    }
  }

  void _seekRelative(double deltaSeconds) {
    final newPos = (_currentPositionSeconds + deltaSeconds).clamp(
      0.0,
      _totalDurationSeconds,
    );
    _lastSeekTime = DateTime.now();
    _lastLocalActionTime = DateTime.now();
    setState(() {
      _currentPositionSeconds = newPos;
    });

    if (_isYouTube && _youtubeEmbedController != null) {
      _youtubeEmbedController!.seekTo(newPos);
    } else if (_videoPlayerController != null &&
        _videoPlayerController!.value.isInitialized) {
      _videoPlayerController!.seekTo(
        Duration(milliseconds: (newPos * 1000).toInt()),
      );
    } else if (_isGoogleDrive && _gDriveId != null) {
      updateGDriveSync(
        driveId: _gDriveId!,
        isPlaying: _isPlaying,
        positionSeconds: newPos,
      );
    }

    _showFeedbackToast(
      deltaSeconds > 0
          ? '+${deltaSeconds.toInt()}s'
          : '${deltaSeconds.toInt()}s',
    );
    _onUserActivity();

    _publishRoomPlayback(
      playbackState: _isPlaying
          ? PlaybackStatus.playing
          : PlaybackStatus.paused,
      positionSeconds: newPos,
    );
    unawaited(_resumePlaybackIfNeeded());
  }

  void _onScrubSeek(double newPos) {
    final clamped = newPos.clamp(0.0, _totalDurationSeconds);
    _lastSeekTime = DateTime.now();
    _lastLocalActionTime = DateTime.now();
    setState(() {
      _currentPositionSeconds = clamped;
      _isUserScrubbing = false;
    });

    if (_isYouTube && _youtubeEmbedController != null) {
      _youtubeEmbedController!.seekTo(clamped);
    } else if (_videoPlayerController != null &&
        _videoPlayerController!.value.isInitialized) {
      _videoPlayerController!.seekTo(
        Duration(milliseconds: (clamped * 1000).toInt()),
      );
    } else if (_isGoogleDrive && _gDriveId != null) {
      updateGDriveSync(
        driveId: _gDriveId!,
        isPlaying: _isPlaying,
        positionSeconds: clamped,
      );
    }

    _showFeedbackToast('Seeked to ${_formatTime(clamped)}');
    _onUserActivity();

    _publishRoomPlayback(
      playbackState: _isPlaying
          ? PlaybackStatus.playing
          : PlaybackStatus.paused,
      positionSeconds: clamped,
    );
    unawaited(_resumePlaybackIfNeeded());
  }

  Future<void> _initRoomAndPlayer() async {
    final service = ref.read(cinemaServiceProvider);
    var room = service.getRoom(widget.roomId);
    if (room == null) {
      await Future.delayed(const Duration(milliseconds: 500));
      room = service.getRoom(widget.roomId);
    }

    if (room != null) {
      _totalDurationSeconds = room.video.duration.inSeconds.toDouble();
      if (_totalDurationSeconds <= 0) _totalDurationSeconds = 300.0;
      _currentPositionSeconds = room.playbackPositionSeconds;
      _isPlaying = room.playbackState == PlaybackStatus.playing;
      _lastRemotePlaybackStatus = room.playbackState;
      _lastAppliedRoomPosition = room.playbackPositionSeconds;
      if (room.members.length < 2) {
        service.addCloudBotParticipants(widget.roomId, count: 2);
      }
    }

    // Always listen to real-time room sync
    _roomSubscription?.cancel();
    _roomSubscription = service.getRoomStream(widget.roomId).listen((
      updatedRoom,
    ) {
      if (updatedRoom == null) return;
      _onRoomSync(updatedRoom);
    });

    // Listen to live reactions
    _reactionSubscription?.cancel();
    _reactionSubscription = service.getRoomReactionStream(widget.roomId).listen(
      (reaction) {
        _addFloatingReaction(reaction.emoji, reaction.userName);
      },
    );

    // Listen to live chat messages to float them on screen (like emojis)
    _chatSubscription?.cancel();
    final initialChat = service.getRoomChat(widget.roomId);
    _lastKnownChatCount = initialChat.length;
    _chatSubscription = service.getRoomChatStream(widget.roomId).listen((
      messages,
    ) {
      if (!mounted) return;
      if (messages.length > _lastKnownChatCount) {
        final newMsgs = messages.sublist(_lastKnownChatCount);
        for (final m in newMsgs) {
          _addFloatingChatMessage(m);
        }
      }
      _lastKnownChatCount = messages.length;
    });

    // Initialize player if videoUrl is available
    final url = room?.video.videoUrl;
    if (url != null && url.isNotEmpty) {
      await _loadAndPlayUrl(url);
    } else if (room?.video.sourceType == VideoSourceType.youtube) {
      // Room-first YouTube room with no video selected yet: stay silent and show YouTube browser
      if (mounted) {
        setState(() {
          _isYouTube = true;
          _youTubeVideoId = null;
          _urlLoadFailed = false;
          _isAutoFallbackActive = false;
        });
      }
    } else {
      await _loadFallbackOrDemoStream();
    }

    // Playback sync clock loop (high-precision sync)
    _playbackClock = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;

      final now = DateTime.now();
      final inSeekCooldown =
          _lastSeekTime != null &&
          now.difference(_lastSeekTime!).inMilliseconds < 2500;

      if (_videoPlayerController != null &&
          _videoPlayerController!.value.isInitialized) {
        if (_videoPlayerController!.value.isBuffering) {
          // Video is buffering from network, do not advance or drift
          return;
        }
        final posSec =
            _videoPlayerController!.value.position.inMilliseconds / 1000.0;
        final durSec =
            _videoPlayerController!.value.duration.inMilliseconds / 1000.0;
        if (durSec > 0 && (_totalDurationSeconds - durSec).abs() > 1.0) {
          _totalDurationSeconds = durSec;
        }

        if (!_isUserScrubbing && !inSeekCooldown) {
          setState(() {
            _currentPositionSeconds = posSec;
          });
        }
      } else if (!_isYouTube &&
          _isPlaying &&
          !_isUserScrubbing &&
          !inSeekCooldown) {
        // Fallback clock only for sources without native/YouTube player
        setState(() {
          _currentPositionSeconds += 0.5;
          if (_currentPositionSeconds >= _totalDurationSeconds) {
            _currentPositionSeconds = _totalDurationSeconds;
            _isPlaying = false;
          }
        });
      }

      // Host publishes position only when it meaningfully moves (reduces guest seek jitter).
      if (_isCurrentUserHost() &&
          _isPlaying &&
          !_isUserScrubbing &&
          !inSeekCooldown) {
        _hostSyncTick++;
        if (_hostSyncTick % 4 == 0) {
          final published = _currentPositionSeconds;
          final last = _lastHostPublishedPosition;
          if (last == null || (published - last).abs() > 1.0) {
            _lastHostPublishedPosition = published;
            unawaited(
              _publishRoomPlayback(
                playbackState: _isPlaying
                    ? PlaybackStatus.playing
                    : PlaybackStatus.paused,
                positionSeconds: published,
              ),
            );
          }
        }
      }
    });

    // Cloud bot live reaction loop
    _botReactionTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!mounted || !_isPlaying) return;
      final currentRoom = ref
          .read(cinemaServiceProvider)
          .getRoom(widget.roomId);
      if (currentRoom == null) return;
      final botMembers = currentRoom.members
          .where((m) => m.userId.startsWith('bot_'))
          .toList();
      if (botMembers.isNotEmpty) {
        final bot = botMembers[Random().nextInt(botMembers.length)];
        const emojis = ['🔥', '🍿', '❤️', '👏', '😮', '🎉'];
        final emoji = emojis[Random().nextInt(emojis.length)];
        _addFloatingReaction(emoji, bot.name.split(' ').first);
      }
    });

    if (mounted) setState(() {});
  }

  Future<void> _loadAndPlayUrl(String url, {bool forceReset = false}) async {
    final effectiveUrl = url.trim();
    _lastAttemptedUrl = effectiveUrl;
    _urlLoadFailed = false;

    if (forceReset) {
      _currentPositionSeconds = 0.0;
      _totalDurationSeconds = 180.0;
      _isPlaying = true;
    }

    final service = ref.read(cinemaServiceProvider);
    final room = service.getRoom(widget.roomId);
    var driveId = StreamUrlResolver.extractGoogleDriveId(effectiveUrl);
    if ((driveId == null || driveId.isEmpty) &&
        room?.video.sourceType == VideoSourceType.googleDrive &&
        room?.video.storagePath != null &&
        room!.video.storagePath!.isNotEmpty) {
      driveId = room.video.storagePath;
    }
    final isDrive =
        driveId != null ||
        room?.video.sourceType == VideoSourceType.googleDrive ||
        StreamUrlResolver.isGoogleDriveUrl(effectiveUrl);

    final extractedYtId = StreamUrlResolver.extractYouTubeId(effectiveUrl);
    final ytId =
        extractedYtId ??
        (effectiveUrl.isEmpty &&
                room?.video.sourceType == VideoSourceType.youtube
            ? room?.video.storagePath
            : null);
    final isYouTube =
        ytId != null || StreamUrlResolver.isYouTubeUrl(effectiveUrl);

    // Room-first YouTube room with no video selected yet: show embedded YouTube browser
    if (room?.video.sourceType == VideoSourceType.youtube &&
        (ytId == null || ytId.isEmpty) &&
        effectiveUrl.isEmpty) {
      await _videoPlayerController?.dispose();
      _videoPlayerController = null;
      _youtubeEmbedController?.dispose();
      _youtubeEmbedController = null;
      if (mounted) {
        setState(() {
          _isYouTube = true;
          _youTubeVideoId = null;
          _urlLoadFailed = false;
          _isAutoFallbackActive = false;
        });
      }
      return;
    }

    if (isYouTube && ytId != null) {
      if (_isYouTube &&
          _youTubeVideoId == ytId &&
          _youtubeEmbedController != null &&
          !forceReset) {
        return;
      }

      final startAt = forceReset
          ? 0.0
          : (_currentPositionSeconds > 0 ? _currentPositionSeconds : 0.0);
      final shouldPlay = _isPlaying;
      await _videoPlayerController?.dispose();
      _videoPlayerController = null;
      _youtubeEmbedController?.dispose();
      _youtubeEmbedController = null;

      final embedController = YouTubeEmbedController(
        videoId: ytId,
        initialSeconds: startAt,
        autoPlay: shouldPlay,
        onReady: (dur) {
          if (!mounted) return;
          setState(() {
            if (dur > 0) _totalDurationSeconds = dur;
            _urlLoadFailed = false;
          });
        },
        onStateChanged: (playing) {
          if (!mounted) return;
          if (!playing &&
              _currentPositionSeconds >= _totalDurationSeconds - 1.0 &&
              _totalDurationSeconds > 5) {
            setState(() => _isPlaying = false);
          }
        },
        onProgress: (pos, dur) {
          if (!mounted || _isUserScrubbing) return;
          final seekCooldown =
              _lastSeekTime != null &&
              DateTime.now().difference(_lastSeekTime!).inMilliseconds < 2500;
          if (seekCooldown) return;
          final posChanged = (pos - _currentPositionSeconds).abs() >= 0.75;
          final durChanged =
              dur > 0 && (dur - _totalDurationSeconds).abs() > 1.0;
          if (!posChanged && !durChanged) return;
          setState(() {
            if (pos >= 0) _currentPositionSeconds = pos;
            if (dur > 0) _totalDurationSeconds = dur;
          });
        },
        onError: (code) {
          debugPrint('YouTube embed error code: $code');
          if (!mounted) return;
          setState(() => _urlLoadFailed = true);
        },
      );

      if (mounted) {
        setState(() {
          _isYouTube = true;
          _youTubeVideoId = ytId;
          _youtubeEmbedController = embedController;
          _isGoogleDrive = false;
          _gDriveId = null;
          _gDrivePreviewUrl = null;
          _urlLoadFailed = false;
          _isAutoFallbackActive = false;
        });
      }
      return;
    }

    final currentUser = service.currentUser;
    final isHost = room?.hostId == currentUser.id;

    if (effectiveUrl.startsWith('blob:') && !isHost) {
      debugPrint(
        'Local host blob URL cannot be loaded directly on remote client',
      );
      _urlLoadFailed = true;
      if (!_isAutoFallbackActive) {
        await _loadFallbackOrDemoStream();
      }
      if (mounted) setState(() {});
      return;
    }

    // Google Drive: Resolve actual stream URL then use native VideoPlayerController
    if (isDrive && driveId != null) {
      final driveFileId = driveId;
      await _videoPlayerController?.dispose();
      _videoPlayerController = null;
      _youtubeEmbedController?.dispose();
      _youtubeEmbedController = null;

      setState(() {
        _isYouTube = false;
        _youTubeVideoId = null;
      });

      bool nativeLoaded = false;

      // Step 1: Try resolving the actual video stream URL (follows Google redirects)
      try {
        final resolved = await GoogleDriveStreamResolver.resolve(
          driveFileId,
        ).timeout(const Duration(seconds: 18));
        if (resolved != null) {
          debugPrint('Google Drive resolved URL: ${resolved.streamUrl}');
          final controller = buildVideoPlayerController(
            resolved.streamUrl,
            httpHeaders: resolved.headers,
          );
          _videoPlayerController = controller;
          controller.addListener(() {
            if (mounted) setState(() {});
          });

          await controller.initialize().timeout(const Duration(seconds: 20));
          controller.setLooping(false);

          if (controller.value.duration.inSeconds > 0) {
            _totalDurationSeconds = controller.value.duration.inSeconds
                .toDouble();
          }
          if (!isHost && _currentPositionSeconds > 2.0) {
            await controller.seekTo(
              Duration(seconds: _currentPositionSeconds.toInt()),
            );
          }
          if (_isPlaying) {
            try {
              await controller.play();
            } catch (_) {
              try {
                await controller.setVolume(0.0);
                await controller.play();
              } catch (_) {}
            }
          }

          nativeLoaded = true;
          setState(() {
            _isGoogleDrive = true;
            _gDriveId = driveId;
            _gDrivePreviewUrl =
                null; // Native player active — no WebView needed
            _urlLoadFailed = false;
            _isAutoFallbackActive = false;
          });
          debugPrint('Google Drive native player loaded via resolved URL');
        }
      } catch (e) {
        debugPrint('Google Drive stream resolver failed: $e');
        await _videoPlayerController?.dispose();
        _videoPlayerController = null;
      }

      // Step 2: If resolver failed, try raw direct URLs (some shared files work without redirect)
      if (!nativeLoaded) {
        final driveUrls = [
          StreamUrlResolver.getGoogleDriveDirectStreamUrl(driveFileId),
          StreamUrlResolver.getGoogleDriveUcStreamUrl(driveFileId),
        ];
        final driveHeaders = {
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        };

        for (final streamUrl in driveUrls) {
          try {
            final controller = buildVideoPlayerController(
              streamUrl,
              httpHeaders: driveHeaders,
            );
            _videoPlayerController = controller;
            controller.addListener(() {
              if (mounted) setState(() {});
            });

            await controller.initialize().timeout(const Duration(seconds: 15));
            controller.setLooping(false);

            if (controller.value.duration.inSeconds > 0) {
              _totalDurationSeconds = controller.value.duration.inSeconds
                  .toDouble();
            }
            if (!isHost && _currentPositionSeconds > 2.0) {
              await controller.seekTo(
                Duration(seconds: _currentPositionSeconds.toInt()),
              );
            }
            if (_isPlaying) {
              try {
                await controller.play();
              } catch (_) {
                try {
                  await controller.setVolume(0.0);
                  await controller.play();
                } catch (_) {}
              }
            }

            nativeLoaded = true;
            setState(() {
              _isGoogleDrive = true;
              _gDriveId = driveId;
              _gDrivePreviewUrl = null;
              _urlLoadFailed = false;
              _isAutoFallbackActive = false;
            });
            debugPrint(
              'Google Drive native player loaded via direct URL: $streamUrl',
            );
            break;
          } catch (e) {
            debugPrint(
              'Google Drive native playback failed for $streamUrl: $e',
            );
            await _videoPlayerController?.dispose();
            _videoPlayerController = null;
          }
        }
      }

      // Step 3: Fallback to WebView preview embed (limited sync but always works)
      if (!nativeLoaded) {
        debugPrint(
          'All Google Drive native attempts failed, falling back to WebView preview',
        );
        setState(() {
          _isGoogleDrive = true;
          _gDriveId = driveId;
          _gDrivePreviewUrl = StreamUrlResolver.getGoogleDrivePreviewUrl(
            driveFileId,
          );
          _urlLoadFailed = false;
          _isAutoFallbackActive = false;
        });
      }
      return;
    }

    // Direct playback candidates (enables native HTML5 player with 100% room sync)
    final List<String> urlsToTry = [];
    if (effectiveUrl.isNotEmpty) {
      urlsToTry.add(StreamUrlResolver.resolvePlayableUrl(effectiveUrl));
    }

    bool loadedSuccessfully = false;

    for (final testUrl in urlsToTry) {
      try {
        await _videoPlayerController?.dispose();
        _videoPlayerController = null;

        final controller = buildVideoPlayerController(testUrl);
        _videoPlayerController = controller;
        controller.addListener(() {
          if (mounted) setState(() {});
        });

        await controller.initialize().timeout(const Duration(seconds: 12));
        controller.setLooping(false);

        _isGoogleDrive = false;
        _gDriveId = null;
        _gDrivePreviewUrl = null;
        _urlLoadFailed = false;
        _isAutoFallbackActive = false;

        if (controller.value.duration.inSeconds > 0) {
          _totalDurationSeconds = controller.value.duration.inSeconds
              .toDouble();
        }
        if (!isHost && _currentPositionSeconds > 2.0) {
          await controller.seekTo(
            Duration(seconds: _currentPositionSeconds.toInt()),
          );
        }
        if (_isPlaying) {
          try {
            await controller.play();
          } catch (_) {
            try {
              await controller.setVolume(0.0);
              await controller.play();
            } catch (_) {}
          }
        }
        loadedSuccessfully = true;
        if (mounted) setState(() {});
        break;
      } catch (e) {
        debugPrint('Direct video playback error for $testUrl: $e');
      }
    }

    if (loadedSuccessfully) return;

    // Fallback: If direct streaming fails and it's a Google Drive link, activate preview embed
    if (isDrive && driveId != null) {
      final driveFileId = driveId;
      await _videoPlayerController?.dispose();
      _videoPlayerController = null;
      setState(() {
        _isGoogleDrive = true;
        _gDriveId = driveFileId;
        _gDrivePreviewUrl = StreamUrlResolver.getGoogleDrivePreviewUrl(
          driveFileId,
        );
        _urlLoadFailed = false;
        _isAutoFallbackActive = false;
      });
      return;
    }

    _urlLoadFailed = true;
    if (mounted) setState(() {});
  }

  Future<void> _loadFallbackOrDemoStream() async {
    _isAutoFallbackActive = true;
    const demoStreamUrl = 'https://vjs.zencdn.net/v/oceans.mp4';
    try {
      await _videoPlayerController?.dispose();
      _videoPlayerController = null;
      final controller = buildVideoPlayerController(demoStreamUrl);
      _videoPlayerController = controller;
      await controller.initialize().timeout(const Duration(seconds: 12));
      controller.setLooping(false);
      if (controller.value.duration.inSeconds > 0) {
        _totalDurationSeconds = controller.value.duration.inSeconds.toDouble();
      }
      if (_currentPositionSeconds > 0) {
        await controller.seekTo(
          Duration(seconds: _currentPositionSeconds.toInt()),
        );
      }
      if (_isPlaying) {
        try {
          await controller.play();
        } catch (_) {
          try {
            await controller.setVolume(0.0);
            await controller.play();
          } catch (_) {}
        }
      }
      _urlLoadFailed = false;
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Fallback demo stream error: $e');
    }
  }

  void _onRoomSync(CinemaRoom room) {
    if (!mounted) return;

    if (room.status == RoomStatus.ended) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This live screening has ended.'),
          backgroundColor: GKColors.surfaceElevated,
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
      return;
    }

    // Check if room video URL was added or updated
    final rawUrl = room.video.videoUrl;
    final incomingUrl = rawUrl;
    if (incomingUrl != null &&
        incomingUrl.isNotEmpty &&
        (incomingUrl != _lastAttemptedUrl || _urlLoadFailed)) {
      _urlLoadFailed = false;
      _loadAndPlayUrl(incomingUrl, forceReset: true);
    }

    final currentUser = ref.read(cinemaServiceProvider).currentUser;
    final isHost = room.hostId == currentUser.id;

    if (_lastLocalActionTime != null &&
        DateTime.now().difference(_lastLocalActionTime!).inMilliseconds <
            2500) {
      return;
    }

    final shouldPlay = room.playbackState == PlaybackStatus.playing;
    final roomPosition = room.playbackPositionSeconds;

    // Ignore truly out-of-order / older snapshots using room.updatedAt
    if (!isHost &&
        _lastAppliedRoomUpdatedAt != null &&
        room.updatedAt.isBefore(_lastAppliedRoomUpdatedAt!)) {
      return;
    }
    if (!isHost) {
      _lastAppliedRoomUpdatedAt = room.updatedAt;
    }

    final hostJumped =
        _lastAppliedRoomPosition >= 0 &&
        (roomPosition - _lastAppliedRoomPosition).abs() >= 3.0;

    final playbackStateChanged =
        _lastRemotePlaybackStatus != room.playbackState;
    if (playbackStateChanged) {
      _lastRemotePlaybackStatus = room.playbackState;
    }

    if (playbackStateChanged && _isPlaying != shouldPlay) {
      setState(() => _isPlaying = shouldPlay);
    }

    // 0. YouTube Embed Player Sync
    if (_isYouTube && _youtubeEmbedController != null) {
      if (playbackStateChanged) {
        if (shouldPlay) {
          _youtubeEmbedController!.play();
        } else {
          _youtubeEmbedController!.pause();
        }
      }
      // Only guests follow host's roomPosition; host never seeks itself from its own echo.
      if (!isHost && !_isUserScrubbing && roomPosition >= 0) {
        final seekCooldown =
            _lastSeekTime != null &&
            DateTime.now().difference(_lastSeekTime!).inMilliseconds < 2500;
        final drift = (_currentPositionSeconds - roomPosition).abs();
        if (hostJumped || (!seekCooldown && drift > 2.5)) {
          _lastSeekTime = DateTime.now();
          _lastAppliedRoomPosition = roomPosition;
          _currentPositionSeconds = roomPosition;
          _youtubeEmbedController!.seekTo(roomPosition);
          if (mounted) setState(() {});
        } else {
          _lastAppliedRoomPosition = roomPosition;
        }
      } else {
        _lastAppliedRoomPosition = roomPosition;
      }
    }

    // A. Native Video Player Sync
    if (_videoPlayerController != null &&
        _videoPlayerController!.value.isInitialized) {
      if (playbackStateChanged) {
        if (shouldPlay && !_videoPlayerController!.value.isPlaying) {
          _videoPlayerController!.play().catchError((_) {
            _videoPlayerController!.setVolume(0.0);
            return _videoPlayerController!.play();
          });
        } else if (!shouldPlay && _videoPlayerController!.value.isPlaying) {
          _videoPlayerController!.pause();
        }
      }

      if (!isHost && !_isUserScrubbing && roomPosition >= 0) {
        final seekCooldown =
            _lastSeekTime != null &&
            DateTime.now().difference(_lastSeekTime!).inMilliseconds < 2500;
        final pos =
            _videoPlayerController!.value.position.inMilliseconds / 1000.0;
        final drift = (pos - roomPosition).abs();
        if (hostJumped || (!seekCooldown && drift > 2.5)) {
          _lastSeekTime = DateTime.now();
          _lastAppliedRoomPosition = roomPosition;
          _currentPositionSeconds = roomPosition;
          _videoPlayerController!.seekTo(
            Duration(milliseconds: (roomPosition * 1000).toInt()),
          );
          if (shouldPlay) unawaited(_resumePlaybackIfNeeded());
          if (mounted) setState(() {});
        } else {
          _lastAppliedRoomPosition = roomPosition;
        }
      } else {
        _lastAppliedRoomPosition = roomPosition;
      }
    }

    // B. Google Drive embed / WebView fallback (native player unavailable)
    if (_isGoogleDrive &&
        _gDriveId != null &&
        _gDrivePreviewUrl != null &&
        _videoPlayerController == null) {
      if (!isHost) {
        final posJump =
            _lastAppliedRoomPosition >= 0 &&
            (roomPosition - _lastAppliedRoomPosition).abs() > 5.0;
        final playChanged = playbackStateChanged;
        if (playChanged || posJump) {
          final remoteToken =
              '${shouldPlay ? 1 : 0}|${roomPosition.toStringAsFixed(1)}';
          if (_lastGDriveRemoteSyncToken != remoteToken) {
            _lastGDriveRemoteSyncToken = remoteToken;
            _currentPositionSeconds = roomPosition;
            _lastAppliedRoomPosition = roomPosition;
            updateGDriveSync(
              driveId: _gDriveId!,
              isPlaying: shouldPlay,
              positionSeconds: roomPosition,
            );
            if (mounted) setState(() {});
          }
        }
      }
    }
  }

  void _addFloatingReaction(String emoji, String userName) {
    if (!mounted) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    setState(() {
      _reactions.add(
        FloatingReaction(id: id, emoji: emoji, userName: userName),
      );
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

  void _addFloatingChatMessage(ChatMessage msg) {
    if (!mounted) return;
    final currentUser = ref.read(cinemaServiceProvider).currentUser;
    final isMe = msg.senderId == currentUser.id;
    final id = 'flt_msg_${DateTime.now().microsecondsSinceEpoch}';

    setState(() {
      if (_floatingMessages.length >= 3) {
        _floatingMessages.removeAt(0);
      }
      _floatingMessages.add(
        FloatingChatMessage(
          id: id,
          senderName: msg.senderName,
          message: msg.message,
          isMe: isMe,
          timestamp: DateTime.now(),
        ),
      );
    });

    // Remove floating message after 4.5 seconds
    Future.delayed(const Duration(milliseconds: 4500), () {
      if (mounted) {
        setState(() {
          _floatingMessages.removeWhere((m) => m.id == id);
        });
      }
    });
  }

  void _confirmDeleteScreening() {
    HapticFeedback.lightImpact();
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Delete Live Screening?'),
        content: const Text(
          'Are you sure you want to end and delete this screening room? All viewers on all devices will be disconnected.',
        ),
        actions: [
          CupertinoDialogAction(
            child: const Text('Cancel'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () async {
              Navigator.of(ctx).pop();
              if (!mounted) return;
              HapticFeedback.heavyImpact();
              setState(() => _isExitingScreen = true);
              _roomSubscription?.cancel();
              _playbackClock?.cancel();
              try {
                await ref.read(cinemaServiceProvider).deleteRoom(widget.roomId);
              } catch (_) {}
              if (mounted) Navigator.of(context).pop();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _openYouTubePicker() async {
    HapticFeedback.lightImpact();
    final selected = await Navigator.of(context).push<YouTubeVideoItem>(
      CupertinoPageRoute(
        builder: (_) => const YouTubePartyScreen(isPicker: true),
      ),
    );
    if (selected == null || !mounted) return;
    await _playSelectedYouTubeVideo(selected);
  }

  Future<void> _playSelectedYouTubeVideo(YouTubeVideoItem selected) async {
    setState(() {
      _currentPositionSeconds = 0.0;
      _totalDurationSeconds = selected.duration.inSeconds > 0
          ? selected.duration.inSeconds.toDouble()
          : 180.0;
      _isPlaying = true;
    });

    final currentRoom = ref.read(cinemaServiceProvider).getRoom(widget.roomId);
    if (currentRoom != null) {
      final updatedVideo = currentRoom.video.copyWith(
        title: selected.title,
        thumbnail: selected.thumbnailUrl,
        duration: selected.duration > Duration.zero
            ? selected.duration
            : currentRoom.video.duration,
        videoUrl: selected.watchUrl,
        sourceType: VideoSourceType.youtube,
        storagePath: selected.id,
        channelName: selected.channelName.isNotEmpty
            ? selected.channelName
            : 'YouTube Cinema',
      );
      await ref
          .read(cinemaServiceProvider)
          .updateRoomVideo(roomId: widget.roomId, video: updatedVideo);
      await _publishRoomPlayback(
        playbackState: PlaybackStatus.playing,
        positionSeconds: 0.0,
      );
    }

    _showFeedbackToast('Playing: ${selected.title}');
    await _loadAndPlayUrl(selected.watchUrl, forceReset: true);
  }

  void _sendReaction(String emoji) {
    ref.read(cinemaServiceProvider).sendReaction(widget.roomId, emoji);
  }

  void _sendFunnyComment(String text) {
    ref.read(cinemaServiceProvider).sendChatMessage(widget.roomId, text);
  }

  void _sendChat() {
    final text = _chatController.text.trim();
    if (text.isEmpty) return;
    final reply = _replyingTo;
    ref
        .read(cinemaServiceProvider)
        .sendChatMessage(
          widget.roomId,
          text,
          replyToMessageId: reply?.id,
          replyToSenderName: reply?.senderName,
          replyToText: reply?.message,
        );
    _chatController.clear();
    setState(() => _replyingTo = null);
  }

  void _startReply(ChatMessage msg) {
    HapticFeedback.selectionClick();
    setState(() => _replyingTo = msg);
  }

  void _toggleChatPanel() {
    setState(() {
      _isChatOpen = !_isChatOpen;
      if (_isChatOpen) _isParticipantsOpen = false;
    });
    _onUserActivity();
  }

  void _showLiveReactSheet() {
    HapticFeedback.selectionClick();
    _onUserActivity();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.48,
          minChildSize: 0.38,
          maxChildSize: 0.78,
          expand: false,
          builder: (_, scrollController) {
            return ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.88),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: Colors.white38,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      const Row(
                        children: [
                          Text('🎭', style: TextStyle(fontSize: 22)),
                          SizedBox(width: 10),
                          Text(
                            'React Live',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Emojis room par dikhenge • funny comments screen par float karenge',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Emojis',
                        style: TextStyle(
                          color: GKColors.accent,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final emoji in _kTheaterReactionEmojis)
                            Material(
                              color: Colors.white.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  _sendReaction(emoji);
                                  Navigator.of(sheetContext).pop();
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Text(
                                    emoji,
                                    style: const TextStyle(fontSize: 26),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      const Row(
                        children: [
                          Icon(
                            CupertinoIcons.text_bubble_fill,
                            color: GKColors.primary,
                            size: 16,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Funny comments',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ..._kFunnyComments.map(
                        (line) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: GKColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                _sendFunnyComment(line);
                                Navigator.of(sheetContext).pop();
                              },
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: GKColors.primary.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  line,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildChatMenuPill() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _toggleChatPanel,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _isChatOpen
                ? GKColors.primary
                : Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isChatOpen ? GKColors.primary : Colors.white24,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _isChatOpen
                    ? CupertinoIcons.chat_bubble_2_fill
                    : CupertinoIcons.chat_bubble_2,
                color: _isChatOpen ? Colors.black : Colors.white,
                size: 16,
              ),
              const SizedBox(width: 4),
              Text(
                'Chat',
                style: TextStyle(
                  color: _isChatOpen ? Colors.black : Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPortraitTransportDeck(BuildContext context, bool isHost) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(12, 28, 12, 8 + bottom),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withValues(alpha: 0.95),
            Colors.black.withValues(alpha: 0.72),
            Colors.transparent,
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_showTransportDeck)
            Row(
              children: [
                Text(
                  _formatTime(
                    _isUserScrubbing ? _scrubValue : _currentPositionSeconds,
                  ),
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: GKColors.primary,
                      inactiveTrackColor: Colors.white24,
                      thumbColor: GKColors.primary,
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      overlayShape: SliderComponentShape.noOverlay,
                    ),
                    child: Slider(
                      value:
                          (_isUserScrubbing
                                  ? _scrubValue
                                  : _currentPositionSeconds)
                              .clamp(
                                0.0,
                                _totalDurationSeconds > 0
                                    ? _totalDurationSeconds
                                    : 1.0,
                              ),
                      min: 0.0,
                      max: _totalDurationSeconds > 0
                          ? _totalDurationSeconds
                          : 1.0,
                      onChanged: (val) {
                        setState(() {
                          _isUserScrubbing = true;
                          _scrubValue = val;
                        });
                      },
                      onChangeEnd: _onScrubSeek,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _formatTime(_totalDurationSeconds),
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _isYouTube
                        ? 'YouTube'
                        : (_isGoogleDrive ? 'Drive' : 'Synced'),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_showTransportDeck) ...[
                  IconButton(
                    style: _compactTheaterIconButtonStyle,
                    icon: const Icon(
                      CupertinoIcons.gobackward_10,
                      color: Colors.white,
                      size: 20,
                    ),
                    onPressed: () => _seekRelative(-10),
                  ),
                  IconButton(
                    style: _compactTheaterIconButtonStyle,
                    icon: Icon(
                      _isPlaying
                          ? CupertinoIcons.pause_fill
                          : CupertinoIcons.play_fill,
                      color: Colors.white,
                      size: 24,
                    ),
                    onPressed: _togglePlayPause,
                  ),
                  IconButton(
                    style: _compactTheaterIconButtonStyle,
                    icon: const Icon(
                      CupertinoIcons.goforward_10,
                      color: Colors.white,
                      size: 20,
                    ),
                    onPressed: () => _seekRelative(10),
                  ),
                ],
                IconButton(
                  style: _compactTheaterIconButtonStyle,
                  tooltip: 'Landscape',
                  icon: const Icon(
                    CupertinoIcons.fullscreen,
                    color: Colors.white,
                    size: 22,
                  ),
                  onPressed: _toggleLandscape,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReactMenuPill({bool compact = false}) {
    final radius = compact ? 14.0 : 20.0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _showLiveReactSheet,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 10,
            vertical: compact ? 6 : 6,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: compact ? 0.12 : 0.15),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white24, width: 1.2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('🎭', style: TextStyle(fontSize: compact ? 15 : 16)),
              SizedBox(width: compact ? 4 : 4),
              Text(
                'React',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: compact ? 11 : 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _controlsTimer?.cancel();
    _playbackClock?.cancel();
    _botReactionTimer?.cancel();
    _toastTimer?.cancel();
    _roomSubscription?.cancel();
    _reactionSubscription?.cancel();
    _chatSubscription?.cancel();
    _youtubeEmbedController?.dispose();
    _videoPlayerController?.dispose();
    _chatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fetchedRoom = ref.watch(cinemaServiceProvider).getRoom(widget.roomId);
    if (fetchedRoom != null) {
      _lastKnownRoom = fetchedRoom;
    }
    final room = fetchedRoom ?? _lastKnownRoom;
    final currentUser = ref.watch(cinemaServiceProvider).currentUser;
    final isHost = room?.hostId == currentUser.id;

    if (_isExitingScreen) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CupertinoActivityIndicator(color: GKColors.primary),
        ),
      );
    }

    if (room == null) {
      // Never auto-pop on transient null snapshots while syncing; just wait with a loader.
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CupertinoActivityIndicator(color: GKColors.primary),
        ),
      );
    }

    // Room-first YouTube Watch Together: show full YouTube inside the room until a video is picked
    final hasNoYouTubeVideo =
        room.video.sourceType == VideoSourceType.youtube &&
        (room.video.videoUrl == null || room.video.videoUrl!.trim().isEmpty) &&
        (room.video.storagePath == null ||
            room.video.storagePath!.trim().isEmpty) &&
        _youtubeEmbedController == null;
    if (hasNoYouTubeVideo) {
      return YouTubePartyScreen(
        isPicker: true,
        inviteLink: room.inviteLink,
        onBack: () => Navigator.of(context).maybePop(),
        onVideoSelected: _playSelectedYouTubeVideo,
      );
    }

    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return PopScope(
      canPop: !isLandscape,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isLandscape) {
          _toggleLandscape();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          top: !isLandscape,
          bottom: false,
          left: isLandscape,
          right: isLandscape,
          child: SizedBox.expand(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: TheaterStageView(
                    isLandscape: isLandscape,
                    showTransportDeck: _showTransportDeck,
                    chromeOverlayOpacity: _chromeOverlayOpacity,
                    chromeOverlayIgnoresPointers: _chromeOverlayIgnorePointers,
                    onToggleControls: _toggleControls,
                    isPlaying: _isPlaying,
                    videoController: _videoPlayerController,
                    youtubeController: _youtubeEmbedController,
                    isGoogleDrive: _isGoogleDrive,
                    gDriveId: _gDriveId,
                    gDrivePreviewUrl: _gDrivePreviewUrl,
                    positionSeconds: _currentPositionSeconds,
                    showControls: _showControls,
                    syncToastText: _syncToastText,
                    floatingMessages: _floatingMessages,
                    reactions: _reactions,
                    onSeekBack10: () => _seekRelative(-10),
                    onSeekForward10: () => _seekRelative(10),
                    onTogglePlayPause: _togglePlayPause,
                  ),
                ),
                if (!isLandscape)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: AnimatedOpacity(
                      opacity: _chromeOverlayOpacity,
                      duration: const Duration(milliseconds: 250),
                      child: IgnorePointer(
                        ignoring: _chromeOverlayIgnorePointers,
                        child: PointerInterceptor(
                          child: Material(
                            elevation: 12,
                            color: Colors.transparent,
                            child: _buildPortraitTransportDeck(context, isHost),
                          ),
                        ),
                      ),
                    ),
                  ),

                // Top Bar Overlay (Transparent with subtle top gradient and Title only)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: AnimatedOpacity(
                    opacity: _chromeOverlayOpacity,
                    duration: const Duration(milliseconds: 250),
                    child: IgnorePointer(
                      ignoring: _chromeOverlayIgnorePointers,
                      child: SafeArea(
                        child: Container(
                          margin: EdgeInsets.symmetric(
                            horizontal: isLandscape ? 16 : 10,
                            vertical: isLandscape ? 2 : 4,
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: isLandscape ? 6 : 10,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.75),
                                Colors.black.withValues(alpha: 0.35),
                                Colors.transparent,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                style: _compactTheaterIconButtonStyle,
                                icon: Icon(
                                  isLandscape
                                      ? CupertinoIcons.fullscreen_exit
                                      : CupertinoIcons.chevron_back,
                                  color: Colors.white,
                                  size: 24,
                                ),
                                onPressed: () {
                                  if (isLandscape) {
                                    _toggleLandscape();
                                  } else {
                                    Navigator.of(context).pop();
                                  }
                                },
                              ),
                              // Transparent Title Only (No heavy box, no subtitle)
                              Expanded(
                                child: Text(
                                  (room.video.title.isNotEmpty &&
                                          room.video.title != 'Screening Video')
                                      ? room.video.title
                                      : room.roomName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black87,
                                        blurRadius: 10,
                                      ),
                                      Shadow(
                                        color: Colors.black,
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Flexible(
                                child: SizedBox(
                                  height: 48,
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      reverse: true,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          // In-Room YouTube Picker Button (Browse & switch video without pasting links)
                                          Material(
                                            color: Colors.transparent,
                                            child: InkWell(
                                              onTap: _openYouTubePicker,
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 6,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFFFF0000,
                                                  ).withValues(alpha: 0.28),
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                  border: Border.all(
                                                    color: const Color(
                                                      0xFFFF0000,
                                                    ).withValues(alpha: 0.8),
                                                    width: 1.2,
                                                  ),
                                                ),
                                                child: const Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      CupertinoIcons
                                                          .play_rectangle_fill,
                                                      color: Colors.white,
                                                      size: 16,
                                                    ),
                                                    SizedBox(width: 5),
                                                    Text(
                                                      'YouTube',
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          _buildReactMenuPill(),
                                          const SizedBox(width: 6),
                                          _buildChatMenuPill(),
                                          // Audience / People Toggle Button
                                          IconButton(
                                            tooltip: 'Viewers',
                                            style:
                                                _compactTheaterIconButtonStyle,
                                            icon: Stack(
                                              children: [
                                                const Icon(
                                                  CupertinoIcons.person_2,
                                                  color: Colors.white,
                                                  size: 22,
                                                ),
                                                Positioned(
                                                  top: 0,
                                                  right: 0,
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.all(3),
                                                    decoration:
                                                        const BoxDecoration(
                                                          color:
                                                              GKColors.primary,
                                                          shape:
                                                              BoxShape.circle,
                                                        ),
                                                    child: Text(
                                                      '${room.memberCount}',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 9,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _isParticipantsOpen =
                                                    !_isParticipantsOpen;
                                                if (_isParticipantsOpen)
                                                  if (_isParticipantsOpen) {
                                                    _isChatOpen = false;
                                                  }
                                              });
                                            },
                                          ),

                                          // Rotate / Landscape Fullscreen Toggle
                                          IconButton(
                                            tooltip: isLandscape
                                                ? 'Exit Fullscreen'
                                                : 'Fullscreen Landscape',
                                            style:
                                                _compactTheaterIconButtonStyle,
                                            icon: Icon(
                                              isLandscape
                                                  ? CupertinoIcons
                                                        .fullscreen_exit
                                                  : CupertinoIcons.fullscreen,
                                              color: Colors.white,
                                              size: 22,
                                            ),
                                            onPressed: _toggleLandscape,
                                          ),
                                          // End / Delete Screening Button
                                          IconButton(
                                            tooltip: 'End & Delete Screening',
                                            style:
                                                _compactTheaterIconButtonStyle,
                                            icon: const Icon(
                                              CupertinoIcons.trash,
                                              color: GKColors.error,
                                              size: 22,
                                            ),
                                            onPressed: _confirmDeleteScreening,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                if (isLandscape)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: AnimatedOpacity(
                      opacity: _chromeOverlayOpacity,
                      duration: const Duration(milliseconds: 250),
                      child: IgnorePointer(
                        ignoring: _chromeOverlayIgnorePointers,
                        child: PointerInterceptor(
                          child: Material(
                            elevation: 16,
                            color: Colors.transparent,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [
                                    Colors.black.withValues(alpha: 0.95),
                                    Colors.black.withValues(alpha: 0.65),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                              child: SafeArea(
                                top: false,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_showTransportDeck)
                                      Row(
                                        children: [
                                          Text(
                                            _formatTime(
                                              _isUserScrubbing
                                                  ? _scrubValue
                                                  : _currentPositionSeconds,
                                            ),
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: SliderTheme(
                                              data: SliderTheme.of(context)
                                                  .copyWith(
                                                    activeTrackColor:
                                                        GKColors.primary,
                                                    inactiveTrackColor:
                                                        Colors.white24,
                                                    thumbColor:
                                                        GKColors.primary,
                                                    trackHeight: 3,
                                                    thumbShape:
                                                        const RoundSliderThumbShape(
                                                          enabledThumbRadius: 6,
                                                        ),
                                                    overlayShape:
                                                        SliderComponentShape
                                                            .noOverlay,
                                                  ),
                                              child: Slider(
                                                value:
                                                    (_isUserScrubbing
                                                            ? _scrubValue
                                                            : _currentPositionSeconds)
                                                        .clamp(
                                                          0.0,
                                                          _totalDurationSeconds >
                                                                  0
                                                              ? _totalDurationSeconds
                                                              : 1.0,
                                                        ),
                                                min: 0.0,
                                                max: _totalDurationSeconds > 0
                                                    ? _totalDurationSeconds
                                                    : 1.0,
                                                onChanged: (val) {
                                                  setState(() {
                                                    _isUserScrubbing = true;
                                                    _scrubValue = val;
                                                  });
                                                },
                                                onChangeEnd: _onScrubSeek,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _formatTime(_totalDurationSeconds),
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),

                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (_showTransportDeck) ...[
                                              IconButton(
                                                icon: const Icon(
                                                  CupertinoIcons.gobackward_10,
                                                  color: Colors.white,
                                                  size: 20,
                                                ),
                                                onPressed: () =>
                                                    _seekRelative(-10),
                                              ),
                                              IconButton(
                                                icon: Icon(
                                                  _isPlaying
                                                      ? CupertinoIcons.pause
                                                      : CupertinoIcons.play,
                                                  color: Colors.white,
                                                  size: 22,
                                                ),
                                                onPressed: _togglePlayPause,
                                              ),
                                              IconButton(
                                                icon: const Icon(
                                                  CupertinoIcons.goforward_10,
                                                  color: Colors.white,
                                                  size: 20,
                                                ),
                                                onPressed: () =>
                                                    _seekRelative(10),
                                              ),
                                            ] else
                                              Text(
                                                _isYouTube
                                                    ? 'YouTube'
                                                    : (_isGoogleDrive
                                                          ? 'Drive'
                                                          : 'Synced'),
                                                style: const TextStyle(
                                                  color: Colors.white54,
                                                  fontSize: 12,
                                                ),
                                              ),
                                          ],
                                        ),

                                        IconButton(
                                          tooltip: 'Portrait Mode',
                                          icon: const Icon(
                                            CupertinoIcons.fullscreen_exit,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                          onPressed: _toggleLandscape,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                if (_isChatOpen)
                  Positioned(
                    top: isLandscape ? 8 : 70,
                    bottom: isLandscape ? 8 : 16,
                    right: 16,
                    width: isLandscape
                        ? 340
                        : (MediaQuery.of(context).size.width > 500
                              ? 380
                              : MediaQuery.of(context).size.width - 32),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.06),
                                  border: Border(
                                    bottom: BorderSide(
                                      color: Colors.white.withValues(
                                        alpha: 0.12,
                                      ),
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Row(
                                      children: [
                                        Icon(
                                          CupertinoIcons.chat_bubble_2_fill,
                                          color: GKColors.primary,
                                          size: 18,
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          'Cinema Chat',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        CupertinoIcons.xmark_circle_fill,
                                        color: Colors.white70,
                                        size: 22,
                                      ),
                                      onPressed: () =>
                                          setState(() => _isChatOpen = false),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Consumer(
                                  builder: (context, ref, _) {
                                    final chatAsync = ref.watch(
                                      roomChatProvider(widget.roomId),
                                    );
                                    return chatAsync.when(
                                      data: (messages) {
                                        if (messages.isEmpty) {
                                          return const Center(
                                            child: Text(
                                              'No messages yet. Chat while watching!',
                                              style: TextStyle(
                                                color: Colors.white54,
                                              ),
                                            ),
                                          );
                                        }
                                        return ListView.builder(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 10,
                                          ),
                                          reverse: true,
                                          itemCount: messages.length,
                                          itemBuilder: (context, index) {
                                            final msg =
                                                messages[messages.length -
                                                    1 -
                                                    index];
                                            final isMe =
                                                msg.senderId == currentUser.id;
                                            return Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 4,
                                                  ),
                                              child: Dismissible(
                                                key: ValueKey(
                                                  'reply_${msg.id}',
                                                ),
                                                direction:
                                                    DismissDirection.startToEnd,
                                                confirmDismiss: (_) async {
                                                  _startReply(msg);
                                                  return false;
                                                },
                                                background: const Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: Padding(
                                                    padding: EdgeInsets.only(
                                                      left: 8,
                                                    ),
                                                    child: Icon(
                                                      CupertinoIcons.reply,
                                                      color: Colors.white,
                                                      size: 20,
                                                    ),
                                                  ),
                                                ),
                                                child: Align(
                                                  alignment: isMe
                                                      ? Alignment.centerRight
                                                      : Alignment.centerLeft,
                                                  child: ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                          maxWidth: 280,
                                                        ),
                                                    child: Column(
                                                      crossAxisAlignment: isMe
                                                          ? CrossAxisAlignment
                                                                .end
                                                          : CrossAxisAlignment
                                                                .start,
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        if (!isMe)
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets.only(
                                                                  left: 4,
                                                                  bottom: 2,
                                                                ),
                                                            child: Text(
                                                              msg.senderName,
                                                              style: const TextStyle(
                                                                fontSize: 11,
                                                                color: GKColors
                                                                    .accent,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                            ),
                                                          ),
                                                        if (msg.replyToText !=
                                                                null &&
                                                            msg
                                                                .replyToText!
                                                                .isNotEmpty)
                                                          Container(
                                                            margin:
                                                                const EdgeInsets.only(
                                                                  bottom: 4,
                                                                ),
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 8,
                                                                  vertical: 4,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              color: Colors
                                                                  .white
                                                                  .withValues(
                                                                    alpha: 0.10,
                                                                  ),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    8,
                                                                  ),
                                                              border: Border(
                                                                left: BorderSide(
                                                                  color: GKColors
                                                                      .primary
                                                                      .withValues(
                                                                        alpha:
                                                                            0.9,
                                                                      ),
                                                                  width: 2,
                                                                ),
                                                              ),
                                                            ),
                                                            child: Text(
                                                              '${msg.replyToSenderName ?? 'Message'}: ${msg.replyToText}',
                                                              maxLines: 2,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style:
                                                                  const TextStyle(
                                                                    color: Colors
                                                                        .white70,
                                                                    fontSize:
                                                                        11,
                                                                  ),
                                                            ),
                                                          ),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                horizontal: 4,
                                                                vertical: 4,
                                                              ),
                                                          color: Colors
                                                              .transparent,
                                                          child: Text(
                                                            msg.message,
                                                            style: const TextStyle(
                                                              color:
                                                                  Colors.white,
                                                              fontSize: 14,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              shadows: [
                                                                Shadow(
                                                                  color: Colors
                                                                      .black,
                                                                  blurRadius: 8,
                                                                ),
                                                                Shadow(
                                                                  color: Colors
                                                                      .black87,
                                                                  blurRadius: 2,
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          },
                                        );
                                      },
                                      loading: () => const Center(
                                        child: CupertinoActivityIndicator(
                                          color: GKColors.primary,
                                        ),
                                      ),
                                      error: (_, _) => const Center(
                                        child: Text(
                                          'Chat unavailable',
                                          style: TextStyle(
                                            color: Colors.white54,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              if (_replyingTo != null)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    8,
                                    12,
                                    0,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.10,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border(
                                        left: BorderSide(
                                          color: GKColors.primary,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Reply to ${_replyingTo!.senderId == currentUser.id ? 'you' : _replyingTo!.senderName}: ${_replyingTo!.message}',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(
                                            CupertinoIcons.xmark,
                                            color: Colors.white70,
                                            size: 16,
                                          ),
                                          onPressed: () => setState(
                                            () => _replyingTo = null,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _chatController,
                                        onSubmitted: (_) => _sendChat(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: 'Message…',
                                          hintStyle: TextStyle(
                                            color: Colors.white.withValues(
                                              alpha: 0.45,
                                            ),
                                          ),
                                          isDense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 16,
                                                vertical: 10,
                                              ),
                                          filled: true,
                                          fillColor: Colors.white.withValues(
                                            alpha: 0.08,
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              24,
                                            ),
                                            borderSide: BorderSide(
                                              color: Colors.white.withValues(
                                                alpha: 0.25,
                                              ),
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              24,
                                            ),
                                            borderSide: BorderSide(
                                              color: Colors.white.withValues(
                                                alpha: 0.25,
                                              ),
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              24,
                                            ),
                                            borderSide: const BorderSide(
                                              color: GKColors.primary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    InkWell(
                                      onTap: _sendChat,
                                      borderRadius: BorderRadius.circular(20),
                                      child: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: const BoxDecoration(
                                          color: GKColors.primary,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          CupertinoIcons.arrow_up,
                                          size: 16,
                                          color: Colors.white,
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

                // In-Theater Participants Panel (PRD Section 17)
                if (_isParticipantsOpen)
                  Positioned(
                    top: isLandscape ? 8 : 70,
                    bottom: isLandscape ? 8 : 16,
                    right: 16,
                    width: 320,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: GKColors.surface.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: GKColors.cardBorder.withValues(alpha: 0.7),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.6),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Viewers in Room',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  CupertinoIcons.xmark_circle_fill,
                                  color: GKColors.textSecondary,
                                  size: 22,
                                ),
                                onPressed: () =>
                                    setState(() => _isParticipantsOpen = false),
                              ),
                            ],
                          ),
                          Text(
                            room.capacity == RoomCapacity.unlimited
                                ? '${room.memberCount} viewers (Unlimited)'
                                : '${room.memberCount} of ${room.capacity.maxCount} viewers',
                            style: const TextStyle(
                              fontSize: 12,
                              color: GKColors.accent,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: ListView.separated(
                              itemCount: room.members.length,
                              separatorBuilder: (_, _) => Divider(
                                color: GKColors.cardBorder.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                              itemBuilder: (context, index) {
                                final member = room.members[index];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: UserAvatar(
                                    name: member.name,
                                    photoUrl: member.photoUrl,
                                    radius: 20,
                                  ),
                                  title: Text(
                                    member.name,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Text(
                                    member.isHost
                                        ? '👑 Host (Master Control)'
                                        : '👤 Viewer',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                );
                              },
                            ),
                          ),
                          if (isHost)
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: GKColors.error,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(double.infinity, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onPressed: () {
                                ref
                                    .read(cinemaServiceProvider)
                                    .leaveRoom(widget.roomId);
                                Navigator.of(context).pop();
                              },
                              icon: const Icon(
                                CupertinoIcons.stop_circle,
                                size: 18,
                              ),
                              label: const Text(
                                'End Cinema Screening',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
