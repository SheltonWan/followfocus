import 'package:flutter_test/flutter_test.dart';
import 'package:followfocus/models/video_file.dart';
import 'package:followfocus/models/person_detection.dart';
import 'package:followfocus/models/tracking_path.dart';
import 'package:followfocus/models/tracking_params.dart';

void main() {
  group('VideoFile', () {
    test('fromMap creates correct VideoFile', () {
      final map = {
        'path': '/test/video.mp4',
        'durationMs': 10000,
        'width': 1920,
        'height': 1080,
        'fps': 30.0,
      };
      final video = VideoFile.fromMap(map);
      expect(video.path, '/test/video.mp4');
      expect(video.durationMs, 10000);
      expect(video.width, 1920);
      expect(video.height, 1080);
      expect(video.fps, 30.0);
      expect(video.aspectRatio, 1920 / 1080);
    });

    test('toMap produces correct map', () {
      final video = VideoFile(
        path: '/test/video.mp4',
        durationMs: 10000,
        width: 1920,
        height: 1080,
        fps: 30.0,
      );
      final map = video.toMap();
      expect(map['path'], '/test/video.mp4');
      expect(map['durationMs'], 10000);
    });
  });

  group('PersonDetection', () {
    test('fromMap creates correct detection', () {
      final map = {
        'frameIndex': 5,
        'x': 0.3,
        'y': 0.2,
        'width': 0.25,
        'height': 0.55,
        'confidence': 0.92,
        'personId': 'person_1',
      };
      final detection = PersonDetection.fromMap(map);
      expect(detection.frameIndex, 5);
      expect(detection.bbox.left, 0.3);
      expect(detection.bbox.top, 0.2);
      expect(detection.confidence, 0.92);
      expect(detection.personId, 'person_1');
    });

    test('toMap roundtrips correctly', () {
      final map = {
        'frameIndex': 5,
        'x': 0.3,
        'y': 0.2,
        'width': 0.25,
        'height': 0.55,
        'confidence': 0.92,
        'personId': 'person_1',
      };
      final detection = PersonDetection.fromMap(map);
      final output = detection.toMap();
      expect(output['frameIndex'], 5);
      expect(output['confidence'], 0.92);
      expect(output['personId'], 'person_1');
    });
  });

  group('FrameTransform', () {
    test('identity transform has zero offset and scale 1', () {
      expect(FrameTransform.identity.dx, 0.0);
      expect(FrameTransform.identity.dy, 0.0);
      expect(FrameTransform.identity.scale, 1.0);
    });

    test('fromMap and toMap roundtrip', () {
      final map = {'dx': 0.15, 'dy': -0.08, 'scale': 1.5};
      final transform = FrameTransform.fromMap(map);
      expect(transform.dx, 0.15);
      expect(transform.dy, -0.08);
      expect(transform.scale, 1.5);

      final output = transform.toMap();
      expect(output['dx'], 0.15);
      expect(output['dy'], -0.08);
      expect(output['scale'], 1.5);
    });
  });

  group('TrackingPath', () {
    test('empty path returns identity transforms', () {
      const path = TrackingPath.empty;
      expect(path.totalFrames, 0);
      expect(path.transforms, isEmpty);
    });

    test('transformForFrame returns correct transform', () {
      final transforms = [
        const FrameTransform(dx: 0.1, dy: 0.0, scale: 1.0),
        const FrameTransform(dx: 0.2, dy: 0.0, scale: 1.2),
      ];
      final path = TrackingPath(transforms: transforms, totalFrames: 2);
      expect(path.transformForFrame(0).dx, 0.1);
      expect(path.transformForFrame(1).dx, 0.2);
      expect(path.transformForFrame(1).scale, 1.2);
    });

    test('transformForFrame returns identity for out of bounds', () {
      final path = TrackingPath(
        transforms: [const FrameTransform(dx: 0.1, dy: 0.0, scale: 1.0)],
        totalFrames: 1,
      );
      final outOfBounds = path.transformForFrame(99);
      expect(outOfBounds.dx, 0.0);
      expect(outOfBounds.scale, 1.0);
    });

    test('fromMap and toMap roundtrip', () {
      final map = {
        'transforms': [
          {'dx': 0.1, 'dy': -0.05, 'scale': 1.0},
          {'dx': 0.2, 'dy': 0.0, 'scale': 1.2},
        ],
        'totalFrames': 2,
      };
      final path = TrackingPath.fromMap(map);
      expect(path.totalFrames, 2);
      expect(path.transforms.length, 2);

      final output = path.toMap();
      expect(output['totalFrames'], 2);
      expect((output['transforms'] as List).length, 2);
    });
  });

  group('TrackingParams', () {
    test('default values are correct', () {
      const params = TrackingParams(targetPersonId: 'test');
      expect(params.targetPersonId, 'test');
      expect(params.smoothness, 50.0);
      expect(params.zoomLevel, 1.0);
    });

    test('copyWith creates new instance', () {
      const params = TrackingParams(targetPersonId: 'test');
      final updated = params.copyWith(smoothness: 75.0, zoomLevel: 1.5);
      expect(updated.targetPersonId, 'test');
      expect(updated.smoothness, 75.0);
      expect(updated.zoomLevel, 1.5);
      // Original unchanged
      expect(params.smoothness, 50.0);
    });

    test('supportedZoomLevels contains expected values', () {
      expect(TrackingParams.supportedZoomLevels, [1.0, 1.2, 1.5]);
    });
  });
}
