// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';
import '../widgets/circle_icon_button.dart';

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

  @override
  void initState() {
    super.initState();
    part = widget.object.parts[widget.partIndex];
  }

  @override
  Widget build(BuildContext context) {
    final sections = part.details;
    final hasSections = sections != null && sections.isNotEmpty;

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
                child: Row(
                  children: [
                    CircleIconButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: 'Back to AR',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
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
                        ],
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
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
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
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final sectionList = sections;
                    final section = sectionList[index];
                    return _DetailSection(section: section);
                  }, childCount: sections.length),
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
}

/// Renders a single detail section based on its type.
class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.section});

  final ARObjectPartDetailSection section;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ---- Heading ----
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
          const SizedBox(height: 12),

          // ---- Content by type ----
          if (section.type == 'bullets' && section.items != null) ...[
            for (final item in section.items!) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: AppColors.mint,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 13,
                          color: AppColors.text,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ] else if (section.type == 'steps' && section.items != null) ...[
            for (var i = 0; i < section.items!.length; i++) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.mint.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.mint.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.mint,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        section.items![i],
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 13,
                          color: AppColors.text,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ] else if (section.type == 'table' &&
              section.columns != null &&
              section.rows != null) ...[
            _DetailTable(columns: section.columns!, rows: section.rows!),
          ],
        ],
      ),
    );
  }
}

/// Renders a table section with columns and rows.
class _DetailTable extends StatelessWidget {
  const _DetailTable({required this.columns, required this.rows});

  final List<String> columns;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ---- Header row ----
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surfaceHighest.withValues(alpha: 0.5),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          ),
          child: Row(
            children: [
              for (final col in columns)
                Expanded(
                  child: Text(
                    col,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.mint,
                      height: 1.3,
                    ),
                  ),
                ),
            ],
          ),
        ),
        // ---- Data rows ----
        for (final row in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
              ),
            ),
            child: Row(
              children: [
                for (final cell in row)
                  Expanded(
                    child: Text(
                      cell,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontSize: 12,
                        color: AppColors.text,
                        height: 1.4,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Previous / Next part navigation row.
class _PartNavigation extends StatelessWidget {
  const _PartNavigation({
    required this.object,
    required this.currentIndex,
    required this.onPartChanged,
  });

  final ARObject object;
  final int currentIndex;
  final ValueChanged<int> onPartChanged;

  @override
  Widget build(BuildContext context) {
    final hasPrevious = currentIndex > 0;
    final hasNext = currentIndex < object.parts.length - 1;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          // ---- Previous ----
          Expanded(
            child: OutlinedButton.icon(
              onPressed: hasPrevious
                  ? () => onPartChanged(currentIndex - 1)
                  : null,
              icon: const Icon(Icons.chevron_left_rounded, size: 18),
              label: const Text('Previous part'),
              style: OutlinedButton.styleFrom(
                foregroundColor: hasPrevious
                    ? AppColors.mint
                    : AppColors.textFaint,
                side: BorderSide(
                  color: hasPrevious ? AppColors.mint : AppColors.outlineSoft,
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // ---- Next ----
          Expanded(
            child: OutlinedButton.icon(
              onPressed: hasNext ? () => onPartChanged(currentIndex + 1) : null,
              icon: const Icon(Icons.chevron_right_rounded, size: 18),
              label: const Text('Next part'),
              style: OutlinedButton.styleFrom(
                foregroundColor: hasNext ? AppColors.mint : AppColors.textFaint,
                side: BorderSide(
                  color: hasNext ? AppColors.mint : AppColors.outlineSoft,
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
