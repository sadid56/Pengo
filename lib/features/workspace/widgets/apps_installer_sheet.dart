import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/models/linux_app_preset.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/design_system/sections.dart';
import 'package:linux_mobile/features/workspace/widgets/app_brand_icon.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';

/// In-memory cache per container + query so reopening the drawer is instant.
final Map<String, List<LinuxPackageResult>> _repoCache = {};

Future<void> showAppsInstallerSheet(
  BuildContext context,
  LinuxController controller, {
  required VoidCallback onOpenConsole,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _AppsInstallerSheet(
      controller: controller,
      onOpenConsole: onOpenConsole,
    ),
  );
}

class _AppsInstallerSheet extends StatefulWidget {
  const _AppsInstallerSheet({
    required this.controller,
    required this.onOpenConsole,
  });

  final LinuxController controller;
  final VoidCallback onOpenConsole;

  @override
  State<_AppsInstallerSheet> createState() => _AppsInstallerSheetState();
}

class _AppsInstallerSheetState extends State<_AppsInstallerSheet> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;
  String _activeFilter = 'Featured';
  bool _loading = true;
  String? _error;
  List<LinuxPackageResult> _packages = const [];

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _loadPackages('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String _cacheKey(String query) =>
      '${widget.controller.activeContainerId}::${query.toLowerCase()}';

  Future<void> _loadPackages(String query, {bool force = false}) async {
    final trimmed = query.trim();
    if (trimmed.length == 1) return;
    final key = _cacheKey(trimmed);
    final cached = _repoCache[key];
    if (!force && cached != null) {
      setState(() {
        _packages = cached;
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await widget.controller.searchPackages(trimmed);
      _repoCache[key] = results;
      if (!mounted) return;
      setState(() {
        _packages = results;
        _loading = false;
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _packages = const [];
        _error = e.message ?? 'Could not query packages';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _packages = const [];
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    setState(() {
      if (value.trim().isNotEmpty) _activeFilter = '';
    });
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _loadPackages(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final profile = widget.controller.activeProfile;
    final brand = DistroLogo.brandColorFor(profile.id);
    final query = _searchController.text.trim();
    final focused = _searchFocus.hasFocus;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.80,
      minChildSize: 0.50,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Column(
          children: [
            // Minimal M3 header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
              child: Row(
                children: [
                  DistroLogo(distroId: profile.id, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Linux Apps',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: brand.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      profile.shortName,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.brandInk(brand),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            // Modern Material 3 stadium SearchBar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: AnimatedContainer(
                duration: AppMotion.duration(
                  context,
                  const Duration(milliseconds: 160),
                ),
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: focused
                        ? brand.withValues(alpha: 0.65)
                        : scheme.outlineVariant.withValues(alpha: 0.35),
                    width: focused ? 1.4 : 1,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: focused
                          ? scheme.brandInk(brand)
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocus,
                        textInputAction: TextInputAction.search,
                        onChanged: _onSearchChanged,
                        onSubmitted: (v) => _loadPackages(v, force: true),
                        style: theme.textTheme.bodyMedium,
                        decoration: InputDecoration(
                          hintText: 'Search ${profile.shortName} packages',
                          hintStyle: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          border: InputBorder.none,
                          isCollapsed: true,
                        ),
                      ),
                    ),
                    if (_loading && query.isNotEmpty)
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: brand,
                        ),
                      )
                    else if (query.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _searchController.clear();
                          setState(() => _activeFilter = 'Featured');
                          _loadPackages('');
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // Slim category filter chips
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: LinuxPackageManager.quickFilters.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final filter = LinuxPackageManager.quickFilters[index];
                  final selected = filter.label == _activeFilter;
                  return ChoiceChip(
                    label: Text(filter.label),
                    selected: selected,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      _searchController.text = filter.query;
                      setState(() => _activeFilter = filter.label);
                      _loadPackages(filter.query);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                children: [
                  if (_loading) ...[
                    SectionHeading(
                      query.isEmpty
                          ? 'Loading ${profile.shortName} packages…'
                          : 'Searching "$query"…',
                    ),
                    const _PackageListSkeleton(),
                  ] else ...[
                    if (_error != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                    ],
                    SectionHeading(
                      query.isEmpty
                          ? '${profile.shortName} packages · ${_packages.length}'
                          : 'Results for "$query" · ${_packages.length}',
                    ),
                    if (_packages.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          'No packages found in ${profile.shortName}.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      SectionCard(
                        children: [
                          for (var i = 0; i < _packages.length; i++) ...[
                            if (i > 0) const SectionDivider(),
                            _PackageRow(
                              pkg: _packages[i],
                              distroShortName: profile.shortName,
                              onInstall: () {
                                HapticFeedback.selectionClick();
                                _repoCache.remove(_cacheKey(query));
                                Navigator.pop(context);
                                widget.controller
                                    .installPackage(_packages[i].name);
                                widget.onOpenConsole();
                              },
                            ),
                          ],
                        ],
                      ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PackageListSkeleton extends StatefulWidget {
  const _PackageListSkeleton();

  @override
  State<_PackageListSkeleton> createState() => _PackageListSkeletonState();
}

class _PackageListSkeletonState extends State<_PackageListSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.of(context)) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final alpha = 0.45 + (_pulse.value * 0.35);
        final fill = scheme.surfaceContainerHighest.withValues(alpha: alpha);
        return SectionCard(
          children: [
            for (var i = 0; i < 6; i++) ...[
              if (i > 0) const SectionDivider(),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FractionallySizedBox(
                            widthFactor: i.isEven ? 0.46 : 0.38,
                            child: Container(
                              height: 13,
                              decoration: BoxDecoration(
                                color: fill,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          FractionallySizedBox(
                            widthFactor: i.isEven ? 0.82 : 0.72,
                            child: Container(
                              height: 10,
                              decoration: BoxDecoration(
                                color: fill,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 64,
                      height: 30,
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _PackageRow extends StatelessWidget {
  const _PackageRow({
    required this.pkg,
    required this.distroShortName,
    required this.onInstall,
  });

  final LinuxPackageResult pkg;
  final String distroShortName;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          AppBrandIcon(
            packageName: pkg.name,
            localIconPath: pkg.iconPath,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pkg.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  pkg.description.isEmpty
                      ? '$distroShortName package'
                      : pkg.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (pkg.installed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: scheme.success.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Installed',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: onInstall,
              child: const Text('Install'),
            ),
        ],
      ),
    );
  }
}
