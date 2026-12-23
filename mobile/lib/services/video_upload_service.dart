import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api_client.dart';
import '../core/api_errors.dart';
import '../core/config.dart';

/// Uploads a video file to EkkoU storage and waits until processing is ready.
class VideoUploadService {
  VideoUploadService({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// [videoType] is `user` or `comparison`.
  Future<UploadResult> uploadAndProcess({
    required Uint8List bytes,
    required String filename,
    required String videoType,
    String? sportId,
    String? skillId,
    void Function(double progress, String message)? onProgress,
  }) async {
    final safeName = filename.toLowerCase().endsWith('.mp4') ? filename : '$filename.mp4';

    onProgress?.call(0.1, 'Preparing upload...');

    // Use chunked upload for large files (>8 MB) in local dev mode
    if (bytes.length > 8 * 1024 * 1024) {
      return _uploadChunked(
        bytes: bytes,
        filename: safeName,
        videoType: videoType,
        sportId: sportId,
        skillId: skillId,
        onProgress: onProgress,
      );
    }

    final presignResp = await _api.post('/videos/presign', {
      'filename': safeName,
      'content_type': 'video/mp4',
      'video_type': videoType,
      if (sportId != null) 'sport_id': sportId,
      if (skillId != null) 'skill_id': skillId,
    });

    if (presignResp.statusCode != 200) {
      throw UploadException('Upload presign failed (${presignResp.statusCode}).');
    }

    final presign = jsonDecode(presignResp.body) as Map<String, dynamic>;
    onProgress?.call(0.35, 'Uploading video...');

    final uploadUrl = ApiConfig.resolveMediaUrl(presign['upload_url'] as String?);
    if (uploadUrl.isEmpty) {
      throw UploadException('Upload URL missing from server response.');
    }

    final token = await _api.token;
    final uploadResp = await http.put(
      Uri.parse(uploadUrl),
      body: bytes,
      headers: {
        'Content-Type': 'video/mp4',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      },
    ).timeout(ApiClient.uploadTimeout);
    if (uploadResp.statusCode < 200 || uploadResp.statusCode >= 300) {
      final p = Uri.tryParse(uploadUrl)?.path ?? '';
      throw UploadException('Video upload failed (${uploadResp.statusCode}) at $p');
    }

    onProgress?.call(0.55, 'Registering video...');
    final registerPath = videoType == 'comparison' ? '/videos/comparison' : '/videos/user';
    final regResp = await _api.post(registerPath, {
      's3_key': presign['s3_key'],
      'original_filename': safeName,
      'mime_type': 'video/mp4',
      if (sportId != null) 'sport_id': sportId,
      if (skillId != null) 'skill_id': skillId,
    });

    if (regResp.statusCode != 200) {
      var detail = 'Video registration failed (${regResp.statusCode}).';
      try {
        final err = decodeApiJson(regResp.body);
        detail = parseApiError(err, fallback: detail);
      } catch (_) {
        final snippet = regResp.body.trim();
        if (snippet.isNotEmpty) {
          detail = '$detail ${snippet.length > 120 ? snippet.substring(0, 120) : snippet}';
        }
      }
      throw UploadException(detail);
    }

    final video = jsonDecode(regResp.body) as Map<String, dynamic>;
    final videoId = video['id'].toString();

    onProgress?.call(0.7, 'Processing video...');
    final ready = await _waitForReady(videoId, videoType, onProgress);
    if (!ready) {
      final errResp = await _api.get('/videos/$videoType/$videoId');
      var err = 'Video processing failed.';
      if (errResp.statusCode == 200) {
        final v = jsonDecode(errResp.body) as Map<String, dynamic>;
        err = v['processing_error']?.toString() ?? err;
      }
      throw UploadException(err);
    }

    onProgress?.call(1.0, 'Video ready');
    final detailResp = await _api.get('/videos/$videoType/$videoId');
    Map<String, dynamic> detail = video;
    if (detailResp.statusCode == 200) {
      detail = jsonDecode(detailResp.body) as Map<String, dynamic>;
    }
    return UploadResult(
      id: videoId,
      filename: safeName,
      durationSeconds: (detail['duration_seconds'] as num?)?.toDouble(),
      streamUrl: ApiConfig.resolveMediaUrl(detail['stream_url'] as String?),
      thumbnailUrl: ApiConfig.resolveMediaUrl(detail['thumbnail_url'] as String?),
      videoType: videoType,
    );
  }

  Future<bool> _waitForReady(
    String videoId,
    String videoType,
    void Function(double progress, String message)? onProgress,
  ) async {
    for (var i = 0; i < 60; i++) {
      await Future.delayed(const Duration(seconds: 1));
      final resp = await _api.get('/videos/$videoType/$videoId');
      if (resp.statusCode != 200) continue;
      final video = jsonDecode(resp.body) as Map<String, dynamic>;
      final status = video['status'] as String? ?? '';
      if (status == 'ready') return true;
      if (status == 'failed') return false;
      onProgress?.call(0.7 + (i / 60) * 0.25, 'Processing... ($status)');
    }
    return false;
  }

  Future<UploadResult> _uploadChunked({
    required Uint8List bytes,
    required String filename,
    required String videoType,
    String? sportId,
    String? skillId,
    void Function(double progress, String message)? onProgress,
  }) async {
    const chunkSize = 5 * 1024 * 1024;
    final initResp = await _api.post('/videos/multipart/init', {
      'filename': filename,
      'content_type': 'video/mp4',
      'video_type': videoType,
      if (sportId != null) 'sport_id': sportId,
      if (skillId != null) 'skill_id': skillId,
      'total_size': bytes.length,
    });
    if (initResp.statusCode != 200) throw UploadException('Chunk upload init failed.');
    final init = jsonDecode(initResp.body) as Map<String, dynamic>;
    final uploadId = init['upload_id'] as String;
    final s3Key = init['s3_key'] as String;
    final totalChunks = (bytes.length / chunkSize).ceil();

    for (var i = 0; i < totalChunks; i++) {
      final start = i * chunkSize;
      final end = (start + chunkSize > bytes.length) ? bytes.length : start + chunkSize;
      final chunk = bytes.sublist(start, end);
      onProgress?.call(0.1 + (i / totalChunks) * 0.5, 'Uploading chunk ${i + 1}/$totalChunks...');
      final putResp = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/videos/multipart/$uploadId/$i'),
        body: chunk,
        headers: {
          'Content-Type': 'application/octet-stream',
          if (await _api.token != null) 'Authorization': 'Bearer ${await _api.token}',
        },
      ).timeout(ApiClient.uploadTimeout);
      if (putResp.statusCode < 200 || putResp.statusCode >= 300) {
        throw UploadException('Chunk $i upload failed.');
      }
    }

    onProgress?.call(0.7, 'Finalizing upload...');
    final completeResp = await _api.post('/videos/multipart/complete', {
      'upload_id': uploadId,
      's3_key': s3Key,
      'video_type': videoType,
      'original_filename': filename,
      'mime_type': 'video/mp4',
      if (sportId != null) 'sport_id': sportId,
      if (skillId != null) 'skill_id': skillId,
      'file_size_bytes': bytes.length,
      'total_chunks': totalChunks,
    });
    if (completeResp.statusCode != 200) throw UploadException('Chunk upload finalize failed.');
    final video = jsonDecode(completeResp.body) as Map<String, dynamic>;
    final videoId = video['id'].toString();
    final ready = await _waitForReady(videoId, videoType, onProgress);
    if (!ready) throw UploadException('Video processing failed.');
    onProgress?.call(1.0, 'Video ready');
    return UploadResult(
      id: videoId,
      filename: filename,
      durationSeconds: (video['duration_seconds'] as num?)?.toDouble(),
      streamUrl: ApiConfig.resolveMediaUrl(video['stream_url'] as String?),
      thumbnailUrl: ApiConfig.resolveMediaUrl(video['thumbnail_url'] as String?),
      videoType: videoType,
    );
  }
}

class UploadResult {
  const UploadResult({
    required this.id,
    required this.filename,
    this.durationSeconds,
    this.streamUrl,
    this.thumbnailUrl,
    this.videoType = 'user',
  });
  final String id;
  final String filename;
  final double? durationSeconds;
  final String? streamUrl;
  final String? thumbnailUrl;
  final String videoType;
}

class UploadException implements Exception {
  UploadException(this.message);
  final String message;
  @override
  String toString() => message;
}
