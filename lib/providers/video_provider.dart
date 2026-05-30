import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:followfocus/models/video_file.dart';
import 'package:followfocus/services/video_service.dart';

/// 视频选择状态
enum VideoStateStatus {
  /// 初始状态，未选择视频
  idle,

  /// 正在加载视频元数据
  loading,

  /// 视频已就绪
  ready,

  /// 错误状态
  error,
}

/// 视频状态
class VideoState {
  final VideoStateStatus status;
  final VideoFile? video;
  final String? errorMessage;

  const VideoState({
    this.status = VideoStateStatus.idle,
    this.video,
    this.errorMessage,
  });

  VideoState copyWith({
    VideoStateStatus? status,
    VideoFile? video,
    String? errorMessage,
  }) {
    return VideoState(
      status: status ?? this.status,
      video: video ?? this.video,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// 视频 Provider
class VideoNotifier extends StateNotifier<VideoState> {
  final VideoService _videoService;

  VideoNotifier(this._videoService) : super(const VideoState());

  /// 从文件路径加载视频
  Future<void> loadVideo(String filePath) async {
    debugPrint('[VideoProvider] loadVideo 开始, path=$filePath');

    if (!File(filePath).existsSync()) {
      debugPrint('[VideoProvider] 文件不存在: $filePath');
      state = state.copyWith(
        status: VideoStateStatus.error,
        errorMessage: '视频文件不存在',
      );
      return;
    }

    state = state.copyWith(status: VideoStateStatus.loading);
    debugPrint('[VideoProvider] 状态切换为 loading，即将调用 getVideoMetadata');

    try {
      final metadata = await _videoService.getVideoMetadata(filePath);
      debugPrint('[VideoProvider] getVideoMetadata 返回: $metadata');
      final videoFile = VideoFile.fromMap(metadata);
      debugPrint(
        '[VideoProvider] VideoFile 构建完成: durationMs=${videoFile.durationMs}, '
        'width=${videoFile.width}, height=${videoFile.height}, fps=${videoFile.fps}',
      );
      state = state.copyWith(
        status: VideoStateStatus.ready,
        video: videoFile,
        errorMessage: null,
      );
    } catch (e) {
      debugPrint('[VideoProvider] loadVideo 失败: $e');
      state = state.copyWith(
        status: VideoStateStatus.error,
        errorMessage: '无法读取视频信息: $e',
      );
    }
  }

  /// 重置到初始状态
  void reset() {
    state = const VideoState();
  }
}

/// VideoNotifier Provider
final videoProvider =
    StateNotifierProvider<VideoNotifier, VideoState>((ref) {
  return VideoNotifier(VideoService());
});
