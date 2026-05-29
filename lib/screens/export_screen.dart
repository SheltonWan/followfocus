import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:gallery_saver/gallery_saver.dart';
import 'package:followfocus/providers/export_provider.dart';
import 'package:followfocus/providers/video_provider.dart';
import 'package:followfocus/providers/tracking_provider.dart';
import 'package:followfocus/utils/constants.dart';

/// 导出页 — 进度显示 + 完成状态
class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  bool _exportStarted = false;

  @override
  void initState() {
    super.initState();
    // 监听导出完成 — 在 initState 中注册，避免 build 中重复注册
    ref.listen<ExportState>(exportProvider, (prev, next) {
      if (prev?.status != ExportStatus.completed &&
          next.status == ExportStatus.completed) {
        HapticFeedback.heavyImpact();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startExport();
    });
  }

  Future<void> _startExport() async {
    if (_exportStarted) return;
    _exportStarted = true;

    final videoState = ref.read(videoProvider);
    final trackingState = ref.read(trackingProvider);
    final video = videoState.video;
    final trackingPath = trackingState.trackingPath;

    if (video == null || trackingPath == null) {
      ref.read(exportProvider.notifier).reset();
      return;
    }

    final dir = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final outputPath = '${dir.path}/followfocus_$timestamp.mp4';

    if (mounted) {
      await ref.read(exportProvider.notifier).startExport(
        videoPath: video.path,
        trackingPath: trackingPath.toMap(),
        outputPath: outputPath,
      );
      // 导出成功时触觉反馈在 ExportNotifier 中状态变为 completed 时处理
    }
  }

  Future<void> _saveToGallery() async {
    final exportState = ref.read(exportProvider);
    final path = exportState.outputPath;
    if (path == null) return;

    try {
      final success = await GallerySaver.saveVideo(path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success == true ? '已保存到相册' : '保存失败，请重试'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e')),
        );
      }
    }
  }

  Future<void> _share() async {
    final exportState = ref.read(exportProvider);
    final path = exportState.outputPath;
    if (path == null) return;

    try {
      await Share.shareXFiles([XFile(path)]);
    } catch (e) {
      // 用户取消分享
    }
  }

  @override
  Widget build(BuildContext context) {
    final exportState = ref.watch(exportProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: exportState.status != ExportStatus.exporting
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.go(AppConstants.editorRoute),
              )
            : null,
        title: const Text('导出'),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: _buildContent(exportState, theme),
        ),
      ),
    );
  }

  Widget _buildContent(ExportState state, ThemeData theme) {
    switch (state.status) {
      case ExportStatus.idle:
        return _buildIdleState(theme);
      case ExportStatus.exporting:
        return _buildExportingState(state, theme);
      case ExportStatus.completed:
        return _buildCompletedState(theme);
      case ExportStatus.error:
        return _buildErrorState(state, theme);
      case ExportStatus.cancelled:
        return _buildCancelledState(theme);
    }
  }

  Widget _buildIdleState(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 24),
        Text('准备导出...', style: theme.textTheme.bodyLarge),
      ],
    );
  }

  Widget _buildExportingState(ExportState state, ThemeData theme) {
    final progressPercent = (state.progress * 100).round();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 160,
          height: 160,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 160,
                height: 160,
                child: CircularProgressIndicator(
                  value: state.progress,
                  strokeWidth: 8,
                  strokeCap: StrokeCap.round,
                ),
              ),
              Text(
                '$progressPercent%',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        Text(
          '正在处理视频...',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withAlpha(179),
          ),
        ),
        const SizedBox(height: 32),
        OutlinedButton(
          onPressed: () {
            ref.read(exportProvider.notifier).cancelExport();
          },
          child: const Text('取消导出'),
        ),
      ],
    );
  }

  Widget _buildCompletedState(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.check_circle_outline, size: 80, color: Colors.green),
        const SizedBox(height: 16),
        Text(
          '导出完成!',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: FilledButton.icon(
            onPressed: _saveToGallery,
            icon: const Icon(Icons.save_alt_outlined),
            label: const Text('保存到相册'),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: _share,
            icon: const Icon(Icons.share_outlined),
            label: const Text('分享'),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => context.go(AppConstants.homeRoute),
          child: const Text('返回首页'),
        ),
      ],
    );
  }

  Widget _buildErrorState(ExportState state, ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.error_outline, size: 80, color: Colors.red),
        const SizedBox(height: 16),
        Text(
          '导出失败',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          state.errorMessage ?? '未知错误',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withAlpha(179),
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 32),
        FilledButton(
          onPressed: () {
            ref.read(exportProvider.notifier).reset();
            _exportStarted = false;
            _startExport();
          },
          child: const Text('重试'),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => context.go(AppConstants.editorRoute),
          child: const Text('返回编辑'),
        ),
      ],
    );
  }

  Widget _buildCancelledState(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cancel_outlined, size: 80, color: Colors.orange),
        const SizedBox(height: 16),
        Text(
          '导出已取消',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 32),
        FilledButton(
          onPressed: () {
            ref.read(exportProvider.notifier).reset();
            _exportStarted = false;
            _startExport();
          },
          child: const Text('重新导出'),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => context.go(AppConstants.editorRoute),
          child: const Text('返回编辑'),
        ),
      ],
    );
  }
}
