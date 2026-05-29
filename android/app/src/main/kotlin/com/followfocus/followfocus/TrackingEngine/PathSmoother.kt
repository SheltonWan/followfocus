package com.followfocus.followfocus.TrackingEngine

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * 追踪路径平滑器 — 使用 EMA（指数移动平均）算法
 */
object PathSmoother {

    /**
     * 计算 EMA 平滑后的序列
     * @param values 原始值序列
     * @param alpha 平滑系数 (0.0-1.0)，0=完全平滑，1=完全跟随
     * @return 平滑后的值序列
     */
    fun smooth(values: List<Double>, alpha: Double): List<Double> {
        if (values.isEmpty()) return emptyList()
        if (values.size == 1) return values

        val clampedAlpha = alpha.coerceIn(0.0, 1.0)
        val smoothed = MutableList(values.size) { 0.0 }
        smoothed[0] = values[0]

        for (i in 1 until values.size) {
            smoothed[i] = clampedAlpha * values[i] + (1.0 - clampedAlpha) * smoothed[i - 1]
        }

        return smoothed
    }

    /**
     * 将 smoothness (0-100) 转换为 EMA alpha 值
     * smoothness=0 → alpha=1.0 (完全跟随，无平滑)
     * smoothness=100 → alpha=0.05 (极度平滑)
     */
    fun alphaFromSmoothness(smoothness: Double): Double {
        val clamped = smoothness.coerceIn(0.0, 100.0)
        return 1.0 - (clamped / 100.0) * 0.95
    }

    /**
     * 线性插值：在已知检测帧之间填充缺失帧的位置
     * @return 每帧的 (centerX, centerY) 归一化坐标 (0.0-1.0)
     */
    fun interpolateCenters(
        detections: List<Map<String, Any?>>,
        totalFrames: Int
    ): List<Pair<Double, Double>> {
        if (detections.isEmpty() || totalFrames <= 0) {
            return List(totalFrames) { Pair(0.5, 0.5) }
        }

        // 解析检测结果，按 frameIndex 排序
        data class DetCenter(val frame: Int, val x: Double, val y: Double)

        val centers = detections.mapNotNull { det ->
            val frame = det["frameIndex"] as? Int ?: return@mapNotNull null
            val bx = (det["x"] as? Number)?.toDouble() ?: return@mapNotNull null
            val by = (det["y"] as? Number)?.toDouble() ?: return@mapNotNull null
            val bw = (det["width"] as? Number)?.toDouble() ?: return@mapNotNull null
            val bh = (det["height"] as? Number)?.toDouble() ?: return@mapNotNull null
            DetCenter(frame, bx + bw / 2.0, by + bh / 2.0)
        }.sortedBy { it.frame }

        if (centers.isEmpty()) {
            return List(totalFrames) { Pair(0.5, 0.5) }
        }

        val result = mutableListOf<Pair<Double, Double>>()

        for (frame in 0 until totalFrames) {
            // 找到最近的检测帧
            var nearest = centers[0]
            var minDist = abs((nearest.frame - frame).toDouble())

            for (center in centers) {
                val dist = abs((center.frame - frame).toDouble())
                if (dist < minDist) {
                    minDist = dist
                    nearest = center
                }
            }

            result.add(Pair(nearest.x, nearest.y))
        }

        return result
    }

    /**
     * 计算完整追踪路径
     * @return 追踪路径 Map（用于 Flutter Method Channel）
     */
    fun calculatePath(
        detections: List<Map<String, Any?>>,
        smoothness: Double,
        zoomLevel: Double,
        autoZoom: Boolean,
        easingCurve: String,
        compositionRule: String,
        videoWidth: Int,
        videoHeight: Int,
        totalFrames: Int
    ): Map<String, Any> {

        val rawCenters = interpolateCenters(detections, totalFrames)

        // 缓动曲线 alpha
        val alpha = when (easingCurve) {
            "easeInOut" -> alphaEaseInOut(smoothness)
            "elastic" -> alphaElastic(smoothness)
            else -> alphaFromSmoothness(smoothness)
        }

        val rawX = rawCenters.map { it.first }
        val rawY = rawCenters.map { it.second }
        val smoothedX = smooth(rawX, alpha)
        val smoothedY = smooth(rawY, alpha)

        // 自动缩放
        val effectiveZoom = if (autoZoom) calculateAutoZoom(detections) else zoomLevel

        val (targetX, targetY) = compositionTarget(compositionRule, detections)

        val transforms = mutableListOf<Map<String, Any>>()
        val scaleFactor = effectiveZoom
        val margin = (scaleFactor - 1.0) / (2.0 * scaleFactor)

        for (frame in 0 until totalFrames) {
            val rawDx = targetX - smoothedX[frame]
            val rawDy = targetY - smoothedY[frame]

            val clampedDx = max(-margin, min(margin, rawDx))
            val clampedDy = max(-margin, min(margin, rawDy))

            transforms.add(mapOf(
                "dx" to clampedDx,
                "dy" to clampedDy,
                "scale" to scaleFactor
            ))
        }

        // Step 5: 运动模糊补偿
        val finalTransforms = applyMotionBlur(transforms, totalFrames)

        return mapOf(
            "transforms" to finalTransforms,
            "totalFrames" to totalFrames
        )
    }

