package com.followfocus.followfocus.TrackingEngine

import android.graphics.Bitmap
import android.graphics.RectF
import android.media.MediaMetadataRetriever
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseDetector
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions
import kotlin.math.max
import kotlin.math.min

/**
 * 人物检测器 — 使用 ML Kit Pose Detection 检测视频中的所有人
 */
object PersonDetector {

    /**
     * 检测视频中所有人物
     * @param videoPath 视频文件路径
     * @param sampleRate 每 N 帧检测一次
     * @param progressHandler 进度回调
     * @param completion 完成回调
     */
    fun detectPersons(
        videoPath: String,
        sampleRate: Int = 5,
        progressHandler: (Double) -> Unit,
        completion: (List<Map<String, Any>>?, String?) -> Unit
    ) {
        try {
            val retriever = MediaMetadataRetriever()
            retriever.setDataSource(videoPath)

            // 获取视频信息
            val durationMs = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION
            )?.toLongOrNull() ?: 10000L

            val fpsStr = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE
            )
            val fps = fpsStr?.toDoubleOrNull() ?: 30.0
            val totalFrames = ((durationMs / 1000.0) * fps).toInt()

            val videoWidth = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH
            )?.toIntOrNull() ?: 1920
            val videoHeight = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT
            )?.toIntOrNull() ?: 1080

            // 创建 Pose Detector（高性能模式）
            val options = PoseDetectorOptions.Builder()
                .setDetectorMode(PoseDetectorOptions.STREAM_MODE)
                .build()
            val detector = PoseDetection.getClient(options)

            val allDetections = mutableListOf<Map<String, Any>>()
            val trackedPersons = mutableListOf<Pair<String, RectF>>()
            var nextPersonId = 1
            val sampleInterval = max(sampleRate, 1)

            try {
                for (frameIndex in 0 until totalFrames step sampleInterval) {
                    // 获取帧（微秒）
                    val frameTimeUs = (frameIndex / fps * 1_000_000).toLong()
                    val bitmap = retriever.getFrameAtTime(
                        frameTimeUs,
                        MediaMetadataRetriever.OPTION_CLOSEST
                    ) ?: continue

                    // ML Kit 检测
                    val image = InputImage.fromBitmap(bitmap, 0)
                    val poses = com.google.android.gms.tasks.Tasks.await(
                        detector.process(image)
                    )

                    for (pose in poses) {
                        // 从姿势关键点计算边界框
                        val landmarks = pose.allPoseLandmarks
                        if (landmarks.isEmpty()) continue

                        var minX = 1.0f; var minY = 1.0f
                        var maxX = 0.0f; var maxY = 0.0f
                        for (lm in landmarks) {
                            minX = min(minX, lm.position3D.x)
                            minY = min(minY, lm.position3D.y)
                            maxX = max(maxX, lm.position3D.x)
                            maxY = max(maxY, lm.position3D.y)
                        }

                        // 归一化坐标
                        val nx = minX / videoWidth
                        val ny = minY / videoHeight
                        val nw = (maxX - minX) / videoWidth
                        val nh = (maxY - minY) / videoHeight

                        // 添加边距
                        val expandedRect = RectF(
                            max(0f, nx - nw * 0.15f),
                            max(0f, ny - nh * 0.1f),
                            min(1f, nx + nw * 1.15f),
                            min(1f, ny + nh * 1.2f)
                        )

                        // IoU 匹配
                        var bestMatchId: String? = null
                        var bestIoU = 0.0f
                        val matchedIndices = mutableSetOf<Int>()

                        for ((idx, tracked) in trackedPersons.withIndex()) {
                            if (idx in matchedIndices) continue
                            val iou = computeIoU(expandedRect, tracked.second)
                            if (iou > bestIoU && iou > 0.3f) {
                                bestIoU = iou
                                bestMatchId = tracked.first
                                matchedIndices.add(idx)
                            }
                        }

                        val personId = bestMatchId ?: "person_${nextPersonId++}"

                        allDetections.add(mapOf(
                            "frameIndex" to frameIndex,
                            "x" to expandedRect.left.toDouble(),
                            "y" to expandedRect.top.toDouble(),
                            "width" to expandedRect.width().toDouble(),
                            "height" to expandedRect.height().toDouble(),
                            "confidence" to (pose.allPoseLandmarks.firstOrNull()
                                ?.inFrameLikelihood ?: 0.8).toDouble(),
                            "personId" to personId
                        ))
                    }

                    // 更新已追踪列表
                    trackedPersons.clear()
                    trackedPersons.addAll(
                        allDetections
                            .filter { (it["frameIndex"] as? Int) == frameIndex }
                            .map { det ->
                                Pair(
                                    (det["personId"] as? String) ?: "",
                                    RectF(
                                        ((det["x"] as? Number)?.toFloat() ?: 0f),
                                        ((det["y"] as? Number)?.toFloat() ?: 0f),
                                        ((det["x"] as? Number)?.toFloat() ?: 0f) +
                                            ((det["width"] as? Number)?.toFloat() ?: 0f),
                                        ((det["y"] as? Number)?.toFloat() ?: 0f) +
                                            ((det["height"] as? Number)?.toFloat() ?: 0f)
                                    )
                                )
                            }
                    )

                    // 回收 bitmap
                    bitmap.recycle()

                    val progress = frameIndex.toDouble() / max(totalFrames, 1)
                    progressHandler(min(progress, 1.0))
                }
            } finally {
                detector.close()
                retriever.release()
            }

            progressHandler(1.0)
            completion(allDetections, null)

        } catch (e: Exception) {
            completion(null, "ML Kit 检测失败: ${e.message}")
        }
    }

    private fun computeIoU(a: RectF, b: RectF): Float {
        val left = max(a.left, b.left)
        val top = max(a.top, b.top)
        val right = min(a.right, b.right)
        val bottom = min(a.bottom, b.bottom)

        if (left >= right || top >= bottom) return 0f

        val intersection = (right - left) * (bottom - top)
        val areaA = a.width() * a.height()
        val areaB = b.width() * b.height()
        val union = areaA + areaB - intersection

        return if (union > 0f) intersection / union else 0f
    }
}
