import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/models/linux_app_preset.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/design_system/sections.dart';
import 'package:linux_mobile/features/workspace/widgets/app_brand_icon.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';

/// In-memory cache per container + query so reopening the sheet is instant.
final Map<String, List<LinuxPackageResult>> _repoCache = {};

Future<void> showAppsInstallerSheet(
  BuildContext context,
  LinuxController controller, {
  required VoidCallback onOpenConsole,
}) {
  final scheme = Theme.of(context).colorScheme;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: scheme.surface,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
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
      final results = (await widget.controller.searchPackages(trimmed))
          .where((pkg) => !pkg.installed)
          .toList();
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
    _debounce = Timer(const Duration(milliseconds: 340), () {
      _loadPackages(value);
    });
  }

  void _clearSearch() {
    HapticFeedback.selectionClick();
    _searchController.clear();
    setState(() => _activeFilter = 'Featured');
    _loadPackages('');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final profile = widget.controller.activeProfile;
    final de = widget.controller.displayConfig.desktopEnvironment;
    final containerLabel = '${profile.shortName} • ${de.label}';
    final brand = DistroLogo.brandColorFor(profile.id);
    final accent = scheme.brandInk(brand);
    final query = _searchController.text.trim();
    final focused = _searchFocus.hasFocus;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.84,
      minChildSize: 0.52,
      maxChildSize: 0.96,
      builder: (context, scrollController) {
        return Column(
          children: [
            // Crisp custom M3 drag pill
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 8),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            // Clean minimal header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 12, 12),
              child: Row(
                children: [
                  DistroLogo(distroId: profile.id, size: 26),
                  const SizedBox(width: 10),
                  Text(
                    'Apps',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: brand.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      containerLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _loading
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            _loadPackages(query, force: true);
                          },
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    tooltip: 'Refresh packages',
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            // Modern M3 SearchBar (Play Store / Android 15 style)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Material(
                color: focused
                    ? scheme.surfaceContainerHighest
                    : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(28),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  height: 50,
                  child: Row(
                    children: [
                      const SizedBox(width: 16),
                      Icon(
                        Icons.search_rounded,
                        size: 21,
                        color: focused ? accent : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocus,
                          textInputAction: TextInputAction.search,
                          onChanged: _onSearchChanged,
                          onSubmitted: (v) => _loadPackages(v, force: true),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 15,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search ${profile.shortName} packages',
                            hintStyle: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                            border: InputBorder.none,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: AppMotion.duration(
                          context,
                          const Duration(milliseconds: 140),
                        ),
                        child: query.isEmpty
                            ? const SizedBox(width: 14)
                            : IconButton(
                                key: const ValueKey('clear'),
                                onPressed: _clearSearch,
                                icon: Icon(
                                  Icons.cancel_rounded,
                                  size: 19,
                                  color: scheme.onSurfaceVariant,
                                ),
                                tooltip: 'Clear search',
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Borderless M3 tonal filter pills
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: LinuxPackageManager.quickFilters.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final filter = LinuxPackageManager.quickFilters[index];
                  final selected = filter.label == _activeFilter;
                  return _FilterPill(
                    label: filter.label,
                    selected: selected,
                    brand: brand,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _searchController.text = filter.query;
                      setState(() => _activeFilter = filter.label);
                      _loadPackages(filter.query);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            // Content list
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                children: [
                  if (_loading) ...[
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
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Row(
                        children: [
                          Text(
                            query.isEmpty
                                ? 'Available in ${profile.shortName}'
                                : 'Results for "$query"',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${_packages.length}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_packages.isEmpty)
                      SectionCard(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 28,
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.search_off_rounded,
                                  size: 32,
                                  color: scheme.onSurfaceVariant
                                      .withValues(alpha: 0.7),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'No packages found in ${profile.shortName}',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    else
                      SectionCard(
                        children: [
                          for (var i = 0; i < _packages.length; i++) ...[
                            if (i > 0) const SectionDivider(),
                            _PackageRow(
                              pkg: _packages[i],
                              brand: brand,
                              distroShortName: profile.shortName,
                              onInstall: () {
                                HapticFeedback.selectionClick();
                                final prefix =
                                    '${widget.controller.activeContainerId}::';
                                _repoCache
                                    .removeWhere((k, _) => k.startsWith(prefix));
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

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.brand,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color brand;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? brand.withValues(alpha: 0.16)
          : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Center(
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color:
                    selected ? scheme.brandInk(brand) : scheme.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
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
    duration: const Duration(milliseconds: 900),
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
        final alpha = 0.42 + (_pulse.value * 0.34);
        final fill = scheme.surfaceContainerHighest.withValues(alpha: alpha);
        return SectionCard(
          children: [
            for (var i = 0; i < 7; i++) ...[
              if (i > 0) const SectionDivider(),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FractionallySizedBox(
                            widthFactor: i.isEven ? 0.44 : 0.36,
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
                            widthFactor: i.isEven ? 0.80 : 0.68,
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
                    const SizedBox(width: 12),
                    Container(
                      width: 62,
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
    required this.brand,
    required this.distroShortName,
    required this.onInstall,
  });

  final LinuxPackageResult pkg;
  final Color brand;
  final String distroShortName;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = scheme.brandInk(brand);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          AppBrandIcon(
            packageName: pkg.name,
            localIconPath: pkg.iconPath,
            size: 40,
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
                  style: theme.textTheme.titleSmall?.copyWith(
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
          Material(
            color: brand.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onInstall,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                child: Text(
                  'Install',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
