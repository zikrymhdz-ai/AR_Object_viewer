// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3, Vector4;

/// Result of projecting a 3D world point to 2D screen coordinates.
class ArProjectionResult {
  const ArProjectionResult({
    required this.screenPosition,
    required this.isVisible,
    required this.distance,
    required this.isBehindCamera,
    required this.scale,
  });

  /// Screen position in logical pixels (offset from top-left).
  final Offset screenPosition;

  /// Whether the point is in front of the camera and within the frustum.
  final bool isVisible;

  /// Distance from the camera to the point in meters.
  final double distance;

  /// Whether the point is behind the camera.
  final bool isBehindCamera;

  /// Suggested on-screen scale factor (1.0 = reference size).
  final double scale;
}

/// Builds a perspective projection matrix and projects world points to screen.
///
/// `ar_flutter_plugin_plus` only exposes `getCameraPose()` (camera-to-world,
/// column-major). It does not expose a projection matrix, so we build one
/// ourselves here. The math is approximate: it assumes a symmetric perspective
/// frustum with a fixed vertical FOV, which may not exactly match the device's
/// camera intrinsics. Use the debug FOV slider (long-press the part selector
/// bar) to tune alignment on a real phone.
class ArProjection {
  const ArProjection();

  /// Default vertical field of view in degrees. Tune this at runtime via the
  /// hidden debug overlay (long-press the part selector bar).
  static double fovDegrees = 60.0;

  /// Minimum and maximum on-screen scale for the floating cards.
  static const double _minScale = 0.55;
  static const double _maxScale = 1.8;

  /// Reference distance (meters) at which cards are drawn at 1:1 scale.
  static const double _referenceDistance = 1.6;

  /// Near and far clipping planes for the approximation frustum.
  static const double _near = 0.05;
  static const double _far = 200.0;

  /// Margin (logical pixels) kept around the screen edges so panels never
  /// touch the physical boundary.
  static const double _edgeMargin = 24.0;

  /// Builds a perspective projection matrix for the given [fovDegrees] and
  /// [aspect] (width / height).
  ///
  /// Uses OpenGL-style NDC: x,y in [-1,1], z in [-1,1], column-major layout.
  static Matrix4 perspectiveMatrix(double fovDegrees, double aspect) {
    final fovRad = fovDegrees * math.pi / 180.0;
    final f = 1.0 / math.tan(fovRad / 2.0);
    final n = _near;
    final fPlane = _far;

    return Matrix4.zero()
      ..setEntry(0, 0, f / aspect)
      ..setEntry(1, 1, f)
      ..setEntry(2, 2, (fPlane + n) / (n - fPlane))
      ..setEntry(2, 3, (2 * fPlane * n) / (n - fPlane))
      ..setEntry(3, 2, -1.0);
  }

  /// Projects a world-space position [worldPosition] to screen coordinates.
  ///
  /// [viewMatrix] is the world-to-camera matrix (inverse of the camera pose
  /// returned by `getCameraPose()`). [size] is the AR view size in logical
  /// pixels.
  static ArProjectionResult project(
    Vector3 worldPosition, {
    required Matrix4 viewMatrix,
    required Size size,
  }) {
    // World → camera space.
    final cameraSpace =
        viewMatrix * Vector4(worldPosition.x, worldPosition.y, worldPosition.z, 1.0);

    final isBehindCamera = cameraSpace.z > 0.0;
    final distance = cameraSpace.position.length;

    if (isBehindCamera || distance < 0.05) {
      return ArProjectionResult(
        screenPosition: Offset.zero,
        isVisible: false,
        distance: distance,
        isBehindCamera: isBehindCamera,
        scale: _minScale,
      );
    }

    // Camera → clip space.
    final projection = perspectiveMatrix(fovDegrees, size.width / size.height);
    final clipSpace = projection * cameraSpace;

    if (clipSpace.w == 0.0) {
      return const ArProjectionResult(
        screenPosition: Offset.zero,
        isVisible: false,
        distance: 0.0,
        isBehindCamera: false,
        scale: _minScale,
      );
    }

    // Perspective divide.
    final ndc = Vector3(
      clipSpace.x / clipSpace.w,
      clipSpace.y / clipSpace.w,
      clipSpace.z / clipSpace.w,
    );

    // NDC → screen coordinates.
    // OpenGL NDC: x,y in [-1, 1], y-up. Flutter: y-down from top-left.
    final screenX = (ndc.x + 1.0) / 2.0 * size.width;
    final screenY = (1.0 - ndc.y) / 2.0 * size.height;

    // Frustum culling with edge margin.
    final ndcX = ndc.x;
    final ndcY = ndc.y;
    final marginNdc = 2.0 * _edgeMargin / size.width.clamp(1, double.infinity);
    final isInFrustum =
        ndcX >= -1.0 + marginNdc &&
        ndcX <= 1.0 - marginNdc &&
        ndcY >= -1.0 + marginNdc &&
        ndcY <= 1.0 - marginNdc;

    final isVisible = isInFrustum && distance > 0.05;

    // Distance-based scale: closer = larger, clamped.
    final scale = (_referenceDistance / distance).clamp(_minScale, _maxScale);

    return ArProjectionResult(
      screenPosition: Offset(screenX, screenY),
      isVisible: isVisible,
      distance: distance,
      isBehindCamera: isBehindCamera,
      scale: scale,
    );
  }
}
