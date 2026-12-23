// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Centred message layout used for full-screen loading, error and permission
/// states on the library and AR screens.
class AppStatusView extends StatelessWidget {
  const AppStatusView({
    super.key,
    this.icon = Icons.info_outline_rounded,
    this.badge,
    required this.title,
    required this.message,
    this.accent = AppColors.mint,
    this.primaryAction,
    this.secondaryAction,
    this.showIcon = true,
  });

  /// Icon shown inside the circular badge when [badge] is null.
  final IconData icon;

  /// Optional custom leading widget (for example an animated spinner) shown
  /// instead of the default icon badge.
  final Widget? badge;

  final String title;
  final String message;
  final Color accent;
  final Widget? primaryAction;
  final Widget? secondaryAction;
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(26, 32, 26, 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (badge != null || showIcon) ...[
                if (badge != null)
                  badge!
                else
                  Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withValues(alpha: 0.09),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.26),
                      ),
                    ),
                    child: Icon(icon, size: 36, color: accent),
                  ),
                const SizedBox(height: 24),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.headlineSmall?.copyWith(
                  fontSize: 25,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textMuted,
                  height: 1.62,
                ),
              ),
              if (primaryAction != null) ...[
                const SizedBox(height: 28),
                SizedBox(width: double.infinity, child: primaryAction),
              ],
              if (secondaryAction != null) ...[
                const SizedBox(height: 8),
                secondaryAction!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
