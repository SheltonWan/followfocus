import 'dart:ui';

/// Dart 扩展方法
extension RectExtension on Rect {
  /// 边界框中心点
  Offset get center => Offset(left + width / 2, top + height / 2);
}

/// Duration 扩展
extension DurationExtension on Duration {
  /// 格式化为 mm:ss
  String get formatted => '${inMinutes.toString().padLeft(2, '0')}:${(inSeconds % 60).toString().padLeft(2, '0')}';
}

/// double 扩展
extension DoubleExtension on double {
  /// 钳制在 [min, max] 范围内
  double clampRange(double min, double max) => this < min ? min : (this > max ? max : this);
}
