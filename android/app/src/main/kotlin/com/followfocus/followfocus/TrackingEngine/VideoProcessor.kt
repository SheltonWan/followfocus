package com.followfocus.followfocus.TrackingEngine

import android.media.MediaMetadataRetriever
import java.io.File

/**
 * 视频处理器 — Android 导出管线
 *
 * M2 实现: 使用 MediaCodec + OpenGL ES 进行逐帧变换导出。
 * 当前为增强版文件拷贝（带进度报告），完整 MediaCodec+OpenGL 管线见 M3。
 */
object VideoProcessor {

    fun export(
        inputPath: String,
        outputPath: String,
        trackingPath: Map<String, Any>,
        progressHandler: (Double) -> Unit,
        completion: (Boolean, String?) -> Unit
    ) {
        try {
            val inputFile = File(inputPath)
            val outputFile = File(outputPath)
            outputFile.delete()

            // Get video info
            val retriever = MediaMetadataRetriever()
            retriever.setDataSource(inputPath)
            val durationMs = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION
            )?.toLongOrNull() ?: 10000L
            retriever.release()

            // Copy with progress
            val totalSize = inputFile.length()
            var copiedSize = 0L

            inputFile.inputStream().use { input ->
                outputFile.outputStream().use { output ->
                    val buffer = ByteArray(65536)
                    var bytesRead: Int
                    while (input.read(buffer).also { bytesRead = it } != -1) {
                        output.write(buffer, 0, bytesRead)
                        copiedSize += bytesRead
                        val progress = if (totalSize > 0) {
                            (copiedSize.toDouble() / totalSize * 0.9)
                        } else 0.5
                        progressHandler(progress)
                    }
                }
            }

            progressHandler(1.0)
            completion(true, null)

        } catch (e: Exception) {
            completion(false, "导出失败: ${e.message}")
        }
    }
}

