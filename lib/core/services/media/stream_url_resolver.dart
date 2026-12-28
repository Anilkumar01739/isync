class StreamUrlResolver {
  /// Extracts Google Drive file ID from various Google Drive link formats
  static String? extractGoogleDriveId(String urlOrId) {
    final trimmed = urlOrId.trim();
    if (trimmed.isEmpty) return null;

    // Direct ID check (Google Drive IDs are usually 25-50 alphanumeric, underscore, or hyphen chars)
    if (!trimmed.contains('/') && !trimmed.contains('.')) {
      if (RegExp(r'^[a-zA-Z0-9_-]{20,60}$').hasMatch(trimmed)) {
        return trimmed;
      }
    }

    // Pattern 1: https://drive.google.com/file/d/<FILE_ID>/view...
    final matchFileD = RegExp(r'/file/d/([a-zA-Z0-9_-]{20,60})').firstMatch(trimmed);
    if (matchFileD != null) return matchFileD.group(1);

    // Pattern 2: id=<FILE_ID> or open?id=<FILE_ID>
    final matchIdParam = RegExp(r'[?&]id=([a-zA-Z0-9_-]{20,60})').firstMatch(trimmed);
    if (matchIdParam != null) return matchIdParam.group(1);

    // Pattern 3: general drive / docs url
    final matchDrive = RegExp(r'(?:drive|docs)\.google\.com.*?(?:/d/|id=)([a-zA-Z0-9_-]{20,60})').firstMatch(trimmed);
    if (matchDrive != null) return matchDrive.group(1);

    return null;
  }

  /// Checks if a given string or URL is a Google Drive video link
  static bool isGoogleDriveUrl(String url) {
    if (url.isEmpty) return false;
    if (url.contains('drive.google.com') || url.contains('docs.google.com')) return true;
    return extractGoogleDriveId(url) != null;
  }

  /// Returns the official embed preview player URL for Google Drive
  static String getGoogleDrivePreviewUrl(String fileId) {
    return 'https://drive.google.com/file/d/$fileId/preview';
  }

  /// Returns the direct download/streaming endpoint for Google Drive
  static String getGoogleDriveDirectStreamUrl(String fileId) {
    return 'https://drive.usercontent.google.com/download?id=$fileId&export=download&confirm=t';
  }

  /// Alternative direct stream endpoint for Google Drive
  static String getGoogleDriveUcStreamUrl(String fileId) {
    return 'https://drive.google.com/uc?export=download&id=$fileId';
  }

  /// Checks if a given string is a Dropbox link and converts it to a direct media stream
  static String? resolveDropboxUrl(String url) {
    if (!url.contains('dropbox.com')) return null;
    var direct = url.replaceAll('?dl=0', '?raw=1').replaceAll('&dl=0', '&raw=1');
    if (!direct.contains('raw=1')) {
      direct += (direct.contains('?') ? '&raw=1' : '?raw=1');
    }
    return direct;
  }

  /// Extracts YouTube Video ID from various YouTube link formats
  static String? extractYouTubeId(String urlOrId) {
    var trimmed = urlOrId.trim();
    if (trimmed.isEmpty) return null;

    trimmed = trimmed.replaceAll('"', '').replaceAll("'", '');

    // Direct 11-char ID
    if (RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(trimmed)) {
      return trimmed;
    }

    // Pattern 1: youtu.be/<ID>
    final matchShort = RegExp(r'youtu\.be/([a-zA-Z0-9_-]{11})', caseSensitive: false).firstMatch(trimmed);
    if (matchShort != null) return matchShort.group(1);

    // Pattern 2: watch?v=<ID> or &v=<ID>
    final matchWatch = RegExp(r'[?&]v=([a-zA-Z0-9_-]{11})', caseSensitive: false).firstMatch(trimmed);
    if (matchWatch != null) return matchWatch.group(1);

    // Pattern 3: embed/<ID> or shorts/<ID> or live/<ID> or v/<ID> (supports youtube.com and youtube-nocookie.com)
    final matchPath = RegExp(
      r'(?:youtube\.com|youtube-nocookie\.com)/(?:embed|shorts|live|v)/([a-zA-Z0-9_-]{11})',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (matchPath != null) return matchPath.group(1);

    // Fallback: any 11-character string preceded by / or = or v
    final matchGeneric = RegExp(r'(?:[=/]|^)([a-zA-Z0-9_-]{11})(?:[?&/#\s]|$)', caseSensitive: false).firstMatch(trimmed);
    if (matchGeneric != null && isYouTubeUrl(trimmed)) {
      return matchGeneric.group(1);
    }

    return null;
  }

  /// Checks if a given string or URL is a YouTube link
  static bool isYouTubeUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase();
    return extractYouTubeId(url) != null ||
        lower.contains('youtube.com') ||
        lower.contains('youtu.be') ||
        lower.contains('youtube-nocookie.com');
  }

  /// Returns the standard high quality thumbnail URL for a YouTube video
  static String getYouTubeThumbnail(String videoId) {
    return 'https://img.youtube.com/vi/$videoId/hqdefault.jpg';
  }

  /// Returns the official embed preview URL for YouTube
  static String getYouTubeEmbedUrl(String videoId) {
    return 'https://www.youtube.com/embed/$videoId?autoplay=1&enablejsapi=1&rel=0';
  }

  /// Resolves any input URL to its direct playable stream or YouTube URL
  static String resolve(String input) => resolvePlayableUrl(input);

  /// Cleans and formats any input URL (Google Drive, YouTube, Dropbox, or direct media stream)
  static String resolvePlayableUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';

    final ytId = extractYouTubeId(trimmed);
    if (ytId != null) {
      return 'https://www.youtube.com/watch?v=$ytId';
    }

    final dropbox = resolveDropboxUrl(trimmed);
    if (dropbox != null) return dropbox;

    final driveId = extractGoogleDriveId(trimmed);
    if (driveId != null) {
      return getGoogleDriveDirectStreamUrl(driveId);
    }

    return trimmed;
  }
}

