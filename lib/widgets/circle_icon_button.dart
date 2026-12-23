// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A circular, dark glass-style icon button used over immersive surfaces
/// (the 3D preview stage and the live AR camera view).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 46,
    this.iconColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final color = iconColor ?? Colors.white;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: AppColors.ink.withValues(alpha: 0.64),
          shape: CircleBorder(
            side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            splashColor: AppColors.mint.withValues(alpha: 0.16),
            highlightColor: Colors.white.withValues(alpha: 0.06),
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                icon,
                size: size * 0.46,
                color: onPressed == null
                    ? color.withValues(alpha: 0.4)
                    : color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
