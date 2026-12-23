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

/// Home screen: a searchable, filterable grid of the local 3D object library.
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
  static const String _allCategory = 'All';

  final TextEditingController _searchController = TextEditingController();

  List<ARObject>? _objects;
  ObjectLoadingException? _error;
  bool _loading = true;
  String _query = '';
  String _selectedCategory = _allCategory;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _loadObjects();
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final nextQuery = _searchController.text.trim();
    if (nextQuery == _query) {
      return;
    }
    setState(() {
      _query = nextQuery;
      _selectedCategory = _normaliseCategory(
        _selectedCategory,
        _applySearch(nextQuery, _objects ?? const []),
      );
    });
  }

  String _normaliseCategory(String category, List<ARObject> matches) {
    if (category == _allCategory) {
      return category;
    }
    final stillAvailable = matches.any((object) => object.category == category);
    return stillAvailable ? category : _allCategory;
  }

  List<ARObject> _applySearch(String query, List<ARObject> objects) {
    if (query.isEmpty) {
      return objects;
    }
    final needle = query.toLowerCase();
    return objects
        .where(
          (object) =>
              object.name.toLowerCase().contains(needle) ||
              object.category.toLowerCase().contains(needle),
        )
        .toList(growable: false);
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
        _selectedCategory = _normaliseCategory(_selectedCategory, objects);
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

  void _selectCategory(String category) {
    FocusScope.of(context).unfocus();
    if (category == _selectedCategory) {
      return;
    }
    setState(() => _selectedCategory = category);
  }

  void _clearFilters() {
    FocusScope.of(context).unfocus();
    _searchController.clear();
    setState(() {
      _query = '';
      _selectedCategory = _allCategory;
    });
  }

  void _openDetail(ARObject object) {
    FocusScope.of(context).unfocus();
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
    final searchMatches = _applySearch(_query, objects);
    final categories = <String>[
      _allCategory,
      ...{for (final object in searchMatches) object.category},
    ];
    final selectedCategory = categories.contains(_selectedCategory)
        ? _selectedCategory
        : _allCategory;
    final visible = selectedCategory == _allCategory
        ? searchMatches
        : searchMatches
              .where((object) => object.category == selectedCategory)
              .toList(growable: false);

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
                    0,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _SearchField(
                      controller: _searchController,
                      hasQuery: _query.isNotEmpty,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: Row(
                        children: [
                          for (var index = 0; index < categories.length; index++) ...[
                            if (index > 0) const SizedBox(width: 8),
                            _CategoryChip(
                              label: categories[index],
                              count: categories[index] == _allCategory
                                  ? searchMatches.length
                                  : searchMatches
                                        .where(
                                          (object) =>
                                              object.category ==
                                              categories[index],
                                        )
                                        .length,
                              selected: categories[index] == selectedCategory,
                              onTap: () => _selectCategory(categories[index]),
                            ),
                          ],
                        ],
                      ),
                    ),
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
                      title: _query.isEmpty && selectedCategory == _allCategory
                          ? 'The collection'
                          : 'Results',
                      detail:
                          '${visible.length} of ${objects.length} '
                          '${objects.length == 1 ? 'object' : 'objects'}',
                    ),
                  ),
                ),
                if (visible.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyResults(onClear: _clearFilters),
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
                          final object = visible[index];
                          return ObjectCard(
                            key: ValueKey(object.id),
                            object: object,
                            onTap: () => _openDetail(object),
                          );
                        },
                        childCount: visible.length,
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
        const SizedBox(height: 34),
        Semantics(
          header: true,
          child: Text.rich(
            TextSpan(
              style: textTheme.displayLarge?.copyWith(fontSize: 39),
              children: const [
                TextSpan(text: 'Bring objects\n'),
                TextSpan(
                  text: 'into your space.',
                  style: TextStyle(color: AppColors.mint),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Text(
            'Pick a model, study it from every angle, then place it anywhere '
            'in your space through your camera.',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textMuted,
              fontSize: 14.5,
              height: 1.62,
            ),
          ),
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.hasQuery});

  final TextEditingController controller;
  final bool hasQuery;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      textInputAction: TextInputAction.search,
      onTapOutside: (_) => FocusScope.of(context).unfocus(),
      style: const TextStyle(
        fontFamily: AppTheme.bodyFont,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.text,
      ),
      decoration: InputDecoration(
        hintText: 'Search objects or categories',
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: 6, right: 2),
          child: Icon(Icons.search_rounded, size: 22),
        ),
        suffixIcon: hasQuery
            ? Padding(
                padding: const EdgeInsets.only(right: 4),
                child: IconButton(
                  onPressed: controller.clear,
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              )
            : null,
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? const Color(0xFF04231F) : AppColors.text;

    return Semantics(
      button: true,
      selected: selected,
      label: '$label, $count ${count == 1 ? 'object' : 'objects'}',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(99),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: AppColors.mint.withValues(alpha: 0.14),
          highlightColor: Colors.white.withValues(alpha: 0.04),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.mint
                  : AppColors.surface.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: selected ? AppColors.mint : AppColors.outlineSoft,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFont,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                    color: foreground,
                    height: 1.1,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  '$count',
                  style: TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? const Color(0xFF04231F).withValues(alpha: 0.62)
                        : AppColors.textFaint,
                    height: 1.1,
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
  const _EmptyResults({required this.onClear});

  final VoidCallback onClear;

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
                  Icons.search_off_rounded,
                  size: 32,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Nothing matches that search',
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(fontSize: 20),
              ),
              const SizedBox(height: 8),
              Text(
                'Try a different object name or category, or clear the '
                'filters to see the whole collection.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textMuted,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 18),
              TextButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: const Text('Clear filters'),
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
