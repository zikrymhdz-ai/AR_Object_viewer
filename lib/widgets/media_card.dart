// ignore_for_file: deprecated_member_use
import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';

/// A compact semi-transparent glass card that floats beside the placed AR
/// model next to the info card.
///
/// Shows the selected part's media. When [media.loopInline] is true, the
/// video plays inline (muted, looping, auto-started) inside the card. When
/// [media.type] is `"image"`, the image is shown in the card and tapping it
/// opens a full-screen pinch-to-zoom viewer. Otherwise, tapping the card
/// opens a tap-to-play dialog. Animates in with a fade + scale when it
/// appears and animates out when dismissed.
///
/// Positioned by `ar_screen.dart`. In compact mode (width == null) the card
/// is 150-170 px wide so it never covers the 3D model. In static mode
/// (width != null) the card is full-width with larger text for easier
/// reading, and the media area follows the image/video aspect ratio.
class MediaCard extends StatefulWidget {
  const MediaCard({
    super.key,
    required this.media,
    required this.visible,
    required this.onPlay,
    this.width, // when non-null, static full-width layout; null = compact
    this.maxHeight, // optional max height for the media area (static mode)
  });

  /// The part's media content.
  final ARObjectPartMedia media;

  /// Whether the card is currently visible. Drives the fade + scale animation.
  final bool visible;

  /// Called when the user taps the card to play the video (non-inline mode)
  /// or to open the image viewer (image mode).
  final VoidCallback onPlay;

  /// Card width in logical pixels. When non-null (static/fixed mode) the card
  /// uses a larger layout; when null (compact/floating mode) it uses the
  /// default [cardWidth].
  final double? width;

  /// Optional max height for the media area (used in static/fixed mode so the
  /// video/image area can shrink to fit the available vertical space).
  final double? maxHeight;

  /// Card width in logical pixels (clamped to 150-170) for compact mode.
  static const double cardWidth = 160.0;

  /// Whether this card is rendered in the static full-width layout.
  bool get _isStatic => width != null;

  /// Width used for layout.
  double get _cardWidth => _isStatic ? width! : cardWidth;

  /// Horizontal padding for the card content.
  double get _pad => _isStatic ? 18.0 : 14.0;

