import 'dart:async';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

final Map<String, WebViewController> _gdriveWebControllers = {};

String _gdrivePlaybackJs({
  required bool isPlaying,
  required double positionSeconds,
}) {
  final pos = positionSeconds.isFinite ? positionSeconds : 0.0;
  final playFlag = isPlaying ? 'true' : 'false';
  return '''
(function() {
  var v = document.querySelector('video');
  if (!v) {
    var nodes = document.querySelectorAll('video');
    if (nodes.length) v = nodes[0];
  }
  if (!v) return;
  var target = $pos;
  if (Math.abs(v.currentTime - target) > 6.0) {
    try { v.currentTime = target; } catch (_) {}
  }
  if ($playFlag) {
    var p = v.play();
    if (p && p.catch) p.catch(function() {});
  } else {
    v.pause();
  }
})();
''';
}

void _applyGDriveWebViewSync(WebViewController controller, {required bool isPlaying, required double positionSeconds}) {
  controller.runJavaScript(_gdrivePlaybackJs(isPlaying: isPlaying, positionSeconds: positionSeconds));
}

Widget buildPlatformGDrivePlayer({
  required String driveId,
  required String previewUrl,
  required bool isPlaying,
  required double positionSeconds,
}) {
  return PlatformGDrivePlayer(
    driveId: driveId,
    previewUrl: previewUrl,
    isPlaying: isPlaying,
    positionSeconds: positionSeconds,
  );
}

class PlatformGDrivePlayer extends StatefulWidget {
  final String driveId;
  final String previewUrl;
  final bool isPlaying;
  final double positionSeconds;

  const PlatformGDrivePlayer({
    super.key,
    required this.driveId,
    required this.previewUrl,
    required this.isPlaying,
    required this.positionSeconds,
  });

  @override
  State<PlatformGDrivePlayer> createState() => _PlatformGDrivePlayerState();
}

class _PlatformGDrivePlayerState extends State<PlatformGDrivePlayer> {
  late final WebViewController _controller;
  bool _isLoading = true;
  Timer? _loadingCapTimer;

  void _markPlayerReady() {
    if (!_isLoading) return;
    if (!mounted) return;
    setState(() => _isLoading = false);
    _loadingCapTimer?.cancel();
    _gdriveWebControllers[widget.driveId] = _controller;
    _applyGDriveWebViewSync(
      _controller,
      isPlaying: widget.isPlaying,
      positionSeconds: widget.positionSeconds,
    );
  }

  @override
  void initState() {
    super.initState();
    _loadingCapTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && _isLoading) _markPlayerReady();
    });
    final url = widget.previewUrl.isNotEmpty
        ? widget.previewUrl
        : 'https://drive.google.com/file/d/${widget.driveId}/preview';
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (progress >= 35) _markPlayerReady();
          },
          onPageFinished: (_) => _markPlayerReady(),
          onWebResourceError: (error) {
            debugPrint('GDrive WebView error: ${error.description}');
            _markPlayerReady();
          },
        ),
      )
      ..loadRequest(Uri.parse(url));
    _gdriveWebControllers[widget.driveId] = _controller;
  }

  @override
  void didUpdateWidget(covariant PlatformGDrivePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isLoading) return;

  if (oldWidget.isPlaying != widget.isPlaying) {
      _applyGDriveWebViewSync(
        _controller,
        isPlaying: widget.isPlaying,
        positionSeconds: widget.positionSeconds,
      );
      return;
    }

    // Position-only: host seek jumps only — avoids constant WebView JS = buffering.
    if ((oldWidget.positionSeconds - widget.positionSeconds).abs() > 7.0) {
      _applyGDriveWebViewSync(
        _controller,
        isPlaying: widget.isPlaying,
        positionSeconds: widget.positionSeconds,
      );
    }
  }

  @override
  void dispose() {
    _loadingCapTimer?.cancel();
    _gdriveWebControllers.remove(widget.driveId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          WebViewWidget(controller: _controller),
          if (_isLoading)
            const Center(
              child: SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(color: Colors.redAccent, strokeWidth: 2.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _GDriveSyncState {
  bool isPlaying;
  double positionSeconds;

  _GDriveSyncState({required this.isPlaying, required this.positionSeconds});
}

final Map<String, _GDriveSyncState> _lastGDriveSyncApplied = {};

void updateGDriveSync({
  required String driveId,
  required bool isPlaying,
  required double positionSeconds,
}) {
  final last = _lastGDriveSyncApplied[driveId];
  if (last != null &&
      last.isPlaying == isPlaying &&
      (last.positionSeconds - positionSeconds).abs() < 3.0) {
    return;
  }
  _lastGDriveSyncApplied[driveId] = _GDriveSyncState(isPlaying: isPlaying, positionSeconds: positionSeconds);

  final controller = _gdriveWebControllers[driveId];
  if (controller != null) {
    _applyGDriveWebViewSync(controller, isPlaying: isPlaying, positionSeconds: positionSeconds);
  }
}