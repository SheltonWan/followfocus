import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:followfocus/models/person_detection.dart';
import 'package:followfocus/models/tracking_path.dart';
import 'package:followfocus/models/tracking_params.dart';
import 'package:followfocus/services/tracking_service.dart';

/// 追踪处理状态
enum TrackingStatus {
  /// 初始状态
  idle,

  /// 正在检测人物
  detecting,

  /// 检测完成，等待用户选择目标
  detected,

  /// 正在计算追踪路径
  calculating,

  /// 追踪路径就绪
  ready,

  /// 错误状态
  error,
}

/// 追踪状态
class TrackingState {
  final TrackingStatus status;
  final List<PersonDetection> detections;
  final String? selectedPersonId;
  final TrackingPath? trackingPath;
  final TrackingParams params;
  final String? errorMessage;

  const TrackingState({
    this.status = TrackingStatus.idle,
    this.detections = const [],
    this.selectedPersonId,
    this.trackingPath,
    this.params = const TrackingParams(targetPersonId: ''),
    this.errorMessage,
  });

  TrackingState copyWith({
    TrackingStatus? status,
    List<PersonDetection>? detections,
    String? selectedPersonId,
    TrackingPath? trackingPath,
    TrackingParams? params,
    String? errorMessage,
    bool clearSelectedPerson = false,
    bool clearTrackingPath = false,
  }) {
    return TrackingState(
      status: status ?? this.status,
      detections: detections ?? this.detections,
      selectedPersonId: clearSelectedPerson ? null : (selectedPersonId ?? this.selectedPersonId),
      trackingPath: clearTrackingPath ? null : (trackingPath ?? this.trackingPath),
      params: params ?? this.params,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }

  /// 获取唯一人物 ID 列表
  List<String> get uniquePersonIds {
    return detections.map((d) => d.personId).toSet().toList();
  }

  /// 获取选中人物的检测结果
  List<PersonDetection> get selectedPersonDetections {
    if (selectedPersonId == null) return [];
    return detections.where((d) => d.personId == selectedPersonId).toList();
  }
}

/// 追踪 Provider
class TrackingNotifier extends StateNotifier<TrackingState> {
  final TrackingService _trackingService;

  TrackingNotifier(this._trackingService) : super(const TrackingState());

  /// 开始人物检测
  Future<void> startDetection(String videoPath, {int sampleRate = 3}) async {
    state = state.copyWith(status: TrackingStatus.detecting);

    try {
      final detections =
          await _trackingService.detectPersons(videoPath: videoPath, sampleRate: sampleRate);

      if (detections.isEmpty) {
        state = state.copyWith(
          status: TrackingStatus.error,
          errorMessage: '未检测到人物',
        );
        return;
      }

      state = state.copyWith(
        status: TrackingStatus.detected,
        detections: detections,
        errorMessage: null,
      );
    } catch (e) {
      state = state.copyWith(
        status: TrackingStatus.error,
        errorMessage: '人物检测失败: $e',
      );
    }
  }

  /// 选择目标人物
  void selectPerson(String personId) {
    final newParams = state.params.copyWith(targetPersonId: personId);
    state = state.copyWith(
      selectedPersonId: personId,
      params: newParams,
      clearTrackingPath: true,
    );
  }

  /// 取消选择
  void deselectPerson() {
    state = state.copyWith(
      clearSelectedPerson: true,
      clearTrackingPath: true,
    );
  }

  /// 更新平滑度
  void updateSmoothness(double smoothness) {
    final newParams = state.params.copyWith(smoothness: smoothness);
    state = state.copyWith(params: newParams, clearTrackingPath: true);
  }

  /// 更新缩放级别
  void updateZoomLevel(double zoomLevel) {
    final newParams = state.params.copyWith(zoomLevel: zoomLevel);
    state = state.copyWith(params: newParams, clearTrackingPath: true);
  }

  /// 切换自动智能缩放
  void toggleAutoZoom() {
    final newParams = state.params.copyWith(autoZoom: !state.params.autoZoom);
    state = state.copyWith(params: newParams, clearTrackingPath: true);
  }

  /// 更新缓动曲线
  void updateEasingCurve(EasingCurve curve) {
    final newParams = state.params.copyWith(easingCurve: curve);
    state = state.copyWith(params: newParams, clearTrackingPath: true);
  }

  /// 更新画幅比例
  void updateAspectRatio(OutputAspectRatio ratio) {
    final newParams = state.params.copyWith(aspectRatio: ratio);
    state = state.copyWith(params: newParams, clearTrackingPath: true);
  }

  /// 更新构图规则
  void updateCompositionRule(CompositionRule rule) {
    final newParams = state.params.copyWith(compositionRule: rule);
    state = state.copyWith(params: newParams, clearTrackingPath: true);
  }

  /// 切换音乐节奏同步
  void toggleRhythmSync() {
    final newParams = state.params.copyWith(rhythmSync: !state.params.rhythmSync);
    state = state.copyWith(params: newParams, clearTrackingPath: true);
  }

  /// 计算追踪路径
  Future<void> calculatePath({
    required int videoWidth,
    required int videoHeight,
    required int totalFrames,
  }) async {
    if (state.selectedPersonId == null) return;

    state = state.copyWith(status: TrackingStatus.calculating);

    try {
      final path = await _trackingService.calculatePath(
        detections: state.detections,
        params: state.params,
        videoWidth: videoWidth,
        videoHeight: videoHeight,
        totalFrames: totalFrames,
      );

      state = state.copyWith(
        status: TrackingStatus.ready,
        trackingPath: path,
        errorMessage: null,
      );
    } catch (e) {
      state = state.copyWith(
        status: TrackingStatus.error,
        errorMessage: '追踪路径计算失败: $e',
      );
    }
  }

  /// 取消检测
  Future<void> cancelDetection() async {
    await _trackingService.cancelDetection();
    state = state.copyWith(status: TrackingStatus.idle);
  }

  /// 重置
  void reset() {
    state = const TrackingState();
  }
}

/// TrackingNotifier Provider
final trackingProvider =
    StateNotifierProvider<TrackingNotifier, TrackingState>((ref) {
  return TrackingNotifier(TrackingService());
});
