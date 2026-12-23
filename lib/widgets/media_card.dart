// ignore_for_file: deprecated_member_use
import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';

/// A semi-transparent glass card that floats beside the placed AR model
/// next to the info card.
///
/// Shows the selected part's media. When [media.loopInline] is true, the
/// video plays inline (muted, looping, auto-started) inside the card. When
/// false, tapping the card opens a tap-to-play dialog. Animates in with a
/// fade + scale when it appears and animates out when dismissed.
///
/// Positioned by `ar_screen.dart` using the approximate 3D→2D projection
/// from `lib/utils/ar_projection.dart`. When the projection is invalid the
/// card falls back to a fixed left-side position.
class MediaCard extends StatefulWidget {
  const MediaCard({
    super.key,
    required this.media,
    required this.visible,
    required this.onPlay,
  });

  /// The part's media content.
  final ARObjectPartMedia media;

  /// Whether the card is currently visible. Drives the fade + scale animation.
  final bool visible;

  /// Called when the user taps the card to play the video (non-inline mode).
  final VoidCallback onPlay;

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
    if (widget.media.loopInline) {
      _initializeInline();
    }
  }

  @override
  void didUpdateWidget(MediaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.media.video != widget.media.video) {
      _disposeController();
      if (widget.media.loopInline) {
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
    _controller = VideoPlayerController.asset(widget.media.video);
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
    if (!widget.media.loopInline) {
      return _buildTapToPlayCard(context);
    }
    return _buildInlineCard(context);
  }

  Widget _buildTapToPlayCard(BuildContext context) {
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
            width: 320,
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh.withValues(alpha: 0.68),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 32,
                  offset: const Offset(0, 16),
                ),
                BoxShadow(
                  color: AppColors.mint.withValues(alpha: 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, -8),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onPlay,
              borderRadius: BorderRadius.circular(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.play_circle_outline_rounded,
                              size: 16,
                              color: AppColors.mint,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.media.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: AppTheme.displayFont,
                                  fontSize: 15.5,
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
                          style: const TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: 11,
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            widget.media.thumbnail,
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
                          Center(
                            child: Container(
                              width: 60,
                              height: 60,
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
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInlineCard(BuildContext context) {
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
            width: 320,
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh.withValues(alpha: 0.68),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 32,
                  offset: const Offset(0, 16),
                ),
                BoxShadow(
                  color: AppColors.mint.withValues(alpha: 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, -8),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.videocam_rounded,
                            size: 16,
                            color: AppColors.mint,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.media.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppTheme.displayFont,
                                fontSize: 15.5,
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
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 11,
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: _buildVideoPlayer(),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoPlayer() {
    if (_error != null) {
      return Container(
        width: double.infinity,
        height: 170,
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
        height: 170,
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
      aspectRatio: _controller!.value.aspectRatio > 0
          ? _controller!.value.aspectRatio
          : 16 / 9,
      child: VideoPlayer(_controller!),
    );
  }
}
