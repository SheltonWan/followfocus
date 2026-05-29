import Foundation

/// 追踪路径平滑器 — 使用 EMA（指数移动平均）算法
struct PathSmoother {

    /// 计算 EMA 平滑后的序列
    /// - Parameters:
    ///   - values: 原始值序列
    ///   - alpha: 平滑系数 (0.0-1.0)，0=完全平滑无响应，1=完全跟随无平滑
    /// - Returns: 平滑后的值序列
    static func smooth(_ values: [Double], alpha: Double) -> [Double] {
        guard !values.isEmpty else { return [] }
        guard values.count > 1 else { return values }

        let clampedAlpha = min(max(alpha, 0.0), 1.0)
        var smoothed = [Double](repeating: 0.0, count: values.count)
        smoothed[0] = values[0]

        for i in 1..<values.count {
            smoothed[i] = clampedAlpha * values[i] + (1.0 - clampedAlpha) * smoothed[i - 1]
        }

        return smoothed
    }

    /// 将 smoothness (0-100) 转换为 EMA alpha 值
    /// smoothness=0 → alpha=1.0 (完全跟随，无平滑)
    /// smoothness=100 → alpha=0.05 (极度平滑)
    static func alpha(from smoothness: Double) -> Double {
        let clamped = min(max(smoothness, 0.0), 100.0)
        return 1.0 - (clamped / 100.0) * 0.95
    }

    /// 线性插值：在已知检测帧之间填充缺失帧的位置
    /// - Parameters:
    ///   - detections: 按 frameIndex 排序的人物检测列表
    ///   - totalFrames: 视频总帧数
    ///   - videoWidth: 视频宽度（用于归一化坐标）
    ///   - videoHeight: 视频高度（用于归一化坐标）
    /// - Returns: 每帧的 (centerX, centerY) 归一化坐标 (0.0-1.0)
    static func interpolateCenters(
        detections: [[String: Any]],
        totalFrames: Int,
        videoWidth: Int,
        videoHeight: Int
    ) -> [(x: Double, y: Double)] {
        guard !detections.isEmpty, totalFrames > 0 else {
            return Array(repeating: (x: 0.5, y: 0.5), count: totalFrames)
        }

        // 解析检测结果，按 frameIndex 排序
        let sorted = detections.sorted {
            ($0["frameIndex"] as? Int ?? 0) < ($1["frameIndex"] as? Int ?? 0)
        }

        // 提取中心点
        let centers: [(frame: Int, x: Double, y: Double)] = sorted.compactMap { det in
            guard let frame = det["frameIndex"] as? Int,
                  let bx = det["x"] as? Double,
                  let by = det["y"] as? Double,
                  let bw = det["width"] as? Double,
                  let bh = det["height"] as? Double else {
                return nil
            }
            return (frame: frame, x: bx + bw / 2.0, y: by + bh / 2.0)
        }

        guard !centers.isEmpty else {
            return Array(repeating: (x: 0.5, y: 0.5), count: totalFrames)
        }

        var result = [(x: Double, y: Double)](repeating: (x: 0.5, y: 0.5), count: totalFrames)

        // 对于每一帧，找到最近的有检测结果的帧
        for frame in 0..<totalFrames {
            var nearest = centers[0]
            var minDist = abs(Double(nearest.frame - frame))

            for center in centers {
                let dist = abs(Double(center.frame - frame))
                if dist < minDist {
                    minDist = dist
                    nearest = center
                }
            }

            result[frame] = (x: nearest.x, y: nearest.y)
        }

        return result
    }

