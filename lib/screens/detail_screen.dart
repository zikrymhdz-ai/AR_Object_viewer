// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../models/ar_object.dart';
import '../services/ar_support_service.dart';
import '../theme/app_theme.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/part_tile.dart';
import 'ar_screen.dart';

/// Detail screen: interactive 3D preview, description, part breakdown and the
/// primary "View in AR" action.
class DetailScreen extends StatefulWidget {
  const DetailScreen({
    super.key,
    required this.object,
    this.supportService = const ArSupportService(),
  });

  final ARObject object;
  final ArSupportService supportService;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  bool _previewLoaded = false;
  bool _previewFailed = false;
  int _previewKey = 0;
  bool _openingAr = false;

  static const String _previewCss = '''
    model-viewer {
      --poster-color: transparent;
      --progress-bar-color: transparent;
      --progress-bar-height: 0px;
      outline: none;
      background: transparent;
    }
  ''';

  static const String _previewBridgeJs = '''
    (function () {
      var viewer = document.querySelector('model-viewer');
      if (!viewer) { return; }
      viewer.addEventListener('load', function () {
        if (window.ModelViewerBridge) {
          window.ModelViewerBridge.postMessage('loaded');
        }
      });
      viewer.addEventListener('error', function () {
        if (window.ModelViewerBridge) {
          window.ModelViewerBridge.postMessage('error');
        }
      });
    })();
  ''';

  void _onPreviewMessage(String text) {
    if (!mounted) {
      return;
    }
    if (text == 'loaded' && (!_previewLoaded || _previewFailed)) {
      setState(() {
        _previewLoaded = true;
        _previewFailed = false;
      });
    } else if (text == 'error' && !_previewFailed) {
      setState(() {
        _previewLoaded = false;
        _previewFailed = true;
      });
    }
  }

  void _retryPreview() {
    setState(() {
      _previewFailed = false;
      _previewLoaded = false;
      _previewKey++;
    });
  }

