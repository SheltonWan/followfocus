import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  /// 外部控制播放/暂停（来自编辑页底部预览按钮）
  final bool isPlaying;

  /// 初始化完成后回调，通知调用方视频是否可以实际播放
  final ValueChanged<bool>? onCanPlayChanged;

  const VideoPreviewPlayer({
    super.key,
    required this.videoPath,
    required this.trackingState,
    required this.videoFps,
    required this.videoWidth,
    required this.videoHeight,
    this.onPlayStateChanged,
    this.isPlaying = false,
    this.onCanPlayChanged,
  });

  @override
  State<VideoPreviewPlayer> createState() => _VideoPreviewPlayerState();
}

class _VideoPreviewPlayerState extends State<VideoPreviewPlayer> {
  static const _videoChannel = MethodChannel('com.followfocus/video');

  VideoPlayerController? _controller;
  bool _initialized = false; // 视频播放器初始化完成
  bool _showControls = true;

  /// 当 VideoPlayerController 不可用时，回退到第一帧缩略图
  Uint8List? _thumbnailBytes;
  bool _usingThumbnail = false;

  @override
  void initState() {
    super.initState();
    debugPrint('[VideoPreviewPlayer] initState, path=${widget.videoPath}');
    _initializePlayer();
  }

  @override
  void didUpdateWidget(VideoPreviewPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 外部 isPlaying 变化时同步控制器（缩略图模式无需处理）
    if (!_usingThumbnail &&
        widget.isPlaying != oldWidget.isPlaying &&
        _controller != null) {
      if (widget.isPlaying) {
        _controller!.play();
        setState(() => _showControls = false);
      } else {
        _controller!.pause();
        setState(() => _showControls = true);
      }
    }
  }

  Future<void> _initializePlayer() async {
    // 先尝试视频播放器
    try {
      final controller = VideoPlayerController.file(File(widget.videoPath));
      controller.addListener(_onPlayerUpdate);

      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() => _controller = controller);

      debugPrint('[VideoPreviewPlayer] controller.initialize() 开始');
      await controller.initialize();
      debugPrint(
        '[VideoPreviewPlayer] controller.initialize() 成功, '
        'size=${controller.value.size}, duration=${controller.value.duration}',
      );
      if (mounted) {
        setState(() => _initialized = true);
        widget.onCanPlayChanged?.call(true); // 正常播放器可用
      }
      return;
    } catch (e) {
      debugPrint('[VideoPreviewPlayer] VideoPlayer 初始化失败: $e');
      _controller?.dispose();
      if (mounted) setState(() => _controller = null);
    }

    // 回退：通过原生 AVAssetImageGenerator 提取第一帧（支持 HEVC，绕过 AVPlayer 管道）
    debugPrint('[VideoPreviewPlayer] 回退到第一帧缩略图模式');
    try {
      final data = await _videoChannel.invokeMethod<Uint8List>(
        'getFirstFrame',
        {'videoPath': widget.videoPath},
      );
      if (data != null && mounted) {
        setState(() {
          _thumbnailBytes = data;
          _usingThumbnail = true;
          _initialized = true;
        });
        debugPrint('[VideoPreviewPlayer] 第一帧提取成功，${data.length} bytes');
        widget.onCanPlayChanged?.call(false); // 缩略图模式，无法播放
      }
    } catch (e) {
      debugPrint('[VideoPreviewPlayer] 第一帧提取失败: $e');
      if (mounted) setState(() => _initialized = true);
      widget.onCanPlayChanged?.call(false);
    }
  }

  void _onPlayerUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_onPlayerUpdate);
    _controller?.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    final c = _controller;
    if (c == null) return;
    if (c.value.isPlaying) {
      c.pause();
      _showControls = true;
    } else {
      c.play();
      _showControls = false;
    }
    setState(() {});
    widget.onPlayStateChanged?.call();
  }

  void _seekTo(Duration position) {
    _controller?.seekTo(position);
    setState(() {});
  }

  int get _currentFrame {
    if (widget.videoFps <= 0) return 0;
    final positionMs = _controller?.value.position.inMilliseconds ?? 0;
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

            // 播放大图标（暂停时显示，缩略图模式不显示）
            if (!_usingThumbnail && _controller?.value.isPlaying != true)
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

            // 底部控制栏（缩略图模式不显示）
            if (!_usingThumbnail &&
                (_showControls || _controller?.value.isPlaying != true))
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
    // 缩略图模式（iOS 模拟器 HEVC 回退）
    if (_usingThumbnail && _thumbnailBytes != null) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: Image.memory(
          _thumbnailBytes!,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
        ),
      );
    }

    final videoWidget = VideoPlayer(_controller!);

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
    final duration = _controller?.value.duration ?? Duration.zero;
    final position = _controller?.value.position ?? Duration.zero;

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
                    _controller?.value.isPlaying == true
                        ? Icons.pause
                        : Icons.play_arrow,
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
