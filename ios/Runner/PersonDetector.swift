import AVFoundation
import Vision

/// 人物检测器 — 使用 Apple Vision 框架检测视频中的所有人
class PersonDetector {

    /// 检测视频中所有人物
    /// - Parameters:
    ///   - videoPath: 视频文件路径
    ///   - sampleRate: 每 N 帧检测一次（默认 5）
    ///   - progressHandler: 进度回调 (0.0 - 1.0)
    ///   - completion: 完成回调 (detections, error)
    static func detectPersons(
        in videoPath: String,
        sampleRate: Int = 5,
        progressHandler: @escaping (Double) -> Void,
        completion: @escaping ([[String: Any]]?, String?) -> Void
    ) {
        let url = URL(fileURLWithPath: videoPath)
        let asset = AVAsset(url: url)

        guard let videoTrack = asset.tracks(withMediaType: .video).first else {
            completion(nil, "无法读取视频轨道")
            return
        }

        let duration = asset.duration
        let totalFrames = Int(CMTimeGetSeconds(duration) * Double(videoTrack.nominalFrameRate))
        let videoWidth = videoTrack.naturalSize.width
        let videoHeight = videoTrack.naturalSize.height

        // 创建 AVAssetReader
        guard let reader = try? AVAssetReader(asset: asset) else {
            completion(nil, "无法创建视频读取器")
            return
        }

        let outputSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]

        let trackOutput = AVAssetReaderTrackOutput(
            track: videoTrack,
            outputSettings: outputSettings
        )
        trackOutput.alwaysCopiesSampleData = false
        reader.add(trackOutput)

        guard reader.startReading() else {
            completion(nil, "无法开始读取视频: \(reader.error?.localizedDescription ?? "")")
            return
        }

        // 跨帧追踪：使用 IoU 匹配保持 personId 一致性
        var allDetections: [[String: Any]] = []
        var trackedPersons: [(id: String, bbox: CGRect)] = []
        var nextPersonId = 1
        var frameIndex = 0
        let sampleInterval = max(sampleRate, 1)

        let processingQueue = DispatchQueue(label: "com.followfocus.detection", qos: .userInitiated)
        let semaphore = DispatchSemaphore(value: 0)
        var detectionError: String?

        // 逐帧处理
        while let sampleBuffer = trackOutput.copyNextSampleBuffer() {
            // 按采样率跳帧
            if frameIndex % sampleInterval != 0 {
                frameIndex += 1
                continue
            }
            defer { frameIndex += 1 }

            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
                continue
            }

            // Vision 请求
            let request = VNDetectHumanRectanglesRequest()
            if #available(iOS 15.0, *) {
                request.upperBodyOnly = false
            }

            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])

            do {
                try handler.perform([request])
            } catch {
                detectionError = "Vision 检测失败: \(error.localizedDescription)"
                break
            }

            guard let results = request.results else { continue }

            // 匹配当前帧的检测结果到已追踪的人物
            var matchedIndices = Set<Int>()

            for observation in results {
                let bbox = observation.boundingBox
                // Vision 返回归一化坐标 (0,0) 在左下角，需要转换
                let normalizedRect = CGRect(
                    x: bbox.origin.x,
                    y: 1.0 - bbox.origin.y - bbox.height,
                    width: bbox.width,
                    height: bbox.height
                )

                // IoU 匹配已追踪人物
                var bestMatchId: String?
                var bestIoU: CGFloat = 0.0

                for (idx, tracked) in trackedPersons.enumerated() where !matchedIndices.contains(idx) {
                    let iou = computeIoU(normalizedRect, tracked.bbox)
                    if iou > bestIoU && iou > 0.3 {
                        bestIoU = iou
                        bestMatchId = tracked.id
                        matchedIndices.insert(idx)
                    }
                }

                let personId: String
                if let matched = bestMatchId {
                    personId = matched
                } else {
                    personId = "person_\(nextPersonId)"
                    nextPersonId += 1
                }

                allDetections.append([
                    "frameIndex": frameIndex,
                    "x": normalizedRect.origin.x,
                    "y": normalizedRect.origin.y,
                    "width": normalizedRect.width,
                    "height": normalizedRect.height,
                    "confidence": observation.confidence,
                    "personId": personId
                ])
            }

            // 更新已追踪人物列表
            trackedPersons = allDetections
                .filter { ($0["frameIndex"] as? Int) == frameIndex }
                .map { det in
                    let x = (det["x"] as? CGFloat) ?? 0
                    let y = (det["y"] as? CGFloat) ?? 0
                    let w = (det["width"] as? CGFloat) ?? 0
                    let h = (det["height"] as? CGFloat) ?? 0
                    return (id: (det["personId"] as? String) ?? "", bbox: CGRect(x: x, y: y, width: w, height: h))
                }

            // 进度
            let progress = Double(frameIndex) / Double(max(totalFrames, 1))
            progressHandler(min(progress, 1.0))
            semaphore.signal()
        }

        semaphore.wait()
        reader.cancelReading()

        if let error = detectionError {
            completion(nil, error)
        } else {
            progressHandler(1.0)
            completion(allDetections, nil)
        }
    }

    /// 计算两个归一化矩形的 IoU（交并比）
    private static func computeIoU(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        if intersection.isNull { return 0.0 }

        let intersectionArea = intersection.width * intersection.height
        let unionArea = a.width * a.height + b.width * b.height - intersectionArea

        return unionArea > 0 ? intersectionArea / unionArea : 0.0
    }
}
