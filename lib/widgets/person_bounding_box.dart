import 'package:flutter/material.dart';
import 'package:followfocus/models/person_detection.dart';

/// 人物边界框组件
class PersonBoundingBox extends StatelessWidget {
  final PersonDetection detection;
  final bool isSelected;
  final VoidCallback onTap;
  final int colorIndex;
  final List<Color> colors;
  /// 原始视频尺寸，用于计算 BoxFit.contain 后的实际显示区域
  final int videoWidth;
  final int videoHeight;

  const PersonBoundingBox({
    super.key,
    required this.detection,
    required this.isSelected,
    required this.onTap,
    required this.colorIndex,
    required this.colors,
    required this.videoWidth,
    required this.videoHeight,
  });

  @override
  Widget build(BuildContext context) {
    final color = colors[colorIndex % colors.length];

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 计算 BoxFit.contain 时视频内容在容器内的实际显示区域
          final cw = constraints.maxWidth;
          final ch = constraints.maxHeight;
          final videoAspect = videoWidth / videoHeight;
          final containerAspect = cw / ch;
          final double displayW, displayH, offsetX, offsetY;
          if (videoAspect > containerAspect) {
            // 视频更宽：左右无黑边，上下有黑边（letterbox）
            displayW = cw;
            displayH = cw / videoAspect;
            offsetX = 0;
            offsetY = (ch - displayH) / 2;
          } else {
            // 视频更高：上下无黑边，左右有黑边（pillarbox）
            displayH = ch;
            displayW = ch * videoAspect;
            offsetX = (cw - displayW) / 2;
            offsetY = 0;
          }
          final boxLeft = offsetX + detection.bbox.left * displayW;
          final boxTop = offsetY + detection.bbox.top * displayH;
          final boxWidth = detection.bbox.width * displayW;
          final boxHeight = detection.bbox.height * displayH;

          return Stack(
            children: [
              Positioned(
                left: boxLeft,
                top: boxTop,
                width: boxWidth,
                height: boxHeight,
                child: GestureDetector(
                  onTap: onTap,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: isSelected
                            ? color.withAlpha(255)
                            : color.withAlpha(isSelected ? 255 : 128),
                        width: isSelected ? 3.0 : 1.5,
                      ),
                      borderRadius: BorderRadius.circular(4),
                      color: isSelected
                          ? color.withAlpha(51)
                          : color.withAlpha(isSelected ? 51 : 20),
                    ),
                    child: isSelected
                        ? Align(
                            alignment: Alignment.topCenter,
                            child: Container(
                              margin: const EdgeInsets.only(top: 4),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '追踪中',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
