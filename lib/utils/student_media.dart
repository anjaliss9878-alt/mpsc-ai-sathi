// Student-facing helpers for notes media. Never expose Firebase URLs,
// Storage paths, or raw browser/CORS exceptions in the UI.

bool looksLikeUrl(String value) {
  final v = value.trim().toLowerCase();
  return v.contains('http://') ||
      v.contains('https://') ||
      v.contains('firebasestorage') ||
      v.contains('googleapis.com') ||
      v.contains('appspot.com') ||
      v.startsWith('gs://');
}

/// Display name for an attachment. Strips upload timestamps and rejects URLs.
String friendlyAttachmentName(String? raw, {String fallback = 'Notes'}) {
  var name = (raw ?? '').trim();
  if (name.isEmpty || looksLikeUrl(name)) return fallback;
  if (RegExp(r'^\d{8,}_').hasMatch(name)) {
    name = name.substring(name.indexOf('_') + 1);
  }
  if (name.isEmpty || looksLikeUrl(name)) return fallback;
  return name;
}

bool isYoutubeUrl(String url) {
  return youtubeVideoId(url) != null;
}

String? youtubeVideoId(String url) {
  var source = url.trim();
  if (!source.contains('://')) source = 'https://$source';
  final uri = Uri.tryParse(source);
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  String? candidate;
  if (host == 'youtu.be' || host == 'www.youtu.be') {
    candidate = uri.pathSegments.firstOrNull;
  } else if (const {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'youtube-nocookie.com',
    'www.youtube-nocookie.com',
  }.contains(host)) {
    candidate = uri.queryParameters['v'];
    if (candidate == null && uri.pathSegments.length >= 2) {
      if (const {'embed', 'shorts', 'live'}.contains(uri.pathSegments.first)) {
        candidate = uri.pathSegments[1];
      }
    }
  }
  return candidate != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(candidate)
      ? candidate
      : null;
}

/// Maps load/play failures to a short student message (no stack, no URL).
String studentFacingMediaError(Object error) {
  final s = error.toString().toLowerCase();
  if (s.contains('failed to fetch') ||
      s.contains('typeerror') ||
      s.contains('cors') ||
      s.contains('xmlhttprequest') ||
      s.contains('network')) {
    return 'ही फाइल सध्या उघडता आली नाही. कृपया पुन्हा प्रयत्न करा.';
  }
  if (s.contains('permission') ||
      s.contains('unauthorized') ||
      s.contains('403') ||
      s.contains('401')) {
    return 'ही फाइल सध्या उपलब्ध नाही.';
  }
  if (s.contains('not found') || s.contains('404')) {
    return 'ही फाइल उपलब्ध नाही.';
  }
  return 'ही फाइल सध्या उघडता आली नाही. कृपया पुन्हा प्रयत्न करा.';
}

String formatMediaClock(Duration duration) {
  final h = duration.inHours;
  final m = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (h > 0) return '$h:$m:$s';
  return '$m:$s';
}

String formatMediaClockSeconds(double seconds) {
  if (seconds.isNaN || seconds.isInfinite || seconds < 0) {
    return '00:00';
  }
  return formatMediaClock(Duration(milliseconds: (seconds * 1000).round()));
}
