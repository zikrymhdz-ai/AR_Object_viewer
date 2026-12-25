// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';

/// A compact semi-transparent glass card that floats beside the placed AR
/// model.
///
/// Shows the selected part's title, short description and an optional
/// "See more..." button when the part has extended details. Animates in with
/// a fade + scale when it appears and animates out when dismissed. A close
/// (X) button at the top right hides the panels.
///
/// Positioned by `ar_screen.dart` using projected screen coordinates. The
/// card is compact (150-170 px wide) so it never covers the 3D model.
class FloatingInfoCard extends StatelessWidget {
  const FloatingInfoCard({
    super.key,
    required this.part,
    required this.visible,
    required this.onClose,
    this.onSeeMore,
    this.width, // when non-null, static full-width layout; null = compact
  });

  /// The part whose info is shown.
  final ARObjectPart part;

  /// Whether the card is currently visible. Drives the fade + scale animation.
  final bool visible;

  /// Called when the user taps the close (X) button.
  final VoidCallback onClose;

  /// Called when the user taps "See more...". Only shown when the part has
  /// [ARObjectPart.details].
  final VoidCallback? onSeeMore;

  /// Card width in logical pixels. When non-null (static/fixed mode) the card
  /// uses a larger, easier-to-read layout; when null (compact/floating mode)
  /// it uses the default [cardWidth].
  final double? width;

  /// Card width in logical pixels (clamped to 150-170) for compact/floating mode.
  static const double cardWidth = 160.0;

  /// Whether this card is rendered in the static full-width layout.
  bool get _isStatic => width != null;

  /// Width used for layout.
  double get _cardWidth => _isStatic ? width! : cardWidth;

  /// Horizontal padding for the card content.
  double get _pad => _isStatic ? 18.0 : 14.0;

  @override
  Widget build(BuildContext context) {
    final hasDetails = part.details != null && part.details!.isNotEmpty;
    final showSubtitle = part.label != part.info.title;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      opacity: visible ? 1.0 : 0.0,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        scale: visible ? 1.0 : 0.82,
        child: IgnorePointer(
          ignoring: !visible,
          child: Container(
            width: _cardWidth,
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
                // ---- Header with title and close button ----
                Padding(
                  padding: EdgeInsets.fromLTRB(_pad, _pad, 12, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              part.info.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppTheme.displayFont,
                                fontSize: _isStatic ? 24 : 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                                height: 1.12,
                                letterSpacing: -0.2,
                              ),
                            ),
                            if (showSubtitle) ...[
                              const SizedBox(height: 4),
                              Text(
                                part.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppTheme.bodyFont,
                                  fontSize: _isStatic ? 15 : 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.mint,
                                  letterSpacing: 0.3,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: Colors.white.withValues(alpha: 0.08),
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onClose,
                          borderRadius: BorderRadius.circular(100),
                          child: SizedBox(
                            width: _isStatic ? 40 : 32,
                            height: _isStatic ? 40 : 32,
                            child: Icon(
                              Icons.close_rounded,
                              size: _isStatic ? 22 : 18,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ---- Short description ----
                Padding(
                  padding: EdgeInsets.fromLTRB(_pad, 10, _pad, 0),
                  child: Text(
                    part.info.description,
                    maxLines: _isStatic ? 8 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: _isStatic ? 17 : 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.text,
                      height: 1.5,
                    ),
                  ),
                ),

                // ---- "See more..." button ----
                if (hasDetails && onSeeMore != null) ...[
                  const SizedBox(height: 14),
                  Padding(
                    padding: EdgeInsets.fromLTRB(_pad, 0, _pad, 0),
                    child: SizedBox(
                      width: double.infinity,
                      height: _isStatic ? 48 : null,
                      child: OutlinedButton(
                        onPressed: onSeeMore,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.mint,
                          side: const BorderSide(
                            color: AppColors.mint,
                            width: 1.2,
                          ),
                          padding: EdgeInsets.symmetric(
                            vertical: _isStatic ? 14 : 9,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'See more…',
                              style: TextStyle(
                                fontFamily: AppTheme.bodyFont,
                                fontSize: _isStatic ? 14 : 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
                              ),
                            ),
                            SizedBox(width: 6),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: _isStatic ? 20 : 16,
                              color: AppColors.mint,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
