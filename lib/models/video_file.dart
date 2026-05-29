/// 视频文件信息模型
class VideoFile {
  final String path;
  final int durationMs;
  final int width;
  final int height;
  final double fps;

  const VideoFile({
    required this.path,
    required this.durationMs,
    required this.width,
    required this.height,
    required this.fps,
  });

  /// 从 Method Channel 返回的 Map 构造
  factory VideoFile.fromMap(Map<String, dynamic> map) {
    return VideoFile(
      path: map['path'] as String,
      durationMs: map['durationMs'] as int,
      width: map['width'] as int,
      height: map['height'] as int,
      fps: (map['fps'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'path': path,
      'durationMs': durationMs,
      'width': width,
      'height': height,
      'fps': fps,
    };
  }

  /// 宽高比
  double get aspectRatio => width / height;

  @override
  String toString() =>
      'VideoFile(path: $path, ${width}x$height, ${durationMs}ms, $fps fps)';
}
