import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:followfocus/providers/tracking_provider.dart';
import 'package:followfocus/models/tracking_path.dart';

/// 视频预览播放器 — 显示视频 + 叠加追踪变换效果
class VideoPreviewPlayer extends StatefulWidget {
  final String videoPath;
  final TrackingState trackingState;
  final double videoFps;
  final int videoWidth;
  final int videoHeight;
  final VoidCallback? onPlayStateChanged;

  const VideoPreviewPlayer({
    super.key,
    required this.videoPath,
    required this.trackingState,
    required this.videoFps,
    required this.videoWidth,
    required this.videoHeight,
    this.onPlayStateChanged,
  });

  @override
  State<VideoPreviewPlayer> createState() => _VideoPreviewPlayerState();
}

class _VideoPreviewPlayerState extends State<VideoPreviewPlayer> {
  late VideoPlayerController _controller;
  bool _initialized = false;
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(File(widget.videoPath));
    _initializePlayer();
    _controller.addListener(_onPlayerUpdate);
  }

  Future<void> _initializePlayer() async {
    try {
      await _controller.initialize();
      if (mounted) {
        setState(() => _initialized = true);
      }
    } catch (e) {
      // 初始化失败
    }
  }

  void _onPlayerUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onPlayerUpdate);
    _controller.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    if (_controller.value.isPlaying) {
      _controller.pause();
      _showControls = true;
    } else {
      _controller.play();
      _showControls = false;
    }
    setState(() {});
    widget.onPlayStateChanged?.call();
  }

  void _seekTo(Duration position) {
    _controller.seekTo(position);
    setState(() {});
  }

  /// 根据当前播放位置计算帧索引
  int get _currentFrame {
    if (widget.videoFps <= 0) return 0;
    final positionMs = _controller.value.position.inMilliseconds;
    return ((positionMs / 1000.0) * widget.videoFps).round();
  }

  FrameTransform get _currentTransform {
    final path = widget.trackingState.trackingPath;
    if (path == null || path.transforms.isEmpty) {
      return FrameTransform.identity;
    }
    return path.transformForFrame(_currentFrame);
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return const Center(child: CircularProgressIndicator());
    }

    final hasTrackingPath = widget.trackingState.trackingPath != null &&
        widget.trackingState.trackingPath!.transforms.isNotEmpty;
    final transform = _currentTransform;

    return LayoutBuilder(
      builder: (context, constraints) {
        final widgetWidth = constraints.maxWidth;
        final widgetHeight = constraints.maxHeight;

        final translateX = -transform.dx * widgetWidth * transform.scale;
        final translateY = -transform.dy * widgetHeight * transform.scale;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 视频层（带变换）
            _buildVideoLayer(hasTrackingPath, transform, translateX, translateY),

            // 点击区域
            GestureDetector(
              onTap: _togglePlayPause,
              behavior: HitTestBehavior.opaque,
            ),

            // 播放大图标（暂停时显示）
            if (!_controller.value.isPlaying)
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.play_arrow, size: 36, color: Colors.white),
                ),
              ),

            // 底部控制栏
            if (_showControls || !_controller.value.isPlaying)
              _buildControlBar(),
          ],
        );
      },
    );
  }

  Widget _buildVideoLayer(
    bool hasTrackingPath,
    FrameTransform transform,
    double translateX,
    double translateY,
  ) {
    final videoWidget = VideoPlayer(_controller);

    if (!hasTrackingPath) return videoWidget;

    if (transform.scale > 1.0) {
      final matrix = Matrix4.identity();
      matrix.setEntry(0, 0, transform.scale);
      matrix.setEntry(1, 1, transform.scale);
      matrix.setEntry(0, 3, translateX);
      matrix.setEntry(1, 3, translateY);

      return ClipRect(
        child: Transform(
          alignment: Alignment.center,
          transform: matrix,
          child: videoWidget,
        ),
      );
    }

    return ClipRect(
      child: Transform.translate(
        offset: Offset(translateX, translateY),
        child: videoWidget,
      ),
    );
  }

  Widget _buildControlBar() {
    final duration = _controller.value.duration;
    final position = _controller.value.position;

    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.black.withAlpha(153),
              Colors.transparent,
            ],
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  _formatDuration(position),
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: Colors.white30,
                      thumbColor: Colors.white,
                    ),
                    child: Slider(
                      value: position.inMilliseconds.toDouble().clamp(
                        0.0,
                        duration.inMilliseconds.toDouble(),
                      ),
                      max: duration.inMilliseconds.toDouble(),
                      onChanged: (v) => _seekTo(Duration(milliseconds: v.round())),
                    ),
                  ),
                ),
                Text(
                  _formatDuration(duration),
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: Icon(
                    _controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                  ),
                  onPressed: _togglePlayPause,
                  iconSize: 28,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
