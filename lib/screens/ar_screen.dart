// ignore_for_file: deprecated_member_use
// Flutter 3.50 moved Material into package:material_ui, but
// ar_flutter_plugin_plus still depends on package:flutter/material.dart for
// its ARView and ScaffoldMessenger. Using the same library keeps the AR
// plugin's theme, snack bars and overlays fully compatible with this app.

import 'dart:async';
import 'dart:io';

import 'package:ar_flutter_plugin_plus/ar_flutter_plugin_plus.dart';
import 'package:ar_flutter_plugin_plus/datatypes/config_planedetection.dart';
import 'package:ar_flutter_plugin_plus/datatypes/node_types.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_session_manager.dart';
import 'package:ar_flutter_plugin_plus/models/ar_anchor.dart';
import 'package:ar_flutter_plugin_plus/models/ar_hittest_result.dart';
import 'package:ar_flutter_plugin_plus/models/ar_node.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:video_player/video_player.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3;

import '../models/ar_object.dart';
import '../services/ar_placement.dart';
import '../services/ar_support_service.dart';
import '../theme/app_theme.dart';
import '../utils/ar_projection.dart';
import '../widgets/app_status_view.dart';
import '../widgets/ar_glass_panel.dart';
import '../widgets/ar_tool_button.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/floating_info_card.dart';
import '../widgets/media_card.dart';

import 'part_detail_screen.dart';
import '../widgets/scan_reticle.dart';

/// Which side of the model a card is placed on.
enum CardSide {
  left,
  right,
}

/// High-level state of the AR screen.
///
/// Only [starting] and [active] mount the camera view; every other phase is a
// full-screen explanation with a clear way forward.
enum _ArPhase {
  checkingSupport,
  needsInstall,
  unsupported,
  permissionDenied,
  permissionPermanentlyDenied,
  permissionRestricted,
  starting,
  active,
  failed,
}

/// AR screen: requests camera access, places one local GLB object wherever the
/// user taps (a flat surface, a feature point or open space in front of the
/// camera) and lets the user move, rotate and resize it.
///
/// Gesture support comes from `ar_flutter_plugin_plus`: a one-finger drag pans
/// the placed object (`handlePans`) and a two-finger twist rotates it around
/// its vertical axis (`handleRotation`). The plugin has no pinch-to-scale
/// gesture, so the overlay stepper changes the node scale directly.
///
/// When an object is placed, a part selector bar appears at the top and
/// selecting a part shows floating info + media cards anchored next to the
/// 3D model in the AR scene. Because `ar_flutter_plugin_plus` 1.1.3 exposes
/// only the camera pose (view matrix) and **not** a projection matrix, we
/// build an approximate perspective projection ourselves in
/// `lib/utils/ar_projection.dart`. If the camera pose is unavailable or the
/// projection is invalid, the panels fall back to a fixed position on the
/// left side of the screen.
///
/// Per-part material highlighting is not supported by the plugin (it loads a
/// single GLB node), so highlighting is skipped.
class ArScreen extends StatefulWidget {
  const ArScreen({
    super.key,
    required this.object,
    this.supportService = const ArSupportService(),
  });

  final ARObject object;
  final ArSupportService supportService;

  @override
  State<ArScreen> createState() => _ArScreenState();
}

class _ArScreenState extends State<ArScreen> with WidgetsBindingObserver, TickerProviderStateMixin {
  /// Discrete size steps (35% – 300%). The bundled models are normalised to
  /// 28 cm, so 100% places them at roughly that size.
  static const List<double> _scaleSteps = <double>[
    0.35,
    0.5,
    0.65,
    0.8,
    1.0,
    1.25,
    1.5,
    2.0,
    2.5,
    3.0,
  ];
  static const int _defaultScaleIndex = 4;

  static const Duration _startupTimeout = Duration(seconds: 15);

  // ---- Lifecycle / managers -------------------------------------------------
  ARSessionManager? _sessionManager;
  ARObjectManager? _objectManager;
  ARAnchorManager? _anchorManager;

  /// Incremented whenever the platform view is (re)mounted. Used as the
  /// ARView key and to invalidate the startup timeout.
  int _viewGeneration = 0;

  /// Incremented whenever the platform view callbacks are wired or retired, so
  /// late native events and pending futures can detect that they are stale.
  int _initSequence = 0;

  Timer? _startupTimer;
  Timer? _tapNoticeTimer;

  /// Ticker that drives the approximate 3D→2D projection at ~30 Hz.
  Ticker? _projectionTicker;

  // ---- UI state --------------------------------------------------------------
  _ArPhase _phase = _ArPhase.checkingSupport;
  String? _failureMessage;

  ARNode? _node;
  ARPlaneAnchor? _anchor;
  bool _placing = false;
  int _scaleIndex = _defaultScaleIndex;

  /// Currently selected part for the floating info panels, or `null` when no
  /// part is selected (overview / START state).
  ARObjectPart? _selectedPart;

  /// Controller for the part video dialog, if one is open.
  VideoPlayerController? _videoController;

  /// Latest projection result from `ArProjection.project`.
  ArProjectionResult? _projectionResult;

  /// Smoothed screen position for the floating panels (low-pass filter).
  Offset? _smoothedScreenPosition;

  /// Smoothed scale for the floating panels.
  double _smoothedScale = 1.0;

  /// Whether the hidden FOV debug overlay is visible.
  bool _debugFovOverlay = false;

  /// Current debug FOV value (mirrors [ArProjection.fovDegrees]).
  double _debugFov = ArProjection.fovDegrees;

  /// Whether the hidden placement debug overlay is visible. Toggled by a
  // long-press on the object name in the AR top bar.
  bool _debugPlacementOverlay = false;

  /// Current projection mode: "native" (plugin worldToScreen), "approx"
  /// (lib/utils/ar_projection.dart), or "fixed" (fallback layout).
  String _projectionMode = 'approx';

  /// Latest native projection result from the plugin's worldToScreen channel.
  Map<String, dynamic>? _nativeProjectionResult;

  String? _trackingState;
  String? _trackingReason;
  String? _tapNotice;

  bool _supportCheckInFlight = false;
  bool _permissionFlowInFlight = false;
  bool _fetchingCameraPose = false;

