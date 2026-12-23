import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/config.dart';
import '../core/ekkou_theme.dart';

/// Inline network video player with reliable play/pause controls.
class EkkoUVideoPlayer extends StatefulWidget {
  const EkkoUVideoPlayer({
    super.key,
    required this.url,
    this.height = 200,
    this.autoPlay = false,
    this.borderRadius = 12,
    this.deferLoad = false,
  });

  final String url;
  final double height;
  final bool autoPlay;
  final double borderRadius;
  final bool deferLoad;

  @override
  State<EkkoUVideoPlayer> createState() => _EkkoUVideoPlayerState();
}

class _EkkoUVideoPlayerState extends State<EkkoUVideoPlayer> {
  VideoPlayerController? _controller;
  var _initialized = false;
  var _error = false;
  var _loading = false;
  var _started = false;
  var _playQueued = false;

  @override
  void initState() {
    super.initState();
    if (!widget.deferLoad) {
      _started = true;
      _init();
    }
  }

  @override
  void didUpdateWidget(covariant EkkoUVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _disposeController();
      _started = !widget.deferLoad;
      if (_started) _init();
    }
  }

  Future<void> _init() async {
    final url = ApiConfig.resolveMediaUrl(widget.url);
    if (url.isEmpty) {
      if (mounted) setState(() => _error = true);
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _error = false;
        _initialized = false;
      });
    }
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    controller.addListener(_onTick);
    try {
      await controller.initialize();
      if (!mounted || _controller != controller) return;
      if (controller.value.duration > Duration.zero) {
        await controller.seekTo(Duration.zero);
      }
      if (!mounted || _controller != controller) return;
      await controller.setLooping(false);
      setState(() {
        _initialized = true;
        _loading = false;
      });
      if (widget.autoPlay || _playQueued) {
        _playQueued = false;
        await controller.play();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = true;
          _loading = false;
        });
      }
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  Future<void> _togglePlay() async {
    final c = _controller;
    if (!_started) {
      setState(() {
        _started = true;
        _playQueued = true;
      });
      await _init();
      return;
    }
    if (_loading) {
      _playQueued = true;
      return;
    }
    if (c == null || !_initialized) {
      _playQueued = true;
      await _init();
      return;
    }
    try {
      if (c.value.isPlaying) {
        await c.pause();
      } else {
        // Restart from beginning if ended.
        final pos = c.value.position;
        final dur = c.value.duration;
        if (dur > Duration.zero && pos >= dur - const Duration(milliseconds: 250)) {
          await c.seekTo(Duration.zero);
        }
        await c.play();
      }
    } catch (_) {
      // Re-init once if the controller went stale.
      _disposeController();
      _playQueued = true;
      _started = true;
      await _init();
    }
    if (mounted) setState(() {});
  }

  void _disposeController() {
    final c = _controller;
    _controller = null;
    c?.removeListener(_onTick);
    c?.dispose();
    _initialized = false;
    _error = false;
    _loading = false;
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  String _format(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final playing = _controller?.value.isPlaying == true;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: Container(
        height: widget.height,
        width: double.infinity,
        color: Colors.black,
        child: !_started
            ? InkWell(
                onTap: _togglePlay,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.play_circle_fill, color: EkkoUColors.voltGreen, size: 48),
                      const SizedBox(height: 8),
                      Text('Tap to play', style: EkkoUText.labelSm(color: Colors.white70)),
                    ],
                  ),
                ),
              )
            : _error
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Could not load video', style: EkkoUText.labelSm(color: EkkoUColors.error)),
                        TextButton(
                          onPressed: () {
                            _disposeController();
                            setState(() {
                              _started = true;
                              _error = false;
                            });
                            _init();
                          },
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : !_initialized || _controller == null
                    ? const Center(
                        child: CircularProgressIndicator(color: EkkoUColors.voltGreen),
                      )
                    : Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: SizedBox(
                                width: _controller!.value.size.width > 0
                                    ? _controller!.value.size.width
                                    : 16,
                                height: _controller!.value.size.height > 0
                                    ? _controller!.value.size.height
                                    : 9,
                                child: VideoPlayer(_controller!),
                              ),
                            ),
                          ),
                          // Large tap target for play/pause
                          Positioned.fill(
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: _togglePlay,
                                child: Center(
                                  child: AnimatedOpacity(
                                    opacity: playing ? 0.0 : 1.0,
                                    duration: const Duration(milliseconds: 150),
                                    child: const Icon(
                                      Icons.play_circle_fill,
                                      color: EkkoUColors.voltGreen,
                                      size: 56,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [
                                    Colors.black.withValues(alpha: 0.75),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(4, 12, 8, 4),
                                child: Row(
                                  children: [
                                    IconButton(
                                      icon: Icon(
                                        playing ? Icons.pause : Icons.play_arrow,
                                        color: Colors.white,
                                      ),
                                      onPressed: _togglePlay,
                                    ),
                                    Expanded(
                                      child: VideoProgressIndicator(
                                        _controller!,
                                        allowScrubbing: true,
                                        colors: const VideoProgressColors(
                                          playedColor: EkkoUColors.voltGreen,
                                          bufferedColor: Colors.white24,
                                          backgroundColor: Colors.white12,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${_format(_controller!.value.position)} / ${_format(_controller!.value.duration)}',
                                      style: EkkoUText.labelSm(color: Colors.white),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
      ),
    );
  }
}
