import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:followfocus/services/video_service.dart';

/// 导出状态
enum ExportStatus {
  /// 初始
  idle,

  /// 正在导出
  exporting,

  /// 导出完成
  completed,

  /// 导出失败
  error,

  /// 已取消
  cancelled,
}

/// 导出状态
class ExportState {
  final ExportStatus status;
  final double progress; // 0.0 - 1.0
  final String? outputPath;
  final String? errorMessage;

  const ExportState({
    this.status = ExportStatus.idle,
    this.progress = 0.0,
    this.outputPath,
    this.errorMessage,
  });

  ExportState copyWith({
    ExportStatus? status,
    double? progress,
    String? outputPath,
    String? errorMessage,
  }) {
    return ExportState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      outputPath: outputPath ?? this.outputPath,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// 导出 Provider
class ExportNotifier extends StateNotifier<ExportState> {
  final VideoService _videoService;

  ExportNotifier(this._videoService) : super(const ExportState());

  /// 开始导出
  Future<void> startExport({
    required String videoPath,
    required Map<String, dynamic> trackingPath,
    required String outputPath,
  }) async {
    state = state.copyWith(
      status: ExportStatus.exporting,
      progress: 0.0,
      errorMessage: null,
    );

    // 监听进度
    _videoService.exportProgressStream.listen((progress) {
      if (mounted) {
        state = state.copyWith(progress: progress);
      }
    });

    try {
      final resultPath = await _videoService.exportVideo(
        videoPath: videoPath,
        trackingPath: trackingPath,
        outputPath: outputPath,
      );

      if (mounted) {
        state = state.copyWith(
          status: ExportStatus.completed,
          progress: 1.0,
          outputPath: resultPath,
        );
      }
    } catch (e) {
      if (mounted) {
        state = state.copyWith(
          status: ExportStatus.error,
          errorMessage: '导出失败: $e',
        );
      }
    }
  }

  /// 取消导出
  Future<void> cancelExport() async {
    await _videoService.cancelExport();
    if (mounted) {
      state = state.copyWith(status: ExportStatus.cancelled);
    }
  }

  /// 重置
  void reset() {
    state = const ExportState();
  }
}

/// ExportNotifier Provider
final exportProvider =
    StateNotifierProvider<ExportNotifier, ExportState>((ref) {
  return ExportNotifier(VideoService());
});
