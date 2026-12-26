// ignore_for_file: deprecated_member_use
// Flutter 3.50 moved Material into package:material_ui, but
// ar_flutter_plugin_plus still depends on package:flutter/material.dart for
// its ARView and ScaffoldMessenger. Using the same library keeps the AR
// plugin's theme, snack bars and overlays fully compatible with this app.

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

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

/// Slot around the model where a callout card is placed.
enum _CalloutSlot {
  right,
  left,
  topRight,
  topLeft,
  bottom,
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

/// Ratio of callout card width to model's projected on-screen diameter.
const double imageToModelRatio = 0.9;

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

  /// Part whose callout panels are currently playing their exit animation.
  /// Kept mounted briefly so the cards can fly back to the model before being
  /// removed from the tree.
  ARObjectPart? _exitingPart;
  ARObjectPartMedia? _exitingMedia;

  /// Part whose glTF animation is currently showing (its "show" clip played).
  /// When non-null, the Flutter floating/callout cards are suppressed and the
  /// GLB animation drives the visual instead.
  ARObjectPart? _animatingPart;

  /// Part whose glTF animation failed to play, so the Flutter floating image
  /// card is shown as a fallback.
  ARObjectPart? _glbFallbackPart;

  /// Whether glTF animation playback is supported on this platform.
  /// iOS supports it via the plugin's SCNAnimationPlayer; Android does not
  /// expose a working animation API in this build, so animation is skipped.
  bool get glbAnimationSupported => Platform.isIOS;

  /// Part whose static image is currently showing on the phone screen
  /// (panelMode == "staticImage"). Null when no static image is shown.
  ARObjectPart? _staticImagePart;

  /// Part whose static image is currently playing its exit fade-out.
  /// Kept mounted briefly so the image can fade out before being removed.
  ARObjectPart? _exitingStaticImagePart;
  ARObjectPartMedia? _exitingStaticMedia;

  /// Controller for the part video dialog, if one is open.
  VideoPlayerController? _videoController;

  /// Latest projection result from `ArProjection.project`.
  ArProjectionResult? _projectionResult;

  /// Smoothed screen position for the floating panels (low-pass filter).
  Offset? _smoothedScreenPosition;

  /// Smoothed scale for the floating panels.
  double _smoothedScale = 1.0;

  /// Projected on-screen diameter of the placed model in logical pixels.
  double? _projectionDiameterPx;

  // ---- Debug overlay (kDebugMode only) ---------------------------------------

  /// Raw screen position of the placement anchor (crosshair A).
  Offset? _debugAnchorPos;
  /// Raw screen position of the model's visual center (crosshair B).
  Offset? _debugModelPos;
  /// Debug info string shown in the overlay corner.
  String _debugInfo = '';

  // ---- Callout layout constants (panelMode == "floating", media.images) ----

  /// Duration for a card's entrance flight (model center -> slot).
  static const Duration _calloutEntranceDuration = Duration(milliseconds: 550);
  /// Duration for a card's exit flight (slot -> model center).
  static const Duration _calloutExitDuration = Duration(milliseconds: 350);
  /// Duration for a connector line to draw or retract.
  static const Duration _calloutLineDuration = Duration(milliseconds: 250);
  /// Stagger between card entrances, in milliseconds.
  static const int _calloutEntranceStaggerMs = 110;
  /// Stagger between card exits (reverse order), in milliseconds.
  static const int _calloutExitStaggerMs = 60;
  /// Perspective tilt angle (radians) for the entrance rotateY animation.
  static const double _calloutTiltAngle = 0.9;
  /// Vertical idle motion amplitude in logical pixels.
  static const double _calloutIdleAmplitude = 4.0;
  /// Period of the idle sine motion in seconds.
  static const double _calloutIdlePeriodSeconds = 3.5;
  /// Connector line opacity (0-1).
  static const double _calloutLineOpacity = 0.70;
  /// Connector line width in logical pixels.
  static const double _calloutLineWidth = 1.2;
  /// Connector line start dot radius in logical pixels.
  static const double _calloutDotRadius = 2.0;
  /// Size multiplier for multi-image callouts (relative to imageToModelRatio).
  static const double _calloutMultiImageFactor = 0.6;
  /// Minimum callout card width in logical pixels.
  static const double _calloutMinWidth = 70.0;
  /// Maximum callout card width as a fraction of screen width.
  static const double _calloutMaxWidthFraction = 0.40;
  /// Gap between model edge and callout card near edge, in logical pixels.
  static const double _calloutGap = 16.0;
  /// Fraction of model radius used for the line anchor point on the model.
  static const double _calloutAnchorRadiusFactor = 0.40;
  /// Entrance progress (0-1) at which a card becomes tappable.
  static const double _calloutTapReadiness = 0.80;

  /// Slots in which callout cards are placed around the model, in order.
  ///
  /// For N images the first N slots are used. A single image uses the right
  /// slot (or the side with more free space).
  static const List<_CalloutSlot> _calloutSlots = <_CalloutSlot>[
    _CalloutSlot.right,
    _CalloutSlot.left,
    _CalloutSlot.topRight,
    _CalloutSlot.topLeft,
    _CalloutSlot.bottom,
  ];

  /// Direction vector for each callout slot (normalized).
  static Offset _calloutSlotOffset(_CalloutSlot slot) {
    switch (slot) {
      case _CalloutSlot.right:
        return const Offset(1.0, 0.0);
      case _CalloutSlot.left:
        return const Offset(-1.0, 0.0);
      case _CalloutSlot.topRight:
        return const Offset(0.7, -0.7);
      case _CalloutSlot.topLeft:
        return const Offset(-0.7, -0.7);
      case _CalloutSlot.bottom:
        return const Offset(0.0, 1.0);
    }
  }