  Future<void> _openAr() async {
    if (_openingAr) {
      return;
    }
    _openingAr = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ArScreen(
            object: widget.object,
            supportService: widget.supportService,
          ),
        ),
      );
    } finally {
      _openingAr = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final object = widget.object;
    final screenSize = MediaQuery.sizeOf(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final horizontalPadding = screenSize.width >= 640 ? 32.0 : 22.0;
    final stageHeight = (screenSize.height * 0.50).clamp(372.0, 470.0);
    final textTheme = Theme.of(context).textTheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        bottomNavigationBar: _DetailCtaBar(onPressed: _openAr),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: stageHeight,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(34),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFF162933),
                              Color(0xFF0F1B24),
                              Color(0xFF090F15),
                            ],
                            stops: [0.0, 0.52, 1.0],
                          ),
                          border: Border.all(
                            color: AppColors.outlineSoft.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const IgnorePointer(
                              child: CustomPaint(painter: _StageBackdropPainter()),
                            ),
                            Positioned.fill(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  top: topInset + 50,
                                  bottom: 42,
                                ),
                                child: _buildPreview(),
                              ),
                            ),
                            if (!_previewLoaded && !_previewFailed)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: Center(
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        top: topInset + 10,
                                      ),
                                      child: const _PreviewLoadingPill(),
                                    ),
                                  ),
                                ),
                              ),
                            if (_previewFailed)
                              Positioned.fill(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    24,
                                    topInset + 58,
                                    24,
                                    24,
                                  ),
                                  child: Center(
                                    child: _PreviewErrorCard(
                                      onRetry: _retryPreview,
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: SafeArea(
                                bottom: false,
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    18,
                                    8,
                                    18,
                                    0,
                                  ),
                                  child: Row(
                                    children: [
                                      CircleIconButton(
                                        icon: Icons.arrow_back_rounded,
                                        tooltip: 'Back to library',
                                        onPressed: () =>
                                            Navigator.of(context).maybePop(),
                                      ),
                                      const Spacer(),
                                      const _StageTag(
                                        icon: Icons.view_in_ar_outlined,
                                        label: '3D PREVIEW',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (_previewLoaded && !_previewFailed)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 16,
                                child: Center(
                                  child: _OrbitHintPill(),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      26,
                      horizontalPadding,
                      28,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _CategoryBadge(label: object.category),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                object.groups != null && object.groups!.isNotEmpty
                                    ? '${object.groups!.length} GROUPS  ·  ${object.parts.length} PARTS'
                                    : 'LOCAL GLB  ·  ${object.parts.length} '
                                        '${object.parts.length == 1 ? 'PART' : 'PARTS'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  color: AppColors.textFaint,
                                  fontSize: 9.5,
                                  letterSpacing: 1.15,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 15),
                        Semantics(
                          header: true,
                          child: Text(
                            object.name,
                            style: textTheme.headlineMedium?.copyWith(
                              fontSize: 31,
                              height: 1.05,
                              letterSpacing: -0.7,
                            ),
                          ),
                        ),
                        const SizedBox(height: 13),
                        Text(
                          object.description,
                          style: textTheme.bodyLarge?.copyWith(
                            color: AppColors.textMuted,
                            fontSize: 15,
                            height: 1.66,
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (object.officialUrl != null)
                          _OfficialUrlButton(url: object.officialUrl!),
                        const SizedBox(height: 30),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  'Object parts',
                                  style: textTheme.titleLarge?.copyWith(
                                    fontSize: 20,
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              '${object.parts.length.toString().padLeft(2, '0')} '
                              'DETAILS',
                              style: textTheme.labelSmall?.copyWith(
                                color: AppColors.textFaint,
                                fontSize: 9.5,
                                letterSpacing: 1.15,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        for (var index = 0; index < object.parts.length; index++) ...[
                          if (index > 0) const SizedBox(height: 10),
                          PartTile(index: index, part: object.parts[index]),
                        ],
                        const SizedBox(height: 20),
                        _ReadyForSpaceNote(objectName: object.name),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreview() {
    return ModelViewer(
      key: ValueKey('model-viewer-$_previewKey'),
      src: widget.object.model,
      alt: 'Interactive 3D preview of ${widget.object.name}',
      cameraControls: true,
      touchAction: TouchAction.panY,
      autoRotate: true,
      rotationPerSecond: '16deg',
      cameraOrbit: '35deg 72deg 108%',
      fieldOfView: '30deg',
      interactionPrompt: InteractionPrompt.none,
      environmentImage: 'neutral',
      exposure: 1.06,
      shadowIntensity: 0.95,
      shadowSoftness: 0.85,
      loading: Loading.eager,
      reveal: Reveal.auto,
      backgroundColor: Colors.transparent,
      debugLogging: false,
      relatedCss: _previewCss,
      relatedJs: _previewBridgeJs,
      javascriptChannels: <JavascriptChannel>{
        JavascriptChannel(
          'ModelViewerBridge',
          onMessageReceived: (message) => _onPreviewMessage(message.message),
        ),
      },
    );
  }
}

class _StageBackdropPainter extends CustomPainter {
  const _StageBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.52);

    // Concentric rings give the preview stage depth without competing with
    // the model itself.
    for (final factor in <double>[0.28, 0.43, 0.60]) {
      canvas.drawCircle(
        center,
        size.width * factor,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: 0.055),
      );
    }

    final mintArc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = AppColors.mint.withValues(alpha: 0.38);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: size.width * 0.355),
      -2.55,
      0.95,
      false,
      mintArc,
    );

    final amberArc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = AppColors.amber.withValues(alpha: 0.34);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: size.width * 0.50),
      0.55,
      0.62,
      false,
      amberArc,
    );

    // Soft floor glow under the model.
    final glowRect = Rect.fromCenter(
      center: Offset(center.dx, size.height * 0.80),
      width: size.width * 0.55,
      height: size.height * 0.11,
    );
    canvas.drawOval(
      glowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.mint.withValues(alpha: 0.16),
            AppColors.mint.withValues(alpha: 0.0),
          ],
        ).createShader(glowRect),
    );

    // Tiny orbit markers sitting on the outer ring.
    final markerPaint = Paint()..color = Colors.white.withValues(alpha: 0.32);
    for (final angle in <double>[-2.1, -0.8, 0.4, 2.5]) {
      final radius = size.width * 0.60;
      final point = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      canvas.drawCircle(point, 2.0, markerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _StageBackdropPainter oldDelegate) => false;
}

class _StageTag extends StatelessWidget {
  const _StageTag({required this.icon, required this.label});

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

class _OrbitHintPill extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.ink.withValues(alpha: 0.56),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.swipe_rounded, size: 15, color: AppColors.mint),
          SizedBox(width: 7),
          Text(
            'Drag to orbit  ·  Pinch to zoom',
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewLoadingPill extends StatelessWidget {
  const _PreviewLoadingPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.ink.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.mint),
          ),
          SizedBox(width: 9),
          Text(
            'Loading 3D preview',
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewErrorCard extends StatelessWidget {
  const _PreviewErrorCard({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 310),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.outline),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 26,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.amber.withValues(alpha: 0.1),
              ),
              child: const Icon(
                Icons.view_in_ar_outlined,
                color: AppColors.amber,
                size: 23,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Preview unavailable',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(fontSize: 17),
            ),
            const SizedBox(height: 6),
            Text(
              'The 3D model could not be loaded. Check that the GLB file '
              'exists at its asset path, then try again.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textMuted,
                height: 1.5,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBadge extends StatelessWidget {
  const _CategoryBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: AppColors.amber,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.05,
              color: AppColors.amber,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadyForSpaceNote extends StatelessWidget {
  const _ReadyForSpaceNote({required this.objectName});

  final String objectName;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.mint.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.mint.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.mint.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.view_in_ar_rounded,
              size: 20,
              color: AppColors.mint,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ready for your space',
                  style: textTheme.titleSmall?.copyWith(fontSize: 14.5),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap View in AR to place $objectName wherever you point. '
                  'Drag with one finger to move it, twist with two fingers to '
                  'rotate it, and use the on-screen scale controls to resize it.',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                    fontSize: 13,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailCtaBar extends StatelessWidget {
  const _DetailCtaBar({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = MediaQuery.sizeOf(context).width >= 640
        ? 32.0
        : 22.0;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(
          top: BorderSide(
            color: AppColors.outlineSoft.withValues(alpha: 0.75),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                13,
                horizontalPadding,
                13,
              ),
              child: FilledButton(
                onPressed: onPressed,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.view_in_ar_rounded, size: 22),
                    SizedBox(width: 10),
                    Text('View in AR'),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward_rounded, size: 19),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A button that opens the object's official product page in the external
/// browser using `url_launcher`.
class _OfficialUrlButton extends StatelessWidget {
  const _OfficialUrlButton({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return OutlinedButton.icon(
      onPressed: () async {
        final uri = Uri.parse(url);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      icon: const Icon(Icons.open_in_new_rounded, size: 18),
      label: Text(
        'Official product page',
        style: textTheme.labelLarge?.copyWith(fontSize: 13),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.mint,
        side: const BorderSide(color: AppColors.mint),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}