  /// Currently selected group id (null when no group is selected).
  /// Only used when the object has groups defined.
  String? _selectedGroupId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _projectionTicker = Ticker(_onProjectionTick)..start();
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _projectionTicker?.dispose();
    _projectionTicker = null;
    _startupTimer?.cancel();
    _tapNoticeTimer?.cancel();
    _disposeVideoController();
    _retireManagers();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      unawaited(_handleAppResumed());
    }
  }

  // ---- Support & permission flow ---------------------------------------------

  /// Checks AR support and, if available, continues with the camera permission.
  Future<void> _bootstrap({bool showChecking = false}) async {
    if (!mounted || _supportCheckInFlight) {
      return;
    }
    _supportCheckInFlight = true;
    try {
      if (showChecking && mounted) {
        setState(() {
          _phase = _ArPhase.checkingSupport;
          _failureMessage = null;
        });
      }

      ArSupportStatus status;
      try {
        status = await widget.supportService.check();
      } catch (_) {
        // Let the AR plugin report the real problem if the native check fails.
        status = ArSupportStatus.supported;
      }
      if (!mounted) {
        return;
      }

      if (status == ArSupportStatus.supported) {
        await _ensureCameraAndStart();
        return;
      }

      setState(() {
        _phase = status == ArSupportStatus.needsInstall
            ? _ArPhase.needsInstall
            : _ArPhase.unsupported;
        _failureMessage = null;
      });
    } finally {
      _supportCheckInFlight = false;
    }
  }

  /// Requests the camera permission (when it can still be requested) and starts
  /// the AR view once access is granted.
  Future<void> _ensureCameraAndStart() async {
    if (!mounted || _permissionFlowInFlight) {
      return;
    }
    _permissionFlowInFlight = true;
    try {
      PermissionStatus status;
      try {
        status = await Permission.camera.status;
        if (mounted && status.isDenied) {
          // Ask once from here so this screen can explain every outcome.
          status = await Permission.camera.request();
        }
      } catch (_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _phase = _ArPhase.failed;
          _failureMessage =
              'The camera permission could not be checked. Please try again.';
        });
        return;
      }
      if (!mounted) {
        return;
      }

      if (status.isGranted || status.isLimited) {
        _startSession();
        return;
      }

      setState(() {
        if (status.isRestricted) {
          _phase = _ArPhase.permissionRestricted;
        } else if (status.isPermanentlyDenied) {
          _phase = _ArPhase.permissionPermanentlyDenied;
        } else {
          _phase = _ArPhase.permissionDenied;
        }
        _failureMessage = null;
      });
    } finally {
      _permissionFlowInFlight = false;
    }
  }

  /// Re-checks things that can change while the app is in the background:
  /// installing ARCore from the Play Store or granting camera access in
  /// Settings.
  Future<void> _handleAppResumed() async {
    if (!mounted) {
      return;
    }
    final phase = _phase;
    if (phase == _ArPhase.needsInstall) {
      await _bootstrap(showChecking: true);
    } else if (phase == _ArPhase.permissionPermanentlyDenied) {
      await _ensureCameraAndStart();
    }
  }

  /// Mounts a fresh camera view and arms the startup timeout.
  void _startSession() {
    _retireManagers();
    _startupTimer?.cancel();
    _tapNoticeTimer?.cancel();
    _disposeVideoController();
    _selectPart(null);
    _resetProjection();
    setState(() {
      _viewGeneration++;
      _phase = _ArPhase.starting;
      _failureMessage = null;
      _node = null;
      _anchor = null;
      _placing = false;
      _scaleIndex = _defaultScaleIndex;
      _trackingState = null;
      _trackingReason = null;
      _tapNotice = null;
    });
    _armStartupTimeout();
  }

  void _armStartupTimeout() {
    _startupTimer?.cancel();
    final generation = _viewGeneration;
    _startupTimer = Timer(_startupTimeout, () {
      if (!mounted ||
          generation != _viewGeneration ||
          _phase != _ArPhase.starting) {
        return;
      }
      _failCurrentSession(
        'The AR session didn’t start in time. Close any other app that is '
        'using the camera, make sure Google Play Services for AR (ARCore) is '
        'up to date on Android, then try again.',
      );
    });
  }

  void _retrySession() {
    if (!mounted) {
      return;
    }
    _retireManagers();
    _startupTimer?.cancel();
    _tapNoticeTimer?.cancel();
    _disposeVideoController();
    _selectPart(null);
    _resetProjection();
    setState(() {
      _viewGeneration++;
      _phase = _ArPhase.starting;
      _failureMessage = null;
      _node = null;
      _anchor = null;
      _placing = false;
      _scaleIndex = _defaultScaleIndex;
      _trackingState = null;
      _trackingReason = null;
      _tapNotice = null;
    });
    _armStartupTimeout();
  }

  // ---- Platform view wiring --------------------------------------------------

  /// Drops the current managers (if any) and makes every pending callback stale.
  void _retireManagers() {
    final session = _sessionManager;
    _sessionManager = null;
    _objectManager = null;
    _anchorManager = null;
    _initSequence++;
    if (session != null) {
      unawaited(session.dispose());
    }
  }

  bool _isCurrent(int sequence, ARSessionManager sessionManager) {
    return mounted &&
        sequence == _initSequence &&
        identical(_sessionManager, sessionManager);
  }

  void _onArViewCreated(
    ARSessionManager arSessionManager,
    ARObjectManager arObjectManager,
    ARAnchorManager arAnchorManager,
    ARLocationManager arLocationManager,
  ) {
    if (!mounted) {
      unawaited(arSessionManager.dispose());
      return;
    }

    // If the platform view was recreated, start from a clean slate.
    _retireManagers();
    _initSequence++;
    final sequence = _initSequence;

    _sessionManager = arSessionManager;
    _objectManager = arObjectManager;
    _anchorManager = arAnchorManager;

    // Register callbacks before initialising so early taps or tracking updates
    // are never delivered to a missing handler.
    arSessionManager.onPlaneOrPointTap = (hits) {
      if (_isCurrent(sequence, arSessionManager)) {
        unawaited(_onArTap(sequence, hits));
      }
    };
    arSessionManager.onTrackingStateChanged = (state, reason) {
      if (_isCurrent(sequence, arSessionManager)) {
        _onTrackingStateChanged(state, reason);
      }
    };
    arObjectManager.onPanEnd = (nodeName, transform) {
      if (_isCurrent(sequence, arSessionManager)) {
        _syncNodeTransform(nodeName, transform);
      }
    };
    arObjectManager.onRotationEnd = (nodeName, transform) {
      if (_isCurrent(sequence, arSessionManager)) {
        _syncNodeTransform(nodeName, transform);
      }
    };

    setState(() {
      _phase = _ArPhase.starting;
      _failureMessage = null;
      _node = null;
      _anchor = null;
      _placing = false;
      _scaleIndex = _defaultScaleIndex;
      _tapNotice = null;
    });
    _armStartupTimeout();

    unawaited(
      _initializeSession(sequence, arSessionManager, arObjectManager),
    );
  }

  Future<void> _initializeSession(
    int sequence,
    ARSessionManager sessionManager,
    ARObjectManager objectManager,
  ) async {
    try {
      objectManager.onInitialize(iosScaleFactor: 1.0, androidScaleFactor: 1.0);
      final initFuture = sessionManager.onInitialize(
        showAnimatedGuide: false,
        autoHideCoachingOverlay: true,
        showFeaturePoints: false,
        showPlanes: true,
        showWorldOrigin: false,
        handleTaps: true,
        handlePans: true,
        handleRotation: true,
      );

      if (Platform.isIOS) {
        // The iOS side of ar_flutter_plugin_plus never replies to the `init`
        // method call, even though it configures and runs the AR session.
        // Wait a short moment for the call to reach the platform, then treat
        // the session as ready while still listening for a platform error.
        initFuture.then<void>(
          (_) {},
          onError: (Object error) {
            if (mounted && sequence == _initSequence) {
              _failCurrentSession(_describeInitError(error));
            }
          },
        );
        await Future<void>.delayed(const Duration(milliseconds: 350));
      } else {
        await initFuture;
      }

      if (!mounted || sequence != _initSequence) {
        return;
      }
      _startupTimer?.cancel();
      setState(() {
        _phase = _ArPhase.active;
        _placing = false;
      });
    } catch (error) {
      if (!mounted || sequence != _initSequence) {
        return;
      }
      _failCurrentSession(_describeInitError(error));
    }
  }

  String _describeInitError(Object error) {
    if (error is PlatformException) {
      final detail = error.message?.trim() ?? '';
      final code = error.code.trim();
      final reason = detail.isNotEmpty
          ? detail
          : (code.isNotEmpty && code.toLowerCase() != 'error' ? code : null);
      if (reason != null) {
        final lower = reason.toLowerCase();
        if (lower.contains('not installed')) {
          return 'Google Play Services for AR (ARCore) isn’t installed on this '
              'device. Install it from the Play Store, then try again.';
        }
        if (lower.contains('not compatible') ||
            lower.contains('not supported') ||
            lower.contains('too old')) {
          return 'This device can’t run AR with the current AR software '
              '($reason). Update Google Play Services for AR, or try on '
              'another device.';
        }
        return 'The AR session couldn’t start: $reason';
      }
      return 'The AR session couldn’t start (code: $code).';
    }
    if (error is MissingPluginException) {
      return 'AR isn’t available in this build of the app. Rebuild and '
          'reinstall the app, then try again.';
    }
    return 'The AR session couldn’t start on this device. Close other apps '
        'that use the camera, then try again.';
  }

  /// Fails the current session, unmounts the camera view and shows [message].
  void _failCurrentSession(String message) {
    if (!mounted) {
      return;
    }
    _startupTimer?.cancel();
    _startupTimer = null;
    _tapNoticeTimer?.cancel();
    _disposeVideoController();
    _selectPart(null);
    _resetProjection();
    _retireManagers();
    setState(() {
      _phase = _ArPhase.failed;
      _failureMessage = message;
      _node = null;
      _anchor = null;
      _placing = false;
      _scaleIndex = _defaultScaleIndex;
      _tapNotice = null;
    });
  }

  // ---- Part selection --------------------------------------------------------

  /// Selects or deselects a part. When [part] is `null` (or the same part is
  /// tapped again), the floating info panels are hidden.
  void _selectPart(ARObjectPart? part) {
    if (!mounted) {
      return;
    }
    if (_selectedPart?.id == part?.id) {
      setState(() => _selectedPart = null);
    } else {
      setState(() => _selectedPart = part);
    }
  }

  /// Selects or deselects a part group. When [groupId] is `null` (or the same
  /// group is tapped again), no group is active and no part buttons are shown.
  void _selectGroup(String? groupId) {
    if (!mounted) {
      return;
    }
    if (_selectedGroupId == groupId) {
      setState(() => _selectedGroupId = null);
    } else {
      setState(() => _selectedGroupId = groupId);
    }
  }

  /// Selects the first part of the object (first part of the first group if
  /// the object has groups). Used by the START button when no part is selected.
  void _selectFirstPart() {
    if (!mounted) {
      return;
    }
    final parts = widget.object.parts;
    if (parts.isEmpty) {
      return;
    }
    setState(() => _selectedPart = parts.first);
  }

  /// Plays the part's video clip in a dialog.
  void _playPartVideo(ARObjectPartMedia media) {
    _disposeVideoController();
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.80),
      builder: (_) => _PartVideoDialog(media: media),
    );
  }

  void _disposeVideoController() {
    final controller = _videoController;
    _videoController = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
  }

  // ---- Projection ------------------------------------------------------------

  /// Resets projection state when the session is (re)started or the object is
  /// reset.
  void _resetProjection() {
    _projectionResult = null;
    _nativeProjectionResult = null;
    _projectionMode = 'approx';
    _smoothedScreenPosition = null;
    _smoothedScale = 1.0;
  }

  /// ~30 Hz tick: fetch the camera pose, project the model position, and smooth
  /// the result. Runs only while an object is placed and a part is selected.
  void _onProjectionTick(Duration elapsed) {
    if (!mounted ||
        _phase != _ArPhase.active ||
        _node == null ||
        _anchor == null ||
        _selectedPart == null ||
        _fetchingCameraPose) {
      return;
    }
    _fetchAndProject();
  }

  /// Fetches the camera pose and projects the model's world position to screen.
  ///
  /// Tries the plugin's native worldToScreen first (real camera intrinsics),
  /// then falls back to the approximate projection, then to fixed layout.
  Future<void> _fetchAndProject() async {
    _fetchingCameraPose = true;
    try {
      final sessionManager = _sessionManager;
      if (sessionManager == null || !mounted) {
        return;
      }

      // Model world position = anchor world position + node's anchor-relative
      // offset (updated by pan gestures via _syncNodeTransform).
      final anchorPosition = _anchor!.transformation.getTranslation();
      final nodeOffset = _node!.transform.getTranslation();
      final modelPosition = Vector3(
        anchorPosition.x + nodeOffset.x,
        anchorPosition.y + nodeOffset.y,
        anchorPosition.z + nodeOffset.z,
      );

      // ---- Try native projection first ----
      Map<String, dynamic>? nativeResult;
      try {
        nativeResult = await sessionManager.getWorldToScreen(modelPosition);
      } catch (_) {
        nativeResult = null;
      }

      if (!mounted) {
        return;
      }

      if (nativeResult != null &&
          nativeResult['visible'] == true &&
          nativeResult['x'] != null &&
          nativeResult['y'] != null) {
        final screenX = (nativeResult['x'] as num).toDouble();
        final screenY = (nativeResult['y'] as num).toDouble();
        final depth = (nativeResult['depth'] as num?)?.toDouble() ?? 0.0;
        final distance = depth.clamp(0.05, 200.0);
        final scale = (1.6 / distance).clamp(0.55, 1.8);

        final smoothedOffset = _smoothedScreenPosition == null
            ? Offset(screenX, screenY)
            : Offset(
                _smoothedScreenPosition!.dx +
                    (screenX - _smoothedScreenPosition!.dx) * 0.25,
                _smoothedScreenPosition!.dy +
                    (screenY - _smoothedScreenPosition!.dy) * 0.25,
              );
        final smoothedScale =
            _smoothedScale + (scale - _smoothedScale) * 0.25;

        setState(() {
          _projectionMode = 'native';
          _nativeProjectionResult = nativeResult;
          _projectionResult = ArProjectionResult(
            screenPosition: smoothedOffset,
            isVisible: true,
            distance: distance,
            isBehindCamera: false,
            scale: smoothedScale,
          );
          _smoothedScreenPosition = smoothedOffset;
          _smoothedScale = smoothedScale;
        });
        return;
      }

      // ---- Fall back to approximate projection ----
      Matrix4? cameraPose;
      try {
        cameraPose = await sessionManager.getCameraPose();
      } catch (_) {
        cameraPose = null;
      }
      if (!mounted || cameraPose == null) {
        _setProjectionInvalid();
        return;
      }

      // getCameraPose() returns camera→world (column-major). Invert to get
      // world→camera.
      final viewMatrix = Matrix4.inverted(cameraPose);

      final size = MediaQuery.sizeOf(context);
      final result = ArProjection.project(
        modelPosition,
        viewMatrix: viewMatrix,
        size: size,
      );

      if (!mounted) {
        return;
      }

      if (!result.isVisible ||
          result.screenPosition.dx.isNaN ||
          result.screenPosition.dy.isNaN) {
        _setProjectionInvalid();
        return;
      }

      // Low-pass filter for smooth movement.
      final alpha = 0.25;
      final smoothedOffset = _smoothedScreenPosition == null
          ? result.screenPosition
          : Offset(
              _smoothedScreenPosition!.dx +
                  (result.screenPosition.dx - _smoothedScreenPosition!.dx) *
                      alpha,
              _smoothedScreenPosition!.dy +
                  (result.screenPosition.dy - _smoothedScreenPosition!.dy) *
                      alpha,
            );
      final smoothedScale =
          _smoothedScale + (result.scale - _smoothedScale) * alpha;

      setState(() {
        _projectionMode = 'approx';
        _nativeProjectionResult = null;
        _projectionResult = result;
        _smoothedScreenPosition = smoothedOffset;
        _smoothedScale = smoothedScale;
      });
    } finally {
      _fetchingCameraPose = false;
    }
  }

  void _setProjectionInvalid() {
    if (!mounted) {
      return;
    }
    setState(() {
      _projectionResult = null;
      _nativeProjectionResult = null;
      _projectionMode = 'fixed';
      _smoothedScreenPosition = null;
      _smoothedScale = 1.0;
    });
  }

  // ---- AR interactions -------------------------------------------------------

  void _onTrackingStateChanged(String state, String reason) {
    final nextState = state.trim().toUpperCase();
    final nextReason = reason.trim().toUpperCase();
    if (_trackingState == nextState && _trackingReason == nextReason) {
      return;
    }
    setState(() {
      _trackingState = nextState;
      _trackingReason = nextReason;
    });
  }

  bool get _trackingPaused =>
      _trackingState == 'PAUSED' || _trackingState == 'STOPPED';

  /// Human explanation for a paused or stopped tracking state, if any.
  String? get _trackingIssue {
    if (!_trackingPaused) {
      return null;
    }
    switch ((_trackingReason ?? '').toUpperCase()) {
      case 'INSUFFICIENT_LIGHT':
        return 'It’s too dark here. Move somewhere brighter with more light.';
      case 'EXCESSIVE_MOTION':
        return 'You’re moving too fast. Hold your phone steady for a moment.';
      case 'INSUFFICIENT_FEATURES':
        return 'Not enough detail here. Move slowly across a textured area so '
            'AR can keep track of your space.';
      case 'CAMERA_UNAVAILABLE':
        return 'The camera is unavailable. Close other apps using the camera '
            'and try again.';
      case 'BAD_STATE':
        return 'AR tracking stopped. Tap Reset or reopen this screen to '
            'continue.';
      default:
        return 'Tracking is paused. Move your phone slowly and point it at a '
            'textured area.';
    }
  }

  String get _statusLabel {
    if (_phase != _ArPhase.active) {
      return 'STARTING';
    }
    if (_trackingPaused) {
      return 'PAUSED';
    }
    if (_trackingState == 'TRACKING') {
      return _node != null ? 'PLACED' : 'TRACKING';
    }
    return _node != null ? 'PLACED' : 'READY';
  }

  Color get _statusColor {
    if (_phase != _ArPhase.active) {
      return AppColors.textFaint;
    }
    return _trackingPaused ? AppColors.amber : AppColors.mint;
  }

  void _showTapNotice(String message) {
    _tapNoticeTimer?.cancel();
    setState(() => _tapNotice = message);
    _tapNoticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _tapNotice == message) {
        setState(() => _tapNotice = null);
      }
    });
  }

  /// Handles a tap reported by the native AR session.
  ///
  /// The object is placed only on a tracked plane hit. The hit's pose is used
  // to create an AR anchor at that exact location, and the model node is
  // attached to that anchor so it stays fixed in the real world as the phone
  // moves. Feature-point hits and the "nothing was hit" camera-pose fallback
  // are no longer accepted — without a plane, nothing is placed.
  //
  // The old fallback used `sessionManager.getCameraPose()` to place the model
  // a fixed distance in front of the camera when nothing was hit. Because that
  // position is not anchored to any real-world surface, the object appeared to
  // float and drift as AR tracking refined its understanding of the scene.
  Future<void> _onArTap(int sequence, List<ARHitTestResult> hits) async {
    if (!mounted ||
        sequence != _initSequence ||
        _phase != _ArPhase.active ||
        _placing ||
        _node != null ||
        _anchor != null) {
      return;
    }
    final sessionManager = _sessionManager;
    final objectManager = _objectManager;
    final anchorManager = _anchorManager;
    if (sessionManager == null ||
        objectManager == null ||
        anchorManager == null) {
      return;
    }

    final placement = ArPlacementResolver.resolve(hits);
    if (placement == null) {
      // No tracked plane was hit. Do not fall back to camera-pose placement:
      // an unanchored object would float and drift. Ask the user to keep
      // scanning for a plane instead.
      _showTapNotice(
        'No surface detected yet. Move your phone slowly over the floor or a '
        'table until a plane is found, then tap to place.',
      );
      return;
    }

    _tapNoticeTimer?.cancel();
    setState(() {
      _placing = true;
      _tapNotice = null;
    });

    // Apply arYOffset as a vertical adjustment at placement time. The plane
    // hit pose gives the surface point; arYOffset lifts or lowers the model
    // relative to that point.
    final anchorPosition = placement.position;
    final anchorTransform = Matrix4.translationValues(
      anchorPosition.x,
      anchorPosition.y + widget.object.arYOffset,
      anchorPosition.z,
    );
    final anchor = ARPlaneAnchor(transformation: anchorTransform);
    bool? anchorAdded;
    try {
      anchorAdded = await anchorManager.addAnchor(anchor);
    } catch (_) {
      anchorAdded = false;
    }
    if (!mounted || sequence != _initSequence) {
      anchorManager.removeAnchor(anchor);
      return;
    }
    if (anchorAdded != true) {
      setState(() => _placing = false);
      _showTapNotice(
        'That spot couldn’t be anchored. Hold steady for a moment and tap '
        'again.',
      );
      return;
    }

    setState(() => _anchor = anchor);

    // Apply arScale as the initial model scale. The on-screen zoom stepper
    // acts as a multiplier on top of this value.
    final node = ARNode(
      name: 'ar_object_${widget.object.id}_$sequence',
      type: NodeType.localGLB,
      uri: widget.object.model,
      scale: Vector3.all(widget.object.arScale),
    );

    bool? nodeAdded;
    try {
      nodeAdded = await objectManager.addNode(node, planeAnchor: anchor);
    } catch (_) {
      nodeAdded = false;
    }
    if (!mounted || sequence != _initSequence) {
      // The screen was left (or the session restarted) while the model was
      // being attached — clean up the native side best-effort.
      objectManager.removeNode(node);
      anchorManager.removeAnchor(anchor);
      return;
    }
    if (nodeAdded != true) {
      anchorManager.removeAnchor(anchor);
      setState(() {
        _anchor = null;
        _placing = false;
      });
      _showTapNotice('The model couldn’t be placed. Tap again to try.');
      return;
    }

    // Log placement diagnostics to the console.
    debugPrint(
      'AR placement: object=${widget.object.id} scale=${widget.object.arScale} '
      'yOffset=${widget.object.arYOffset} '
      'position=(${anchorPosition.x.toStringAsFixed(3)},'
      '${anchorPosition.y.toStringAsFixed(3)},'
      '${anchorPosition.z.toStringAsFixed(3)})',
    );

    setState(() {
      _node = node;
      _placing = false;
      _tapNotice = null;
      _scaleIndex = _defaultScaleIndex;
      _selectPart(null);
      _resetProjection();
    });
  }

  /// Keeps the Dart-side node transform in sync with the native pan/rotation
  /// result, so changing the scale afterwards preserves position and rotation.
  void _syncNodeTransform(String nodeName, Matrix4 transform) {
    final node = _node;
    if (node == null || node.name != nodeName) {
      return;
    }
    node.transform = transform;
  }

  void _stepScale(int direction) {
    final node = _node;
    if (node == null) {
      return;
    }
    final next = (_scaleIndex + direction)
        .clamp(0, _scaleSteps.length - 1)
        .toInt();
    if (next == _scaleIndex) {
      return;
    }
    node.scale = Vector3.all(widget.object.arScale * _scaleSteps[next]);
    setState(() => _scaleIndex = next);
  }

  void _resetPlacement() {
    if (_placing) {
      return;
    }
    final node = _node;
    final anchor = _anchor;
    final objectManager = _objectManager;
    final anchorManager = _anchorManager;
    if (node == null && anchor == null) {
      return;
    }

    _tapNoticeTimer?.cancel();
    _disposeVideoController();
    _selectPart(null);
    _resetProjection();
    setState(() {
      _node = null;
      _anchor = null;
      _placing = false;
      _tapNotice = null;
      _scaleIndex = _defaultScaleIndex;
    });

    if (node != null) {
      objectManager?.removeNode(node);
    }
    if (anchor != null) {
      anchorManager?.removeAnchor(anchor);
    }
  }

  // ---- Sheet & navigation actions --------------------------------------------

  void _goBack() {
    Navigator.of(context).maybePop();
  }

  void _openPartDetail(ARObjectPart part) {
    final partIndex = widget.object.parts.indexOf(part);
    if (partIndex == -1) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PartDetailScreen(
          object: widget.object,
          partIndex: partIndex,
        ),
      ),
    );
  }

  Future<void> _openArCoreInstall() async {
    final opened = await widget.supportService.openArCoreInstall();
    if (!mounted || opened) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Couldn’t open the Play Store. Install “Google Play Services for AR” '
          'and tap Check again.',
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    final opened = await openAppSettings();
    if (!mounted || opened) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Couldn’t open device settings. Open Settings and allow Camera for '
          'AR Object Viewer, then come back.',
        ),
      ),
    );
  }

  // ---- Part selector bar -----------------------------------------------------

  /// Returns the parts visible in the selector bar.
  /// When the object has groups and a group is selected, only that group's
  /// parts are shown. Otherwise all parts are shown.
  List<ARObjectPart> _visibleParts() {
    final groups = widget.object.groups;
    if (groups == null || groups.isEmpty || _selectedGroupId == null) {
      return widget.object.parts;
    }
    return widget.object.parts
        .where((part) => part.group == _selectedGroupId)
        .toList(growable: false);
  }

  /// Returns the active group (matching [_selectedGroupId]) or null.
  ARObjectGroup? _activeGroup() {
    final groups = widget.object.groups;
    if (groups == null || groups.isEmpty || _selectedGroupId == null) {
      return null;
    }
    return groups.firstWhere((g) => g.id == _selectedGroupId, orElse: () => throw StateError('Group not found'));
  }

  Widget _buildPartSelectorBar(BuildContext context) {
    final groups = widget.object.groups;
    final hasGroups = groups != null && groups.isNotEmpty;
    final visibleParts = _visibleParts();
    final activeGroup = _activeGroup();

    return GestureDetector(
      onLongPress: () {
        setState(() {
          _debugFovOverlay = !_debugFovOverlay;
          _debugFov = ArProjection.fovDegrees;
        });
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ---- Group pills (only when object has groups) ----
          if (hasGroups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: SizedBox(
                height: 32,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    // All groups pill (shows all parts when active)
                    _GroupPill(
                      label: 'All',
                      isSelected: _selectedGroupId == null,
                      onTap: () {
                        _selectGroup(null);
                        // When switching to "All", deselect any part
                        if (_selectedPart != null) {
                          _selectPart(null);
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    ...groups.map(
                      (group) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _GroupPill(
                          label: group.title,
                          isSelected: _selectedGroupId == group.id,
                          color: group.color,
                          onTap: () {
                            _selectGroup(group.id);
                            // When switching groups, deselect any part
                            if (_selectedPart != null) {
                              _selectPart(null);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          // ---- Part buttons ----
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                // ---- START / overview button ----
                _StartButton(
                  isSelected: _selectedPart == null,
                  onTap: () {
                    if (_selectedPart == null) {
                      _selectFirstPart();
                    } else {
                      _selectPart(null);
                    }
                  },
                ),
                const SizedBox(width: 12),
                // ---- One button per visible part ----
                ...visibleParts.map(
                  (part) => Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: _PartButton(
                      icon: Icons.label_outline_rounded,
                      label: part.shortLabel ?? part.label,
                      isSelected: _selectedPart?.id == part.id,
                      onTap: () {
                        if (_selectedPart?.id == part.id) {
                          _selectPart(null);
                        } else {
                          _selectPart(part);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          // ---- Group label hint (shown when a group is active) ----
          if (hasGroups && activeGroup != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                'Parts in ${activeGroup.title}',
                style: const TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted,
                  letterSpacing: 0.3,
                  height: 1.3,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---- Floating info panels --------------------------------------------------

  /// Half-width of the model in metres, used to compute the on-screen radius
  /// for card placement. The plugin does not expose a bounding-box API, so we
  /// use a default of 0.3 m unless overridden by arTargetSize (not implemented).
  static const double _defaultModelHalfWidth = 0.3;

  /// Floating info + media cards for the selected part, positioned beside the
  /// placed 3D model using projected screen coordinates.
  ///
  /// Cards are small (150-170 px wide) and float to the left/right of the
  /// model, following it as the phone moves. If one side lacks room, both
  /// cards stack on the side with more space. Cards never leave the screen
  /// and never overlap the top bar, part selector, zoom control, or bottom
  /// bar. When the model is off-screen or behind the camera, cards fade out.
  Widget _buildFloatingPanels(BuildContext context) {
    final part = _selectedPart!;
    final media = part.media;
    final hasMedia = media != null;

    final size = MediaQuery.sizeOf(context);
    final result = _projectionResult;
    final useProjection = result?.isVisible == true;

    // Determine the model's screen center and on-screen radius.
    Offset? centerPos;
    double? screenRadius;
    if (useProjection) {
      centerPos = _smoothedScreenPosition ?? result!.screenPosition;
      // Estimate on-screen radius from model half-width and projection scale.
      // At scale 1.0 (reference distance 1.6m), a 0.3m half-width object
      // appears roughly 90px in radius on a typical phone screen.
      final projectedScale = result!.scale;
      screenRadius = _defaultModelHalfWidth * 300.0 * projectedScale;
    }

    final isVisible = useProjection && centerPos != null;

    // Card dimensions (logical pixels), clamped to 42% of screen width.
    final maxCardWidth = (size.width * 0.42).clamp(150.0, 170.0);
    final cardWidth = maxCardWidth.clamp(150.0, 170.0);
    final cardGap = 12.0;

    // Distance-based scale, clamped 0.8x-1.1x.
    double distanceScale = 1.0;
    if (result != null && result.distance > 0) {
      distanceScale = (1.6 / result.distance).clamp(0.8, 1.1);
    }
    final combinedScale = useProjection ? (_smoothedScale * distanceScale) : 1.0;

    // Compute card positions: info to the left, media to the right.
    final radius = screenRadius ?? 0.0;
    final cx = centerPos?.dx ?? size.width / 2;
    final cy = centerPos?.dy ?? size.height / 2;

    // Left card center x, right card center x.
    final infoCenterX = cx - (radius + cardWidth / 2 + cardGap);
    final mediaCenterX = cx + (radius + cardWidth / 2 + cardGap);

    // Check available room on each side.
    final leftRoom = infoCenterX - cardWidth / 2;
    final rightRoom = size.width - (mediaCenterX + cardWidth / 2);

    // Vertical center: keep cards around the model's screen Y.
    final cardCenterY = cy;

    // Decide layout: side-by-side if both sides have room, otherwise stack
    // on the side with more room.
    final bool sideBySide = leftRoom >= 0 && rightRoom >= 0;

    final List<Widget> cardWidgets = [];

    // Info card (always shown).
    final infoVisible = isVisible;
    cardWidgets.add(
      _buildFloatingCard(
        context: context,
        child: FloatingInfoCard(
          key: ValueKey(part.id),
          part: part,
          visible: infoVisible,
          onClose: () => _selectPart(null),
          onSeeMore: part.details != null && part.details!.isNotEmpty
              ? () => _openPartDetail(part)
              : null,
        ),
        centerX: sideBySide ? infoCenterX : (leftRoom >= rightRoom ? infoCenterX : mediaCenterX),
        centerY: cardCenterY,
        cardWidth: cardWidth,
        combinedScale: combinedScale,
        isVisible: infoVisible,
        side: sideBySide ? CardSide.left : (leftRoom >= rightRoom ? CardSide.left : CardSide.right),
        stackIndex: 0,
      ),
    );

    // Media card (shown only if part has media).
    if (hasMedia) {
      if (media.type == 'image') {
        // Plain 2D image floating beside the model, scaled with object scale.
        final objectScale = widget.object.arScale * _scaleSteps[_scaleIndex];
        final imageWidth = (cardWidth * objectScale).clamp(60.0, 500.0);
        cardWidgets.add(
          _buildFloatingImageCard(
            context: context,
            media: media,
            visible: isVisible,
            onTap: () => _openImageViewer(context, media.image ?? '', media.title),
            centerX: sideBySide
                ? mediaCenterX
                : (leftRoom >= rightRoom ? infoCenterX : mediaCenterX),
            centerY: cardCenterY,
            cardWidth: imageWidth,
            combinedScale: combinedScale,
            isVisible: isVisible,
          ),
        );
      } else {
        cardWidgets.add(
          _buildFloatingCard(
            context: context,
            child: MediaCard(
              key: ValueKey(media.title),
              media: media,
              visible: isVisible,
              onPlay: () => _playPartVideo(media),
            ),
            centerX: sideBySide
                ? mediaCenterX
                : (leftRoom >= rightRoom ? infoCenterX : mediaCenterX),
            centerY: cardCenterY,
            cardWidth: cardWidth,
            combinedScale: combinedScale,
            isVisible: isVisible,
            side: sideBySide
                ? CardSide.right
                : (leftRoom >= rightRoom ? CardSide.left : CardSide.right),
            stackIndex: 1,
          ),
        );
      }
    }

    return Stack(
      children: cardWidgets,
    );
  }

  /// A positioned, scaled, fading card widget for the floating panels.
  Widget _buildFloatingCard({
    required BuildContext context,
    required Widget child,
    required double centerX,
    required double centerY,
    required double cardWidth,
    required double combinedScale,
    required bool isVisible,
    required CardSide side,
    required int stackIndex,
  }) {
    final size = MediaQuery.sizeOf(context);
    final halfWidth = cardWidth / 2;

    // Compute left position, clamped so the card never leaves the screen.
    var left = centerX - halfWidth;
    left = left.clamp(8.0, size.width - halfWidth - 8.0);

    // Compute top position, centered vertically on the model, clamped to
    // avoid the top bar and bottom controls.
    var top = centerY - 100; // Approximate half-height; card sizes vary.
    final topBarHeight = 60.0;
    final bottomBarHeight = 90.0;
    top = top.clamp(topBarHeight + 8.0, size.height - bottomBarHeight - 8.0 - 200);

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        ignoring: !isVisible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          opacity: isVisible ? 1.0 : 0.0,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            scale: combinedScale.clamp(0.5, 1.5),
            child: child,
          ),
        ),
      ),
    );
  }

  /// A plain 2D image floating beside the placed 3D model, scaled with the
  /// object's current scale. Used for image-type media parts
  /// (calibration, grey_value, srbsnr). No glass card styling — just the
  /// raw image asset.
  Widget _buildFloatingImageCard({
    required BuildContext context,
    required ARObjectPartMedia media,
    required bool visible,
    required VoidCallback onTap,
    required double centerX,
    required double centerY,
    required double cardWidth,
    required double combinedScale,
    required bool isVisible,
  }) {
    final size = MediaQuery.sizeOf(context);
    final halfWidth = cardWidth / 2;

    // Compute left position, clamped so the image never leaves the screen.
    var left = centerX - halfWidth;
    left = left.clamp(8.0, size.width - halfWidth - 8.0);

    // Compute top position, centered vertically on the model.
    var top = centerY - cardWidth / 2;
    final topBarHeight = 60.0;
    final bottomBarHeight = 90.0;
    top = top.clamp(topBarHeight + 8.0, size.height - bottomBarHeight - 8.0 - cardWidth);

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        ignoring: !isVisible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          opacity: isVisible ? 1.0 : 0.0,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            scale: combinedScale.clamp(0.5, 1.5),
            child: GestureDetector(
              onTap: onTap,
              child: Image.asset(
                media.image ?? '',
                width: cardWidth,
                height: cardWidth,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Container(
                  width: cardWidth,
                  height: cardWidth,
                  color: AppColors.surfaceHighest,
                  child: const Icon(
                    Icons.broken_image_rounded,
                    color: AppColors.textFaint,
                    size: 32,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Opens a full-screen pinch-to-zoom viewer for a manual image.
  void _openImageViewer(BuildContext context, String imagePath, String title) {
    if (imagePath.isEmpty) {
      return;
    }
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.90),
      builder: (_) => _ImageViewerDialog(image: imagePath, title: title),
    );
  }

  /// A small dot that marks the projected 3D anchor point on screen.
  ///
  /// Visible only when the projection is valid, it helps the user see where
  /// the floating panels are tethered in AR space.
  Widget _buildAnchorIndicator(BuildContext context) {
    final smoothedPos = _smoothedScreenPosition;
    if (_projectionResult?.isVisible != true || smoothedPos == null) {
      return const SizedBox.shrink();
    }

    return Positioned(
      left: smoothedPos.dx - 4,
      top: smoothedPos.dy - 4,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: AppColors.mint,
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white,
            width: 1.5,
          ),
        ),
      ),
    );
  }

  /// Hidden debug overlay: adjust the projection FOV live to tune alignment
  /// on a real phone. Shown when `_debugFovOverlay` is true.
  Widget _buildDebugFovOverlay(BuildContext context) {
    return Positioned(
      left: 16,
      right: 16,
      bottom: 16,
      child: ArGlassPanel(
        borderRadius: 16,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.build,
                  color: AppColors.amber,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Debug: projection FOV',
                    style: const TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    setState(() => _debugFovOverlay = false);
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox(width: 60),
                Expanded(
                  child: Slider(
                    value: _debugFov.clamp(30.0, 110.0),
                    min: 30.0,
                    max: 110.0,
                    divisions: 16,
                    label: '${_debugFov.toInt()}°',
                    onChanged: (value) {
                      setState(() {
                        _debugFov = value;
                        ArProjection.fovDegrees = value;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${_debugFov.toInt()}°',
                  style: const TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.mint,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Long-press the part selector bar to toggle. Adjust so the '
              'floating panels line up with the placed model.',
              style: const TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 10.5,
                color: AppColors.textMuted,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Hidden placement debug overlay: shows the current scale, the placed
  /// anchor position, and the model's bounding-box size (the plugin does not
  // expose a bounding-box API, so this is reported as unavailable). Toggled
  // by a long-press on the object name in the AR top bar. The same values are
  // logged to the console when the overlay appears.
  Widget _buildDebugPlacementOverlay(BuildContext context) {
    final anchor = _anchor!;
    final position = anchor.transformation.getTranslation();
    final currentScale = widget.object.arScale * _scaleSteps[_scaleIndex];

    // Log diagnostics once when the overlay becomes visible.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      debugPrint(
        'AR debug: object=${widget.object.id} '
        'currentScale=$currentScale baseScale=${widget.object.arScale} '
        'stepIndex=$_scaleIndex stepValue=${_scaleSteps[_scaleIndex]} '
        'anchorPosition=(${position.x.toStringAsFixed(3)},'
        '${position.y.toStringAsFixed(3)},'
        '${position.z.toStringAsFixed(3)}) '
        'boundingBox=not-exposed-by-plugin '
        'arYOffset=${widget.object.arYOffset}',
      );
    });

    return Positioned(
      left: 16,
      right: 16,
      bottom: 16,
      child: ArGlassPanel(
        borderRadius: 16,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.build,
                  color: AppColors.amber,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Debug: placement',
                    style: const TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    setState(() => _debugPlacementOverlay = false);
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _DebugRow(label: 'Current scale', value: '${currentScale.toStringAsFixed(3)}x'),
            _DebugRow(
              label: 'Base scale (arScale)',
              value: '${widget.object.arScale.toStringAsFixed(3)}x',
            ),
            _DebugRow(
              label: 'Stepper value',
              value: '${_scaleSteps[_scaleIndex].toStringAsFixed(3)}x',
            ),
            _DebugRow(
              label: 'Anchor X',
              value: position.x.toStringAsFixed(3),
              unit: ' m',
            ),
            _DebugRow(
              label: 'Anchor Y',
              value: position.y.toStringAsFixed(3),
              unit: ' m',
            ),
            _DebugRow(
              label: 'Anchor Z',
              value: position.z.toStringAsFixed(3),
              unit: ' m',
            ),
            _DebugRow(
              label: 'Y offset (arYOffset)',
              value: widget.object.arYOffset.toStringAsFixed(3),
              unit: ' m',
            ),
            _DebugRow(
              label: 'Bounding box',
              value: 'not exposed by plugin',
            ),
            const SizedBox(height: 8),
            Text(
              'Long-press the object name to toggle. Values are logged to '
              'the console. The plugin does not expose a bounding-box API, '
              'so arTargetSize scaling is not available.',
              style: const TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 10.5,
                color: AppColors.textMuted,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tiny debug indicator (visible only in kDebugMode) showing the active
  /// projection mode and the current projected screen position of the model.
  Widget _buildDebugModeIndicator(BuildContext context) {
    if (!kDebugMode) {
      return const SizedBox.shrink();
    }

    final result = _projectionResult;
    final pos = result?.screenPosition;
    final scale = result?.scale;
    final distance = result?.distance;
    final nativeResult = _nativeProjectionResult;

    return Positioned(
      left: 8,
      top: 8,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'mode: ',
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _projectionMode,
                  style: TextStyle(
                    fontSize: 10,
                    color: _projectionMode == 'native'
                        ? AppColors.mint
                        : _projectionMode == 'approx'
                            ? AppColors.amber
                            : AppColors.coral,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
            if (pos != null) ...[
              Text(
                'pos: (${pos.dx.toInt()},${pos.dy.toInt()})',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.text,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
            ],
            if (scale != null)
              Text(
                'scale: ${scale.toStringAsFixed(2)}x',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
            if (distance != null)
              Text(
                'dist: ${distance.toStringAsFixed(2)}m',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
            if (nativeResult != null)
              Text(
                'native: x=${(nativeResult['x'] as num?)?.toInt() ?? 0}, y=${(nativeResult['y'] as num?)?.toInt() ?? 0}',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---- Build -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final showLive =
        _phase == _ArPhase.starting || _phase == _ArPhase.active;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.ink,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: AppColors.ink,
        resizeToAvoidBottomInset: false,
        body: showLive ? _buildLiveStage(context) : _buildStaticStage(context),
      ),
    );
  }

  Widget _buildLiveStage(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: ARView(
            key: ValueKey<int>(_viewGeneration),
            onARViewCreated: _onArViewCreated,
            planeDetectionConfig: PlaneDetectionConfig.horizontalAndVertical,
            permissionPromptDescription:
                'Camera access is needed to place ${widget.object.name} in '
                'your space.',
            permissionPromptButtonText: 'Allow camera',
            permissionPromptParentalRestriction:
                'Camera access is restricted on this device, so AR can’t '
                'start.',
          ),
        ),
        Positioned.fill(child: _buildLiveOverlay(context)),
        if (_selectedPart != null && _node != null)
          _buildFloatingPanels(context),
        if (_selectedPart != null && _node != null)
          _buildAnchorIndicator(context),
        if (_debugFovOverlay) _buildDebugFovOverlay(context),
        if (_debugPlacementOverlay && _node != null)
          _buildDebugPlacementOverlay(context),
        _buildDebugModeIndicator(context),
      ],
    );
  }

  Widget _buildLiveOverlay(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isActive = _phase == _ArPhase.active;
    final placed = _node != null;
    final scanning = isActive && !placed && !_placing;
    final hasPlacement = _node != null || _anchor != null;

    return SafeArea(
      child: Column(
        children: [
          // ---- Top bar ----
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Back to 3D preview',
                    onPressed: _goBack,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ArGlassPanel(
                      borderRadius: 24,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'IN YOUR SPACE',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: AppColors.textFaint,
                                    fontSize: 8.5,
                                    letterSpacing: 1.4,
                                    height: 1,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                GestureDetector(
                                  onLongPress: () {
                                    setState(() {
                                      _debugPlacementOverlay =
                                          !_debugPlacementOverlay;
                                    });
                                  },
                                  child: Text(
                                    widget.object.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleMedium?.copyWith(
                                      fontSize: 16,
                                      height: 1.05,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (_phase == _ArPhase.starting)
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: _statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  _statusLabel,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: AppColors.textMuted,
                                    fontSize: 9.5,
                                    letterSpacing: 0.9,
                                    height: 1,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ---- Part selector bar ----
          if (placed) _buildPartSelectorBar(context),

          // ---- Centre guidance ----
          Expanded(
            child: IgnorePointer(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                    vertical: 12,
                  ),
                  child: _buildCentreContent(
                    context,
                    scanning: scanning,
                    placed: placed,
                    isActive: isActive,
                  ),
                ),
              ),
            ),
          ),

          // ---- Bottom controls ----
          if (isActive)
            _buildBottomControls(context, placed: placed, hasPlacement: hasPlacement),
        ],
      ),
    );
  }

  Widget _buildCentreContent(
    BuildContext context, {
    required bool scanning,
    required bool placed,
    required bool isActive,
  }) {
    final textTheme = Theme.of(context).textTheme;

    if (!isActive) {
      return const _StartingPill();
    }

    if (placed) {
      return const SizedBox(width: 1, height: 1);
    }

    final issue = _trackingIssue;
    final paused = _trackingPaused;
    final title = _placing
        ? 'Placing ${widget.object.name}…'
        : (paused ? 'Tracking paused' : 'Move your phone slowly to scan the floor');
    final subtitle = _placing
        ? 'Hold steady while the model is anchored in place.'
        : (paused
              ? 'Move your phone slowly and point it at a textured area, then '
                    'tap to place.'
              : 'Point the camera at a floor or table until a surface is '
                    'detected, then tap to place ${widget.object.name}.');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScanReticle(size: 96, active: scanning && !paused),
        const SizedBox(height: 22),
        Text(
          title,
          textAlign: TextAlign.center,
          style: textTheme.headlineSmall?.copyWith(
            fontSize: 23,
            color: Colors.white,
            shadows: const [
              Shadow(color: Color(0x99000000), blurRadius: 14),
            ],
          ),
        ),
        const SizedBox(height: 9),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 310),
          child: Text(
            subtitle,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 13.5,
              height: 1.5,
              fontWeight: FontWeight.w500,
              shadows: const [
                Shadow(color: Color(0x99000000), blurRadius: 12),
              ],
            ),
          ),
        ),
        if (_placing) ...[
          const SizedBox(height: 18),
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ] else if (issue != null) ...[
          const SizedBox(height: 18),
          _ArNoticePill(
            icon: Icons.warning_amber_rounded,
            color: AppColors.amber,
            text: issue,
          ),
        ] else if (_tapNotice != null) ...[
          const SizedBox(height: 18),
          _ArNoticePill(
            icon: Icons.touch_app_rounded,
            color: AppColors.amber,
            text: _tapNotice!,
          ),
        ],
      ],
    );
  }

  Widget _buildBottomControls(
    BuildContext context, {
    required bool placed,
    required bool hasPlacement,
  }) {
    final issue = placed ? _trackingIssue : null;
    final percent = (_scaleSteps[_scaleIndex] * 100).round();

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (placed) ...[
              if (issue != null)
                _ArNoticePill(
                  icon: Icons.warning_amber_rounded,
                  color: AppColors.amber,
                  text: issue,
                )
              else
                const ArHintPill(
                  icon: Icons.open_with_rounded,
                  text: 'Drag to move  ·  Twist two fingers to rotate',
                ),
              const SizedBox(height: 10),
              _ScaleStepper(
                label: '$percent%',
                onDecrease: _scaleIndex > 0 ? () => _stepScale(-1) : null,
                onIncrease: _scaleIndex < _scaleSteps.length - 1
                    ? () => _stepScale(1)
                    : null,
              ),
              const SizedBox(height: 10),
            ],
            ArGlassPanel(
              borderRadius: 30,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ArToolButton(
                    icon: Icons.restart_alt_rounded,
                    label: 'Reset',
                    accentColor: AppColors.coral,
                    onPressed: hasPlacement && !_placing
                        ? _resetPlacement
                        : null,
                  ),
                  ArToolButton(
                    icon: Icons.arrow_back_rounded,
                    label: 'Back',
                    onPressed: _goBack,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Full-screen information states ----------------------------------------

  Widget _buildStaticStage(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const _ArBackdrop(),
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                child: Row(
                  children: [
                    CircleIconButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: 'Back to 3D preview',
                      onPressed: _goBack,
                    ),
                    const Spacer(),
                    const _PhaseTag(
                      icon: Icons.view_in_ar_outlined,
                      label: 'AR VIEW',
                    ),
                  ],
                ),
              ),
              Expanded(child: _buildPhaseContent(context)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPhaseContent(BuildContext context) {
    final name = widget.object.name;
    switch (_phase) {
      case _ArPhase.checkingSupport:
        return const AppStatusView(
          badge: _SpinnerBadge(),
          title: 'Getting AR ready',
          message:
              'Checking that this device supports AR and that the camera is '
              'ready to use.',
        );

      case _ArPhase.unsupported:
        return AppStatusView(
          icon: Icons.explore_off_outlined,
          accent: AppColors.amber,
          title: 'AR isn’t available on this device',
          message:
              'Placing objects in your space needs a phone or tablet with '
              'Google Play Services for AR (ARCore) on Android, or ARKit on '
              'iPhone and iPad. You can still explore the 3D preview and the '
              'rest of the library.',
          primaryAction: FilledButton.icon(
            onPressed: _goBack,
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
            label: const Text('Back to 3D preview'),
          ),
          secondaryAction: TextButton.icon(
            onPressed: () => _bootstrap(showChecking: true),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Check this device again'),
          ),
        );

      case _ArPhase.needsInstall:
        return AppStatusView(
          icon: Icons.system_update_alt_rounded,
          accent: AppColors.amber,
          title: 'One more install is needed',
          message:
              'AR on this Android device runs on Google Play Services for AR '
              '(ARCore), which isn’t installed or is out of date. Install it '
              'from the Play Store, then come back — this screen will check '
              'again automatically.',
          primaryAction: FilledButton.icon(
            onPressed: _openArCoreInstall,
            icon: const Icon(Icons.open_in_new_rounded, size: 20),
            label: const Text('Install from Play Store'),
          ),
          secondaryAction: TextButton.icon(
            onPressed: () => _bootstrap(showChecking: true),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('I’ve installed it — check again'),
          ),
        );

      case _ArPhase.permissionDenied:
        return AppStatusView(
          icon: Icons.no_photography_outlined,
          accent: AppColors.amber,
          title: 'Camera access needed',
          message:
              'AR uses your camera to understand your space and place $name '
              'wherever you tap. Nothing is recorded or uploaded — everything '
              'stays on this device.',
          primaryAction: FilledButton.icon(
            onPressed: _ensureCameraAndStart,
            icon: const Icon(Icons.photo_camera_outlined, size: 20),
            label: const Text('Allow camera'),
          ),
          secondaryAction: TextButton(
            onPressed: _goBack,
            child: const Text('Not now'),
          ),
        );

      case _ArPhase.permissionPermanentlyDenied:
        return AppStatusView(
          icon: Icons.lock_outline_rounded,
          accent: AppColors.amber,
          title: 'Camera access is turned off',
          message:
              'Camera access for AR Object Viewer is blocked in your device '
              'settings. Open Settings and allow Camera, then come back here. '
              'This screen will continue automatically as soon as access is '
              'granted.',
          primaryAction: FilledButton.icon(
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined, size: 20),
            label: const Text('Open settings'),
          ),
          secondaryAction: TextButton.icon(
            onPressed: _ensureCameraAndStart,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('I’ve allowed it — check again'),
          ),
        );

      case _ArPhase.permissionRestricted:
        return AppStatusView(
          icon: Icons.shield_outlined,
          accent: AppColors.amber,
          title: 'Camera is restricted',
          message:
              'Camera access is blocked by device restrictions, such as Screen '
              'Time or a work profile. Ask the person who manages this device '
              'to allow camera access for AR Object Viewer, then try again.',
          primaryAction: FilledButton.icon(
            onPressed: _goBack,
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
            label: const Text('Back to 3D preview'),
          ),
        );

      case _ArPhase.failed:
        return AppStatusView(
          icon: Icons.view_in_ar_outlined,
          accent: AppColors.coral,
          title: 'AR couldn’t start',
          message:
              _failureMessage ??
              'Something went wrong while starting the AR session.',
          primaryAction: FilledButton.icon(
            onPressed: _retrySession,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('Try again'),
          ),
          secondaryAction: TextButton(
            onPressed: _goBack,
            child: const Text('Back to 3D preview'),
          ),
        );

      case _ArPhase.starting:
      case _ArPhase.active:
        // Rendered by the live stage.
        return const SizedBox.shrink();
    }
  }
}

/// Full-screen pinch-to-zoom viewer for a manual image.
///
/// Uses [InteractiveViewer] for pan / zoom / double-tap-to-zoom. A close
/// button dismisses the dialog; the part title is shown in the header.
/// Full-screen pinch-to-zoom viewer for a manual image.
///
/// Uses [InteractiveViewer] for pan / zoom / double-tap-to-zoom. A close
/// button dismisses the dialog; the part title is shown in the header.
class _ImageViewerDialog extends StatelessWidget {
  const _ImageViewerDialog({
    required this.image,
    required this.title,
  });

  /// Flutter asset path of the image to display.
  final String image;

  /// Title shown in the viewer header.
  final String title;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceHighest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTheme.displayFont,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                        height: 1.2,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.close_rounded,
                        color: AppColors.text,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                panEnabled: true,
                scaleEnabled: true,
                minScale: 0.5,
                maxScale: 4.0,
                child: Center(
                  child: Image.asset(image, fit: BoxFit.contain),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A single row in the placement debug overlay showing a label, value and
// optional unit.
class _DebugRow extends StatelessWidget {
  const _DebugRow({
    required this.label,
    required this.value,
    this.unit,
  });

  final String label;
  final String value;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontFamily: AppTheme.displayFont,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          if (unit != null) ...[
            const SizedBox(width: 4),
            Text(
              unit!,
              style: const TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 11,
                color: AppColors.textFaint,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A single group pill in the part selector bar.
///
/// Shows the group title with optional accent color. When selected, it has
/// a filled background; when unselected it is outlined.
class _GroupPill extends StatelessWidget {
  const _GroupPill({
    required this.label,
    required this.isSelected,
    this.color,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final String? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = isSelected
        ? (color != null ? Color(int.parse('0xFF')).withValues(alpha: 0.18) : AppColors.mint.withValues(alpha: 0.18))
        : Colors.white.withValues(alpha: 0.05);
    final ring = isSelected
        ? (color != null ? Color(int.parse('0xFF')) : AppColors.mint)
        : Colors.white.withValues(alpha: 0.08);
    final textColor = isSelected
        ? const Color(0xFF04231F)
        : AppColors.textMuted;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$label ${isSelected ? 'selected' : 'not selected'}',
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: ring,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpinnerBadge extends StatelessWidget {
  const _SpinnerBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 82,
      height: 82,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.mint.withValues(alpha: 0.07),
        border: Border.all(color: AppColors.mint.withValues(alpha: 0.24)),
      ),
      child: const SizedBox(
        width: 30,
        height: 30,
        child: CircularProgressIndicator(strokeWidth: 2.6),
      ),
    );
  }
}

class _StartingPill extends StatelessWidget {
  const _StartingPill();

  @override
  Widget build(BuildContext context) {
    return ArGlassPanel(
      borderRadius: 99,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
          const SizedBox(width: 11),
          Text(
            'Starting the camera…',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// A compact, dark notice pill used for tracking issues and tap feedback.
class _ArNoticePill extends StatelessWidget {
  const _ArNoticePill({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: ArGlassPanel(
        borderRadius: 22,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                  color: AppColors.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Minus / percentage / plus control for resizing the placed object.
class _ScaleStepper extends StatelessWidget {
  const _ScaleStepper({
    required this.label,
    required this.onDecrease,
    required this.onIncrease,
  });

  final String label;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) {
    return ArGlassPanel(
      borderRadius: 99,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(
            icon: Icons.remove_rounded,
            tooltip: 'Make smaller',
            onPressed: onDecrease,
          ),
          Semantics(
            liveRegion: true,
            label: 'Object size ',
            excludeSemantics: true,
            child: SizedBox(
              width: 68,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppTheme.displayFont,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                  height: 1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          _StepperButton(
            icon: Icons.add_rounded,
            tooltip: 'Make bigger',
            onPressed: onIncrease,
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: enabled
              ? AppColors.mint.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.04),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            splashColor: AppColors.mint.withValues(alpha: 0.2),
            child: SizedBox(
              width: 42,
              height: 42,
              child: Icon(
                icon,
                size: 22,
                color: enabled
                    ? AppColors.mint
                    : AppColors.textFaint.withValues(alpha: 0.45),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhaseTag extends StatelessWidget {
  const _PhaseTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.ink.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.mint),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: AppColors.text,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Calm teal-to-ink background with two soft glows for the information states.
class _ArBackdrop extends StatelessWidget {
  const _ArBackdrop();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0F1F29), AppColors.background, AppColors.ink],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -150,
            right: -130,
            child: IgnorePointer(
              child: Container(
                width: 380,
                height: 380,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.mint.withValues(alpha: 0.12),
                      AppColors.mint.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -170,
            left: -140,
            child: IgnorePointer(
              child: Container(
                width: 380,
                height: 380,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.amber.withValues(alpha: 0.07),
                      AppColors.amber.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Simple dialog that plays a part's video clip.
///
/// Dismissed by tapping the backdrop or the close button. The controller is
/// disposed when the dialog closes, so no video keeps playing in the
/// background.
class _PartVideoDialog extends StatefulWidget {
  const _PartVideoDialog({required this.media});

  final ARObjectPartMedia media;

  @override
  State<_PartVideoDialog> createState() => _PartVideoDialogState();
}

class _PartVideoDialogState extends State<_PartVideoDialog> {
  VideoPlayerController? _controller;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final video = widget.media.video;
    if (video == null || video.isEmpty) {
      if (!mounted) {
        return;
      }
      setState(() {
        _ready = false;
        _error = 'This clip could not be loaded.';
      });
      return;
    }
    final controller = VideoPlayerController.asset(video);
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      if (!mounted || !identical(_controller, controller)) {
        return;
      }
      setState(() => _ready = true);
      await controller.play();
    } catch (_) {
      if (!mounted || !identical(_controller, controller)) {
        return;
      }
      setState(() {
        _ready = false;
        _error = 'This clip could not be loaded.';
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _togglePlayback() {
    final controller = _controller;
    if (controller == null || !_ready) {
      return;
    }
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 340,
        height: 260,
        decoration: BoxDecoration(
          color: AppColors.surfaceHighest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // ---- Header ----
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.media.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTheme.displayFont,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                        height: 1.2,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.close_rounded,
                        color: AppColors.text,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ---- Video ----
            Expanded(
              child: _buildPlayer(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayer() {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_rounded,
              color: AppColors.amber,
              size: 32,
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 12,
                color: AppColors.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final controller = _controller;
    if (!_ready || controller == null) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 2.6),
        ),
      );
    }

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: value.aspectRatio > 0 ? value.aspectRatio : 16 / 9,
                child: VideoPlayer(controller),
              ),
            ),
            if (!value.isPlaying && !value.isBuffering)
              Material(
                color: Colors.black.withValues(alpha: 0.46),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _togglePlayback,
                  child: const SizedBox(
                    width: 54,
                    height: 54,
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ),
              ),
            if (value.isBuffering)
              const SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: Colors.white,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A single circular button in the AR part selector bar.
///
/// Mirrors [PartSelectorBar._PartButton] but lives here so r_screen.dart
/// is self-contained. The selected button carries a mint fill and ring;
/// unselected buttons are subtler.
class _PartButton extends StatelessWidget {
  const _PartButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = isSelected
        ? AppColors.mint.withValues(alpha: 0.18)
        : Colors.white.withValues(alpha: 0.05);
    final ring = isSelected
        ? AppColors.mint
        : Colors.white.withValues(alpha: 0.08);
    final iconColor = isSelected
        ? const Color(0xFF04231F)
        : Colors.white.withValues(alpha: 0.75);
    final labelColor = isSelected
        ? AppColors.mint
        : AppColors.textMuted;

    return Semantics(
      button: true,
      label: '$label ${isSelected ? 'selected' : 'not selected'}',
      child: Tooltip(
        message: label,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: Border.all(
                color: ring,
                width: isSelected ? 3 : 1,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: AppColors.mint.withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: iconColor),
                const SizedBox(height: 5),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFont,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.15,
                    color: labelColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// A larger, accent-colored START button for the part selector bar.
///
/// Visually distinct from the part buttons: slightly bigger (64x64), coral
/// accent ring/fill, and a bold label. Tapping it when no part is selected
/// selects the first part of the object; tapping it when a part is selected
/// deselects that part.
class _StartButton extends StatelessWidget {
  const _StartButton({
    required this.isSelected,
    required this.onTap,
  });

  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = isSelected
        ? AppColors.coral.withValues(alpha: 0.22)
        : Colors.white.withValues(alpha: 0.05);
    final ring = isSelected
        ? AppColors.coral
        : Colors.white.withValues(alpha: 0.08);
    final iconColor = isSelected
        ? const Color(0xFF04231F)
        : Colors.white.withValues(alpha: 0.75);
    final labelColor = isSelected
        ? AppColors.coral
        : AppColors.textMuted;

    return Semantics(
      button: true,
      label: '${isSelected ? 'Selected' : 'Select'} START',
      child: Tooltip(
        message: 'START',
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: Border.all(
                color: ring,
                width: isSelected ? 3 : 1,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: AppColors.coral.withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.home_rounded, size: 22, color: iconColor),
                const SizedBox(height: 4),
                Text(
                  'START',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFont,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: labelColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
