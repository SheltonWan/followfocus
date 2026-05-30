import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:followfocus/utils/constants.dart';

/// 视频处理服务 — 封装 Method Channel 调用
class VideoService {
  static const MethodChannel _channel = MethodChannel(AppConstants.videoChannel);

  final StreamController<double> _progressController =
      StreamController<double>.broadcast();

  VideoService() {
    // 监听原生端的进度回调
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'exportProgress') {
      final progress = (call.arguments as num).toDouble();
      _progressController.add(progress);
    }
  }

  /// 获取视频元数据（带超时保护）
  Future<Map<String, dynamic>> getVideoMetadata(String videoPath) async {
    debugPrint('[VideoService] getMetadata 开始, path=$videoPath');
    try {
      final result = await _channel
          .invokeMethod('getMetadata', {'videoPath': videoPath,
          })
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () => throw VideoException('获取视频信息超时，请检查视频文件是否有效'),
          );

      debugPrint('[VideoService] getMetadata 原始返回: $result');

      if (result == null) {
        throw VideoException('无法获取视频元数据：原生端返回 null');
      }

      final map = Map<String, dynamic>.from(result as Map);
      debugPrint(
        '[VideoService] getMetadata 成功: durationMs=${map['durationMs']}, '
        'width=${map['width']}, height=${map['height']}, fps=${map['fps']}',
      );
      return map;
    } on VideoException {
      rethrow;
    } catch (e) {
      debugPrint('[VideoService] getMetadata 失败: $e');
      if (e is VideoException) rethrow;
      throw VideoException('获取视频元数据失败: $e');
    }
  }

  /// 导出视频
  Future<String> exportVideo({
    required String videoPath,
    required Map<String, dynamic> trackingPath,
    required String outputPath,
  }) async {
    try {
      final result = await _channel.invokeMethod('exportVideo', {
        'videoPath': videoPath,
        'trackingPath': trackingPath,
        'outputPath': outputPath,
      });

      if (result == null) {
        throw VideoException('导出失败，返回空结果');
      }

      return result as String;
    } on PlatformException catch (e) {
      throw VideoException(e.message ?? '导出视频失败');
    } catch (e) {
      if (e is VideoException) rethrow;
      throw VideoException('导出视频失败: $e');
    }
  }

  /// 获取导出进度 Stream
  Stream<double> get exportProgressStream => _progressController.stream;

  /// 取消导出
  Future<void> cancelExport() async {
    try {
      await _channel.invokeMethod('cancelExport');
    } catch (e) {
      // 取消操作失败不抛出异常
    }
  }

  /// 释放资源
  void dispose() {
    _progressController.close();
  }
}

/// 视频处理相关异常
class VideoException implements Exception {
  final String message;
  const VideoException(this.message);

  @override
  String toString() => 'VideoException: $message';
}
