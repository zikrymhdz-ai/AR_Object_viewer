// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Translucent dark panel used for the AR overlay controls.
///
/// Deliberately uses a tinted fill instead of a backdrop blur: the camera view
/// is a native platform view, and blurring over it is expensive (or ignored)
/// on several Android devices.
class ArGlassPanel extends StatelessWidget {
  const ArGlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(7),
    this.borderRadius = 26,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.ink.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Small text-and-icon pill placed inside the AR view for contextual hints.
class ArHintPill extends StatelessWidget {
  const ArHintPill({
    super.key,
    required this.icon,
    required this.text,
    this.iconColor = AppColors.mint,
  });

  final IconData icon;
  final String text;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return ArGlassPanel(
      borderRadius: 99,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.3,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
