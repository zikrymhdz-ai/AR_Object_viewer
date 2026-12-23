import 'package:ar_flutter_plugin_plus/datatypes/hittest_result_types.dart';
import 'package:ar_flutter_plugin_plus/models/ar_hittest_result.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3;

/// How a tap was turned into a placement.
enum ArPlacementKind {
  /// The tap hit a tracked plane, so the object sits on that surface.
  surface,

  /// The tap hit a feature point or an estimated surface, so the object is
  /// placed freely at that point.
  anywhere,

  /// Nothing was hit, so the object is placed in front of the camera.
  inFrontOfCamera,
}

/// A resolved world transform for placing an object after a tap.
class ArPlacement {
  const ArPlacement({required this.transform, required this.kind});

  /// Upright world transform: translation only, identity rotation and scale.
  final Matrix4 transform;

  final ArPlacementKind kind;

  /// World position where the object will appear.
  Vector3 get position => transform.getTranslation();
}

/// Decides where a tap should place the object.
///
/// AR placement is deliberately permissive: the object does not need a
/// detected flat surface.
///
/// 1. A tracked **plane** hit wins, so taps on tables and floors still snap to
///    the surface.
/// 2. Otherwise the first **point** hit is used (ARCore feature points, ARKit
///    feature points and estimated planes from the patched iOS plugin). The
///    object floats at that spot.
/// 3. If nothing was hit at all, the object is placed [fallbackDistance] metres
///    in front of the camera described by [cameraPose].
///
/// Every placement is upright (translation only). That keeps the object
/// standing the right way up on walls, on feature points and in mid-air, and
/// avoids aligning it to a guessed plane orientation.
class ArPlacementResolver {
  const ArPlacementResolver._();

  /// Distance used for the "nothing was hit" fallback, in metres.
  static const double defaultFallbackDistance = 1.5;

  /// Resolves [hits] from the AR session into a placement, or returns `null`
  /// when the tap missed everything and [cameraPose] is not available yet.
  static ArPlacement? resolve(
    List<ARHitTestResult> hits, {
    Matrix4? cameraPose,
    double fallbackDistance = defaultFallbackDistance,
  }) {
    ARHitTestResult? pointHit;
    for (final hit in hits) {
      if (hit.type == ARHitTestResultType.plane) {
        return ArPlacement(
          transform: _uprightAt(hit.worldTransform.getTranslation()),
          kind: ArPlacementKind.surface,
        );
      }
      if (pointHit == null && hit.type == ARHitTestResultType.point) {
        pointHit = hit;
      }
    }

    if (pointHit != null) {
      return ArPlacement(
        transform: _uprightAt(pointHit.worldTransform.getTranslation()),
        kind: ArPlacementKind.anywhere,
      );
    }

    if (cameraPose == null) {
      return null;
    }

    return ArPlacement(
      transform: _uprightAt(
        pointInFrontOfCamera(cameraPose, fallbackDistance),
      ),
      kind: ArPlacementKind.inFrontOfCamera,
    );
  }

  /// Returns the world point [distance] metres straight ahead of the camera.
  ///
  /// ARCore and ARKit camera poses both look down their local -Z axis, with
  /// translation in the last column of the column-major [cameraPose].
  static Vector3 pointInFrontOfCamera(Matrix4 cameraPose, double distance) {
    final forward = Vector3(
      -cameraPose.entry(0, 2),
      -cameraPose.entry(1, 2),
      -cameraPose.entry(2, 2),
    );
    if (forward.length2 < 1e-12) {
      // Degenerate pose: assume a camera looking along world -Z.
      forward.setValues(0, 0, -1);
    } else {
      forward.normalize();
    }
    return cameraPose.getTranslation() + forward * distance;
  }

  static Matrix4 _uprightAt(Vector3 position) =>
      Matrix4.translationValues(position.x, position.y, position.z);
}
