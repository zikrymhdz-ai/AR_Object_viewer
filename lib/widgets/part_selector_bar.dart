// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';

/// A horizontal row of circular icon buttons for selecting which part of the
/// placed AR object to inspect.
///
/// The first button is the "START/overview" button. When it is active (no part
/// selected) it carries a highlighted ring. Tapping it when a part is already
/// selected deselects that part and hides the floating info panels.
///
/// Each subsequent button corresponds to one [ARObjectPart]. The selected part
/// button carries a highlighted ring and an opaque fill; unselected buttons are
/// subtler. Missing icon assets fall back to a built-in icon so the app never
/// crashes.
class PartSelectorBar extends StatelessWidget {
  const PartSelectorBar({
    super.key,
    required this.parts,
    required this.selectedPart,
    required this.onPartSelected,
  });

  /// All parts of the placed object, in catalog order.
  final List<ARObjectPart> parts;

  /// Currently selected part, or `null` when the overview/START state is active.
  final ARObjectPart? selectedPart;

  /// Called with a part when its button is tapped, or with `null` when the
  /// START/overview button is tapped or the same part is tapped again.
  final ValueChanged<ARObjectPart?> onPartSelected;

  @override
  Widget build(BuildContext context) {
    final isOverview = selectedPart == null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: SizedBox(
        height: 60,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            // ---- START / overview button ----
            _PartButton(
              icon: Icons.home_rounded,
              label: 'START',
              isSelected: isOverview,
              onTap: () => onPartSelected(null),
            ),
            const SizedBox(width: 12),
            // ---- One button per part ----
            ...parts.map(
              (part) => Padding(
                padding: const EdgeInsets.only(right: 12),
                child: _PartButton(
                  icon: _iconFor(part),
                  label: part.shortLabel ?? part.label,
                  isSelected: selectedPart?.id == part.id,
                  onTap: () {
                    if (selectedPart?.id == part.id) {
                      onPartSelected(null);
                    } else {
                      onPartSelected(part);
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconFor(ARObjectPart part) {
    if (part.icon != null) {
      // The icon path is an asset, not a built-in IconData. Use a placeholder
      // icon so the button always renders; the asset itself is not displayed
      // inside the circular button (it would be too small and low contrast).
      return Icons.label_outline_rounded;
    }
    return Icons.label_outline_rounded;
  }
}

/// A single circular button in the part selector bar.
class _PartButton extends StatelessWidget {
  const _PartButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = isSelected
        ? AppColors.mint.withValues(alpha: 0.18)
        : Colors.white.withValues(alpha: 0.05);
    final ring = isSelected
        ? AppColors.mint
        : Colors.white.withValues(alpha: 0.08);
    final iconColor = isSelected
        ? const Color(0xFF04231F)
        : Colors.white.withValues(alpha: 0.75);
    final labelColor = isSelected
        ? AppColors.mint
        : AppColors.textMuted;

    return Semantics(
      button: true,
      label: '${isSelected ? 'Selected' : 'Select'} $label',
      child: Tooltip(
        message: label,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: Border.all(
                color: ring,
                width: isSelected ? 3 : 1,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: AppColors.mint.withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: iconColor),
                const SizedBox(height: 5),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFont,
                    fontSize: 9.5,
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
    );
  }
}
