// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';
/// Full-screen page showing the extended details of a single part.
///
/// Pushed on top of the AR screen when the user taps "See more..." on a
/// floating info card. The AR session keeps running underneath; popping this
/// screen returns to the AR view with the model still placed.
class PartDetailScreen extends StatefulWidget {
  const PartDetailScreen({
    super.key,
    required this.object,
    required this.partIndex,
  });

  /// The object containing the part.
  final ARObject object;

  /// Zero-based index of the part within [object.parts].
  final int partIndex;

  @override
  State<PartDetailScreen> createState() => _PartDetailScreenState();
}

class _PartDetailScreenState extends State<PartDetailScreen> {
  late final ARObjectPart part;

  /// Set of expanded section indices. The first section is expanded by default.
  final Set<int> _expandedSections = {};

  /// Whether all sections are expanded.
  bool get _allExpanded {
    final sections = part.details;
    if (sections == null || sections.isEmpty) return true;
    return _expandedSections.length == sections.length;
  }

  @override
  void initState() {
    super.initState();
    part = widget.object.parts[widget.partIndex];

    // Expand the first section by default.
    final sections = part.details;
    if (sections != null && sections.isNotEmpty) {
      _expandedSections.add(0);
    }
  }

  /// Toggles the expanded state of [sectionIndex].
  void _toggleSection(int sectionIndex) {
    setState(() {
      if (_expandedSections.contains(sectionIndex)) {
        _expandedSections.remove(sectionIndex);
      } else {
        _expandedSections.add(sectionIndex);
      }
    });
  }

  /// Toggles all sections on or off.
  void _toggleAllSections() {
    setState(() {
      final sections = part.details;
      if (sections == null || sections.isEmpty) return;
      if (_allExpanded) {
        _expandedSections.clear();
      } else {
        for (var i = 0; i < sections.length; i++) {
          _expandedSections.add(i);
        }
      }
    });
  }

  /// Returns the part index within its group for "Part n of m" display.
  int _partIndexInGroup() {
    final groups = widget.object.groups;
    if (groups == null || groups.isEmpty || part.group == null) {
      return widget.partIndex + 1;
    }
    int count = 0;
    for (var i = 0; i <= widget.partIndex; i++) {
      if (widget.object.parts[i].group == part.group) {
        count++;
      }
    }
    return count;
  }

  /// Returns the total number of parts in this part's group.
  int _partCountInGroup() {
    final groups = widget.object.groups;
    if (groups == null || groups.isEmpty || part.group == null) {
      return widget.object.parts.length;
    }
    return widget.object.parts.where((p) => p.group == part.group).length;
  }

