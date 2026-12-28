// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

String? createVideoBlobUrl(List<int> bytes) {
  try {
    final blob = html.Blob([bytes], 'video/mp4');
    return html.Url.createObjectUrlFromBlob(blob);
  } catch (e) {
    return null;
  }
}

void revokeVideoBlobUrl(String url) {
  try {
    html.Url.revokeObjectUrl(url);
  } catch (_) {}
}
