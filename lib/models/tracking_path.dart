/// 单帧的变换参数
class FrameTransform {
  /// 水平平移量（归一化，-0.5..0.5）
  final double dx;

  /// 垂直平移量（归一化，-0.5..0.5）
  final double dy;

  /// 缩放比（1.0-1.5）
  final double scale;

  const FrameTransform({
    required this.dx,
    required this.dy,
    required this.scale,
  });

  /// 从 Method Channel 返回的 Map 构造
  factory FrameTransform.fromMap(Map<String, dynamic> map) {
    return FrameTransform(
      dx: (map['dx'] as num).toDouble(),
      dy: (map['dy'] as num).toDouble(),
      scale: (map['scale'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'dx': dx,
      'dy': dy,
      'scale': scale,
    };
  }

  /// 无变换（原始位置，不缩放）
  static const FrameTransform identity = FrameTransform(
    dx: 0.0,
    dy: 0.0,
    scale: 1.0,
  );

  @override
  String toString() =>
      'FrameTransform(dx: ${dx.toStringAsFixed(3)}, dy: ${dy.toStringAsFixed(3)}, scale: ${scale.toStringAsFixed(2)})';
}

/// 完整追踪路径 — 所有帧的变换参数集合
class TrackingPath {
  /// 每帧对应的变换参数
  final List<FrameTransform> transforms;

  /// 视频总帧数
  final int totalFrames;

  const TrackingPath({
    required this.transforms,
    required this.totalFrames,
  });

  /// 获取指定帧的变换参数
  FrameTransform transformForFrame(int frameIndex) {
    if (frameIndex < 0 || frameIndex >= transforms.length) {
      return FrameTransform.identity;
    }
    return transforms[frameIndex];
  }

  /// 从 Method Channel 返回的 Map 构造
  factory TrackingPath.fromMap(Map<String, dynamic> map) {
    final List<dynamic> transformList = map['transforms'] as List<dynamic>;
    return TrackingPath(
      transforms: transformList
          .map(
            (e) => FrameTransform.fromMap(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      totalFrames: map['totalFrames'] as int,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'transforms': transforms.map((t) => t.toMap()).toList(),
      'totalFrames': totalFrames,
    };
  }

  /// 空路径（用于初始状态）
  static const TrackingPath empty = TrackingPath(
    transforms: [],
    totalFrames: 0,
  );

  @override
  String toString() =>
      'TrackingPath(frames: $totalFrames, transforms: ${transforms.length})';
}
