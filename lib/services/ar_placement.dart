import 'package:ar_flutter_plugin_plus/datatypes/hittest_result_types.dart';
import 'package:ar_flutter_plugin_plus/models/ar_hittest_result.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3;

/// How a tap was turned into a placement.
///
/// Only [surface] is used: the object must be placed on a tracked plane so it
/// stays fixed in the real world as the phone moves.
enum ArPlacementKind {
  /// The tap hit a tracked plane, so the object sits on that surface.
  surface,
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
/// Placement is deliberately restrictive: the object only goes on a tracked
/// plane. This keeps it anchored to the real world so it does not float or
/// drift as the phone moves.
///
/// 1. A tracked **plane** hit wins, so taps on tables and floors snap to
///    the surface.
/// 2. Feature-point hits and the "nothing was hit" camera-pose fallback are
///    no longer accepted — without a plane, nothing is placed.
class ArPlacementResolver {
  const ArPlacementResolver._();

  /// Resolves [hits] from the AR session into a placement, or returns `null`
  /// when no tracked plane was hit.
  static ArPlacement? resolve(List<ARHitTestResult> hits) {
    for (final hit in hits) {
      if (hit.type == ARHitTestResultType.plane) {
        return ArPlacement(
          transform: _uprightAt(hit.worldTransform.getTranslation()),
          kind: ArPlacementKind.surface,
        );
      }
    }
    return null;
  }

  static Matrix4 _uprightAt(Vector3 position) =>
      Matrix4.translationValues(position.x, position.y, position.z);
}
