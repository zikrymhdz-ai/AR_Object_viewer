// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One labelled icon button in the AR bottom toolbar.
///
/// The button keeps a comfortable 56x56 touch target and exposes a single
/// semantic label for screen readers.
class ArToolButton extends StatelessWidget {
  const ArToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.accentColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// Optional colour for the icon when the button is enabled.
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final iconColor = !enabled
        ? AppColors.textFaint.withValues(alpha: 0.45)
        : (accentColor ?? Colors.white);
    final labelColor = !enabled
        ? AppColors.textFaint.withValues(alpha: 0.5)
        : Colors.white.withValues(alpha: 0.88);

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            splashColor: AppColors.mint.withValues(alpha: 0.14),
            highlightColor: Colors.white.withValues(alpha: 0.07),
            child: SizedBox(
              width: 56,
              height: 58,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22, color: iconColor),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: 10,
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
      ),
    );
  }
}
