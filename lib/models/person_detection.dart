import 'dart:ui';

/// 单个人物检测结果
class PersonDetection {
  /// 帧索引
  final int frameIndex;

  /// 边界框（相对坐标 0.0-1.0）
  final Rect bbox;

  /// 置信度 0.0-1.0
  final double confidence;

  /// 跨帧追踪 ID
  final String personId;

  const PersonDetection({
    required this.frameIndex,
    required this.bbox,
    required this.confidence,
    required this.personId,
  });

  /// 从 Method Channel 返回的 Map 构造
  factory PersonDetection.fromMap(Map<String, dynamic> map) {
    return PersonDetection(
      frameIndex: map['frameIndex'] as int,
      bbox: Rect.fromLTWH(
        (map['x'] as num).toDouble(),
        (map['y'] as num).toDouble(),
        (map['width'] as num).toDouble(),
        (map['height'] as num).toDouble(),
      ),
      confidence: (map['confidence'] as num).toDouble(),
      personId: map['personId'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'frameIndex': frameIndex,
      'x': bbox.left,
      'y': bbox.top,
      'width': bbox.width,
      'height': bbox.height,
      'confidence': confidence,
      'personId': personId,
    };
  }

  /// 边界框中心点
  Offset get center => Offset(
        bbox.left + bbox.width / 2,
        bbox.top + bbox.height / 2,
      );

  @override
  String toString() =>
      'PersonDetection(frame: $frameIndex, person: $personId, conf: ${confidence.toStringAsFixed(2)})';
}
