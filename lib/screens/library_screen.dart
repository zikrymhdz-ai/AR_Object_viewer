// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ar_object.dart';
import '../services/ar_support_service.dart';
import '../services/object_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/app_status_view.dart';
import '../widgets/object_card.dart';
import 'detail_screen.dart';

/// Home screen: a grid of the local 3D object library.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.repository,
    this.supportService = const ArSupportService(),
  });

  final ObjectRepository repository;
  final ArSupportService supportService;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  List<ARObject>? _objects;
  ObjectLoadingException? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadObjects();
  }

  Future<void> _loadObjects() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final objects = await widget.repository.loadObjects(forceReload: true);
      if (!mounted) {
        return;
      }
      setState(() {
        _objects = objects;
        _loading = false;
      });
    } on ObjectLoadingException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = const ObjectLoadingException(
          'The object library could not be loaded. Please try again.',
        );
        _loading = false;
      });
    }
  }

  void _openDetail(ARObject object) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailScreen(
          object: object,
          supportService: widget.supportService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        body: Stack(
          children: [
            const Positioned(
              top: -170,
              right: -130,
              child: IgnorePointer(child: _BackgroundGlow()),
            ),
            SafeArea(
              bottom: false,
              child: _buildContent(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_loading) {
      return const _LibraryLoadingView();
    }

    final error = _error;
    if (error != null) {
      return _buildErrorView(error);
    }

    final objects = _objects ?? const <ARObject>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = math.min(constraints.maxWidth, 760.0);
        final horizontalPadding = contentWidth >= 600 ? 32.0 : 22.0;
        final columns = contentWidth >= 580 ? 3 : 2;
        const spacing = 13.0;
        final gridWidth = contentWidth - horizontalPadding * 2;
        final cellWidth = (gridWidth - spacing * (columns - 1)) / columns;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    18,
                    horizontalPadding,
                    0,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _LibraryHeader(objectCount: objects.length),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    24,
                    horizontalPadding,
                    12,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _CollectionHeading(
                      title: 'The collection',
                      detail:
                          '${objects.length} ${objects.length == 1 ? 'object' : 'objects'}',
                    ),
                  ),
                ),
                if (objects.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyResults(),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                    ),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: spacing,
                        mainAxisSpacing: 14,
                        mainAxisExtent: cellWidth + 78,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final object = objects[index];
                          return ObjectCard(
                            key: ValueKey(object.id),
                            object: object,
                            onTap: () => _openDetail(object),
                          );
                        },
                        childCount: objects.length,
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      28,
                      22,
                      28 + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: const _LibraryFooter(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildErrorView(ObjectLoadingException error) {
    return Stack(
      children: [
        const Positioned(
          top: -170,
          right: -130,
          child: IgnorePointer(child: _BackgroundGlow()),
        ),
        AppStatusView(
          icon: Icons.folder_off_outlined,
          accent: AppColors.amber,
          title: 'Library couldn’t load',
          message: error.message,
          primaryAction: FilledButton.icon(
            onPressed: _loadObjects,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('Try again'),
          ),
        ),
      ],
    );
  }
}

class _BackgroundGlow extends StatelessWidget {
  const _BackgroundGlow();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 420,
      height: 420,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            AppColors.mint.withValues(alpha: 0.14),
            AppColors.mint.withValues(alpha: 0.04),
            AppColors.mint.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.45, 1.0],
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: [
          BoxShadow(
            color: AppColors.mint.withValues(alpha: 0.24),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Icon(
        Icons.view_in_ar_rounded,
        color: const Color(0xFF04231F),
        size: size * 0.54,
      ),
    );
  }
}

class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({required this.objectCount});

  final int objectCount;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const _BrandMark(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AR OBJECT VIEWER',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.text,
                      letterSpacing: 1.7,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'LOCAL 3D LIBRARY',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.textFaint,
                      letterSpacing: 1.5,
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: AppColors.outline),
              ),
              child: Text(
                '${objectCount.toString().padLeft(2, '0')} '
                '${objectCount == 1 ? 'OBJECT' : 'OBJECTS'}',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 9.5,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CollectionHeading extends StatelessWidget {
  const _CollectionHeading({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: textTheme.titleLarge),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          detail,
          style: textTheme.labelSmall?.copyWith(
            color: AppColors.textFaint,
            fontSize: 10.5,
            letterSpacing: 0.7,
          ),
        ),
      ],
    );
  }
}

class _EmptyResults extends StatelessWidget {
  const _EmptyResults();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 26, 26, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.outlineSoft),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  size: 32,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'No objects in the library',
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(fontSize: 20),
              ),
              const SizedBox(height: 8),
              Text(
                'Add 3D models to assets/models/ and list them in '
                'assets/data/objects.json to get started.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textMuted,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryFooter extends StatelessWidget {
  const _LibraryFooter();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 18, height: 1, color: AppColors.outline),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'LOCAL ASSETS  ·  NO ACCOUNT  ·  NO CLOUD',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.textFaint,
              fontSize: 9,
              letterSpacing: 1.25,
            ),
          ),
        ),
      ],
    );
  }
}

class _LibraryLoadingView extends StatefulWidget {
  const _LibraryLoadingView();

  @override
  State<_LibraryLoadingView> createState() => _LibraryLoadingViewState();
}

class _LibraryLoadingViewState extends State<_LibraryLoadingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FadeTransition(
              opacity: Tween<double>(begin: 0.65, end: 1.0).animate(
                CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
              ),
              child: const _BrandMark(size: 64),
            ),
            const SizedBox(height: 26),
            Text(
              'Preparing the library',
              textAlign: TextAlign.center,
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Loading local objects, thumbnails and clips…',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: 26),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.6),
            ),
          ],
        ),
      ),
    );
  }
}
