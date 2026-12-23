import 'dart:convert';

/// Parses FastAPI error responses into user-friendly messages.
String parseApiError(dynamic body, {String fallback = 'Request failed'}) {
  if (body is! Map) return fallback;

  final detail = body['detail'];
  if (detail is String && detail.isNotEmpty) return detail;

  if (detail is List) {
    final messages = <String>[];
    for (final item in detail) {
      if (item is Map) {
        final loc = item['loc'];
        final field = loc is List && loc.isNotEmpty ? loc.last.toString() : 'field';
        final msg = item['msg']?.toString() ?? 'Invalid value';
        messages.add(_friendlyFieldMessage(field, msg, item['type']?.toString()));
      }
    }
    if (messages.isNotEmpty) return messages.join('\n');
  }

  final error = body['error'];
  if (error is String && error.isNotEmpty) return error;

  return fallback;
}

/// Decode API JSON safely. Detects HTML error pages (WAMP/Apache 404) that cause
/// "Unexpected character... DOCTYPE" crashes.
dynamic decodeApiJson(String body, {String fallbackMessage = 'Invalid API response'}) {
  var trimmed = body.trimLeft();
  // Strip UTF-8 BOM / PHP notice junk before the first JSON value.
  if (trimmed.isNotEmpty && trimmed.codeUnitAt(0) == 0xFEFF) {
    trimmed = trimmed.substring(1).trimLeft();
  }
  final jsonStart = trimmed.indexOf(RegExp(r'[\{\[]'));
  if (jsonStart > 0) {
    trimmed = trimmed.substring(jsonStart);
  }
  if (trimmed.isEmpty) {
    throw FormatException(fallbackMessage);
  }
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('<!doctype') || lower.startsWith('<html')) {
    throw FormatException(
      'API returned a web page instead of JSON. '
      'Wrong API URL in the app (not a health-page problem). '
      'On the login screen open API SERVER → USE PUBLIC SERVER. '
      'Expected base: http://149.102.159.253/sportsanalyzer/api/v1',
    );
  }
  return jsonDecode(trimmed);
}

String _friendlyFieldMessage(String field, String msg, String? type) {
  if (type == 'string_too_short' && field == 'password') {
    return 'Password must be at least 8 characters';
  }
  if (type == 'value_error' && field == 'email') {
    return 'Please enter a valid email address';
  }
  if (type == 'string_too_short' && field == 'name') {
    return 'Please enter your full name';
  }
  final label = switch (field) {
    'password' => 'Password',
    'email' => 'Email',
    'name' => 'Name',
    'otp_code' => 'Verification code',
    'user_video_id' => 'Your video',
    'comparison_video_id' => 'Reference video',
    'reference_video_id' => 'Library video',
    'sport_id' => 'Sport',
    'skill_id' => 'Skill',
    'keyframes' => 'Keyframes',
    'mode' => 'Analysis mode',
    _ => field,
  };

  final lower = msg.toLowerCase();
  if (type == 'uuid_parsing' || type == 'uuid_type' || lower.contains('uuid')) {
    return '$label is missing or invalid. Go back and select the video again.';
  }
  if (type == 'missing' || lower.contains('field required')) {
    return '$label is required. Go back and complete the previous step.';
  }
  if (type == 'string_type' || lower.contains('valid string')) {
    return '$label has an invalid value. Please try again.';
  }
  if (lower.contains('end must be greater')) {
    return 'End time must be after start on both clips.';
  }
  if (lower.contains('impact must')) {
    return 'Impact must be between start and end (or clear it on both clips).';
  }
  return '$label: $msg';
}

/// Maps analysis worker error strings into short athlete-facing copy.
String friendlyAnalysisError(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return 'Analysis failed. Please try again with a clearer video.';
  }
  final text = raw.trim();
  final lower = text.toLowerCase();

  if (lower.contains('not ready')) {
    return 'A video is still processing. Wait a moment, then try again.';
  }
  if (lower.contains('not found') && lower.contains('video')) {
    return 'A video file is missing. Re-upload both clips and try again.';
  }
  if (lower.contains('pose model') || lower.contains('mediapipe') || lower.contains('pose extraction')) {
    return 'Body tracking is unavailable on the server right now. Please try again shortly.';
  }
  if (lower.contains('enough body') ||
      (lower.contains('pose') && lower.contains('detect')) ||
      lower.contains('could not detect')) {
    return 'Could not see enough of your body. Film full-body, well lit, with a steady camera.';
  }
  if (lower.contains('json') || lower.contains('serializ') || lower.contains('float64') || lower.contains('numpy')) {
    return 'Report save failed due to a server data error. Please retry — this is usually temporary.';
  }
  if (lower.contains('openai') || lower.contains('narrative')) {
    return 'Scoring finished, but coaching tips failed. Retry to generate the full report.';
  }
  if (lower.contains('queue is full') || lower.contains('too many')) {
    return 'The analysis queue is busy. Please wait a minute and try again.';
  }
  if (lower.contains('ffmpeg') || lower.contains('transcode')) {
    return 'Video conversion failed. Try exporting the clip as MP4 and upload again.';
  }
  if (lower.contains('unsupported operand') ||
      lower.contains("str' and 'str") ||
      lower.contains('typeerror')) {
    return 'Something went wrong while finishing your report. Please retry analysis.';
  }
  if (text.length > 180) {
    return '${text.substring(0, 177)}…';
  }
  return text;
}
