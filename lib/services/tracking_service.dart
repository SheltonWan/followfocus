import 'package:flutter/services.dart';
import 'package:followfocus/models/person_detection.dart';
import 'package:followfocus/models/tracking_path.dart';
import 'package:followfocus/models/tracking_params.dart';
import 'package:followfocus/utils/constants.dart';

/// 追踪服务 — 封装 Method Channel 调用
class TrackingService {
  static const MethodChannel _channel = MethodChannel(AppConstants.trackingChannel);

  /// 检测视频中所有人物
  /// [videoPath] 视频文件路径
  /// [sampleRate] 每 N 帧检测一次，默认 5
  Future<List<PersonDetection>> detectPersons({
    required String videoPath,
    int sampleRate = AppConstants.defaultSampleRate,
  }) async {
    try {
      final result = await _channel.invokeMethod('detectPersons', {
        'videoPath': videoPath,
        'sampleRate': sampleRate,
      });

      if (result == null) return [];

      final List<dynamic> list = result as List<dynamic>;
      return list
          .map(
            (e) => PersonDetection.fromMap(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (e) {
      throw TrackingException('人物检测失败: $e');
    }
  }

  /// 计算追踪路径
  /// [detections] 人物检测结果列表
  /// [params] 追踪参数
  /// [videoWidth] 视频宽度
  /// [videoHeight] 视频高度
  /// [totalFrames] 视频总帧数
  Future<TrackingPath> calculatePath({
    required List<PersonDetection> detections,
    required TrackingParams params,
    required int videoWidth,
    required int videoHeight,
    required int totalFrames,
  }) async {
    try {
      final result = await _channel.invokeMethod('calculatePath', {
        'detections': detections.map((d) => d.toMap()).toList(),
        'targetId': params.targetPersonId,
        'smoothness': params.smoothness,
        'zoom': params.zoomLevel,
        'autoZoom': params.autoZoom,
        'easingCurve': params.easingCurve.name,
        'compositionRule': params.compositionRule.name,
        'rhythmSync': params.rhythmSync,
        'videoWidth': videoWidth,
        'videoHeight': videoHeight,
        'totalFrames': totalFrames,
      });

      if (result == null) {
        throw TrackingException('追踪路径计算返回空结果');
      }

      return TrackingPath.fromMap(Map<String, dynamic>.from(result as Map));
    } catch (e) {
      if (e is TrackingException) rethrow;
      throw TrackingException('追踪路径计算失败: $e');
    }
  }

  /// 取消正在进行的检测
  Future<void> cancelDetection() async {
    try {
      await _channel.invokeMethod('cancelDetection');
    } catch (e) {
      // 取消操作失败不抛出异常
    }
  }

  /// Ping 测试 Method Channel 连通性
  Future<bool> ping() async {
    try {
      final result = await _channel.invokeMethod('ping');
      return result == 'pong';
    } catch (e) {
      return false;
    }
  }
}

/// 追踪相关异常
class TrackingException implements Exception {
  final String message;
  const TrackingException(this.message);

  @override
  String toString() => 'TrackingException: $message';
}
