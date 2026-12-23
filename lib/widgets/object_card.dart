// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/ar_object.dart';
import '../theme/app_theme.dart';

/// Library grid card showing an object's thumbnail, category and name.
class ObjectCard extends StatelessWidget {
  const ObjectCard({super.key, required this.object, required this.onTap});

  final ARObject object;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: '${object.name}, ${object.category}',
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.outlineSoft),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: AppColors.mint.withValues(alpha: 0.09),
          highlightColor: Colors.white.withValues(alpha: 0.035),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      object.thumbnail,
                      fit: BoxFit.cover,
                      semanticLabel: '${object.name} thumbnail',
                      errorBuilder: (_, _, _) => const _ThumbnailFallback(),
                    ),
                    // Subtle darkening at the top keeps the category pill
                    // readable on bright thumbnails.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x66000000), Color(0x00000000)],
                          stops: [0.0, 0.42],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: _CategoryPill(label: object.category),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 11, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        object.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          fontSize: 16,
                          height: 1.15,
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${object.parts.length} PARTS',
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: textTheme.labelSmall?.copyWith(
                                color: AppColors.textFaint,
                                fontSize: 9.5,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.mint.withValues(alpha: 0.09),
                            ),
                            child: const Icon(
                              Icons.arrow_outward_rounded,
                              size: 14,
                              color: AppColors.mint,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.ink.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: AppColors.mint,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.85,
              height: 1,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _ThumbnailFallback extends StatelessWidget {
  const _ThumbnailFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceHigh,
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.view_in_ar_outlined,
            size: 30,
            color: AppColors.textFaint,
          ),
          SizedBox(height: 6),
          Text(
            'No thumbnail',
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textFaint,
            ),
          ),
        ],
      ),
    );
  }
}
