/// 缓动曲线类型
enum EasingCurve {
  linear,
  easeInOut,
  elastic;

  String get label {
    switch (this) {
      case EasingCurve.linear:
        return '线性';
      case EasingCurve.easeInOut:
        return '缓入缓出';
      case EasingCurve.elastic:
        return '弹性';
    }
  }
}

/// 画幅比例
enum OutputAspectRatio {
  ratio16_9,
  ratio9_16,
  ratio1_1;

  double get value {
    switch (this) {
      case OutputAspectRatio.ratio16_9:
        return 16 / 9;
      case OutputAspectRatio.ratio9_16:
        return 9 / 16;
      case OutputAspectRatio.ratio1_1:
        return 1.0;
    }
  }

  String get label {
    switch (this) {
      case OutputAspectRatio.ratio16_9:
        return '16:9 横屏';
      case OutputAspectRatio.ratio9_16:
        return '9:16 竖屏';
      case OutputAspectRatio.ratio1_1:
        return '1:1 方形';
    }
  }
}

/// 追踪参数
class TrackingParams {
  /// 目标人物 ID
  final String targetPersonId;

  /// 平滑度 0-100
  final double smoothness;

  /// 缩放级别（1.0, 1.2, 1.5）
  final double zoomLevel;

  /// 是否启用自动智能缩放
  final bool autoZoom;

  /// 缓动曲线
  final EasingCurve easingCurve;

  /// 画幅比例
  final OutputAspectRatio aspectRatio;

  /// 构图规则
  final CompositionRule compositionRule;

  /// 音乐节奏同步
  final bool rhythmSync;

  const TrackingParams({
    required this.targetPersonId,
    this.smoothness = 50.0,
    this.zoomLevel = 1.0,
    this.autoZoom = false,
    this.easingCurve = EasingCurve.linear,
    this.aspectRatio = OutputAspectRatio.ratio16_9,
    this.compositionRule = CompositionRule.center,
    this.rhythmSync = false,
  });

  /// 支持的缩放级别
  static const List<double> supportedZoomLevels = [1.0, 1.2, 1.5];

  TrackingParams copyWith({
    String? targetPersonId,
    double? smoothness,
    double? zoomLevel,
    bool? autoZoom,
    EasingCurve? easingCurve,
    OutputAspectRatio? aspectRatio,
    CompositionRule? compositionRule,
    bool? rhythmSync,
  }) {
    return TrackingParams(
      targetPersonId: targetPersonId ?? this.targetPersonId,
      smoothness: smoothness ?? this.smoothness,
      zoomLevel: zoomLevel ?? this.zoomLevel,
      autoZoom: autoZoom ?? this.autoZoom,
      easingCurve: easingCurve ?? this.easingCurve,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      compositionRule: compositionRule ?? this.compositionRule,
      rhythmSync: rhythmSync ?? this.rhythmSync,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'targetPersonId': targetPersonId,
      'smoothness': smoothness,
      'zoom': zoomLevel,
      'autoZoom': autoZoom,
      'easingCurve': easingCurve.name,
      'aspectRatio': aspectRatio.value,
      'compositionRule': compositionRule.name,
      'rhythmSync': rhythmSync,
    };
  }

  @override
  String toString() =>
      'TrackingParams(target: $targetPersonId, smoothness: $smoothness, zoom: ${zoomLevel}x, autoZoom: $autoZoom)';
}

/// 构图规则
enum CompositionRule {
  center,
  thirds,
  goldenRatio,
  auto;

  String get label {
    switch (this) {
      case CompositionRule.center: return '中心';
      case CompositionRule.thirds: return '三分法';
      case CompositionRule.goldenRatio: return '黄金比例';
      case CompositionRule.auto: return '自动';
    }
  }

  (double, double) get target {
    switch (this) {
      case CompositionRule.center: return (0.5, 0.5);
      case CompositionRule.thirds: return (1.0 / 3.0, 1.0 / 3.0);
      case CompositionRule.goldenRatio: return (0.382, 0.382);
      case CompositionRule.auto: return (0.5, 0.5);
    }
  }
}
