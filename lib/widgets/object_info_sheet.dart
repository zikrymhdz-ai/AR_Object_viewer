// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';
import 'bottom_sheet_shell.dart';
import 'part_tile.dart';

/// AR "Info" sheet: description, category and a breakdown of each part.
class ObjectInfoSheet extends StatelessWidget {
  const ObjectInfoSheet({super.key, required this.object});

  final ARObject object;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AppBottomSheet(
      eyebrow: 'Object info',
      title: object.name,
      icon: Icons.info_outline_rounded,
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetaChip(
                icon: Icons.sell_outlined,
                label: object.category,
                color: AppColors.amber,
              ),
              _MetaChip(
                icon: Icons.widgets_outlined,
                label:
                    '${object.parts.length} ${object.parts.length == 1 ? 'part' : 'parts'}',
                color: AppColors.mint,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            object.description,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textMuted,
              fontSize: 14.5,
              height: 1.65,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'OBJECT PARTS',
            style: textTheme.labelSmall?.copyWith(
              color: AppColors.textFaint,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          for (var index = 0; index < object.parts.length; index++) ...[
            if (index > 0) const SizedBox(height: 10),
            PartTile(index: index, part: object.parts[index]),
          ],
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
