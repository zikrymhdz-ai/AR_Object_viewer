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

    test('returns null when only point hits are present', () {
      final placement = ArPlacementResolver.resolve([
        _hit(ARHitTestResultType.point, 0, 0, 0),
      ]);
      expect(placement, isNull);
    });

    test('returns null when only undefined hits are present', () {
      final placement = ArPlacementResolver.resolve([
        _hit(ARHitTestResultType.undefined, 9, 9, 9),
      ]);
      expect(placement, isNull);
    });

    test('returns null when nothing was hit', () {
      expect(ArPlacementResolver.resolve(const []), isNull);
    });
  });
}
