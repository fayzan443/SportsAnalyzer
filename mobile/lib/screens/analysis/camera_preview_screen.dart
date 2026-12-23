import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/ekkou_theme.dart';
import '../../services/media_permission_service.dart';
import '../../widgets/ekkou_widgets.dart';

/// Live camera preview before recording — helps frame full-body shots.
class CameraPreviewScreen extends StatefulWidget {
  const CameraPreviewScreen({super.key});

  @override
  State<CameraPreviewScreen> createState() => _CameraPreviewScreenState();
}

class _CameraPreviewScreenState extends State<CameraPreviewScreen> {
  CameraController? _controller;
  var _ready = false;
  var _recording = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final ok = await MediaPermissionService.ensureConsent(context, MediaAccessKind.camera);
        if (!ok || !mounted) return;
        _initCamera();
      });
    }
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return;
      final ctrl = CameraController(cameras.first, ResolutionPreset.high, enableAudio: true);
      await ctrl.initialize();
      if (!mounted) return;
      setState(() {
        _controller = ctrl;
        _ready = true;
      });
    } catch (_) {}
  }

  Future<void> _record() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (_recording) {
      final file = await ctrl.stopVideoRecording();
      if (!mounted) return;
      context.pop(XFile(file.path));
      return;
    }
    await ctrl.startVideoRecording();
    setState(() => _recording = true);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return Scaffold(
        backgroundColor: EkkoUColors.surface,
        appBar: AppBar(title: const Text('Camera Preview')),
        body: Center(child: Text('Use file upload on web.', style: EkkoUText.bodyMd())),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('Frame Your Shot', style: EkkoUText.headlineMd(color: EkkoUColors.voltGreen)),
        leading: IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => context.pop()),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_ready && _controller != null)
            CameraPreview(_controller!)
          else
            const Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen)),
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: Column(
              children: [
                Text(
                  'Keep your full body in frame with good lighting',
                  textAlign: TextAlign.center,
                  style: EkkoUText.labelSm(color: Colors.white70),
                ),
                const SizedBox(height: 16),
                VoltButton(
                  label: _recording ? 'STOP & USE CLIP' : 'START RECORDING',
                  icon: _recording ? Icons.stop : Icons.videocam,
                  onPressed: _ready ? _record : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