    /// 计算完整追踪路径
    static func calculatePath(
        detections: [[String: Any]],
        smoothness: Double,
        zoomLevel: Double,
        autoZoom: Bool,
        easingCurve: String,
        compositionRule: String,
        videoWidth: Int,
        videoHeight: Int,
        totalFrames: Int
    ) -> [String: Any] {

        // Step 1: 插值得到每帧的人物中心位置
        let rawCenters = interpolateCenters(
            detections: detections,
            totalFrames: totalFrames,
            videoWidth: videoWidth,
            videoHeight: videoHeight
        )

        // Step 2: 根据缓动曲线计算 alpha
        let alpha: Double
        switch easingCurve {
        case "easeInOut":
            alpha = alphaEaseInOut(from: smoothness)
        case "elastic":
            alpha = alphaElastic(from: smoothness)
        default:
            alpha = Self.alpha(from: smoothness)
        }

        let rawX = rawCenters.map { $0.x }
        let rawY = rawCenters.map { $0.y }
        let smoothedX = smooth(rawX, alpha: alpha)
        let smoothedY = smooth(rawY, alpha: alpha)

        // Step 3: 自动缩放计算
        var effectiveZoom = zoomLevel
        if autoZoom {
            effectiveZoom = calculateAutoZoom(detections: detections)
        }

        // Step 4: 计算每帧的变换参数
        // Step 4: 根据构图规则确定目标位置
        let (targetX, targetY) = compositionTarget(
            rule: compositionRule,
            detections: detections,
            videoWidth: Double(videoWidth),
            videoHeight: Double(videoHeight)
        )

        var transforms: [[String: Any]] = []
        let scaleFactor = effectiveZoom
        let margin = (scaleFactor - 1.0) / (2.0 * scaleFactor)

        for frame in 0..<totalFrames {
            let rawDx = targetX - smoothedX[frame]
            let rawDy = targetY - smoothedY[frame]

            let clampedDx = max(-margin, min(margin, rawDx))
            let clampedDy = max(-margin, min(margin, rawDy))

            transforms.append([
                "dx": clampedDx,
                "dy": clampedDy,
                "scale": scaleFactor
            ])
        }

        // Step 5: 运动模糊补偿
        let finalTransforms = applyMotionBlur(transforms: transforms, totalFrames: totalFrames)

        return [
            "transforms": finalTransforms,
            "totalFrames": totalFrames
        ]
    }

    /// 运动模糊补偿：在快速移动时添加微小的方向性偏移
    private static func applyMotionBlur(
        transforms: [[String: Any]],
        totalFrames: Int
    ) -> [[String: Any]] {
        guard transforms.count > 2 else { return transforms }

        var result = transforms
        let blurStrength = 0.05

        for i in 1..<(totalFrames - 1) {
            guard i < result.count else { break }

            let prevDx = (result[i - 1]["dx"] as? Double) ?? 0
            let prevDy = (result[i - 1]["dy"] as? Double) ?? 0
            let currDx = (result[i]["dx"] as? Double) ?? 0
            let currDy = (result[i]["dy"] as? Double) ?? 0
            let scale = (result[i]["scale"] as? Double) ?? 1.0

            let velocity = sqrt(pow(currDx - prevDx, 2) + pow(currDy - prevDy, 2))

            if velocity > 0.01 {
                let blurDx = (currDx - prevDx) * blurStrength
                let blurDy = (currDy - prevDy) * blurStrength
                result[i] = ["dx": currDx + blurDx, "dy": currDy + blurDy, "scale": scale]
            }
        }

        return result
    }

    /// 根据人物在画面中的占比自动计算最佳缩放级别
    private static func calculateAutoZoom(detections: [[String: Any]]) -> Double {
        guard !detections.isEmpty else { return 1.0 }

        var totalArea: Double = 0
        for det in detections {
            let w = (det["width"] as? Double) ?? 0
            let h = (det["height"] as? Double) ?? 0
            totalArea += w * h
        }
        let avgArea = totalArea / Double(detections.count)

        if avgArea < 0.05 { return 1.5 }      // 人物很小 → 最大缩放
        if avgArea < 0.12 { return 1.2 }      // 人物较小 → 中等缩放
        return 1.0                             // 人物够大 → 不缩放
    }

    /// EaseInOut 缓动曲线的 alpha 转换
    private static func alphaEaseInOut(from smoothness: Double) -> Double {
        let t = smoothness / 100.0
        // ease-in-out: 两端变化慢，中间变化快
        return 1.0 - t * 0.9
    }

    /// Elastic 缓动曲线的 alpha 转换
    private static func alphaElastic(from smoothness: Double) -> Double {
        let t = smoothness / 100.0
        return 1.0 - t * 0.8
    }

    /// 根据构图规则计算目标位置
    private static func compositionTarget(
        rule: String,
        detections: [[String: Any]],
        videoWidth: Double,
        videoHeight: Double
    ) -> (Double, Double) {
        switch rule {
        case "thirds": return (1.0 / 3.0, 0.45)
        case "goldenRatio": return (0.382, 0.382)
        case "auto": return autoCompositionTarget(detections: detections)
        default: return (0.5, 0.5)
        }
    }

    private static func autoCompositionTarget(detections: [[String: Any]]) -> (Double, Double) {
        guard detections.count >= 2,
              let first = detections.first, let last = detections.last,
              let fx = first["x"] as? Double, let fy = first["y"] as? Double,
              let lx = last["x"] as? Double, let ly = last["y"] as? Double else {
            return (0.5, 0.5)
        }
        let dx = lx - fx
        let dy = ly - fy
        if abs(dx) > abs(dy) {
            return dx > 0 ? (0.33, 0.5) : (0.67, 0.5)
        } else {
            return dy > 0 ? (0.5, 0.38) : (0.5, 0.62)
        }
    }
}
