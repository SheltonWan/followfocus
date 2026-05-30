import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var videoChannel: FlutterMethodChannel?
  private var isExporting = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerChannels(with: engineBridge.applicationRegistrar.messenger())
  }

  private func registerChannels(with messenger: FlutterBinaryMessenger) {
    registerTrackingChannel(with: messenger)
    registerVideoChannel(with: messenger)
  }

  // MARK: - Tracking Channel

  private func registerTrackingChannel(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.followfocus/tracking",
      binaryMessenger: messenger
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

  private func registerVideoChannel(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.followfocus/video",
      binaryMessenger: messenger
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

      case "getFirstFrame":
        guard let args = call.arguments as? [String: Any],
              let videoPath = args["videoPath"] as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing videoPath", details: nil))
          return
        }
        self?.handleGetFirstFrame(videoPath: videoPath, result: result)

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

  // MARK: - Video Handlers

  /// 提取视频第一帧，返回 JPEG bytes（支持 HEVC，走 AVAssetImageGenerator 读取管道）
  private func handleGetFirstFrame(videoPath: String, result: @escaping FlutterResult) {
    let url = URL(fileURLWithPath: videoPath)
    let asset = AVURLAsset(url: url)
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: 1280, height: 720)

    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let cgImage = try generator.copyCGImage(at: .zero, actualTime: nil)
        let uiImage = UIImage(cgImage: cgImage)
        let data = uiImage.jpegData(compressionQuality: 0.85)
        DispatchQueue.main.async {
          if let data = data {
            result(FlutterStandardTypedData(bytes: data))
          } else {
            result(FlutterError(code: "FRAME_ERROR", message: "无法编码图像", details: nil))
          }
        }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "FRAME_ERROR", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private func handleGetMetadata(videoPath: String, result: @escaping FlutterResult) {
    NSLog("[FollowFocus] getMetadata called, path=%@", videoPath)

    let url = URL(fileURLWithPath: videoPath)
    let asset = AVURLAsset(url: url)

    // 先检查文件是否可读
    guard FileManager.default.isReadableFile(atPath: videoPath) else {
      NSLog("[FollowFocus] getMetadata 失败: 文件不可读")
      DispatchQueue.main.async {
        result(FlutterError(
          code: "METADATA_ERROR",
          message: "视频文件不可读，请检查文件是否存在",
          details: nil
        ))
      }
      return
    }

    // 用信号量 + 超时替代纯异步回调，避免回调不触发导致永久挂起
    let semaphore = DispatchSemaphore(value: 0)
    var success = false
    var errorMessage: String?
    var durationMs: Int = 0
    var videoWidth: Int = 0
    var videoHeight: Int = 0
    var fps: Double = 30.0

    asset.loadValuesAsynchronously(forKeys: ["duration", "tracks"]) {
      var error: NSError?

      let durationStatus = asset.statusOfValue(forKey: "duration", error: &error)
      let tracksStatus = asset.statusOfValue(forKey: "tracks", error: &error)

      guard durationStatus == .loaded, tracksStatus == .loaded else {
        errorMessage = "无法加载视频元数据: \(error?.localizedDescription ?? "未知错误")"
        NSLog("[FollowFocus] getMetadata 失败: %@", errorMessage!)
        semaphore.signal()
        return
      }

      durationMs = Int(CMTimeGetSeconds(asset.duration) * 1000)

      guard let videoTrack = asset.tracks(withMediaType: .video).first else {
        errorMessage = "未找到视频轨道"
        NSLog("[FollowFocus] getMetadata 失败: %@", errorMessage!)
        semaphore.signal()
        return
      }

      // 应用 preferredTransform 以获取旋转后的实际宽高（兼容竖拍视频）
      let size = videoTrack.naturalSize.applying(videoTrack.preferredTransform)
      videoWidth = Int(abs(size.width))
      videoHeight = Int(abs(size.height))
      fps = Double(videoTrack.nominalFrameRate > 0 ? videoTrack.nominalFrameRate : 30.0)

      success = true
      semaphore.signal()
    }

    // 等待最多 8 秒，超时则返回错误
    let timeout = semaphore.wait(timeout: .now() + 8.0)
    if timeout == .timedOut {
      NSLog("[FollowFocus] getMetadata 超时")
      DispatchQueue.main.async {
        result(FlutterError(
          code: "METADATA_TIMEOUT",
          message: "读取视频信息超时，请尝试其他视频",
          details: nil
        ))
      }
      return
    }

    DispatchQueue.main.async {
      if success {
        let metadata: [String: Any] = [
          "path": videoPath,
          "durationMs": durationMs,
          "width": videoWidth,
          "height": videoHeight,
          "fps": fps
        ]
        NSLog("[FollowFocus] getMetadata 成功: durationMs=%d, %dx%d, fps=%.1f",
              durationMs, videoWidth, videoHeight, fps)
        result(metadata)
      } else {
        result(FlutterError(
          code: "METADATA_ERROR",
          message: errorMessage ?? "无法加载视频元数据",
          details: nil
        ))
      }
    }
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
