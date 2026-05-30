import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:followfocus/models/person_detection.dart';
import 'package:followfocus/providers/video_provider.dart';
import 'package:followfocus/providers/tracking_provider.dart';
import 'package:followfocus/widgets/video_preview_player.dart';
import 'package:followfocus/widgets/person_bounding_box.dart';
import 'package:followfocus/widgets/smoothness_slider.dart';
import 'package:followfocus/widgets/zoom_selector.dart';
import 'package:followfocus/utils/constants.dart';
import 'package:followfocus/models/tracking_params.dart';

/// 编辑页 — 视频预览 + 人物选择 + 参数调节
class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  bool _isPreviewPlaying = false;
  /// VideoPreviewPlayer 通知的可播放状态（模拟器 HEVC 不可播放）
  bool _canPreview = false;

  @override
  void initState() {
    super.initState();
    debugPrint('[EditorScreen] initState 被调用');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      debugPrint('[EditorScreen] 首帧构建完成，准备启动人物检测');
      _startDetection();
    });
  }

  void _startDetection() {
    final videoState = ref.read(videoProvider);
    final video = videoState.video;
    debugPrint('[EditorScreen] _startDetection: videoState.status=${videoState.status.name}, '
        'hasVideo=${video != null}');
    if (video == null) {
      debugPrint('[EditorScreen] _startDetection: video 为 null，跳过检测');
      return;
    }

    debugPrint('[EditorScreen] 开始人物检测, videoPath=${video.path}');
    ref.read(trackingProvider.notifier).startDetection(video.path);
  }

  void _onPersonTap(String personId) {
    HapticFeedback.selectionClick();
    final tracking = ref.read(trackingProvider);
    if (tracking.selectedPersonId == personId) {
      ref.read(trackingProvider.notifier).deselectPerson();
    } else {
      ref.read(trackingProvider.notifier).selectPerson(personId);
      _recalculatePath();
    }
  }

  void _recalculatePath() {
    final videoState = ref.read(videoProvider);
    final trackingState = ref.read(trackingProvider);
    final video = videoState.video;
    if (video == null || trackingState.selectedPersonId == null) return;

    final totalFrames = (video.durationMs / 1000.0 * video.fps).round();
    ref.read(trackingProvider.notifier).calculatePath(
      videoWidth: video.width,
      videoHeight: video.height,
      totalFrames: totalFrames,
    );
  }

  void _togglePreview() {
    setState(() => _isPreviewPlaying = !_isPreviewPlaying);
  }

  void _onExportTap() {
    HapticFeedback.mediumImpact();
    context.go(AppConstants.exportRoute);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final videoState = ref.watch(videoProvider);
    final trackingState = ref.watch(trackingProvider);
    final video = videoState.video;

    debugPrint('[EditorScreen] build: videoState.status=${videoState.status.name}, '
        'hasVideo=${video != null}, trackingStatus=${trackingState.status.name}');

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go(AppConstants.homeRoute),
        ),
        title: const Text('编辑'),
        actions: [
          TextButton(
            onPressed: trackingState.selectedPersonId != null ? _onExportTap : null,
            child: const Text('导出'),
          ),
        ],
      ),
      body: video == null
          ? const Center(child: Text('视频加载失败'))
          : Column(
              children: [
                // 视频预览区域 — 按视频宽高比收缩，无黑边浪费
                AspectRatio(
                  aspectRatio: video.width / video.height,
                  child: Stack(
                    children: [
                      // 视频预览
                      VideoPreviewPlayer(
                        videoPath: video.path,
                        trackingState: trackingState,
                        videoFps: video.fps,
                        videoWidth: video.width,
                        videoHeight: video.height,
                        isPlaying: _isPreviewPlaying,
                        onPlayStateChanged: _togglePreview,
                        onCanPlayChanged: (can) => setState(() => _canPreview = can),
                      ),
                      // 人物边界框叠加层
                      if (trackingState.status == TrackingStatus.detected ||
                          trackingState.status == TrackingStatus.calculating ||
                          trackingState.status == TrackingStatus.ready ||
                          trackingState.status == TrackingStatus.error)
                        ..._buildBoundingBoxes(trackingState, video.width, video.height),
                      // 加载状态
                      if (trackingState.status == TrackingStatus.detecting)
                        _buildLoadingOverlay(theme),
                      // 无人物检测到
                      if (trackingState.status == TrackingStatus.error &&
                          trackingState.errorMessage == '未检测到人物')
                        _buildNoPersonOverlay(theme),
                      // 其他错误
                      if (trackingState.status == TrackingStatus.error &&
                          trackingState.errorMessage != '未检测到人物')
                        _buildErrorOverlay(theme, trackingState.errorMessage ?? ''),
                      // 未选中提示
                      if (trackingState.status == TrackingStatus.detected &&
                          trackingState.selectedPersonId == null)
                        _buildSelectHint(theme, video.width, video.height),
                      // 追踪路径计算中
                      if (trackingState.status == TrackingStatus.calculating)
                        _buildCalculatingOverlay(theme),
                    ],
                  ),
                ),
                // 控制面板 — 填满剩余空间
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 平滑度滑块
                          SmoothnessSlider(
                            value: trackingState.params.smoothness,
                            enabled: trackingState.selectedPersonId != null,
                            onChanged: (value) {
                              ref
                                  .read(trackingProvider.notifier)
                                  .updateSmoothness(value);
                              _recalculatePath();
                            },
                          ),
                          const SizedBox(height: 16),
                          // 缩放选择器
                          ZoomSelector(
                            selectedZoom: trackingState.params.zoomLevel,
                            autoZoom: trackingState.params.autoZoom,
                            enabled: trackingState.selectedPersonId != null,
                            onChanged: (zoom) {
                              ref
                                  .read(trackingProvider.notifier)
                                  .updateZoomLevel(zoom);
                              _recalculatePath();
                            },
                            onAutoZoomToggled: () {
                              ref
                                  .read(trackingProvider.notifier)
                                  .toggleAutoZoom();
                              _recalculatePath();
                            },
                          ),
                          const SizedBox(height: 12),
                          // 缓动曲线选择器（紧凑版）
                          _buildEasingSelector(theme, trackingState),
                          const SizedBox(height: 12),
                          // 构图规则选择器
                          _buildCompositionSelector(theme, trackingState),
                          const SizedBox(height: 8),
                          // 画幅比例选择器
                          _buildAspectRatioSelector(theme, trackingState),
                          const SizedBox(height: 8),
                          // 音乐节奏同步开关
                          _buildRhythmSyncToggle(theme, trackingState),
                          const SizedBox(height: 16),
                          // 操作按钮
                          Row(
                            children: [
                              Expanded(
                                child: Tooltip(
                                  message: _canPreview ? '' : '模拟器不支持视频预览',
                                  child: OutlinedButton.icon(
                                    onPressed: (_canPreview && trackingState.selectedPersonId != null)
                                        ? _togglePreview
                                        : null,
                                    icon: Icon(_isPreviewPlaying
                                        ? Icons.pause
                                        : Icons.play_arrow),
                                    label: Text(_isPreviewPlaying ? '暂停' : '预览'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: trackingState.selectedPersonId != null
                                      ? _onExportTap
                                      : null,
                                  icon: const Icon(Icons.file_download_outlined),
                                  label: const Text('导出'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  List<Widget> _buildBoundingBoxes(TrackingState trackingState, int videoWidth, int videoHeight) {
    if (trackingState.detections.isEmpty) return [];

    // 跨所有帧收集每个 personId 置信度最高的检测结果
    // 这样即使某人只在少数帧里出现也能显示识别框
    final bestPerPerson = <String, PersonDetection>{};
    for (final d in trackingState.detections) {
      final existing = bestPerPerson[d.personId];
      if (existing == null || d.confidence > existing.confidence) {
        bestPerPerson[d.personId] = d;
      }
    }

    final sortedIds = bestPerPerson.keys.toList()
      ..sort((a, b) => a.compareTo(b));

    return sortedIds.map((personId) {
      final detection = bestPerPerson[personId]!;
      final isSelected = personId == trackingState.selectedPersonId;
      return PersonBoundingBox(
        detection: detection,
        isSelected: isSelected,
        onTap: () => _onPersonTap(personId),
        colorIndex: personId.hashCode % _personColors.length,
        colors: _personColors,
        videoWidth: videoWidth,
        videoHeight: videoHeight,
      );
    }).toList();
  }

  Widget _buildLoadingOverlay(ThemeData theme) {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              '正在分析视频...',
              style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorOverlay(ThemeData theme, String message) {
    final trackingState = ref.read(trackingProvider);
    // 如果有已检测到的人物且有选中对象，优先重试路径计算；否则重新检测
    final canRetryPath = trackingState.detections.isNotEmpty &&
        trackingState.selectedPersonId != null;
    return Container(
      color: Colors.black54,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.white70),
            const SizedBox(height: 16),
            Text(
              message,
              style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: canRetryPath ? _recalculatePath : _startDetection,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white54),
              ),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoPersonOverlay(ThemeData theme) {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.person_off_outlined, size: 48, color: Colors.white54),
            const SizedBox(height: 16),
            Text(
              '未检测到人物',
              style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white70),
            ),
            const SizedBox(height: 8),
            Text(
              '请尝试其他视频',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white38),
            ),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () => context.go(AppConstants.homeRoute),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white54),
              ),
              child: const Text('选择其他视频'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalculatingOverlay(ThemeData theme) {
    return Positioned(
      top: 8,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Text(
                '正在计算追踪路径...',
                style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectHint(ThemeData theme, int videoWidth, int videoHeight) {
    return Positioned(
      bottom: 16,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '点击视频中的人物选择追踪目标',
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
          ),
        ),
      ),
    );
  }

  Widget _buildCompositionSelector(ThemeData theme, TrackingState trackingState) {
    final enabled = trackingState.selectedPersonId != null;
    return Row(
      children: [
        Text(
          '构图',
          style: theme.textTheme.titleSmall?.copyWith(
            color: enabled
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurface.withAlpha(100),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SegmentedButton<CompositionRule>(
            segments: CompositionRule.values
                .map((r) => ButtonSegment<CompositionRule>(
                      value: r,
                      label: Text(r.label, style: const TextStyle(fontSize: 10)),
                    ))
                .toList(),
            selected: {trackingState.params.compositionRule},
            onSelectionChanged: enabled
                ? (Set<CompositionRule> selection) {
                    if (selection.isNotEmpty) {
                      ref
                          .read(trackingProvider.notifier)
                          .updateCompositionRule(selection.first);
                      _recalculatePath();
                    }
                  }
                : null,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRhythmSyncToggle(ThemeData theme, TrackingState trackingState) {
    final enabled = trackingState.selectedPersonId != null;
    return Row(
      children: [
        Icon(Icons.music_note, size: 16, color: enabled ? theme.colorScheme.primary : theme.colorScheme.onSurface.withAlpha(77)),
        const SizedBox(width: 8),
        Text('节奏同步', style: theme.textTheme.bodySmall?.copyWith(
          color: enabled ? theme.colorScheme.onSurface : theme.colorScheme.onSurface.withAlpha(100),
        )),
        const Spacer(),
        SizedBox(
          height: 24,
          child: Switch(
            value: trackingState.params.rhythmSync,
            onChanged: enabled
                ? (_) {
                    ref.read(trackingProvider.notifier).toggleRhythmSync();
                    _recalculatePath();
                  }
                : null,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    );
  }

  static const List<Color> _personColors = [
    Color(0xFFFF6B6B),
    Color(0xFF4ECDC4),
    Color(0xFF45B7D1),
    Color(0xFF96CEB4),
    Color(0xFFFFEAA7),
    Color(0xFFDDA0DD),
    Color(0xFF98D8C8),
    Color(0xFFF7DC6F),
    Color(0xFFBB8FCE),
    Color(0xFF85C1E9),
  ];

  Widget _buildEasingSelector(ThemeData theme, TrackingState trackingState) {
    final enabled = trackingState.selectedPersonId != null;
    return Row(
      children: [
        Text(
          '缓动',
          style: theme.textTheme.titleSmall?.copyWith(
            color: enabled
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurface.withAlpha(100),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SegmentedButton<EasingCurve>(
            segments: EasingCurve.values
                .map((c) => ButtonSegment<EasingCurve>(
                      value: c,
                      label: Text(c.label, style: const TextStyle(fontSize: 11)),
                    ))
                .toList(),
            selected: {trackingState.params.easingCurve},
            onSelectionChanged: enabled
                ? (Set<EasingCurve> selection) {
                    if (selection.isNotEmpty) {
                      ref
                          .read(trackingProvider.notifier)
                          .updateEasingCurve(selection.first);
                      _recalculatePath();
                    }
                  }
                : null,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAspectRatioSelector(ThemeData theme, TrackingState trackingState) {
    final enabled = trackingState.selectedPersonId != null;
    return Row(
      children: [
        Text(
          '画幅',
          style: theme.textTheme.titleSmall?.copyWith(
            color: enabled
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurface.withAlpha(100),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SegmentedButton<OutputAspectRatio>(
            segments: OutputAspectRatio.values
                .map((r) => ButtonSegment<OutputAspectRatio>(
                      value: r,
                      label: Text(r.label, style: const TextStyle(fontSize: 11)),
                    ))
                .toList(),
            selected: {trackingState.params.aspectRatio},
            onSelectionChanged: enabled
                ? (Set<OutputAspectRatio> selection) {
                    if (selection.isNotEmpty) {
                      ref
                          .read(trackingProvider.notifier)
                          .updateAspectRatio(selection.first);
                    }
                  }
                : null,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ],
    );
  }
}
