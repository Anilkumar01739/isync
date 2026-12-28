import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'gdrive_stream_resolver_stub.dart';

/// Resolves Google Drive file IDs to direct streamable video URLs (ExoPlayer compatible)
/// by following redirects, retaining session cookies, and handling virus scan confirmation pages.
class GoogleDriveStreamResolver {
  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  static Future<GoogleDriveStreamResult?> resolve(String fileId) async {
    final candidateUrls = [
      'https://drive.usercontent.google.com/download?id=$fileId&export=download&confirm=t',
      'https://drive.google.com/uc?export=download&id=$fileId',
      'https://drive.google.com/uc?export=download&confirm=t&id=$fileId',
      'https://docs.google.com/uc?export=download&id=$fileId',
    ];

    for (final url in candidateUrls) {
      try {
        final result = await _resolveUrl(url, fileId);
        if (result != null) {
          debugPrint('Google Drive stream resolved: ${result.streamUrl}');
          return result;
        }
      } catch (e) {
        debugPrint('Google Drive resolve attempt error ($url): $e');
      }
    }

    return null;
  }

  static Future<GoogleDriveStreamResult?> _resolveUrl(
    String initialUrl,
    String fileId,
  ) async {
    final client = HttpClient();
    client.autoUncompress = false;
    client.connectionTimeout = const Duration(seconds: 12);

    final allCookies = <String>[];
    String currentUrl = initialUrl;
    String? finalUrl;
    const maxRedirects = 10;

    try {
      for (int i = 0; i < maxRedirects; i++) {
        final request = await client.getUrl(Uri.parse(currentUrl));
        request.followRedirects = false;
        request.headers.set('User-Agent', _userAgent);
        request.headers.set('Accept', '*/*');

        if (allCookies.isNotEmpty) {
          request.headers.set('Cookie', allCookies.join('; '));
        }

        final response = await request.close().timeout(const Duration(seconds: 10));

        // Capture all Set-Cookie headers
        response.headers.forEach((name, values) {
          if (name.toLowerCase() == 'set-cookie') {
            for (final v in values) {
              final cookiePart = v.split(';').first.trim();
              if (cookiePart.isNotEmpty) {
                // Remove older entry for the same cookie name if exists
                final cookieKey = cookiePart.split('=').first;
                allCookies.removeWhere((c) => c.startsWith('$cookieKey='));
                allCookies.add(cookiePart);
              }
            }
          }
        });

        // 1. Handle HTTP redirects (301, 302, 303, 307, 308)
        if (response.statusCode >= 300 && response.statusCode < 400) {
          await response.drain<void>();
          final location = response.headers.value('location');
          if (location == null || location.isEmpty) break;

          if (location.startsWith('http://') || location.startsWith('https://')) {
            currentUrl = location;
          } else {
            final uri = Uri.parse(currentUrl);
            currentUrl = '${uri.scheme}://${uri.host}$location';
          }
          continue;
        }

        // 2. Handle 200 OK responses
        if (response.statusCode == 200) {
          final contentType = response.headers.contentType?.mimeType.toLowerCase() ?? '';

          // A. If direct media/video stream
          if (contentType.startsWith('video/') ||
              contentType == 'application/octet-stream' ||
              contentType.startsWith('audio/') ||
              contentType == 'application/x-mpegurl') {
            await response.drain<void>();
            finalUrl = currentUrl;
            break;
          }

          // B. If HTML confirmation page (e.g., large file virus warning)
          if (contentType.contains('text/html')) {
            String htmlBody;
            try {
              htmlBody = await utf8.decoder.bind(response).join();
            } catch (_) {
              await response.drain<void>();
              break;
            }

            // Look for download confirmation link
            final hrefMatch = RegExp(
              r'href="([^"]*(?:confirm=[^"&]+|export=download)[^"]*)"',
              caseSensitive: false,
            ).firstMatch(htmlBody);

            if (hrefMatch != null) {
              var nextUrl = hrefMatch.group(1)!.replaceAll('&amp;', '&');
              if (!nextUrl.startsWith('http')) {
                final uri = Uri.parse(currentUrl);
                nextUrl = '${uri.scheme}://${uri.host}$nextUrl';
              }
              currentUrl = nextUrl;
              continue;
            }

            // Look for download form with hidden inputs
            final formActionMatch = RegExp(
              r'<form[^>]*action="([^"]+)"[^>]*>',
              caseSensitive: false,
            ).firstMatch(htmlBody);

            if (formActionMatch != null) {
              var formAction = formActionMatch.group(1)!.replaceAll('&amp;', '&');
              if (!formAction.startsWith('http')) {
                final uri = Uri.parse(currentUrl);
                formAction = '${uri.scheme}://${uri.host}$formAction';
              }

              final inputMatches = RegExp(
                r'<input[^>]+name="([^"]+)"[^>]+value="([^"]*)"',
                caseSensitive: false,
              ).allMatches(htmlBody);

              final params = <String, String>{};
              for (final inp in inputMatches) {
                params[inp.group(1)!] = inp.group(2)!;
              }

              if (params.isNotEmpty) {
                final query = params.entries
                    .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
                    .join('&');
                currentUrl = formAction.contains('?') ? '$formAction&$query' : '$formAction?$query';
                continue;
              }
            }

            // Look for confirm token directly in page
            final confirmMatch = RegExp(r'confirm=([0-9a-zA-Z_-]+)').firstMatch(htmlBody);
            final uuidMatch = RegExp(r'uuid=([0-9a-zA-Z_-]+)').firstMatch(htmlBody);
            if (confirmMatch != null) {
              final token = confirmMatch.group(1);
              final uuid = uuidMatch?.group(1);
              currentUrl =
                  'https://drive.usercontent.google.com/download?id=$fileId&export=download&confirm=$token${uuid != null ? '&uuid=$uuid' : ''}';
              continue;
            }

            // If HTML without confirmation elements, cannot stream this URL
            break;
          }

          // Other content types
          await response.drain<void>();
          finalUrl = currentUrl;
          break;
        }

        // Other status codes (4xx, 5xx)
        await response.drain<void>();
        break;
      }
    } finally {
      client.close();
    }

    if (finalUrl != null) {
      return GoogleDriveStreamResult(
        streamUrl: finalUrl,
        headers: {
          'User-Agent': _userAgent,
          'Accept': '*/*',
          if (allCookies.isNotEmpty) 'Cookie': allCookies.join('; '),
        },
      );
    }

    return null;
  }
}
