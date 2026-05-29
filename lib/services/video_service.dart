import 'dart:async';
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

  /// 获取视频元数据
  Future<Map<String, dynamic>> getVideoMetadata(String videoPath) async {
    try {
      final result = await _channel.invokeMethod('getMetadata', {
        'videoPath': videoPath,
      });

      if (result == null) {
        throw VideoException('无法获取视频元数据');
      }

      return Map<String, dynamic>.from(result as Map);
    } catch (e) {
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
