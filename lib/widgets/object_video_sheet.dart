// ignore_for_file: deprecated_member_use
import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';
import 'bottom_sheet_shell.dart';

/// AR "Video" sheet: plays the local showcase clip with play/pause, timeline
/// scrubbing and a retry state if the asset cannot be decoded.
class ObjectVideoSheet extends StatefulWidget {
  const ObjectVideoSheet({super.key, required this.object});

  final ARObject object;

  @override
  State<ObjectVideoSheet> createState() => _ObjectVideoSheetState();
}

class _ObjectVideoSheetState extends State<ObjectVideoSheet> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _initializing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (_initializing) {
      return;
    }
    _initializing = true;

    final previous = _controller;
    final controller = VideoPlayerController.asset(widget.object.video);
    _controller = controller;
    if (mounted) {
      setState(() {
        _ready = false;
        _error = null;
      });
    }
    if (previous != null) {
      // Dispose outside of the new controller's initialization path.
      unawaited(previous.dispose());
    }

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
        _error =
            'This clip could not be loaded. Check that "${widget.object.video}" '
            'exists, is listed in pubspec.yaml and is a valid MP4 video.';
      });
    } finally {
      _initializing = false;
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    final controller = _controller;
    if (controller == null || !_ready) {
      return;
    }
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      if (controller.value.position >= controller.value.duration &&
          controller.value.duration > Duration.zero) {
        await controller.seekTo(Duration.zero);
      }
      await controller.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AppBottomSheet(
      eyebrow: 'Showcase video',
      title: widget.object.name,
      icon: Icons.play_circle_outline_rounded,
      maxHeightFactor: 0.88,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black,
                  border: Border.all(color: AppColors.outlineSoft),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: _buildPlayer(textTheme),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.movie_outlined,
                size: 15,
                color: AppColors.textFaint,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Local clip  ·  ${widget.object.video}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textFaint,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPlayer(TextTheme textTheme) {
    if (_error != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 24).clamp(0, double.infinity),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.videocam_off_outlined,
                      color: AppColors.amber,
                      size: 24,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Video unavailable',
                      style: textTheme.titleSmall?.copyWith(fontSize: 13.5),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: _initialize,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
        return Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                alignment: Alignment.center,
                children: [
                  Center(
                    child: AspectRatio(
                      aspectRatio: value.aspectRatio > 0
                          ? value.aspectRatio
                          : 16 / 9,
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
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 10, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _togglePlayback,
                    tooltip: value.isPlaying ? 'Pause' : 'Play',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.mint,
                      foregroundColor: const Color(0xFF04231F),
                      minimumSize: const Size(42, 42),
                    ),
                    icon: Icon(
                      value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: VideoProgressIndicator(
                      controller,
                      allowScrubbing: true,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      colors: VideoProgressColors(
                        playedColor: AppColors.mint,
                        bufferedColor: AppColors.mint.withValues(alpha: 0.35),
                        backgroundColor: AppColors.surfaceHighest,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_formatDuration(value.position)} / '
                    '${_formatDuration(value.duration)}',
                    style: const TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

String _formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds.clamp(0, 359999);
  final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
