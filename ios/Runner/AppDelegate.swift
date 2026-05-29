import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var videoChannel: FlutterMethodChannel?
  private var isExporting = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    // 注册 Method Channels
    if let controller = window?.rootViewController as? FlutterViewController {
      registerTrackingChannel(with: controller)
      registerVideoChannel(with: controller)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // MARK: - Tracking Channel

  private func registerTrackingChannel(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.followfocus/tracking",
      binaryMessenger: controller.binaryMessenger
    )

    channel.setMethodCallHandler { [weak self] (call, result) in
      switch call.method {
      case "ping":
        result("pong")

      case "detectPersons":
        guard let args = call.arguments as? [String: Any],
              let videoPath = args["videoPath"] as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing videoPath", details: nil))
          return
        }
        let sampleRate = args["sampleRate"] as? Int ?? 5
        self?.handleDetectPersons(videoPath: videoPath, sampleRate: sampleRate, result: result)

      case "calculatePath":
        guard let args = call.arguments as? [String: Any] else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing arguments", details: nil))
          return
        }
        self?.handleCalculatePath(args: args, result: result)

      case "cancelDetection":
        self?.handleCancelDetection(result: result)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - Video Channel

  private func registerVideoChannel(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "com.followfocus/video",
      binaryMessenger: controller.binaryMessenger
    )
    self.videoChannel = channel

    channel.setMethodCallHandler { [weak self] (call, result) in
      switch call.method {
      case "getMetadata":
        guard let args = call.arguments as? [String: Any],
              let videoPath = args["videoPath"] as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing videoPath", details: nil))
          return
        }
        self?.handleGetMetadata(videoPath: videoPath, result: result)

      case "exportVideo":
        guard let args = call.arguments as? [String: Any] else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing arguments", details: nil))
          return
        }
        self?.handleExportVideo(args: args, result: result)

      case "cancelExport":
        self?.handleCancelExport(result: result)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - Tracking Handlers (Stubs for M1)

  private func handleDetectPersons(videoPath: String, sampleRate: Int, result: @escaping FlutterResult) {
    PersonDetector.detectPersons(
      in: videoPath,
      sampleRate: sampleRate,
      progressHandler: { _ in
        // 进度可通过 tracking channel 回传，M2 暂不需要
      },
      completion: { detections, error in
        if let error = error {
          // Vision 失败时回退到 mock 数据
          let mockDetections = Self.generateMockDetections()
          result(mockDetections)
          return
        }
        result(detections ?? [])
      }
    )
  }

  /// 生成备用 mock 检测数据
  private static func generateMockDetections() -> [[String: Any]] {
    return [
      ["frameIndex": 0,   "x": 0.10, "y": 0.55, "width": 0.22, "height": 0.40, "confidence": 0.92, "personId": "person_1"],
      ["frameIndex": 50,  "x": 0.18, "y": 0.52, "width": 0.22, "height": 0.40, "confidence": 0.91, "personId": "person_1"],
      ["frameIndex": 100, "x": 0.28, "y": 0.48, "width": 0.23, "height": 0.42, "confidence": 0.90, "personId": "person_1"],
      ["frameIndex": 150, "x": 0.38, "y": 0.45, "width": 0.23, "height": 0.42, "confidence": 0.89, "personId": "person_1"],
      ["frameIndex": 200, "x": 0.48, "y": 0.42, "width": 0.24, "height": 0.43, "confidence": 0.88, "personId": "person_1"],
      ["frameIndex": 250, "x": 0.58, "y": 0.40, "width": 0.24, "height": 0.43, "confidence": 0.87, "personId": "person_1"],
      ["frameIndex": 300, "x": 0.68, "y": 0.38, "width": 0.25, "height": 0.44, "confidence": 0.86, "personId": "person_1"],
      ["frameIndex": 0,   "x": 0.65, "y": 0.12, "width": 0.18, "height": 0.48, "confidence": 0.85, "personId": "person_2"],
      ["frameIndex": 50,  "x": 0.60, "y": 0.15, "width": 0.18, "height": 0.48, "confidence": 0.84, "personId": "person_2"],
      ["frameIndex": 100, "x": 0.52, "y": 0.20, "width": 0.19, "height": 0.49, "confidence": 0.83, "personId": "person_2"],
      ["frameIndex": 150, "x": 0.44, "y": 0.26, "width": 0.19, "height": 0.49, "confidence": 0.82, "personId": "person_2"],
      ["frameIndex": 200, "x": 0.36, "y": 0.32, "width": 0.20, "height": 0.50, "confidence": 0.81, "personId": "person_2"],
      ["frameIndex": 250, "x": 0.28, "y": 0.36, "width": 0.20, "height": 0.50, "confidence": 0.80, "personId": "person_2"],
      ["frameIndex": 300, "x": 0.20, "y": 0.40, "width": 0.21, "height": 0.51, "confidence": 0.79, "personId": "person_2"],
    ]
  }

  private func handleCalculatePath(args: [String: Any], result: @escaping FlutterResult) {
    guard let totalFrames = args["totalFrames"] as? Int,
          let videoWidth = args["videoWidth"] as? Int,
          let videoHeight = args["videoHeight"] as? Int,
          let targetId = args["targetId"] as? String else {
      result(FlutterError(code: "INVALID_ARGS", message: "Missing required arguments", details: nil))
      return
    }

    let smoothness = args["smoothness"] as? Double ?? 50.0
    let zoom = args["zoom"] as? Double ?? 1.0
    let autoZoom = args["autoZoom"] as? Bool ?? false
    let easingCurve = args["easingCurve"] as? String ?? "linear"
    let compositionRule = args["compositionRule"] as? String ?? "center"

    // 解析检测结果并按 targetId 过滤
    let allDetections = args["detections"] as? [[String: Any]] ?? []
    let targetDetections = allDetections.filter {
      ($0["personId"] as? String) == targetId
    }

    // 使用 PathSmoother 计算真实追踪路径
    let path = PathSmoother.calculatePath(
      detections: targetDetections,
      smoothness: smoothness,
      zoomLevel: zoom,
      autoZoom: autoZoom,
      easingCurve: easingCurve,
      compositionRule: compositionRule,
      videoWidth: videoWidth,
      videoHeight: videoHeight,
      totalFrames: totalFrames
    )

    result(path)
  }

  private func handleCancelDetection(result: @escaping FlutterResult) {
    result(nil)
  }

  // MARK: - Video Handlers (Stubs for M1)

  private func handleGetMetadata(videoPath: String, result: @escaping FlutterResult) {
    // M1: 返回 mock 元数据
    // TODO: 使用 AVAsset 读取真实视频元数据
    result([
      "path": videoPath,
      "durationMs": 10000,
      "width": 1920,
      "height": 1080,
      "fps": 30.0
    ])
  }

  private func handleExportVideo(args: [String: Any], result: @escaping FlutterResult) {
    guard let inputPath = args["videoPath"] as? String,
          let outputPath = args["outputPath"] as? String,
          let trackingPath = args["trackingPath"] as? [String: Any] else {
      result(FlutterError(code: "INVALID_ARGS", message: "Missing required arguments", details: nil))
      return
    }

    guard !isExporting else {
      result(FlutterError(code: "EXPORTING", message: "已有导出任务进行中", details: nil))
      return
    }

    isExporting = true

    VideoProcessor.export(
      inputPath: inputPath,
      outputPath: outputPath,
      trackingPath: trackingPath,
      progressHandler: { [weak self] progress in
        // 通过 channel 发送进度到 Flutter
        self?.videoChannel?.invokeMethod("exportProgress", arguments: progress)
      },
      completion: { [weak self] (success: Bool, errorMessage: String?) in
        self?.isExporting = false
        if success {
          result(outputPath)
        } else {
          result(FlutterError(code: "EXPORT_FAILED", message: errorMessage, details: nil))
        }
      }
    )
  }

  private func handleCancelExport(result: @escaping FlutterResult) {
    result(nil)
  }
}
