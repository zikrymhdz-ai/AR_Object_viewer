import 'dart:math' as math;

import 'package:ar_flutter_plugin_plus/datatypes/hittest_result_types.dart';
import 'package:ar_flutter_plugin_plus/models/ar_hittest_result.dart';
import 'package:ar_object_viewer/services/ar_placement.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3;

ARHitTestResult _hit(
  ARHitTestResultType type,
  double x,
  double y,
  double z, {
  Matrix4? transform,
}) {
  return ARHitTestResult(
    type,
    1.0,
    transform ?? Matrix4.translationValues(x, y, z),
  );
}

void _expectUprightAt(Matrix4 transform, Vector3 expected) {
  expect(transform.getTranslation().x, closeTo(expected.x, 1e-9));
  expect(transform.getTranslation().y, closeTo(expected.y, 1e-9));
  expect(transform.getTranslation().z, closeTo(expected.z, 1e-9));
  // Identity rotation (and scale): the object stands upright.
  expect(transform.entry(0, 0), closeTo(1, 1e-9));
  expect(transform.entry(1, 1), closeTo(1, 1e-9));
  expect(transform.entry(2, 2), closeTo(1, 1e-9));
  expect(transform.entry(0, 2), closeTo(0, 1e-9));
  expect(transform.entry(1, 2), closeTo(0, 1e-9));
  expect(transform.entry(2, 1), closeTo(0, 1e-9));
}

void main() {
  group('ArPlacementResolver.resolve', () {
    test('uses a tracked plane hit and keeps the object upright', () {
      final tiltedPlane = Matrix4.translationValues(1, 2, 3)
        ..rotateX(math.pi / 2);
      final placement = ArPlacementResolver.resolve([
        _hit(ARHitTestResultType.plane, 0, 0, 0, transform: tiltedPlane),
      ]);

      expect(placement, isNotNull);
      expect(placement!.kind, ArPlacementKind.surface);
      _expectUprightAt(placement.transform, Vector3(1, 2, 3));
    });

    test('prefers a plane hit over point hits in any order', () {
      final placement = ArPlacementResolver.resolve([
        _hit(ARHitTestResultType.point, 0.1, 0.2, 0.3),
        _hit(ARHitTestResultType.plane, 4, 5, 6),
        _hit(ARHitTestResultType.point, 7, 8, 9),
      ]);

      expect(placement!.kind, ArPlacementKind.surface);
      _expectUprightAt(placement.transform, Vector3(4, 5, 6));
    });

    test('places freely at a point hit when no plane was hit', () {
      final rotatedPoint = Matrix4.translationValues(0.4, -0.2, -1.1)
        ..rotateZ(0.7);
      final placement = ArPlacementResolver.resolve([
        _hit(ARHitTestResultType.point, 0, 0, 0, transform: rotatedPoint),
      ]);

      expect(placement, isNotNull);
      expect(placement!.kind, ArPlacementKind.anywhere);
      _expectUprightAt(placement.transform, Vector3(0.4, -0.2, -1.1));
    });

    test('uses the first point hit when there are several', () {
      final placement = ArPlacementResolver.resolve([
        _hit(ARHitTestResultType.point, 1, 1, 1),
        _hit(ARHitTestResultType.point, 2, 2, 2),
      ]);

      expect(placement!.kind, ArPlacementKind.anywhere);
      _expectUprightAt(placement.transform, Vector3(1, 1, 1));
    });

    test('ignores undefined hits and falls back to the camera pose', () {
      final camera = Matrix4.translationValues(0, 1.4, 0);
      final placement = ArPlacementResolver.resolve(
        [
          _hit(ARHitTestResultType.undefined, 9, 9, 9),
        ],
        cameraPose: camera,
      );

      expect(placement!.kind, ArPlacementKind.inFrontOfCamera);
      _expectUprightAt(placement.transform, Vector3(0, 1.4, -1.5));
    });

    test('returns null when nothing was hit and there is no camera pose', () {
      expect(ArPlacementResolver.resolve(const []), isNull);
    });

    test('places in front of the camera when the hit list is empty', () {
      final camera = Matrix4.translationValues(0, 1.5, 2);
      final placement = ArPlacementResolver.resolve(
        const [],
        cameraPose: camera,
      );

      expect(placement!.kind, ArPlacementKind.inFrontOfCamera);
      _expectUprightAt(placement.transform, Vector3(0, 1.5, 0.5));
    });

    test('follows the camera direction, not just its position', () {
      // Camera at (2, 3, 4), yawed -90 degrees so it looks along world +X.
      final camera = Matrix4.translationValues(2, 3, 4)
        ..rotateY(-math.pi / 2);
      final placement = ArPlacementResolver.resolve(
        const [],
        cameraPose: camera,
        fallbackDistance: 2,
      );

      final position = placement!.position;
      expect(position.x, closeTo(4, 1e-9));
      expect(position.y, closeTo(3, 1e-9));
      expect(position.z, closeTo(4, 1e-9));
      _expectUprightAt(placement.transform, position);
    });

    test('camera pitched down places the fallback point lower', () {
      final camera = Matrix4.translationValues(0, 1.5, 0)
        ..rotateX(-math.pi / 6);
      final placement = ArPlacementResolver.resolve(
        const [],
        cameraPose: camera,
      );

      final position = placement!.position;
      expect(position.x, closeTo(0, 1e-9));
      expect(position.y, closeTo(1.5 - 1.5 * 0.5, 1e-9));
      expect(position.z, closeTo(-1.5 * math.sqrt(3) / 2, 1e-9));
    });

    test('uses a world -Z forward direction for a degenerate camera pose', () {
      final placement = ArPlacementResolver.resolve(
        const [],
        cameraPose: Matrix4.zero(),
      );

      _expectUprightAt(placement!.transform, Vector3(0, 0, -1.5));
    });

    test('accepts a camera pose when hits only contain point data', () {
      // A plane or point hit must still win over the camera fallback.
      final placement = ArPlacementResolver.resolve(
        [_hit(ARHitTestResultType.point, 5, 6, 7)],
        cameraPose: Matrix4.translationValues(0, 0, 0),
      );

      expect(placement!.kind, ArPlacementKind.anywhere);
      _expectUprightAt(placement.transform, Vector3(5, 6, 7));
    });
  });
}
