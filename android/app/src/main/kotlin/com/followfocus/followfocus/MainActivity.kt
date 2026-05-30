package com.followfocus.followfocus

import android.media.MediaMetadataRetriever
import android.util.Log
import com.followfocus.followfocus.TrackingEngine.PathSmoother
import com.followfocus.followfocus.TrackingEngine.PersonDetector
import com.followfocus.followfocus.TrackingEngine.VideoProcessor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        private const val TAG = "FollowFocus"
    }

    private var videoChannel: MethodChannel? = null
    private var isExporting = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 注册 Tracking Channel
        val trackingChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.followfocus/tracking"
        )
        trackingChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "ping" -> result.success("pong")

                "detectPersons" -> {
                    val args = call.arguments as? Map<*, *>
                    val videoPath = args?.get("videoPath") as? String ?: ""
                    val sampleRate = (args?.get("sampleRate") as? Int) ?: 5

                    PersonDetector.detectPersons(
                        videoPath = videoPath,
                        sampleRate = sampleRate,
                        progressHandler = { _ -> },
                        completion = { detections, error ->
                            if (error != null) {
                                // ML Kit 失败时回退到 mock 数据
                                result.success(generateMockDetections())
                            } else {
                                result.success(detections ?: emptyList<Map<String, Any>>())
                            }
                        }
                    )
                }

                "calculatePath" -> {
                    val args = call.arguments as? Map<*, *>
                    val totalFrames = (args?.get("totalFrames") as? Int) ?: 0
                    val videoWidth = (args?.get("videoWidth") as? Int) ?: 1920
                    val videoHeight = (args?.get("videoHeight") as? Int) ?: 1080
                    val targetId = args?.get("targetId") as? String ?: ""
                    val smoothness = (args?.get("smoothness") as? Number)?.toDouble() ?: 50.0
                    val zoom = (args?.get("zoom") as? Number)?.toDouble() ?: 1.0
                    val autoZoom = args?.get("autoZoom") as? Boolean ?: false
                    val easingCurve = args?.get("easingCurve") as? String ?: "linear"
                    val compositionRule = args?.get("compositionRule") as? String ?: "center"

                    // 解析检测结果并按 targetId 过滤
                    @Suppress("UNCHECKED_CAST")
                    val allDetections = (args?.get("detections") as? List<Map<String, Any?>>) ?: emptyList()
                    val targetDetections = allDetections.filter {
                        it["personId"] == targetId
                    }

                    // 使用 PathSmoother 计算真实追踪路径
                    val path = PathSmoother.calculatePath(
                        detections = targetDetections,
                        smoothness = smoothness,
                        zoomLevel = zoom,
                        autoZoom = autoZoom,
                        easingCurve = easingCurve,
                        compositionRule = compositionRule,
                        videoWidth = videoWidth,
                        videoHeight = videoHeight,
                        totalFrames = totalFrames
                    )
                    result.success(path)
                }

                "cancelDetection" -> result.success(null)

                else -> result.notImplemented()
            }
        }

        // 注册 Video Channel
        videoChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.followfocus/video"
        )
        videoChannel!!.setMethodCallHandler { call, result ->
            when (call.method) {
                "getMetadata" -> {
                    val args = call.arguments as? Map<*, *>
                    val videoPath = args?.get("videoPath") as? String ?: ""

                    Log.d(TAG, "getMetadata called, path=$videoPath")
                    try {
                        val retriever = MediaMetadataRetriever()
                        retriever.setDataSource(videoPath)

                        val durationMs = retriever.extractMetadata(
                            MediaMetadataRetriever.METADATA_KEY_DURATION
                        )?.toLongOrNull() ?: 0L

                        val width = retriever.extractMetadata(
                            MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH
                        )?.toIntOrNull() ?: 0

                        val height = retriever.extractMetadata(
                            MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT
                        )?.toIntOrNull() ?: 0

                        // 尝试获取帧率，部分设备/格式可能不支持
                        val frameRate = retriever.extractMetadata(
                            MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE
                        )?.toDoubleOrNull()

                        // 如果 CAPTURE_FRAMERATE 不可用，回退估算
                        val fps = frameRate
                            ?: retriever.extractMetadata(
                                MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT
                            )?.toIntOrNull()?.let { frameCount ->
                                if (durationMs > 0) frameCount * 1000.0 / durationMs else 30.0
                            } ?: 30.0

                        retriever.release()

                        val metadata = mapOf(
                            "path" to videoPath,
                            "durationMs" to durationMs,
                            "width" to width,
                            "height" to height,
                            "fps" to fps
                        )

                        Log.d(TAG, "getMetadata success: $metadata")
                        result.success(metadata)
                    } catch (e: Exception) {
                        Log.e(TAG, "getMetadata failed: ${e.message}", e)
                        result.error("METADATA_ERROR", "无法读取视频元数据: ${e.message}", null)
                    }
                }

                "exportVideo" -> {
                    val args = call.arguments as? Map<*, *>
                    val inputPath = args?.get("videoPath") as? String ?: ""
                    val outputPath = args?.get("outputPath") as? String ?: ""
                    @Suppress("UNCHECKED_CAST")
                    val trackingPath = args?.get("trackingPath") as? Map<String, Any>

                    if (trackingPath == null) {
                        result.error("INVALID_ARGS", "Missing trackingPath", null)
                        return@setMethodCallHandler
                    }

                    if (isExporting) {
                        result.error("EXPORTING", "已有导出任务进行中", null)
                        return@setMethodCallHandler
                    }

                    isExporting = true

                    VideoProcessor.export(
                        inputPath = inputPath,
                        outputPath = outputPath,
                        trackingPath = trackingPath,
                        progressHandler = { progress ->
                            videoChannel?.invokeMethod("exportProgress", progress)
                        },
                        completion = { success, errorMessage ->
                            isExporting = false
                            if (success) {
                                result.success(outputPath)
                            } else {
                                result.error("EXPORT_FAILED", errorMessage, null)
                            }
                        }
                    )
                }

                "cancelExport" -> result.success(null)

                else -> result.notImplemented()
            }
        }
    }

    /// 生成备用 mock 检测数据（ML Kit 失败时回退）
    private fun generateMockDetections(): List<Map<String, Any>> {
        return listOf(
            mapOf("frameIndex" to 0,   "x" to 0.10, "y" to 0.55, "width" to 0.22, "height" to 0.40, "confidence" to 0.92, "personId" to "person_1"),
            mapOf("frameIndex" to 50,  "x" to 0.18, "y" to 0.52, "width" to 0.22, "height" to 0.40, "confidence" to 0.91, "personId" to "person_1"),
            mapOf("frameIndex" to 100, "x" to 0.28, "y" to 0.48, "width" to 0.23, "height" to 0.42, "confidence" to 0.90, "personId" to "person_1"),
            mapOf("frameIndex" to 150, "x" to 0.38, "y" to 0.45, "width" to 0.23, "height" to 0.42, "confidence" to 0.89, "personId" to "person_1"),
            mapOf("frameIndex" to 200, "x" to 0.48, "y" to 0.42, "width" to 0.24, "height" to 0.43, "confidence" to 0.88, "personId" to "person_1"),
            mapOf("frameIndex" to 250, "x" to 0.58, "y" to 0.40, "width" to 0.24, "height" to 0.43, "confidence" to 0.87, "personId" to "person_1"),
            mapOf("frameIndex" to 300, "x" to 0.68, "y" to 0.38, "width" to 0.25, "height" to 0.44, "confidence" to 0.86, "personId" to "person_1"),
            mapOf("frameIndex" to 0,   "x" to 0.65, "y" to 0.12, "width" to 0.18, "height" to 0.48, "confidence" to 0.85, "personId" to "person_2"),
            mapOf("frameIndex" to 50,  "x" to 0.60, "y" to 0.15, "width" to 0.18, "height" to 0.48, "confidence" to 0.84, "personId" to "person_2"),
            mapOf("frameIndex" to 100, "x" to 0.52, "y" to 0.20, "width" to 0.19, "height" to 0.49, "confidence" to 0.83, "personId" to "person_2"),
            mapOf("frameIndex" to 150, "x" to 0.44, "y" to 0.26, "width" to 0.19, "height" to 0.49, "confidence" to 0.82, "personId" to "person_2"),
            mapOf("frameIndex" to 200, "x" to 0.36, "y" to 0.32, "width" to 0.20, "height" to 0.50, "confidence" to 0.81, "personId" to "person_2"),
            mapOf("frameIndex" to 250, "x" to 0.28, "y" to 0.36, "width" to 0.20, "height" to 0.50, "confidence" to 0.80, "personId" to "person_2"),
            mapOf("frameIndex" to 300, "x" to 0.20, "y" to 0.40, "width" to 0.21, "height" to 0.51, "confidence" to 0.79, "personId" to "person_2"),
        )
    }
}
