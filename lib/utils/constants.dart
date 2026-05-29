/// 应用常量
class AppConstants {
  AppConstants._();

  /// Method Channel 名称
  static const String trackingChannel = 'com.followfocus/tracking';
  static const String videoChannel = 'com.followfocus/video';

  /// 默认值
  static const double defaultSmoothness = 50.0;
  static const double defaultZoomLevel = 1.0;

  /// 追踪参数范围
  static const double minSmoothness = 0.0;
  static const double maxSmoothness = 100.0;

  /// 支持的缩放级别
  static const List<double> zoomLevels = [1.0, 1.2, 1.5];

  /// 人物检测采样率（每 N 帧检测一次）
  static const int defaultSampleRate = 5;

  /// 置信度阈值
  static const double confidenceThreshold = 0.5;

  /// 支持的视频格式
  static const List<String> supportedVideoExtensions = ['mp4', 'mov'];
  static const List<String> supportedMimeTypes = ['video/mp4', 'video/quicktime'];

  /// 路由路径
  static const String homeRoute = '/';
  static const String editorRoute = '/editor';
  static const String exportRoute = '/export';

  /// 应用名称
  static const String appName = 'FollowFocus';

  /// 标语
  static const String tagline = '让每个人都是焦点';
}
