import 'package:flutter/material.dart';
import 'package:followfocus/models/tracking_params.dart';

/// 缩放比选择器
class ZoomSelector extends StatelessWidget {
  final double selectedZoom;
  final bool autoZoom;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final VoidCallback? onAutoZoomToggled;

  const ZoomSelector({
    super.key,
    required this.selectedZoom,
    this.autoZoom = false,
    required this.enabled,
    required this.onChanged,
    this.onAutoZoomToggled,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '缩放',
              style: theme.textTheme.titleSmall?.copyWith(
                color: enabled
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurface.withAlpha(100),
              ),
            ),
            // 自动缩放开关
            if (onAutoZoomToggled != null)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '自动',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: autoZoom
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface.withAlpha(100),
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    height: 24,
                    child: Switch(
                      value: autoZoom,
                      onChanged: enabled ? (_) => onAutoZoomToggled?.call() : null,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        SegmentedButton<double>(
          segments: TrackingParams.supportedZoomLevels
              .map(
                (zoom) => ButtonSegment<double>(
                  value: zoom,
                  label: Text('${zoom.toStringAsFixed(1)}x'),
                ),
              )
              .toList(),
          selected: autoZoom ? {} : {selectedZoom},
          onSelectionChanged: enabled && !autoZoom
              ? (Set<double> newSelection) {
                  if (newSelection.isNotEmpty) {
                    onChanged(newSelection.first);
                  }
                }
              : null,
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