  @override
  Widget build(BuildContext context) {
    final sections = part.details;
    final hasSections = sections != null && sections.isNotEmpty;
    final groups = widget.object.groups;
    final activeGroup =
        part.group != null && groups != null
            ? groups.firstWhere((g) => g.id == part.group, orElse: () => throw StateError('Group not found'))
            : null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.ink,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: AppColors.ink,
        body: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            // ---- Header ----
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            widget.object.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTheme.displayFont,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                              height: 1.15,
                            ),
                          ),
                        ),
                        if (activeGroup != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _groupColor(activeGroup.color)
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _groupColor(activeGroup.color)
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              activeGroup.title,
                              style: const TextStyle(
                                fontFamily: AppTheme.bodyFont,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.mint,
                                letterSpacing: 0.5,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      part.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textMuted,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Part ${_partIndexInGroup()} of ${_partCountInGroup()}',
                      style: const TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textFaint,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ---- Part info card ----
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        part.info.title,
                        style: const TextStyle(
                          fontFamily: AppTheme.displayFont,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        part.info.description,
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.text,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ---- Details sections ----
            if (hasSections)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final section = sections[index];
                      return _DetailSection(
                        section: section,
                        index: index,
                        isExpanded: _expandedSections.contains(index),
                        onToggle: () => _toggleSection(index),
                      );
                    },
                    childCount: sections.length,
                  ),
                ),
              )
            else
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 26),
                  child: Text(
                    'No extended details available for this part.',
                    style: const TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: 13,
                      color: AppColors.textMuted,
                      height: 1.55,
                    ),
                  ),
                ),
              ),

            // ---- Expand all / Collapse all toggle ----
            if (hasSections && sections.length > 1)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: TextButton.icon(
                    onPressed: _toggleAllSections,
                    icon: Icon(
                      _allExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                    ),
                    label: Text(
                      _allExpanded ? 'Collapse all' : 'Expand all',
                      style: const TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.mint,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
              ),

            // ---- Previous / Next part navigation ----
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
                child: _PartNavigation(
                  object: widget.object,
                  currentIndex: widget.partIndex,
                  onPartChanged: (index) {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => PartDetailScreen(
                          object: widget.object,
                          partIndex: index,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Returns the accent color for a group, falling back to mint.
  Color _groupColor(String? hex) {
    if (hex == null || hex.isEmpty) return AppColors.mint;
    try {
      final cleaned = hex.replaceFirst('#', '');
      if (cleaned.length == 6) {
        return Color(int.parse('0xFF$cleaned'));
      }
    } catch (_) {}
    return AppColors.mint;
  }
}

/// Renders a single detail section based on its type.
///
/// Sections can be collapsed/expanded via [isExpanded] and [onToggle].
class _DetailSection extends StatelessWidget {
  const _DetailSection({
    required this.section,
    required this.index,
    required this.isExpanded,
    required this.onToggle,
  });

  final ARObjectPartDetailSection section;
  final int index;
  final bool isExpanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    if (!isExpanded) {
      return const SizedBox.shrink();
    }

    switch (section.type) {
      case 'bullets':
      case 'steps':
        return _buildListSection(section);
      case 'table':
        return _buildTableSection(section);
      case 'image':
        return _buildImageSection(section);
      default:
        return _buildListSection(section);
    }
  }

  Widget _buildListSection(ARObjectPartDetailSection section) {
    final items = section.items ?? <String>[];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.heading,
            style: const TextStyle(
              fontFamily: AppTheme.displayFont,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          ...items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '• ',
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: 13,
                      color: AppColors.mint,
                      height: 1.5,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontSize: 13,
                        color: AppColors.text,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableSection(ARObjectPartDetailSection section) {
    final columns = section.columns ?? <String>[];
    final rows = section.rows ?? <List<String>>[];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.heading,
            style: const TextStyle(
              fontFamily: AppTheme.displayFont,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          ...rows.map(
            (row) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  for (var i = 0; i < columns.length && i < row.length; i++) ...[
                    if (i > 0) const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        row[i],
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 12.5,
                          color: AppColors.text,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageSection(ARObjectPartDetailSection section) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.heading,
            style: const TextStyle(
              fontFamily: AppTheme.displayFont,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
              height: 1.2,
            ),
          ),
          if (section.image != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                section.image!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  height: 160,
                  color: AppColors.surfaceHighest,
                  child: const Icon(
                    Icons.broken_image_rounded,
                    color: AppColors.textFaint,
                    size: 32,
                  ),
                ),
              ),
            ),
          ],
          if (section.caption != null) ...[
            const SizedBox(height: 8),
            Text(
              section.caption!,
              style: const TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 11.5,
                color: AppColors.textMuted,
                fontStyle: FontStyle.italic,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Navigation between parts (Previous / Next).
class _PartNavigation extends StatelessWidget {
  const _PartNavigation({
    required this.object,
    required this.currentIndex,
    required this.onPartChanged,
  });

  final ARObject object;
  final int currentIndex;
  final ValueChanged<int> onPartChanged;

  bool get _hasPrevious => currentIndex > 0;
  bool get _hasNext => currentIndex < object.parts.length - 1;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed:
                _hasPrevious ? () => onPartChanged(currentIndex - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
            label: const Text('Previous'),
            style: OutlinedButton.styleFrom(
              foregroundColor:
                  _hasPrevious ? AppColors.mint : AppColors.textFaint,
              side: BorderSide(
                color: _hasPrevious
                    ? AppColors.mint
                    : Colors.white.withValues(alpha: 0.12),
                width: 1,
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _hasNext ? () => onPartChanged(currentIndex + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
            label: const Text('Next'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _hasNext ? AppColors.mint : AppColors.textFaint,
              side: BorderSide(
                color: _hasNext
                    ? AppColors.mint
                    : Colors.white.withValues(alpha: 0.12),
                width: 1,
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