    private fun applyMotionBlur(
        transforms: List<Map<String, Any>>,
        totalFrames: Int
    ): List<Map<String, Any>> {
        if (transforms.size <= 2) return transforms

        val result = transforms.toMutableList()
        val blurStrength = 0.05

        for (i in 1 until minOf(totalFrames - 1, result.size)) {
            val prevDx = (result[i - 1]["dx"] as? Number)?.toDouble() ?: 0.0
            val prevDy = (result[i - 1]["dy"] as? Number)?.toDouble() ?: 0.0
            val currDx = (result[i]["dx"] as? Number)?.toDouble() ?: 0.0
            val currDy = (result[i]["dy"] as? Number)?.toDouble() ?: 0.0
            val scale = (result[i]["scale"] as? Number)?.toDouble() ?: 1.0

            val velocity = kotlin.math.sqrt(
                (currDx - prevDx) * (currDx - prevDx) + (currDy - prevDy) * (currDy - prevDy)
            )

            if (velocity > 0.01) {
                val blurDx = (currDx - prevDx) * blurStrength
                val blurDy = (currDy - prevDy) * blurStrength
                result[i] = mapOf("dx" to (currDx + blurDx), "dy" to (currDy + blurDy), "scale" to scale)
            }
        }

        return result
    }

    private fun calculateAutoZoom(detections: List<Map<String, Any?>>): Double {
        if (detections.isEmpty()) return 1.0

        var totalArea = 0.0
        for (det in detections) {
            val w = (det["width"] as? Number)?.toDouble() ?: 0.0
            val h = (det["height"] as? Number)?.toDouble() ?: 0.0
            totalArea += w * h
        }
        val avgArea = totalArea / detections.size

        return when {
            avgArea < 0.05 -> 1.5
            avgArea < 0.12 -> 1.2
            else -> 1.0
        }
    }

    private fun alphaEaseInOut(smoothness: Double): Double {
        val t = smoothness / 100.0
        return 1.0 - t * 0.9
    }

    private fun alphaElastic(smoothness: Double): Double {
        val t = smoothness / 100.0
        return 1.0 - t * 0.8
    }

    private fun compositionTarget(rule: String, detections: List<Map<String, Any?>>): Pair<Double, Double> {
        return when (rule) {
            "thirds" -> Pair(1.0 / 3.0, 0.45)
            "goldenRatio" -> Pair(0.382, 0.382)
            "auto" -> autoCompositionTarget(detections)
            else -> Pair(0.5, 0.5)
        }
    }

    private fun autoCompositionTarget(detections: List<Map<String, Any?>>): Pair<Double, Double> {
        if (detections.size < 2) return Pair(0.5, 0.5)
        val first = detections.first()
        val last = detections.last()
        val fx = (first["x"] as? Number)?.toDouble() ?: return Pair(0.5, 0.5)
        val fy = (first["y"] as? Number)?.toDouble() ?: return Pair(0.5, 0.5)
        val lx = (last["x"] as? Number)?.toDouble() ?: return Pair(0.5, 0.5)
        val ly = (last["y"] as? Number)?.toDouble() ?: return Pair(0.5, 0.5)
        val dx = lx - fx
        val dy = ly - fy
        return if (kotlin.math.abs(dx) > kotlin.math.abs(dy)) {
            if (dx > 0) Pair(0.33, 0.5) else Pair(0.67, 0.5)
        } else {
            if (dy > 0) Pair(0.5, 0.38) else Pair(0.5, 0.62)
        }
    }
}
