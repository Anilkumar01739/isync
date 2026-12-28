import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Plays any YouTube video (including music/VEVO/T-Series) reliably by loading
/// the first-party mobile YouTube watch page inside a hidden-chrome WebView
/// and controlling the HTML5 `<video>` element directly from Flutter.
///
/// Avoids both `youtube_explode_dart` HTTP 403 throttling and iframe Error 152
/// ("Video unavailable — Watch video on YouTube").
class YouTubeEmbedController {
  YouTubeEmbedController({
    required this.videoId,
    this.initialSeconds = 0.0,
    this.autoPlay = true,
    this.onReady,
    this.onStateChanged,
    this.onProgress,
    this.onError,
  }) {
    _init();
  }

  final String videoId;
  final double initialSeconds;
  final bool autoPlay;
  final void Function(double durationSeconds)? onReady;
  final void Function(bool isPlaying)? onStateChanged;
  final void Function(double positionSeconds, double durationSeconds)? onProgress;
  final void Function(int errorCode)? onError;

  late final WebViewController webViewController;
  bool _isReady = false;
  bool _disposed = false;
  bool? _pendingPlay;
  double? _pendingSeek;

  static const String _mobileUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  void _init() {
    final safeId = videoId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final watchUrl = Uri.parse('https://m.youtube.com/watch?v=$safeId');

    webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(_mobileUserAgent)
      ..addJavaScriptChannel(
        'GKYouTube',
        onMessageReceived: (message) {
          if (_disposed) return;
          _handleMessage(message.message);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (_disposed) return;
            _injectBridge();
          },
          onNavigationRequest: (req) {
            final url = req.url;
            if (url.startsWith('https://m.youtube.com') ||
                url.startsWith('https://www.youtube.com') ||
                url.startsWith('https://youtube.com') ||
                url.startsWith('https://youtu.be') ||
                url.startsWith('https://accounts.google.com') ||
                url.startsWith('https://consent.youtube.com') ||
                url.startsWith('about:') ||
                url.startsWith('data:')) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(watchUrl);

    // Allow unmuted audio/video autoplay on Android WebView without requiring a gesture inside the WebView.
    final platform = webViewController.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
  }

  Future<void> _injectBridge() async {
    if (_disposed) return;
    final startSec = initialSeconds > 1.0 ? initialSeconds.floor() : 0;
    final auto = autoPlay ? 'true' : 'false';

    final js = '''
(function() {
  if (window.__gkBridgeInstalled) return;
  window.__gkBridgeInstalled = true;

  function post(obj) {
    try { GKYouTube.postMessage(JSON.stringify(obj)); } catch (e) {}
  }

  function applyCinemaCss() {
    if (document.getElementById('__gk_cinema_css')) return;
    var style = document.createElement('style');
    style.id = '__gk_cinema_css';
    style.textContent =
      'html, body { margin: 0 !important; padding: 0 !important; background: #000 !important; overflow: hidden !important; width: 100vw !important; height: 100vh !important; }' +
      'ytm-mobile-topbar-renderer, ytm-pivot-bar-renderer, ytm-item-section-renderer, ytm-slim-video-metadata-section-renderer, ytm-single-column-watch-next-results-renderer, #header-bar, .player-controls-content, .player-controls-middle, .player-controls-top, .player-controls-bottom, ytm-custom-control, .ytp-chrome-top, .ytp-chrome-bottom, .ytp-watermark, .ytp-pause-overlay, .ytp-gradient-top, .ytp-gradient-bottom, .ytm-mealbar-promo-renderer, .upsell-dialog-renderer, #bottom-sheet-container, ytm-engagement-panel-section-list-renderer, .ytp-endscreen-content, .player-api ~ * { display: none !important; opacity: 0 !important; pointer-events: none !important; }' +
      '#player-container-id, #player, .player-container, .html5-video-player, .html5-video-container { position: fixed !important; inset: 0 !important; top: 0 !important; left: 0 !important; width: 100vw !important; height: 100vh !important; background: #000 !important; z-index: 99990 !important; margin: 0 !important; padding: 0 !important; }' +
      'video { position: fixed !important; inset: 0 !important; top: 0 !important; left: 0 !important; width: 100vw !important; height: 100vh !important; object-fit: contain !important; background: #000 !important; z-index: 99999 !important; }';
    (document.head || document.documentElement).appendChild(style);
  }

  function dismissOverlays() {
    var btns = document.querySelectorAll('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, button[aria-label*="Accept"], button[aria-label*="Dismiss"], button[aria-label*="No thanks"], button[aria-label*="Not now"], .ytp-large-play-button');
    for (var i = 0; i < btns.length; i++) {
      try {
        var b = btns[i];
        if (b && b.offsetParent !== null) {
          if (b.classList.contains('ytp-large-play-button') && !$auto) continue;
          b.click();
        }
      } catch (e) {}
    }
  }

  var boundVideo = null;
  var didInitialSetup = false;

  function attachVideo() {
    applyCinemaCss();
    dismissOverlays();
    var v = document.querySelector('video');
    if (!v) return;

    // Make sure video always fills viewport cleanly
    v.setAttribute('playsinline', '');
    v.setAttribute('webkit-playsinline', '');
    v.controls = false;

    if (v !== boundVideo) {
      boundVideo = v;
      v.addEventListener('play', function() { post({ type: 'state', state: 1 }); });
      v.addEventListener('pause', function() { post({ type: 'state', state: 2 }); });
      v.addEventListener('ended', function() { post({ type: 'state', state: 0 }); });
      v.addEventListener('loadedmetadata', function() {
        post({ type: 'ready', duration: isFinite(v.duration) ? v.duration : 0 });
      });
    }

    if (!didInitialSetup && (v.readyState >= 1 || v.duration > 0)) {
      didInitialSetup = true;
      post({ type: 'ready', duration: isFinite(v.duration) ? v.duration : 0 });
      if ($startSec > 0) {
        try { v.currentTime = $startSec; } catch (e) {}
      }
      if ($auto) {
        v.muted = false;
        v.volume = 1.0;
        var p = v.play();
        if (p && p.catch) {
          p.catch(function() {
            // Retry play shortly once page media session settles
            setTimeout(function() {
              try {
                v.muted = false;
                v.volume = 1.0;
                v.play().catch(function() {});
              } catch (e) {}
            }, 300);
          });
        }
      }
    }

    // Keep audio unmuted whenever video is actively playing
    if (!v.paused && v.muted) {
      try {
        v.muted = false;
        v.volume = 1.0;
      } catch (e) {}
    }

    if (didInitialSetup) {
      post({
        type: 'time',
        position: isFinite(v.currentTime) ? v.currentTime : 0,
        duration: isFinite(v.duration) ? v.duration : 0
      });
    }
  }

  window.gkPlay = function() {
    var v = document.querySelector('video');
    if (v) {
      v.muted = false;
      v.volume = 1.0;
      var p = v.play();
      if (p && p.catch) {
        p.catch(function() {
          setTimeout(function() {
            try {
              v.muted = false;
              v.volume = 1.0;
              v.play().catch(function(){});
            } catch (e) {}
          }, 250);
        });
      }
    }
  };
  window.gkPause = function() {
    var v = document.querySelector('video');
    if (v) v.pause();
  };
  window.gkSeek = function(sec) {
    var v = document.querySelector('video');
    if (v) {
      try { v.currentTime = sec; } catch (e) {}
    }
  };

  applyCinemaCss();
  setInterval(attachVideo, 1000);
})();
''';

    try {
      await webViewController.runJavaScript(js);
    } catch (e) {
      debugPrint('YouTubeEmbedPlayer inject error: $e');
    }
  }

  void _handleMessage(String raw) {
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final type = data['type']?.toString();
      switch (type) {
        case 'ready':
          _isReady = true;
          final dur = (data['duration'] as num?)?.toDouble() ?? 0.0;
          onReady?.call(dur);
          if (_pendingSeek != null) {
            final s = _pendingSeek!;
            _pendingSeek = null;
            seekTo(s);
          }
          if (_pendingPlay != null) {
            final p = _pendingPlay!;
            _pendingPlay = null;
            p ? play() : pause();
          }
          break;
        case 'state':
          final state = (data['state'] as num?)?.toInt() ?? -1;
          if (state == 1) {
            onStateChanged?.call(true);
          } else if (state == 2 || state == 0) {
            onStateChanged?.call(false);
          }
          break;
        case 'time':
          final pos = (data['position'] as num?)?.toDouble() ?? 0.0;
          final dur = (data['duration'] as num?)?.toDouble() ?? 0.0;
          onProgress?.call(pos, dur);
          break;
        case 'error':
          final code = (data['code'] as num?)?.toInt() ?? -1;
          debugPrint('YouTubeEmbedPlayer error code: $code for $videoId');
          onError?.call(code);
          break;
      }
    } catch (e) {
      debugPrint('YouTubeEmbedPlayer bridge parse error: $e');
    }
  }

  Future<void> play() async {
    if (_disposed) return;
    if (!_isReady) {
      _pendingPlay = true;
      return;
    }
    try {
      await webViewController.runJavaScript('if(window.gkPlay) window.gkPlay();');
    } catch (_) {}
  }

  Future<void> pause() async {
    if (_disposed) return;
    if (!_isReady) {
      _pendingPlay = false;
      return;
    }
    try {
      await webViewController.runJavaScript('if(window.gkPause) window.gkPause();');
    } catch (_) {}
  }

  Future<void> seekTo(double seconds) async {
    if (_disposed) return;
    if (!_isReady) {
      _pendingSeek = seconds;
      return;
    }
    final safe = seconds < 0 ? 0.0 : seconds;
    try {
      await webViewController.runJavaScript('if(window.gkSeek) window.gkSeek($safe);');
    } catch (_) {}
  }

  void dispose() {
    _disposed = true;
    try {
      webViewController.loadHtmlString('<html><body style="background:#000"></body></html>');
    } catch (_) {}
  }
}

class YouTubeEmbedPlayer extends StatelessWidget {
  const YouTubeEmbedPlayer({
    super.key,
    required this.controller,
  });

  final YouTubeEmbedController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      width: double.infinity,
      height: double.infinity,
      child: WebViewWidget(
        controller: controller.webViewController,
        gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
      ),
    );
  }
}
