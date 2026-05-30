import AVFoundation
import Vision

/// 人物检测器 — 使用 Apple Vision 框架检测视频中的所有人
class PersonDetector {

    /// 检测视频中所有人物
    /// - Parameters:
    ///   - videoPath: 视频文件路径
    ///   - sampleRate: 每 N 帧检测一次（默认 3）
    ///   - progressHandler: 进度回调 (0.0 - 1.0)
    ///   - completion: 完成回调 (detections, error)
    static func detectPersons(
        in videoPath: String,
        sampleRate: Int = 3,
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

        // 在后台队列执行检测，避免阻塞主线程（Flutter UI）
        processingQueue.async {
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

                // Vision 请求：矩形检测 + Body Pose 双管齐下
                let rectRequest = VNDetectHumanRectanglesRequest()
                if #available(iOS 15.0, *) {
                    rectRequest.upperBodyOnly = false
                }

                var requestsToPerform: [VNRequest] = [rectRequest]
                var poseRequest: AnyObject? = nil
                if #available(iOS 14.0, *) {
                    let pr = VNDetectHumanBodyPoseRequest()
                    poseRequest = pr
                    requestsToPerform.append(pr)
                }

                let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])

                do {
                    try handler.perform(requestsToPerform)
                } catch {
                    detectionError = "Vision 检测失败: \(error.localizedDescription)"
                    break
                }

                // 收集结果：Body Pose 为主（iOS 14+），Rectangle 补充未覆盖的人
                var frameRects: [(rect: CGRect, confidence: Float)] = []

                // 主检测：Body Pose（每人一个独立骨架框，密集场景更准确）
                if #available(iOS 14.0, *) {
                    if let pr = poseRequest as? VNDetectHumanBodyPoseRequest,
                       let poseResults = pr.results {
                        for pose in poseResults {
                            let allPoints = (try? pose.recognizedPoints(.all)) ?? [:]
                            let visiblePoints = allPoints.values.filter { $0.confidence > 0.1 }
                            guard visiblePoints.count >= 2 else { continue }
                            let xs = visiblePoints.map { $0.location.x }
                            let ys = visiblePoints.map { $0.location.y }
                            let minX = xs.min()!, maxX = xs.max()!
                            let minY = ys.min()!, maxY = ys.max()!
                            // Vision 骨架点 (0,0) 在左下，转换为顶左原点
                            let poseBbox = CGRect(
                                x: max(minX - 0.02, 0),
                                y: max(1.0 - maxY - 0.02, 0),
                                width: min((maxX - minX) + 0.04, 1.0),
                                height: min((maxY - minY) + 0.08, 1.0)
                            )
                            // 在 Body Pose 结果内去重（防止同一人被重复添加）
                            let duplicate = frameRects.contains { computeIoU(poseBbox, $0.rect) > 0.4 }
                            if !duplicate {
                                frameRects.append((rect: poseBbox, confidence: 0.7))
                            }
                        }
                    }
                }

                // 补充检测：Rectangle 结果（覆盖 Body Pose 未检出的人）
                if let rectResults = rectRequest.results {
                    for obs in rectResults {
                        let b = obs.boundingBox
                        let r = CGRect(
                            x: b.origin.x,
                            y: 1.0 - b.origin.y - b.height,
                            width: b.width,
                            height: b.height
                        )
                        // 仅添加与已有 Pose 结果不重叠的矩形
                        let coveredByPose = frameRects.contains { computeIoU(r, $0.rect) > 0.2 }
                        if !coveredByPose {
                            frameRects.append((rect: r, confidence: obs.confidence))
                        }
                    }
                }

                let results = frameRects

                // 匹配当前帧的检测结果到已追踪的人物
                var matchedIndices = Set<Int>()

                for (normalizedRect, confidence) in results {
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
                        "confidence": confidence,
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

                // 进度（在主线程回调，确保 UI 更新安全）
                let progress = Double(frameIndex) / Double(max(totalFrames, 1))
                DispatchQueue.main.async {
                    progressHandler(min(progress, 1.0))
                }
            }

            reader.cancelReading()

            // 回到主线程回调结果
            DispatchQueue.main.async {
                if let error = detectionError {
                    completion(nil, error)
                } else {
                    progressHandler(1.0)
                    completion(allDetections, nil)
                }
            }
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