  /// Card width for a given slot and count, following the model's projected
  /// size. Multi-image callouts are smaller so several fit around the model.
  static double _calloutCardWidth(
    _CalloutSlot slot,
    int count,
    double? diameterPx,
    Size size,
  ) {
    final diameter = diameterPx ?? 0.0;
    double width;
    if (count > 1 && diameter > 0) {
      width = _calloutMultiImageFactor * imageToModelRatio * diameter;
    } else if (diameter > 0) {
      width = imageToModelRatio * diameter;
    } else {
      width = size.width * (count > 1 ? _calloutMaxWidthFraction : 0.45);
    }
    final minWidth = count > 1 ? _calloutMinWidth : _minFloatingImageWidth;
    final maxFraction = count > 1 ? _calloutMaxWidthFraction : _maxFloatingImageWidthFraction;
    return width.clamp(minWidth, size.width * maxFraction);
  }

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
    arObjectManager.onAnimationComplete = (nodeName, animName) {
      if (_isCurrent(sequence, arSessionManager)) {
        _onAnimationComplete(nodeName, animName);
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
  /// tapped again), any showing UI for the part is hidden. For staticImage
  /// parts the manual image overlay is toggled; for glTF-animated parts the
  /// "hide" clip is played on iOS only (Android skips animation entirely).
  void _selectPart(ARObjectPart? part) {
    if (!mounted) {
      return;
    }
    if (_selectedPart?.id == part?.id) {
      // Toggling off the same part.
      if (_selectedPart != null) {
        if (_selectedPart!.glbAnimation != null && glbAnimationSupported) {
          _playGlbHide(_selectedPart!);
        } else if (_selectedPart!.panelMode == 'floating') {
          _exitingPart = _selectedPart;
          _exitingMedia = _selectedPart!.media;
        } else if (_selectedPart!.panelMode == 'staticImage') {
          _exitingStaticImagePart = _selectedPart;
          _exitingStaticMedia = _selectedPart!.media;
        }
      }
      setState(() {
        _selectedPart = null;
        _staticImagePart = null;
      });
      return;
    }
    final current = _selectedPart;
    // Hide the previously animating part's glTF animation, if any (iOS only).
    if (current != null && current.glbAnimation != null && glbAnimationSupported) {
      _playGlbHide(current);
    } else if (current != null && current.panelMode == 'floating') {
      _exitingPart = current;
      _exitingMedia = current.media;
    } else if (current != null && current.panelMode == 'staticImage') {
      _exitingStaticImagePart = current;
      _exitingStaticMedia = current.media;
    }
    setState(() {
      _selectedPart = part;
      _staticImagePart =
          (part != null && part.panelMode == 'staticImage') ? part : null;
    });
    // If the newly selected part has glTF animation and the platform supports
    // it, play its "show" clip. On Android animation APIs are not called;
    // the planes stay visible as authored in the glb.
    if (part != null &&
        part.glbAnimation != null &&
        glbAnimationSupported) {
      _playGlbShow(part);
    }
  }

  /// Called by a callout panel when its exit animation finishes, so the
  /// exiting part can be removed from the tree.
  void _onCalloutExitComplete() {
    if (!mounted) {
      return;
    }
    setState(() {
      _exitingPart = null;
      _exitingMedia = null;
    });
  }

  /// Called by a static image panel when its exit fade-out finishes.
  void _onStaticImageExitComplete() {
    if (!mounted) {
      return;
    }
    setState(() {
      _exitingStaticImagePart = null;
      _exitingStaticMedia = null;
    });
  }
  /// Returns true if the clip was successfully started.
  /// On failure only logs in debug mode — there is no Flutter floating image
  /// fallback anymore.
  Future<bool> _playGlbShow(ARObjectPart part) async {
    final animName = part.glbAnimation!['show'];
    if (animName == null || animName.isEmpty) {
      return false;
    }
    if (_node == null || _objectManager == null) {
      return false;
    }
    // Log the clip name in debug mode.
    if (kDebugMode) {
      debugPrint('AR animation: playing "show" clip "$animName" for part "${part.id}"');
    }
    final success = await _objectManager!.playAnimation(_node!.name, animName) ?? false;
    if (success && mounted) {
      setState(() {
        _animatingPart = part;
        _glbFallbackPart = null;
      });
    } else if (mounted) {
      if (kDebugMode) {
        debugPrint('AR animation: "show" clip "$animName" failed for part "${part.id}" — no fallback');
      }
      setState(() {
        _animatingPart = null;
        _glbFallbackPart = null;
      });
    }
    return success;
  }

  /// Plays the "hide" clip of a glTF-animated part on the placed model.
  /// Only called on platforms that support animation (iOS).
  Future<void> _playGlbHide(ARObjectPart part) async {
    final animName = part.glbAnimation!['hide'];
    if (animName == null || animName.isEmpty) {
      return;
    }
    if (_node == null || _objectManager == null) {
      return;
    }
    if (kDebugMode) {
      debugPrint('AR animation: playing "hide" clip "$animName" for part "${part.id}"');
    }
    await _objectManager!.playAnimation(_node!.name, animName);
    if (mounted && _animatingPart?.id == part.id) {
      setState(() => _animatingPart = null);
    }
  }

  /// Hides all glTF-animated parts (seeks every "hide" clip to its end so the
  /// planes start hidden). Used on placement, reset, back, and screen leave.
  /// Only called on iOS.
  Future<void> _hideAllGlbAnimations() async {
    if (!glbAnimationSupported) {
      return;
    }
    if (_node == null || _objectManager == null) {
      return;
    }
    for (final part in widget.object.parts) {
      if (part.glbAnimation != null) {
        final hideName = part.glbAnimation!['hide'];
        if (hideName != null && hideName.isNotEmpty) {
          // Seek the hide clip to its end so planes start hidden.
          final duration =
              await _objectManager!.getAnimationDuration(_node!.name, hideName);
          if (duration != null && mounted) {
            await _objectManager!
                .setAnimationTime(_node!.name, duration);
          }
        }
      }
    }
    if (mounted) {
      setState(() => _animatingPart = null);
    }
  }

  /// Callback from the native plugin when an animation clip finishes playing.
  void _onAnimationComplete(String nodeName, String animName) {
    if (!mounted || _node == null || _node!.name != nodeName) {
      return;
    }
    if (kDebugMode) {
      debugPrint('AR animation: clip "$animName" completed on node "$nodeName"');
    }
    // If the hiding clip finished for the current animating part, clear it.
    if (_animatingPart != null &&
        _animatingPart!.glbAnimation!['hide'] == animName) {
      setState(() => _animatingPart = null);
    }
  }

  void _disposeVideoController() {
    final controller = _videoController;
    _videoController = null;
    if (controller != null) {
      unawaited(controller.dispose());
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

  /// Plays the part's video clip in a dialog.
  void _playPartVideo(ARObjectPartMedia media) {
    _disposeVideoController();
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.80),
      builder: (_) => _PartVideoDialog(media: media),
    );
  }

  // ---- Projection ------------------------------------------------------------

  /// Resets projection state when the session is (re)started or the object is
  /// reset.
  void _resetProjection() {
    _projectionResult = null;
    _nativeProjectionResult = null;
    _projectionMode = 'approx';
    _projectionDiameterPx = null;
    _smoothedScreenPosition = null;
    _smoothedScale = 1.0;
    _debugAnchorPos = null;
    _debugModelPos = null;
    _debugInfo = '';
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
  ///
  /// The model position includes [ARObject.arCenterOffset] applied scaled and
  /// rotated like the model, so fly-out cards and connector lines target the
  /// model's visual center rather than its origin. Native worldToScreen results
  /// are returned in logical pixels (Android divides by display density; iOS
  /// already reports points).
  Future<void> _fetchAndProject() async {
    _fetchingCameraPose = true;
    try {
      final sessionManager = _sessionManager;
      if (sessionManager == null || !mounted) {
        return;
      }

      // Model world position = anchor world position + node's anchor-relative
      // offset (updated by pan gestures via _syncNodeTransform), plus
      // arCenterOffset applied scaled and rotated like the model.
      final anchorPosition = _anchor!.transformation.getTranslation();
      final nodeOffset = _node!.transform.getTranslation();
      final currentScale = widget.object.arScale * _scaleSteps[_scaleIndex];
      final offsetLocal = Vector3(
        widget.object.arCenterOffset.x * currentScale,
        widget.object.arCenterOffset.y * currentScale,
        widget.object.arCenterOffset.z * currentScale,
      );
      // Rotate the local offset by the node's rotation (columns 0-2 of the
      // transform matrix, ignoring translation).
      final c0 = _node!.transform.getColumn(0);
      final c1 = _node!.transform.getColumn(1);
      final c2 = _node!.transform.getColumn(2);
      final offsetWorld = Vector3(
        c0.x * offsetLocal.x + c1.x * offsetLocal.y + c2.x * offsetLocal.z,
        c0.y * offsetLocal.x + c1.y * offsetLocal.y + c2.y * offsetLocal.z,
        c0.z * offsetLocal.x + c1.z * offsetLocal.y + c2.z * offsetLocal.z,
      );
      final modelPosition = Vector3(
        anchorPosition.x + nodeOffset.x + offsetWorld.x,
        anchorPosition.y + nodeOffset.y + offsetWorld.y,
        anchorPosition.z + nodeOffset.z + offsetWorld.z,
      );

      // World half-width of the model at current scale (arScale × zoom step).
      final halfWidthWorld =
          _defaultModelHalfWidth * widget.object.arScale * _scaleSteps[_scaleIndex];

      // ---- Try native projection first (center point) ----
      Map<String, dynamic>? nativeCenter;
      try {
        nativeCenter = await sessionManager.getWorldToScreen(modelPosition);
      } catch (_) {
        nativeCenter = null;
      }
      if (!mounted) {
        return;
      }

      Offset? centerScreen;
      double distance = 0.0;
      double scale = 1.0;
      if (nativeCenter != null &&
          nativeCenter['visible'] == true &&
          nativeCenter['x'] != null &&
          nativeCenter['y'] != null) {
        centerScreen = Offset(
          (nativeCenter['x'] as num).toDouble(),
          (nativeCenter['y'] as num).toDouble(),
        );
        distance = (nativeCenter['depth'] as num?)?.toDouble() ?? 0.0;
        scale = (1.6 / distance).clamp(0.55, 1.8);
        _projectionMode = 'native';
        _nativeProjectionResult = nativeCenter;
      }

      // ---- Fall back to approximate projection (center point) ----
      if (centerScreen == null) {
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
        centerScreen = result.screenPosition;
        distance = result.distance;
        scale = result.scale;
        _projectionMode = 'approx';
        _nativeProjectionResult = null;
      }

      // ---- Projected on-screen diameter (center + half-width offset) ----
      double? diameterPx;
      final offsetPosition = Vector3(
        modelPosition.x + halfWidthWorld,
        modelPosition.y,
        modelPosition.z,
      );
      Offset? offsetScreen;
      if (_projectionMode == 'native') {
        Map<String, dynamic>? nativeOffset;
        try {
          nativeOffset = await sessionManager.getWorldToScreen(offsetPosition);
        } catch (_) {
          nativeOffset = null;
        }
        if (!mounted) {
          return;
        }
        if (nativeOffset != null &&
            nativeOffset['visible'] == true &&
            nativeOffset['x'] != null &&
            nativeOffset['y'] != null) {
          offsetScreen = Offset(
            (nativeOffset['x'] as num).toDouble(),
            (nativeOffset['y'] as num).toDouble(),
          );
        }
      } else {
        // Approx: re-fetch camera pose and project the offset point.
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
        final viewMatrix = Matrix4.inverted(cameraPose);
        final size = MediaQuery.sizeOf(context);
        final offsetResult = ArProjection.project(
          offsetPosition,
          viewMatrix: viewMatrix,
          size: size,
        );
        if (!mounted) {
          return;
        }
        if (offsetResult.isVisible) {
          offsetScreen = offsetResult.screenPosition;
        }
      }

      if (offsetScreen != null) {
        diameterPx = (offsetScreen.dx - centerScreen!.dx).abs() * 2.0;
      } else {
        // Estimate from scale when the offset point is not visible.
        diameterPx = 2.0 * halfWidthWorld * 300.0 * scale;
      }

      if (!mounted) {
        return;
      }

      // Low-pass filter for smooth movement. Blend factor 0.35; snap to target
      // if the jump is large (>50 px) so the point doesn't lag behind the model.
      final alpha = 0.35;
      final snapThreshold = 50.0;
      final jumped = _smoothedScreenPosition == null ||
          (centerScreen! - _smoothedScreenPosition!).distance > snapThreshold;
      final smoothedOffset = _smoothedScreenPosition == null || jumped
          ? centerScreen!
          : Offset(
              _smoothedScreenPosition!.dx +
                  (centerScreen!.dx - _smoothedScreenPosition!.dx) * alpha,
              _smoothedScreenPosition!.dy +
                  (centerScreen!.dy - _smoothedScreenPosition!.dy) * alpha,
            );
      final smoothedScale = _smoothedScale + (scale - _smoothedScale) * alpha;

      // Store raw positions for the debug overlay.
      _debugAnchorPos = centerScreen;
      _debugModelPos = centerScreen;

      // Build debug info string.
      final size = MediaQuery.sizeOf(context);
      final dpr = window.devicePixelRatio;
      _debugInfo =
          'mode=${_projectionMode} | world=(${modelPosition.x.toStringAsFixed(2)},${modelPosition.y.toStringAsFixed(2)},${modelPosition.z.toStringAsFixed(2)})m | '
          'screen=(${smoothedOffset.dx.toInt()},${smoothedOffset.dy.toInt()})px | '
          'view=${size.width.toInt()}x${size.height.toInt()} | dpr=${dpr.toStringAsFixed(1)} | '
          'fov=${ArProjection.fovDegrees.toInt()}° | aspect=${(size.width / size.height).toStringAsFixed(2)}';

      setState(() {
        _projectionResult = ArProjectionResult(
          screenPosition: smoothedOffset,
          isVisible: true,
          distance: distance,
          isBehindCamera: false,
          scale: smoothedScale,
        );
        _projectionDiameterPx = diameterPx;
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
      // Hide all glTF animations on (re-)placement.
      unawaited(_hideAllGlbAnimations());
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
    // Hide all glTF animations on reset.
    unawaited(_hideAllGlbAnimations());
    setState(() {
      _node = null;
      _anchor = null;
      _placing = false;
      _tapNotice = null;
      _scaleIndex = _defaultScaleIndex;
      _exitingStaticImagePart = null;
      _exitingStaticMedia = null;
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

  /// Minimum width (logical px) for the compact floating image (single image,
  /// panelMode "floating" without media.images).
  static const double _minFloatingImageWidth = 80.0;
  /// Maximum width of the compact floating image as a fraction of screen width.
  static const double _maxFloatingImageWidthFraction = 0.45;

  /// Floating info + media panels for the selected part.
  ///
  /// Dispatches to either [panelMode] == "floating" (callout image cards
  /// anchored beside the 3D model) or the default "fixed" layout (info card
  /// and media card stacked at a fixed position on the phone screen).
  Widget _buildFloatingPanels(BuildContext context) {
    final part = _selectedPart!;
    final media = part.media;
    final panelMode = part.panelMode;

    // If the part has glTF animation and the animation is active, show
    // nothing — the GLB animation drives the visual.
    if (part.glbAnimation != null && _animatingPart?.id == part.id) {
      return const SizedBox.shrink();
    }

    // If the part has glTF animation but it failed (fallback), show the
    // existing Flutter floating image card.
    if (part.glbAnimation != null && _glbFallbackPart?.id == part.id) {
      return _buildFloatingImageFallback(context, part, media);
    }

    // If the part has glTF animation but is not currently animating (e.g.
    // hidden state), show nothing.
    if (part.glbAnimation != null) {
      return const SizedBox.shrink();
    }

    switch (panelMode) {
      case 'floating':
        return _CalloutPanels(
          part: part,
          images: _calloutImages(media),
          modelCenter: _smoothedScreenPosition ?? _projectionResult?.screenPosition,
          diameterPx: _projectionDiameterPx,
          isExiting: false,
          size: MediaQuery.sizeOf(context),
          onExitComplete: _onCalloutExitComplete,
          onImageTap: (index) => _openCalloutViewer(context, index, _calloutImages(media)),
        );
      case 'staticImage':
        // Static image is rendered by _buildStaticImagePanel in the live
        // stage overlay, not as a floating panel.
        return const SizedBox.shrink();
      case 'fixed':
      default:
        return _buildFixedPanelStack(context, part, media);
    }
  }

  /// Returns the list of image asset paths for callout display.
  /// Falls back to [media.image] as a single item when [media.images] is
  /// absent or empty.
  List<String> _calloutImages(ARObjectPartMedia? media) {
    if (media == null) return <String>[];
    if (media.images != null && media.images!.isNotEmpty) {
      return List<String>.from(media.images!);
    }
    if (media.image != null && media.image!.isNotEmpty) {
      return [media.image!];
    }
    return <String>[];
  }

  /// Fallback floating image card for a glTF-animated part whose animation
  /// could not be played. Shows the existing callout image panel around the
  /// model.
  Widget _buildFloatingImageFallback(
    BuildContext context,
    ARObjectPart part,
    ARObjectPartMedia? media,
  ) {
    return _CalloutPanels(
      part: part,
      images: _calloutImages(media),
      modelCenter: _smoothedScreenPosition ?? _projectionResult?.screenPosition,
      diameterPx: _projectionDiameterPx,
      isExiting: false,
      size: MediaQuery.sizeOf(context),
      onExitComplete: _onCalloutExitComplete,
      onImageTap: (index) => _openCalloutViewer(context, index, _calloutImages(media)),
    );
  }

  /// Fixed mode: info card and media card stacked at a fixed position on the
  /// phone screen, not anchored to the AR model. The cards are full-width
  /// (screen width minus 24 px margins), stacked without overlap (info card on
  /// top, media card below) between the bottom of the selector bar and the top
  /// of the zoom control/bottom bar. If vertical space is tight, the media
  /// card height shrinks first; if the stack is still too tall it becomes
  /// vertically scrollable. The cards never overlap the top bar, the selector,
  /// the zoom control or the bottom bar.
  Widget _buildFixedPanelStack(
    BuildContext context,
    ARObjectPart part,
    ARObjectPartMedia? media,
  ) {
    final size = MediaQuery.sizeOf(context);
    final topBarHeight = 60.0;
    final partSelectorHeight = 140.0; // group pills + part buttons row
    final bottomReserve = 140.0; // zoom control + bottom tool buttons
    final cardsTop = topBarHeight + partSelectorHeight + 16.0;
    final cardWidth = size.width - 24.0;
    final availableHeight =
        (size.height - cardsTop - bottomReserve).clamp(200.0, size.height);

    final children = <Widget>[
      FloatingInfoCard(
        key: const ValueKey('fixed-info'),
        part: part,
        visible: true,
        width: cardWidth,
        onClose: () => _selectPart(null),
        onSeeMore: part.details != null && part.details!.isNotEmpty
            ? () => _openPartDetail(part)
            : null,
      ),
    ];

    if (media != null) {
      children.add(const SizedBox(height: 12));
      children.add(
        MediaCard(
          key: const ValueKey('fixed-media'),
          media: media,
          visible: true,
          width: cardWidth,
          maxHeight: availableHeight,
          onPlay: () => _playPartVideo(media),
        ),
      );
    }

    return Positioned(
      left: 12.0,
      top: cardsTop.clamp(0.0, size.height - bottomReserve - 24.0),
      child: SizedBox(
        width: cardWidth,
        height: availableHeight,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ),
    );
  }

  /// Opens the full-screen viewer starting from callout card [index].
  void _openCalloutViewer(BuildContext context, int index, List<String> images) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.90),
      builder: (_) => _CalloutViewerDialog(
        images: images,
        initialIndex: index,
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

  /// Shows the selected part's manual image directly on the phone screen
  /// (panelMode == "staticImage"), not anchored in AR.
  ///
  /// Centered horizontally, width = screen width minus 16 px, height up to
  /// about 60% of the screen height, BoxFit.contain, small rounded corners,
  /// a subtle shadow only (no border). Placed in the free space between the
  /// bottom of the part selector and the top of the bottom bar, vertically
  /// centered, never overlapping them.
  ///
  /// When [isExiting] is true the panel fades + scales out before being
  /// removed via [onExitComplete].
  Widget _buildStaticImagePanel(BuildContext context,
      {ARObjectPart? part,
      ARObjectPartMedia? media,
      bool isExiting = false,
      VoidCallback? onExitComplete}) {
    final p = part ?? _staticImagePart;
    final m = media ?? p?.media ?? _exitingStaticMedia;
    if (m == null) return const SizedBox.shrink();
    final images = _calloutImages(m);
    if (images.isEmpty) return const SizedBox.shrink();

    final size = MediaQuery.sizeOf(context);
    final topBarHeight = 60.0;
    final partSelectorHeight = 140.0; // group pills + part buttons row
    const bottomReserve = 140.0; // zoom control + bottom tool buttons
    final cardsTop = topBarHeight + partSelectorHeight + 16.0;
    final availableHeight =
        (size.height - cardsTop - bottomReserve).clamp(200.0, size.height);
    final cardWidth = (size.width - 16.0).clamp(1.0, size.width);
    final cardHeight = (availableHeight * 0.60).clamp(1.0, availableHeight);
    // Vertically center the panel in the free space between the selector
    // and the bottom bar.
    final cardTop = cardsTop + (availableHeight - cardHeight) / 2.0;

    final visible = !isExiting;
    final index = _staticImagePageIndex;

    // When exiting, clear the exiting part after the fade-out animation.
    if (isExiting && onExitComplete != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 220), () {
          if (mounted) {
            onExitComplete();
          }
        });
      });
    }

    return Positioned(
      left: 8.0,
      top: cardTop.clamp(cardsTop, size.height - bottomReserve - cardHeight - 16.0),
      width: cardWidth,
      height: cardHeight,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          opacity: visible ? 1.0 : 0.0,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            scale: visible ? 1.0 : 0.82,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ---- Header row with optional close icon ----
                if (showCloseIcon)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      InkWell(
                        onTap: () => _selectPart(null),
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
                // ---- Image(s) ----
                Expanded(
                  child: images.length == 1
                      ? Center(
                          child: Image.asset(
                            images[0],
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const _NeutralImageTile(),
                          ),
                        )
                      : _StaticImagePageView(
                          images: images,
                          initialIndex: index,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Index of the current page in the multi-image static viewer.
  int _staticImagePageIndex = 0;

  /// Whether the static image panel shows a close icon at its top-right.
  /// Default true; controlled by this one named constant.
  static const bool showCloseIcon = true;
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

    /// The mode to show in the debug indicator: "glb" when the selected part
    /// uses glTF animation (iOS only), "static" when it shows a static image,
    /// "floating" when it uses AR-anchored callout cards, otherwise "fixed"
    /// or the active projection mode ("native"/"approx").
    String debugPanelMode() {
      final part = _selectedPart;
      if (part == null) {
        return 'none';
      }
      if (part.panelMode == 'staticImage') {
        return 'static';
      }
      if (part.glbAnimation != null) {
        return 'glb';
      }
      if (part.panelMode == 'floating') {
        return _projectionMode;
      }
      return 'fixed';
    }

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
                  debugPanelMode(),
                  style: TextStyle(
                    fontSize: 10,
                    color: debugPanelMode() == 'native'
                        ? AppColors.mint
                        : debugPanelMode() == 'approx'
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

  /// Debug overlay (kDebugMode only) showing two crosshairs on the model:
  /// crosshair A (cyan) = projected anchor/hit pose, crosshair B (yellow) =
  /// projected model node position (with arCenterOffset). Also shows debug info
  /// text in the corner.
  Widget _buildProjectionDebugOverlay(BuildContext context) {
    if (!kDebugMode) {
      return const SizedBox.shrink();
    }

    final anchorPos = _debugAnchorPos;
    final modelPos = _debugModelPos;
    final size = MediaQuery.sizeOf(context);

    final children = <Widget>[];

    // Crosshair A (cyan): anchor position.
    if (anchorPos != null) {
      children.add(
        Positioned(
          left: anchorPos.dx - 6,
          top: anchorPos.dy - 6,
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.cyan.withValues(alpha: 0.8),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
          ),
        ),
      );
      children.add(
        Positioned(
          left: anchorPos.dx - 40,
          top: anchorPos.dy - 20,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              'A: anchor',
              style: TextStyle(
                color: Colors.cyan,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
      );
    }

    // Crosshair B (yellow): model position.
    if (modelPos != null) {
      children.add(
        Positioned(
          left: modelPos.dx - 6,
          top: modelPos.dy - 6,
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.8),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
          ),
        ),
      );
      children.add(
        Positioned(
          left: modelPos.dx + 8,
          top: modelPos.dy - 20,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              'B: model',
              style: TextStyle(
                color: Colors.amber,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
      );
    }

    // Debug info text in top-left corner.
    if (_debugInfo.isNotEmpty) {
      children.add(
        Positioned(
          left: 8,
          top: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Text(
              _debugInfo,
              style: const TextStyle(
                fontSize: 9,
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
                height: 1.3,
              ),
            ),
          ),
        ),
      );
    }

    if (children.isEmpty) {
      return const SizedBox.shrink();
    }

    return Stack(
      children: children,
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
        if (_staticImagePart != null && _node != null)
          _buildStaticImagePanel(context),
        if (_exitingPart != null && _node != null)
          _CalloutPanels(
            part: _exitingPart!,
            images: _calloutImages(_exitingMedia!),
            modelCenter: _smoothedScreenPosition ?? _projectionResult?.screenPosition,
            diameterPx: _projectionDiameterPx,
            isExiting: true,
            size: MediaQuery.sizeOf(context),
            onExitComplete: _onCalloutExitComplete,
            onImageTap: (index) {},
          ),
        if (_exitingStaticImagePart != null && _node != null)
          _buildStaticImagePanel(context,
              part: _exitingStaticImagePart!,
              media: _exitingStaticMedia!,
              isExiting: true,
              onExitComplete: _onStaticImageExitComplete),
        if (_selectedPart != null && _node != null)
          _buildAnchorIndicator(context),
        if (_debugFovOverlay) _buildDebugFovOverlay(context),
        if (_debugPlacementOverlay && _node != null)
          _buildDebugPlacementOverlay(context),
        _buildDebugModeIndicator(context),
        _buildProjectionDebugOverlay(context),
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
/// Mirrors [PartSelectorBar._PartButton] but lives here so ar_screen.dart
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

/// One callout card: image only, BoxFit.contain, no border, no background,
/// no X, no text. Animated in/out with scale, opacity, position and tilt.
class _CalloutCard extends StatelessWidget {
  const _CalloutCard({
    required this.image,
    required this.slot,
    required this.showProgress, // 0 (hidden) -> 1 (fully shown)
    required this.cardWidth,
    required this.size,
    required this.isTappable,
    required this.onTap,
  });

  final String image;
  final _CalloutSlot slot;
  final double showProgress;
  final double cardWidth;
  final Size size;
  final bool isTappable;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tiltSign = slot == _CalloutSlot.left || slot == _CalloutSlot.topLeft
        ? -1.0
        : 1.0;
    final tilt = Curves.easeOutCubic.transform(1.0 - showProgress) *
        _ArScreenState._calloutTiltAngle *
        tiltSign;
    final opacity = Curves.easeOutCubic.transform(showProgress);
    final scale = 0.15 + (1.0 - 0.15) * Curves.easeOutCubic.transform(showProgress);

    return Transform(
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.001)
        ..rotateY(tilt * (1.0 - showProgress)),
      alignment: Alignment.center,
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: scale,
          child: GestureDetector(
            onTap: isTappable ? onTap : null,
            child: Image.asset(
              image,
              width: cardWidth,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Connector lines drawn in one layer under the cards, recomputed every frame.
class _CalloutLines extends CustomPainter {
  const _CalloutLines({
    required this.modelAnchors,
    required this.cardEdges,
    required this.progresses,
  });

  final List<Offset> modelAnchors;
  final List<Offset> cardEdges;
  final List<double> progresses;

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: _ArScreenState._calloutLineOpacity)
      ..strokeWidth = _ArScreenState._calloutLineWidth;
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.90);

    for (int i = 0; i < modelAnchors.length; i++) {
      final model = modelAnchors[i];
      final card = cardEdges[i];
      final progress = progresses[i];
      final end = Offset.lerp(
        model,
        card,
        Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0)),
      )!;
      canvas.drawLine(model, end, linePaint);
      canvas.drawCircle(model, _ArScreenState._calloutDotRadius, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_CalloutLines old) {
    return old.modelAnchors != modelAnchors ||
        old.cardEdges != cardEdges ||
        old.progresses != progresses;
  }
}

/// Manages all callout cards for one part: staggered entrance/exit, idle
/// motion, connector lines, and tap handling.
class _CalloutPanels extends StatefulWidget {
  const _CalloutPanels({
    required this.part,
    required this.images,
    required this.modelCenter,
    required this.diameterPx,
    required this.isExiting,
    required this.size,
    required this.onExitComplete,
    required this.onImageTap,
  });

  final ARObjectPart part;
  final List<String> images;
  final Offset? modelCenter;
  final double? diameterPx;
  final bool isExiting;
  final Size size;
  final VoidCallback onExitComplete;
  final ValueChanged<int> onImageTap;

  @override
  State<_CalloutPanels> createState() => _CalloutPanelsState();
}

class _CalloutPanelsState extends State<_CalloutPanels>
    with TickerProviderStateMixin {
  late List<AnimationController> _showControllers;
  late List<AnimationController> _lineControllers;
  late AnimationController _idleController;
  bool _disposed = false;
  bool _exitCompleteSent = false;

  int get _count => widget.images.length;

  @override
  void initState() {
    super.initState();
    final entryDuration = widget.isExiting
        ? _ArScreenState._calloutExitDuration
        : _ArScreenState._calloutEntranceDuration;
    _showControllers = List.generate(_count, (i) {
      return AnimationController(
        duration: entryDuration,
        vsync: this,
        value: widget.isExiting ? 1.0 : 0.0,
      );
    });
    _lineControllers = List.generate(_count, (_) {
      return AnimationController(
        duration: _ArScreenState._calloutLineDuration,
        vsync: this,
        value: 0.0,
      );
    });
    _idleController = AnimationController(
      duration: Duration(seconds: _ArScreenState._calloutIdlePeriodSeconds.round()),
      vsync: this,
    )..repeat(reverse: true);

    if (widget.isExiting) {
      _startExit();
    } else {
      _startEntrance();
    }
  }

  void _startEntrance() {
    for (int i = 0; i < _count; i++) {
      Future.delayed(Duration(milliseconds: i * _ArScreenState._calloutEntranceStaggerMs), () {
        if (_disposed) return;
        _showControllers[i].forward().then((_) {
          if (_disposed) return;
          _lineControllers[i].forward();
        });
      });
    }
  }

  void _startExit() {
    // Lines retract immediately.
    for (int i = 0; i < _count; i++) {
      _lineControllers[i].reverse();
    }
    // Cards fly back in reverse order with stagger.
    for (int i = 0; i < _count; i++) {
      final reverseIndex = _count - 1 - i;
      Future.delayed(Duration(milliseconds: i * _ArScreenState._calloutExitStaggerMs), () {
        if (_disposed) return;
        _showControllers[reverseIndex].reverse().then((_) {
          if (_disposed) return;
          if (reverseIndex == 0 && !_exitCompleteSent) {
            _exitCompleteSent = true;
            widget.onExitComplete();
          }
        });
      });
    }
  }

  @override
  void didUpdateWidget(_CalloutPanels oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isExiting && oldWidget.isExiting && !_exitCompleteSent) {
      _startEntrance();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final c in _showControllers) c.dispose();
    for (final c in _lineControllers) c.dispose();
    _idleController.dispose();
    super.dispose();
  }

  double _progress(int i) => _showControllers[i].value;

  bool _isTappable(int i) {
    if (widget.isExiting) return false;
    return _showControllers[i].value >= _ArScreenState._calloutTapReadiness;
  }

  double _cardWidthForSlot(_CalloutSlot slot, Size size) {
    return _ArScreenState._calloutCardWidth(slot, _count, widget.diameterPx, size);
  }

  /// Computes card positions, resolving overlaps by pushing cards apart
  /// along their slot direction, then shrinking all cards if still needed.
  List<Offset> _computePositions(List<double> widths) {
    final center = widget.modelCenter;
    final diameter = widget.diameterPx ?? 0.0;
    final radius = diameter / 2.0;

    final positions = <Offset>[];
    for (int i = 0; i < _count; i++) {
      final slot = _ArScreenState._calloutSlots[i % _ArScreenState._calloutSlots.length];
      final offset = _ArScreenState._calloutSlotOffset(slot);
      final progress = _progress(i);
      final cardWidth = widths[i];

      Offset target;
      if (center != null && diameter > 0) {
        target = center + offset * (radius + _ArScreenState._calloutGap + cardWidth / 2.0);
      } else {
        // Fallback: vertical stack on the right side.
        target = Offset(
          widget.size.width - cardWidth - 16.0,
          170.0 + i * (cardWidth + 12.0),
        );
      }

      // During entrance/exit, lerp between model center and target.
      final current = Offset.lerp(
        center ?? Offset(widget.size.width * 0.75, 170.0),
        target,
        Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0)),
      )!;

      // Idle motion when fully shown.
      if (!widget.isExiting && progress >= 0.95) {
        final phase = i * 0.7;
        final idle = sin((_idleController.value + phase) * 2 * pi) *
            _ArScreenState._calloutIdleAmplitude;
        positions.add(current + Offset(0, idle));
      } else {
        positions.add(current);
      }
    }

    // Resolve overlaps by pushing apart along slot direction.
    final resolved = _resolveOverlaps(positions, widths);
    return resolved;
  }

  List<Offset> _resolveOverlaps(List<Offset> positions, List<double> widths) {
    final result = List<Offset>.from(positions);
    const minSeparation = 24.0;
    for (int iter = 0; iter < 4; iter++) {
      bool moved = false;
      for (int i = 0; i < result.length; i++) {
        for (int j = i + 1; j < result.length; j++) {
          final wi = widths[i] / 2.0;
          final wj = widths[j] / 2.0;
          final dx = result[j].dx - result[i].dx;
          final dy = result[j].dy - result[i].dy;
          final distSq = dx * dx + dy * dy;
          final minDist = (wi + wj) / 2.0 + minSeparation;
          if (distSq < minDist * minDist && distSq > 0) {
            final dist = sqrt(distSq);
            final push = (minDist - dist) / 2.0;
            final pushX = dx / dist * push;
            final pushY = dy / dist * push;
            result[i] = Offset(result[i].dx - pushX, result[i].dy - pushY);
            result[j] = Offset(result[j].dx + pushX, result[j].dy + pushY);
            moved = true;
          }
        }
      }
      if (!moved) break;
    }
    return result;
  }

  /// Clamps a position so the card stays fully on screen, clear of UI bars.
  Offset _clampPosition(Offset pos, double cardWidth, Size size) {
    final topBarHeight = 60.0;
    final bottomReserve = 110.0;
    final cardHeight = cardWidth; // conservative: square
    final left = pos.dx.clamp(8.0, widget.size.width - cardWidth - 8.0);
    final top = pos.dy.clamp(
      topBarHeight + 100.0,
      widget.size.height - bottomReserve - cardHeight - 16.0,
    ).clamp(0.0, widget.size.height - cardHeight - 16.0);
    return Offset(left, top);
  }

  /// Model anchor points (center offset toward each card).
  List<Offset> _modelAnchors(List<double> widths, List<Offset> positions) {
    final anchors = <Offset>[];
    final center = widget.modelCenter;
    final diameter = widget.diameterPx ?? 0.0;
    final radius = diameter / 2.0;
    for (int i = 0; i < _count; i++) {
      final slot = _ArScreenState._calloutSlots[i % _ArScreenState._calloutSlots.length];
      final offset = _ArScreenState._calloutSlotOffset(slot);
      Offset anchor;
      if (center != null && diameter > 0) {
        anchor = center + offset * (radius * _ArScreenState._calloutAnchorRadiusFactor);
      } else {
        anchor = Offset(widget.size.width * 0.75, 170.0);
      }
      anchors.add(anchor);
    }
    return anchors;
  }

  /// Card edge points nearest to the model.
  List<Offset> _cardEdges(List<double> widths, List<Offset> positions) {
    final edges = <Offset>[];
    for (int i = 0; i < _count; i++) {
      final slot = _ArScreenState._calloutSlots[i % _ArScreenState._calloutSlots.length];
      final offset = _ArScreenState._calloutSlotOffset(slot);
      final pos = positions[i];
      final cardWidth = widths[i];
      edges.add(pos - offset * (cardWidth / 2.0));
    }
    return edges;
  }

  @override
  Widget build(BuildContext context) {
    // Compute card widths first (needed for position computation).
    final widths = List.generate(_count, (i) => _cardWidthForSlot(
      _ArScreenState._calloutSlots[i % _ArScreenState._calloutSlots.length],
      widget.size,
    ));
    final positions = _computePositions(widths);

    // Build positioned cards.
    final cards = <Widget>[];
    for (int i = 0; i < _count; i++) {
      final slot = _ArScreenState._calloutSlots[i % _ArScreenState._calloutSlots.length];
      final cardWidth = widths[i];
      final pos = _clampPosition(positions[i], cardWidth, widget.size);

      cards.add(
        Positioned(
          left: pos.dx,
          top: pos.dy,
          width: cardWidth,
          child: _CalloutCard(
            image: widget.images[i],
            slot: slot,
            showProgress: _progress(i),
            cardWidth: cardWidth,
            size: widget.size,
            isTappable: _isTappable(i),
            onTap: () => widget.onImageTap(i),
          ),
        ),
      );
    }

    return SizedBox.expand(
      child: Stack(
        children: [
          // Connector lines under the cards.
          CustomPaint(
            painter: _CalloutLines(
              modelAnchors: _modelAnchors(widths, positions),
              cardEdges: _cardEdges(widths, positions),
              progresses: List.generate(_count, (i) => _progress(i)),
            ),
          ),
          // Cards on top.
          ...cards,
        ],
      ),
    );
  }
}

/// Full-screen viewer for one or more callout images with PageView swiping.
class _CalloutViewerDialog extends StatelessWidget {
  const _CalloutViewerDialog({
    required this.images,
    required this.initialIndex,
  });

  final List<String> images;
  final int initialIndex;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    images.length > 1
                        ? 'Manual images (${initialIndex + 1}/${images.length})'
                        : images[0],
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
            child: PageView.builder(
              itemCount: images.length,
              itemBuilder: (_, i) => Center(
                child: Image.asset(
                  images[i],
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Container(
                    color: AppColors.surfaceHighest,
                    child: const Icon(
                      Icons.broken_image_rounded,
                      color: AppColors.textFaint,
                      size: 48,
                    ),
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

/// Neutral placeholder tile shown when a static image asset is missing.
/// No text, no error message — just an image icon.
class _NeutralImageTile extends StatelessWidget {
  const _NeutralImageTile();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceHighest,
      child: const Center(
        child: Icon(
          Icons.image_rounded,
          color: AppColors.textFaint,
          size: 48,
        ),
      ),
    );
  }
}

/// Swipeable page view with small dot indicators for multiple manual images.
class _StaticImagePageView extends StatefulWidget {
  const _StaticImagePageView({
    required this.images,
    required this.initialIndex,
  });

  final List<String> images;
  final int initialIndex;

  @override
  State<_StaticImagePageView> createState() => _StaticImagePageViewState();
}

class _StaticImagePageViewState extends State<_StaticImagePageView> {
  late PageController _controller;

  @override
  void initState() {
    super.initState();
    _controller = PageController(
        initialPage: widget.initialIndex.clamp(0, widget.images.length - 1));
  }

  void _openViewer(BuildContext context, int index) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.90),
      builder: (_) => _CalloutViewerDialog(
        images: widget.images,
        initialIndex: index,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: widget.images.length,
          onPageChanged: (index) {
            // Parent tracks active page externally.
          },
          itemBuilder: (_, i) => GestureDetector(
            onTap: () => _openViewer(context, i),
            child: Center(
              child: Image.asset(
                widget.images[i],
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const _NeutralImageTile(),
              ),
            ),
          ),
        ),
        // Dot indicators at bottom center.
        Positioned(
          bottom: 8,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.images.length, (i) {
              final active = i == widget.initialIndex;
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 8 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active ? AppColors.mint : Colors.white.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}
