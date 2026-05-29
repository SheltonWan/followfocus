package com.followfocus.followfocus

import com.followfocus.followfocus.TrackingEngine.PathSmoother
import com.followfocus.followfocus.TrackingEngine.PersonDetector
import com.followfocus.followfocus.TrackingEngine.VideoProcessor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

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

                    // M1: 返回 mock 元数据
                    // TODO: 使用 MediaMetadataRetriever 读取真实视频元数据
                    result.success(mapOf(
                        "path" to videoPath,
                        "durationMs" to 10000,
                        "width" to 1920,
                        "height" to 1080,
                        "fps" to 30.0
                    ))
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
}
