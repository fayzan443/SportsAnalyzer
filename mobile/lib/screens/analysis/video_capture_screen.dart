import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/app_session_storage.dart';
import '../../services/media_permission_service.dart';
import '../../services/video_upload_service.dart';
import '../../widgets/ekkou_video_player.dart';
import '../../widgets/ekkou_widgets.dart';

/// Dual-video comparison: your performance vs a reference player clip you upload.
class VideoCaptureScreen extends StatefulWidget {
  const VideoCaptureScreen({super.key});

  @override
  State<VideoCaptureScreen> createState() => _VideoCaptureScreenState();
}

class _VideoCaptureScreenState extends State<VideoCaptureScreen> {
  final _uploader = VideoUploadService();
  final _session = AppSessionStorage();
  final _api = ApiClient();
  final _picker = ImagePicker();

  bool _contextReady = false;
  bool _busy = false;
  String _statusMessage = '';
  double _progress = 0;
  Map<String, dynamic> _analysisContext = {};

  String? _selfVideoId;
  String? _selfFilename;
  String? _selfStreamUrl;
  double? _selfDuration;
  String? _referenceVideoId;
  String? _referenceFilename;
  String? _referenceStreamUrl;
  double? _referenceDuration;
  @override
  void initState() {
    super.initState();
    _session.setOnboardingStep(AppSessionStorage.stepVideo);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadContext());
  }

  Future<void> _loadContext() async {
    final fromRoute = GoRouterState.of(context).extra;
    if (fromRoute is Map && fromRoute.isNotEmpty) {
      _analysisContext = Map<String, dynamic>.from(fromRoute);
      await _session.saveAnalysisContext(_analysisContext);
    } else {
      _analysisContext = await _session.getAnalysisContext() ?? {};
    }
    if (mounted) setState(() => _contextReady = true);
  }

  Future<Uint8List?> _pickVideoBytes({required bool fromCamera}) async {
    if (!kIsWeb) {
      final kind = fromCamera ? MediaAccessKind.camera : MediaAccessKind.gallery;
      final ok = await MediaPermissionService.ensureConsent(context, kind);
      if (!ok) return null;
    }
    if (fromCamera) {
      if (kIsWeb) {
        _showError('Camera recording is not available in the browser. Upload a file instead.');
        return null;
      }
      final file = await _picker.pickVideo(
        source: ImageSource.camera,
        maxDuration: const Duration(seconds: 120),
      );
      if (file == null) return null;
      return file.readAsBytes();
    }

    if (kIsWeb) {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.video,
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return null;
      final picked = result.files.single;
      if (picked.bytes == null || picked.bytes!.isEmpty) {
        _showError('Could not read the selected video file.');
        return null;
      }
      return picked.bytes;
    }

    final file = await _picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 120),
    );
    if (file == null) return null;
    return file.readAsBytes();
  }

  Future<void> _uploadSelf({bool fromCamera = false}) async {
    if (_busy) return;
    final sportId = _analysisContext['sport_id']?.toString();
    final skillId = _analysisContext['skill_id']?.toString();
    if (sportId == null || skillId == null) {
      _showError('Select a sport and skill first.');
      return;
    }

    final bytes = await _pickVideoBytes(fromCamera: fromCamera);
    if (bytes == null || !mounted) return;

    final filename = fromCamera ? 'my-recording.mp4' : 'my-performance.mp4';
    await _uploadVideo(
      bytes: bytes,
      filename: filename,
      videoType: 'user',
      onDone: (result) => setState(() {
        _selfVideoId = result.id;
        _selfFilename = result.filename;
        _selfStreamUrl = result.streamUrl;
        _selfDuration = result.durationSeconds;
      }),
    );
  }

  Future<void> _uploadReference({bool fromCamera = false}) async {
    if (_busy) return;
    final sportId = _analysisContext['sport_id']?.toString();
    final skillId = _analysisContext['skill_id']?.toString();
    if (sportId == null || skillId == null) {
      _showError('Select a sport and skill first.');
      return;
    }

    final bytes = await _pickVideoBytes(fromCamera: fromCamera);
    if (bytes == null || !mounted) return;

    final filename = fromCamera ? 'player-recording.mp4' : 'player-reference.mp4';
    await _uploadVideo(
      bytes: bytes,
      filename: filename,
      videoType: 'comparison',
      onDone: (result) => setState(() {
        _referenceVideoId = result.id;
        _referenceFilename = result.filename;
        _referenceStreamUrl = result.streamUrl;
        _referenceDuration = result.durationSeconds;
      }),
    );
  }

  Future<void> _uploadVideo({
    required Uint8List bytes,
    required String filename,
    required String videoType,
    required void Function(UploadResult result) onDone,
  }) async {
    setState(() {
      _busy = true;
      _progress = 0;
      _statusMessage = 'Uploading...';
    });

    try {
      final result = await _uploader.uploadAndProcess(
        bytes: bytes,
        filename: filename,
        videoType: videoType,
        sportId: _analysisContext['sport_id']?.toString(),
        skillId: _analysisContext['skill_id']?.toString(),
        onProgress: (p, msg) {
          if (mounted) {
            setState(() {
              _progress = p;
              _statusMessage = msg;
            });
          }
        },
      );
      onDone(result);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${videoType == 'user' ? 'Your' : 'Reference'} video ready')),
        );
      }
    } on UploadException catch (e) {
      _showError(e.message);
    } catch (e) {
      _showError(e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = 0;
          _statusMessage = '';
        });
      }
    }
  }

  Future<void> _pickExistingSelf() async {
    if (_busy) return;
    final picked = await _showVideoPickerSheet(
      title: 'Your uploaded clips',
      emptyMessage: 'No ready performance clips yet. Upload or record one first.',
      loader: () async {
        final resp = await _api.get('/videos/user', auth: true);
        if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
        final list = jsonDecode(resp.body) as List;
        return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).where((v) => v['status'] == 'ready').toList();
      },
      labelOf: (v) => v['original_filename']?.toString() ?? 'Performance clip',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selfVideoId = picked['id']?.toString();
      _selfFilename = picked['original_filename']?.toString() ?? 'Existing clip';
      _selfStreamUrl = picked['stream_url']?.toString();
      _selfDuration = (picked['duration_seconds'] as num?)?.toDouble();
    });
  }

  Future<Map<String, dynamic>?> _showVideoPickerSheet({
    required String title,
    required String emptyMessage,
    required Future<List<Map<String, dynamic>>> Function() loader,
    required String Function(Map<String, dynamic>) labelOf,
  }) async {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: EkkoUColors.surface,
      isScrollControlled: true,
      builder: (ctx) {
        return FutureBuilder<List<Map<String, dynamic>>>(
          future: loader(),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 200,
                child: Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen)),
              );
            }
            if (snap.hasError) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load videos: ${snap.error}', style: EkkoUText.bodyMd(color: EkkoUColors.error)),
              );
            }
            final items = snap.data ?? [];
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.55,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Text(title, style: EkkoUText.headlineMd(color: Colors.white)),
                    ),
                    if (items.isEmpty)
                      Expanded(
                        child: Center(child: Text(emptyMessage, style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant), textAlign: TextAlign.center)),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final v = items[i];
                            final dur = (v['duration_seconds'] as num?)?.toDouble();
                            return ListTile(
                              title: Text(labelOf(v), style: EkkoUText.bodyMd(color: Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                dur != null ? '${dur.toStringAsFixed(1)}s' : (v['status']?.toString() ?? ''),
                                style: EkkoUText.labelSm(),
                              ),
                              onTap: () => Navigator.pop(ctx, v),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _startComparison() async {
    if (_selfVideoId == null || _referenceVideoId == null) {
      _showError('Select both your video and a player reference.');
      return;
    }

    if (!mounted) return;
    context.push('/analyze/keyframes', extra: {
      'mode': 'custom',
      'user_video_id': _selfVideoId,
      'comparison_video_id': _referenceVideoId,
      'user_video_url': ApiConfig.resolveMediaUrl(_selfStreamUrl),
      'reference_video_url': ApiConfig.resolveMediaUrl(_referenceStreamUrl),
      'user_duration': _selfDuration,
      'reference_duration': _referenceDuration,
      'sport_id': _analysisContext['sport_id']?.toString(),
      'skill_id': _analysisContext['skill_id']?.toString(),
    });
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }


  @override
  Widget build(BuildContext context) {
    if (!_contextReady) {
      return const Scaffold(
        backgroundColor: EkkoUColors.surface,
        body: Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen)),
      );
    }

    final sportName = (_analysisContext['sport_name'] as String? ?? '').toUpperCase();
    final skillName = _analysisContext['skill_name'] as String? ?? '';
    final missingContext = _analysisContext['sport_id'] == null || _analysisContext['skill_id'] == null;
    final canCompare = _selfVideoId != null && _referenceVideoId != null && !_busy;

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: const EkkoUHeader(showAvatar: true),
      body: Column(
        children: [
          if (_busy)
            Material(
              color: EkkoUColors.surfaceVariant,
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: EkkoUColors.voltGreen),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _statusMessage.isNotEmpty ? _statusMessage : 'Uploading…',
                            style: EkkoUText.labelMd(color: Colors.white),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${(_progress * 100).clamp(0, 100).toInt()}%',
                          style: EkkoUText.labelMd(color: EkkoUColors.voltGreen),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _progress > 0 ? _progress.clamp(0.0, 1.0) : null,
                        minHeight: 6,
                        color: EkkoUColors.voltGreen,
                        backgroundColor: EkkoUColors.surface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              children: [
                Text('Add your videos', style: EkkoUText.headlineLg(color: Colors.white)),
                const SizedBox(height: 6),
                Text(
                  'Add your clip and a player reference. Then continue to build your report.',
                  style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                ),
                if (sportName.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('$sportName · $skillName', style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant)),
                ],
                if (missingContext) ...[
                  const SizedBox(height: 16),
                  GlassPanel(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Choose a sport and skill first', style: EkkoUText.bodyMd(color: EkkoUColors.error)),
                        const SizedBox(height: 8),
                        VoltButton(
                          label: 'SELECT SPORT',
                          icon: Icons.sports,
                          onPressed: () => context.go('/analyze/sport'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                _VideoSlot(
                  title: '1. Your video',
                  subtitle: _labelFor(_selfFilename, empty: 'Not added yet'),
                  ready: _selfVideoId != null,
                  busy: _busy,
                  streamUrl: _selfStreamUrl,
                  buttonLabel: _selfVideoId == null ? 'Add video' : 'Change video',
                  onPressed: missingContext ? null : () => _showAddOptions(isSelf: true),
                ),
                const SizedBox(height: 16),
                _VideoSlot(
                  title: '2. Player reference',
                  subtitle: _labelFor(_referenceFilename, empty: 'Not added yet'),
                  ready: _referenceVideoId != null,
                  busy: _busy,
                  streamUrl: _referenceStreamUrl,
                  buttonLabel: _referenceVideoId == null ? 'Add video' : 'Change video',
                  onPressed: missingContext ? null : () => _showAddOptions(isSelf: false),
                ),
                const SizedBox(height: 28),
                VoltButton(
                  label: _busy
                      ? 'UPLOADING…'
                      : (_selfVideoId == null || _referenceVideoId == null)
                          ? 'ADD BOTH VIDEOS TO CONTINUE'
                          : 'CONTINUE',
                  icon: Icons.arrow_forward,
                  enabled: canCompare,
                  onPressed: canCompare ? _startComparison : null,
                ),
                if (!context.watch<AuthProvider>().onboardingCompleted) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              await context.read<AuthProvider>().updateProfile({'onboarding_completed': true});
                              await _session.clearOnboarding();
                              if (context.mounted) context.go('/home');
                            },
                      child: Text('Skip for now', style: EkkoUText.labelMd(color: EkkoUColors.onSurfaceVariant)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _labelFor(String? filename, {required String empty}) {
    if (filename == null || filename.isEmpty) return empty;
    return filename;
  }

  Future<void> _showAddOptions({required bool isSelf}) async {
    if (_busy) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: EkkoUColors.surface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isSelf ? 'Add your video' : 'Add player reference',
                style: EkkoUText.headlineMd(color: Colors.white),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.upload_file, color: EkkoUColors.voltGreen),
                title: Text('Choose from gallery', style: EkkoUText.bodyMd(color: Colors.white)),
                onTap: () => Navigator.pop(ctx, 'upload'),
              ),
              if (!kIsWeb)
                ListTile(
                  leading: const Icon(Icons.videocam, color: EkkoUColors.voltGreen),
                  title: Text('Record now', style: EkkoUText.bodyMd(color: Colors.white)),
                  onTap: () => Navigator.pop(ctx, 'record'),
                ),
              ListTile(
                leading: const Icon(Icons.folder_open, color: EkkoUColors.voltGreen),
                title: Text(
                  'Use a previous upload',
                  style: EkkoUText.bodyMd(color: Colors.white),
                ),
                onTap: () => Navigator.pop(ctx, 'existing'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    if (isSelf) {
      if (choice == 'upload') await _uploadSelf();
      if (choice == 'record') {
        if (!mounted) return;
        final file = await context.push<XFile>('/analyze/camera');
        if (file == null || !mounted) return;
        await _uploadVideo(
          bytes: await file.readAsBytes(),
          filename: 'my-recording.mp4',
          videoType: 'user',
          onDone: (result) => setState(() {
            _selfVideoId = result.id;
            _selfFilename = result.filename;
            _selfStreamUrl = result.streamUrl;
            _selfDuration = result.durationSeconds;
          }),
        );
      }
      if (choice == 'existing') await _pickExistingSelf();
      return;
    }

    if (choice == 'upload') {
      await _uploadReference();
    } else if (choice == 'record') {
      await _uploadReference(fromCamera: true);
    } else if (choice == 'existing') {
      await _pickMineReferenceOnly();
    }
  }

  Future<void> _pickMineReferenceOnly() async {
    final picked = await _showVideoPickerSheet(
      title: 'Your reference clips',
      emptyMessage: 'No ready reference uploads yet.',
      loader: () async {
        final resp = await _api.get('/videos/comparison', auth: true);
        if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
        final list = jsonDecode(resp.body) as List;
        return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).where((v) => v['status'] == 'ready').toList();
      },
      labelOf: (v) => v['original_filename']?.toString() ?? 'Reference clip',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _referenceVideoId = picked['id']?.toString();
      _referenceFilename = picked['original_filename']?.toString() ?? 'Existing reference';
      _referenceStreamUrl = picked['stream_url']?.toString();
      _referenceDuration = (picked['duration_seconds'] as num?)?.toDouble();
    });
  }
}

class _VideoSlot extends StatelessWidget {
  const _VideoSlot({
    required this.title,
    required this.subtitle,
    required this.ready,
    required this.busy,
    required this.buttonLabel,
    this.streamUrl,
    this.onPressed,
  });

  final String title;
  final String subtitle;
  final bool ready;
  final bool busy;
  final String buttonLabel;
  final String? streamUrl;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ready ? Icons.check_circle : Icons.videocam_outlined,
                color: ready ? EkkoUColors.voltGreen : EkkoUColors.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                    Text(subtitle, style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant), maxLines: 2),
                  ],
                ),
              ),
            ],
          ),
          if (streamUrl != null && streamUrl!.isNotEmpty && !busy) ...[
            const SizedBox(height: 12),
            EkkoUVideoPlayer(url: streamUrl!, height: 160, autoPlay: false, deferLoad: true),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: busy ? null : onPressed,
              icon: Icon(ready ? Icons.swap_horiz : Icons.add, size: 18),
              label: Text(buttonLabel),
              style: OutlinedButton.styleFrom(
                foregroundColor: EkkoUColors.voltGreen,
                side: const BorderSide(color: EkkoUColors.outlineMuted),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
