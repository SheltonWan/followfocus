import AVFoundation
import CoreImage

/// 视频处理器 — 通过 AVVideoComposition 逐帧应用追踪变换
class VideoProcessor {

    /// 导出处理后的视频
    /// - Parameters:
    ///   - inputPath: 原始视频路径
    ///   - outputPath: 输出路径
    ///   - trackingPath: 追踪路径数据（来自 PathSmoother 的输出）
    ///   - progressHandler: 进度回调 (0.0 - 1.0)
    ///   - completion: 完成回调 (success, errorMessage)
    static func export(
        inputPath: String,
        outputPath: String,
        trackingPath: [String: Any],
        progressHandler: @escaping (Double) -> Void,
        completion: @escaping (Bool, String?) -> Void
    ) {
        let inputURL = URL(fileURLWithPath: inputPath)
        let outputURL = URL(fileURLWithPath: outputPath)

        // 移除已存在的输出文件
        try? FileManager.default.removeItem(at: outputURL)

        let asset = AVAsset(url: inputURL)

        // 获取视频轨道信息
        guard let videoTrack = asset.tracks(withMediaType: .video).first else {
            completion(false, "没有找到视频轨道")
            return
        }

        let videoWidth = videoTrack.naturalSize.width
        let videoHeight = videoTrack.naturalSize.height
        let fps = videoTrack.nominalFrameRate > 0 ? Double(videoTrack.nominalFrameRate) : 30.0

        // 解析追踪路径
        guard let transforms = trackingPath["transforms"] as? [[String: Any]],
              let totalFrames = trackingPath["totalFrames"] as? Int,
              !transforms.isEmpty else {
            completion(false, "追踪路径数据无效")
            return
        }

        // 创建 VideoComposition
        let videoComposition = AVMutableVideoComposition(
            asset: asset,
            applyingCIFiltersWithHandler: { request in
                // 计算当前帧索引
                let currentTime = request.compositionTime
                let seconds = CMTimeGetSeconds(currentTime)
                let frameIndex = min(Int(seconds * fps), totalFrames - 1)

                // 获取该帧的变换参数
                let transform: (dx: Double, dy: Double, scale: Double)
                if frameIndex < transforms.count {
                    let t = transforms[frameIndex]
                    transform = (
                        dx: (t["dx"] as? Double) ?? 0.0,
                        dy: (t["dy"] as? Double) ?? 0.0,
                        scale: (t["scale"] as? Double) ?? 1.0
                    )
                } else {
                    transform = (dx: 0.0, dy: 0.0, scale: 1.0)
                }

                let sourceImage = request.sourceImage

                // 1. 缩放
                let scaleFilter = CIFilter(name: "CILanczosScaleTransform")!
                scaleFilter.setValue(sourceImage, forKey: kCIInputImageKey)
                scaleFilter.setValue(transform.scale, forKey: kCIInputScaleKey)
                scaleFilter.setValue(1.0, forKey: kCIInputAspectRatioKey)

                guard var outputImage = scaleFilter.outputImage else {
                    request.finish(with: sourceImage, context: nil)
                    return
                }

                // 2. 平移（将人物移到画面中心）
                let translateX = transform.dx * videoWidth * transform.scale
                let translateY = transform.dy * videoHeight * transform.scale

                let translateFilter = CIFilter(name: "CIAffineTransform")!
                let affineTransform = CGAffineTransform(translationX: -translateX, y: -translateY)
                translateFilter.setValue(outputImage, forKey: kCIInputImageKey)
                translateFilter.setValue(NSValue(cgAffineTransform: affineTransform), forKey: kCIInputTransformKey)

                if let translatedImage = translateFilter.outputImage {
                    outputImage = translatedImage
                }

                // 3. 裁剪到原始分辨率
                let cropRect = CGRect(
                    x: (outputImage.extent.width - videoWidth) / 2,
                    y: (outputImage.extent.height - videoHeight) / 2,
                    width: videoWidth,
                    height: videoHeight
                )
                outputImage = outputImage.cropped(to: cropRect)

                request.finish(with: outputImage, context: nil)
            }
        )

        videoComposition.renderSize = CGSize(width: videoWidth, height: videoHeight)
        videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))

        // 处理音频
        var audioMix: AVMutableAudioMix? = nil
        if let audioTrack = asset.tracks(withMediaType: .audio).first {
            let audioParams = AVMutableAudioMixInputParameters(track: audioTrack)
            audioMix = AVMutableAudioMix()
            audioMix!.inputParameters = [audioParams]
        }

        // 创建导出会话
        guard let exportSession = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            completion(false, "无法创建导出会话")
            return
        }

        exportSession.videoComposition = videoComposition
        exportSession.audioMix = audioMix
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.timeRange = CMTimeRange(start: .zero, duration: asset.duration)

        // 监听进度
        let progressTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            progressHandler(Double(exportSession.progress))
        }

        // 开始导出
        exportSession.exportAsynchronously {
            progressTimer.invalidate()

            DispatchQueue.main.async {
                switch exportSession.status {
                case .completed:
                    progressHandler(1.0)
                    completion(true, nil)
                case .failed:
                    completion(false, exportSession.error?.localizedDescription ?? "导出失败")
                case .cancelled:
                    completion(false, "导出已取消")
                default:
                    completion(false, "导出状态异常: \(exportSession.status.rawValue)")
                }
            }
        }
    }
}
