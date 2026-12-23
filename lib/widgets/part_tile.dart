// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';

/// A numbered card describing one part of an object.
///
/// Shared by the detail screen and the AR info sheet so both stay visually
/// consistent.
class PartTile extends StatelessWidget {
  const PartTile({super.key, required this.index, required this.part});

  /// Zero-based index; displayed as a two-digit number (01, 02, ...).
  final int index;
  final ARObjectPart part;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.outlineSoft),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.mint.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.mint.withValues(alpha: 0.22),
              ),
            ),
            child: Text(
              (index + 1).toString().padLeft(2, '0'),
              style: const TextStyle(
                fontFamily: AppTheme.displayFont,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.mint,
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  part.label,
                  style: textTheme.titleSmall?.copyWith(
                    fontSize: 14.5,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  part.info.description,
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
