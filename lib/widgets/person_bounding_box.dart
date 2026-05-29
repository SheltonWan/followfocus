import 'package:flutter/material.dart';
import 'package:followfocus/models/person_detection.dart';

/// 人物边界框组件
class PersonBoundingBox extends StatelessWidget {
  final PersonDetection detection;
  final bool isSelected;
  final VoidCallback onTap;
  final int colorIndex;
  final List<Color> colors;

  const PersonBoundingBox({
    super.key,
    required this.detection,
    required this.isSelected,
    required this.onTap,
    required this.colorIndex,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final color = colors[colorIndex % colors.length];

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final boxLeft = detection.bbox.left * constraints.maxWidth;
          final boxTop = detection.bbox.top * constraints.maxHeight;
          final boxWidth = detection.bbox.width * constraints.maxWidth;
          final boxHeight = detection.bbox.height * constraints.maxHeight;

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