  @override
  State<MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends State<MediaCard> {
  VideoPlayerController? _controller;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.media.type == 'video' && widget.media.loopInline) {
      _initializeInline();
    }
  }

  @override
  void didUpdateWidget(MediaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.media.video != widget.media.video ||
        oldWidget.media.type != widget.media.type) {
      _disposeController();
      if (widget.media.type == 'video' && widget.media.loopInline) {
        _initializeInline();
      }
    }
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  Future<void> _initializeInline() async {
    _controller = VideoPlayerController.asset(widget.media.video!);
    try {
      await _controller!.initialize();
      await _controller!.setLooping(true);
      await _controller!.setVolume(0.0);
      if (!mounted) {
        return;
      }
      setState(() => _ready = true);
      await _controller!.play();
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _ready = false;
        _error = 'This clip could not be loaded.';
      });
    }
  }

  void _disposeController() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.media.type == 'image') {
      return _buildImageCard(context);
    }
    if (!widget.media.loopInline) {
      return _buildTapToPlayCard(context);
    }
    return _buildInlineCard(context);
  }

  // ---- Image-type card ------------------------------------------------------

  Widget _buildImageCard(BuildContext context) {
    final pad = widget._pad;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      opacity: widget.visible ? 1.0 : 0.0,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        scale: widget.visible ? 1.0 : 0.82,
        child: IgnorePointer(
          ignoring: !widget.visible,
          child: Container(
            width: widget._cardWidth,
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: AppColors.mint.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _openImageViewer(context),
              borderRadius: BorderRadius.circular(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(pad, pad, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.description_rounded,
                              size: widget._isStatic ? 20 : 16,
                              color: AppColors.mint,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.media.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppTheme.displayFont,
                                  fontSize: widget._isStatic ? 20 : 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                  height: 1.12,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.media.label ?? 'Manual · tap to open',
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: widget._isStatic ? 13 : 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textMuted,
                            letterSpacing: 0.3,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Media area: width follows the card, height follows the image
                  // aspect ratio via BoxFit.contain. In static mode the height
                  // is capped by maxHeight so the card can shrink to fit.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: widget.maxHeight ?? double.infinity,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(pad, 0, pad, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          widget.media.image ?? '',
                          fit: BoxFit.contain,
                          width: widget._cardWidth - 2 * pad,
                          errorBuilder: (_, Object error, StackTrace? stackTrace) => Container(
                            color: AppColors.surfaceHighest,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.broken_image_rounded,
                                  color: AppColors.textFaint,
                                  size: 32,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Manual image not available',
                                  style: const TextStyle(
                                    fontFamily: AppTheme.bodyFont,
                                    fontSize: 12,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- Video tap-to-play card ----------------------------------------------

  Widget _buildTapToPlayCard(BuildContext context) {
    final pad = widget._pad;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      opacity: widget.visible ? 1.0 : 0.0,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        scale: widget.visible ? 1.0 : 0.82,
        child: IgnorePointer(
          ignoring: !widget.visible,
          child: Container(
            width: widget._cardWidth,
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: AppColors.mint.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onPlay,
              borderRadius: BorderRadius.circular(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(pad, pad, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.play_circle_outline_rounded,
                              size: widget._isStatic ? 20 : 16,
                              color: AppColors.mint,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.media.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppTheme.displayFont,
                                  fontSize: widget._isStatic ? 20 : 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                  height: 1.12,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Tap to play video',
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: widget._isStatic ? 13 : 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textMuted,
                            letterSpacing: 0.3,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Video thumbnail in 16:9, width follows the card. The play
                  // button overlays the thumbnail.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: widget.maxHeight ?? double.infinity,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(pad, 0, pad, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Stack(
                          children: [
                            AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Image.asset(
                                widget.media.thumbnail ?? '',
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  color: AppColors.surfaceHighest,
                                  child: const Icon(
                                    Icons.videocam_off_rounded,
                                    color: AppColors.textFaint,
                                    size: 32,
                                  ),
                                ),
                              ),
                            ),
                            Center(
                              child: Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    width: 1,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 30,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- Video inline card ----------------------------------------------------

  Widget _buildInlineCard(BuildContext context) {
    final pad = widget._pad;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      opacity: widget.visible ? 1.0 : 0.0,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        scale: widget.visible ? 1.0 : 0.82,
        child: IgnorePointer(
          ignoring: !widget.visible,
          child: Container(
            width: widget._cardWidth,
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: AppColors.mint.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(pad, pad, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.videocam_rounded,
                            size: widget._isStatic ? 20 : 16,
                            color: AppColors.mint,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.media.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppTheme.displayFont,
                                fontSize: widget._isStatic ? 20 : 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                                height: 1.12,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Playing inline · muted · loop',
                        style: TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: widget._isStatic ? 13 : 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                          letterSpacing: 0.3,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Inline video in 16:9, width follows the card.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: widget.maxHeight ?? double.infinity,
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: _buildVideoPlayer(),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoPlayer() {
    final height = widget.maxHeight ?? 130.0;
    if (_error != null) {
      return Container(
        width: double.infinity,
        height: height,
        color: AppColors.surfaceHighest,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.videocam_off_rounded,
              color: AppColors.amber,
              size: 36,
            ),
            const SizedBox(height: 10),
            Text(
              'Video coming soon',
              style: const TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 13.5,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      );
    }

    if (!_ready || _controller == null) {
      return Container(
        width: double.infinity,
        height: height,
        color: AppColors.surfaceHighest,
        child: const Center(
          child: SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(strokeWidth: 2.6),
          ),
        ),
      );
    }

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: VideoPlayer(_controller!),
    );
  }

  // ---- Full-screen image viewer ---------------------------------------------

  /// Opens a full-screen pinch-to-zoom viewer for the media image.
  void _openImageViewer(BuildContext context) {
    final image = widget.media.image;
    if (image == null || image.isEmpty) {
      return;
    }
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.90),
      builder: (_) => _ImageViewerDialog(
        image: image,
        title: widget.media.title,
      ),
    );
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
            // ---- Header ----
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

            // ---- Image ----
            Expanded(
              child: InteractiveViewer(
                panEnabled: true,
                scaleEnabled: true,
                minScale: 0.5,
                maxScale: 4.0,
                child: Center(
                  child: Image.asset(
                    image,
                    fit: BoxFit.contain,
                    errorBuilder: (_, Object error, StackTrace? stackTrace) => Container(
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
      ),
    );
  }
}
