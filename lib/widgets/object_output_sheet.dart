// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';
import 'bottom_sheet_shell.dart';

/// AR "Output" sheet.
///
/// Renders [ARObjectOutput.content] according to its runtime JSON type and
/// uses [ARObjectOutput.type] to choose the heading and icon. New output types
/// work automatically: unknown types fall back to a generic title.
class ObjectOutputSheet extends StatelessWidget {
  const ObjectOutputSheet({super.key, required this.object});

  final ARObject object;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final output = object.output;

    return AppBottomSheet(
      eyebrow: 'Object output',
      title: _titleFor(output.type),
      icon: _iconFor(output.type),
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.mint.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: AppColors.mint.withValues(alpha: 0.22),
              ),
            ),
            child: Text(
              'TYPE  /  ${output.type.toUpperCase()}',
              style: textTheme.labelSmall?.copyWith(
                color: AppColors.mint,
                fontSize: 9.5,
                letterSpacing: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _OutputContent(content: output.content, textTheme: textTheme),
          const SizedBox(height: 16),
          Text(
            'Output is read from "output" in assets/data/objects.json. '
            'Strings, lists and key/value maps are rendered automatically.',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textFaint,
              fontSize: 11.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

String _titleFor(String type) {
  switch (type.toLowerCase()) {
    case 'fact':
      return 'Did you know?';
    case 'detail':
      return 'Model notes';
    case 'spec':
      return 'Object specs';
    default:
      return 'Additional output';
  }
}

IconData _iconFor(String type) {
  switch (type.toLowerCase()) {
    case 'fact':
      return Icons.auto_awesome_rounded;
    case 'detail':
      return Icons.notes_rounded;
    case 'spec':
      return Icons.tune_rounded;
    default:
      return Icons.article_outlined;
  }
}

class _OutputContent extends StatelessWidget {
  const _OutputContent({required this.content, required this.textTheme});

  final Object? content;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    final value = content;

    if (value == null) {
      return _SurfaceCard(
        child: Text(
          'No output is attached to this object yet.',
          style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
      );
    }

    if (value is String) {
      return _SurfaceCard(
        child: Text(
          value,
          style: textTheme.bodyLarge?.copyWith(
            fontSize: 15,
            height: 1.68,
            color: AppColors.text,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    if (value is num || value is bool) {
      return _SurfaceCard(
        child: Text(
          value.toString(),
          style: textTheme.bodyLarge?.copyWith(
            fontFamily: AppTheme.displayFont,
            fontSize: 24,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (value is List) {
      if (value.isEmpty) {
        return const _SurfaceCard(
          child: Text(
            'This list is empty.',
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              color: AppColors.textMuted,
            ),
          ),
        );
      }
      final allStrings = value.every((item) => item is String);
      if (allStrings) {
        return _SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < value.length; index++) ...[
                if (index > 0) const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      margin: const EdgeInsets.only(top: 1),
                      decoration: BoxDecoration(
                        color: AppColors.mint.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.mint.withValues(alpha: 0.24),
                        ),
                      ),
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(
                          fontFamily: AppTheme.displayFont,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.mint,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        value[index] as String,
                        style: textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                          height: 1.6,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      }
    }

    if (value is Map) {
      if (value.isEmpty) {
        return const _SurfaceCard(
          child: Text(
            'This output map is empty.',
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              color: AppColors.textMuted,
            ),
          ),
        );
      }
      final entries = value.entries.toList(growable: false);
      return _SurfaceCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var index = 0; index < entries.length; index++) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _humanizeKey('${entries[index].key}').toUpperCase(),
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.mint,
                        fontSize: 9.5,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _stringify(entries[index].value),
                      style: textTheme.bodyMedium?.copyWith(
                        fontSize: 14,
                        height: 1.55,
                        color: AppColors.text,
                      ),
                    ),
                  ],
                ),
              ),
              if (index < entries.length - 1)
                const Divider(height: 1, indent: 18, endIndent: 18),
            ],
          ],
        ),
      );
    }

    // Anything else (nested lists/maps with mixed values) is shown as
    // formatted JSON so no data is ever hidden.
    return _SurfaceCard(
      child: Text(
        const JsonEncoder.withIndent('  ').convert(value),
        style: textTheme.bodySmall?.copyWith(
          fontFamily: 'monospace',
          fontSize: 12.5,
          height: 1.55,
          color: AppColors.text,
        ),
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.outlineSoft),
      ),
      child: child,
    );
  }
}

String _humanizeKey(String key) {
  final withSpaces = key
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (match) => '${match.group(1)} ${match.group(2)}',
      )
      .replaceAll(RegExp(r'[_-]+'), ' ')
      .trim();
  if (withSpaces.isEmpty) {
    return key;
  }
  return withSpaces[0].toUpperCase() + withSpaces.substring(1);
}

String _stringify(Object? value) {
  if (value == null) {
    return '—';
  }
  if (value is String) {
    return value;
  }
  if (value is num || value is bool) {
    return value.toString();
  }
  if (value is List) {
    if (value.every((item) => item is String)) {
      return value.join('\n');
    }
    return const JsonEncoder.withIndent('  ').convert(value);
  }
  if (value is Map) {
    return value.entries
        .map((entry) => '${_humanizeKey('${entry.key}')}: ${_stringify(entry.value)}')
        .join('\n');
  }
  return value.toString();
}
