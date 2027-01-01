import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pengo/core/models/linux_app_preset.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/design_system/design.dart';
import 'package:pengo/features/workspace/widgets/app_brand_icon.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';

/// In-memory cache per container + query so reopening the sheet is instant.
final Map<String, List<LinuxPackageResult>> _repoCache = {};

Future<void> showAppsInstallerSheet(
  BuildContext context,
  LinuxController controller, {
  required VoidCallback onOpenConsole,
}) {
  return showModalBottomSheet<void>(
    sheetAnimationStyle: AppMotion.sheet(context),
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    clipBehavior: Clip.antiAlias,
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
  int _request = 0;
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
    _debounce?.cancel();
    final ticket = ++_request;
    final trimmed = query.trim();
    if (trimmed.length == 1) {
      setState(() {
        _packages = const [];
        _loading = false;
        _error = null;
      });
      return;
    }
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
      if (!mounted || ticket != _request || key != _cacheKey(trimmed)) return;
      if (_repoCache.length >= 32) _repoCache.remove(_repoCache.keys.first);
      _repoCache[key] = results;
      setState(() {
        _packages = results;
        _loading = false;
      });
    } on PlatformException catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() {
        _packages = const [];
        _error = e.message ?? 'Could not query packages';
        _loading = false;
      });
    } catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() {
        _packages = const [];
        _error = 'Package search failed. Check your connection and retry.';
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _request++;
    setState(() {
      _loading = true;
      _error = null;
      _packages = const [];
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

  void _fixAll() {
    HapticFeedback.mediumImpact();
    final prefix = '${widget.controller.activeContainerId}::';
    _repoCache.removeWhere((k, _) => k.startsWith(prefix));
    Navigator.pop(context);
    widget.controller.fixPackages();
    widget.onOpenConsole();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final profile = widget.controller.activeProfile;
    final de = widget.controller.displayConfig.desktopEnvironment;
    final containerLabel = '${profile.shortName} · ${de.label}';
    final query = _searchController.text.trim();
    final focused = _searchFocus.hasFocus;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.84,
      minChildSize: 0.52,
      maxChildSize: 0.96,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom + 24),
          children: [
            // Clean minimal header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
              child: Row(
                children: [
                  DistroLogo(distroId: profile.id, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('Apps', style: theme.textTheme.titleLarge),
                        Text(containerLabel,
                            style: theme.textTheme.labelMedium),
                      ])),
                  IconButton(
                    onPressed: widget.controller.shellCommandRunning
                        ? null
                        : _fixAll,
                    icon: const Icon(Icons.build_rounded, size: 19),
                    tooltip: 'Fix all packages',
                  ),
                  IconButton(
                    onPressed: _loading
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            _loadPackages(query, force: true);
                          },
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    tooltip: 'Refresh packages',
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            // Modern M3 SearchBar (Play Store style)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: AnimatedContainer(
                duration: AppMotion.duration(
                  context,
                  const Duration(milliseconds: 160),
                ),
                constraints: const BoxConstraints(minHeight: 52),
                decoration: BoxDecoration(
                  color: focused
                      ? scheme.surfaceContainerHighest
                      : scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: focused
                        ? scheme.primary.withValues(alpha: 0.65)
                        : scheme.subtleBorder,
                  ),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    Icon(
                      Icons.search_rounded,
                      size: 21,
                      color: focused ? scheme.primary : scheme.onSurfaceVariant,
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
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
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
            // Borderless M3 tonal filter pills
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(14) + 20,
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
            if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 64),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ExpressiveLoadingIndicator(
                      size: 44,
                      contained: true,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Loading packages…',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else if (query.length == 1)
              const Padding(
                  padding: AppLayout.page,
                  child: Text('Type at least two characters to search.'))
            else if (_error != null)
              Padding(
                  padding: AppLayout.page,
                  child: Column(children: [
                    Text(_error!, style: TextStyle(color: scheme.error)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        TextButton.icon(
                            onPressed: () => _loadPackages(query, force: true),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Try again')),
                        FilledButton.tonalIcon(
                            onPressed: widget.controller.shellCommandRunning
                                ? null
                                : _fixAll,
                            icon: const Icon(Icons.build_rounded, size: 18),
                            label: const Text('Fix all')),
                      ],
                    ),
                  ]))
            else if (_packages.isEmpty)
              const Padding(
                  padding: AppLayout.page,
                  child:
                      Text('No matching packages available. Try another name.'))
            else ...[
              Padding(
                  padding: AppLayout.page.copyWith(bottom: 10),
                  child: Text(
                      query.isEmpty
                          ? 'Available in ${profile.shortName} (${_packages.length})'
                          : 'Results for "$query" (${_packages.length})',
                      style: theme.textTheme.labelLarge)),
              for (final (i, pkg) in _packages.indexed)
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 3),
                    child: _PackageRow(
                      pkg: pkg,
                      distroShortName: profile.shortName,
                      isFirst: i == 0,
                      isLast: i == _packages.length - 1,
                      onInstall: () {
                        HapticFeedback.selectionClick();
                        final prefix =
                            '${widget.controller.activeContainerId}::';
                        _repoCache.removeWhere((k, _) => k.startsWith(prefix));
                        Navigator.pop(context);
                        widget.controller.installPackage(pkg.name);
                        widget.onOpenConsole();
                      },
                    )),
            ],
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
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Material(
      color: selected ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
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
                color: selected
                    ? scheme.onSecondaryContainer
                    : scheme.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PackageRow extends StatelessWidget {
  const _PackageRow({
    required this.pkg,
    required this.distroShortName,
    required this.onInstall,
    this.isFirst = false,
    this.isLast = false,
  });

  final LinuxPackageResult pkg;
  final String distroShortName;
  final VoidCallback onInstall;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final stacked = MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(14) > 17;
    const outer = Radius.circular(22);
    const inner = Radius.circular(6);
    final radius = BorderRadius.vertical(
      top: isFirst ? outer : inner,
      bottom: isLast ? outer : inner,
    );

    return Material(
      color: scheme.surfaceContainerHigh.withValues(alpha: 0.55),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Flex(
          direction: stacked ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBrandIcon(
              packageName: pkg.name,
              localIconPath: pkg.iconPath,
              size: 40,
            ),
            SizedBox(width: 12, height: stacked ? 8 : 0),
            Flexible(
              fit: stacked ? FlexFit.loose : FlexFit.tight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pkg.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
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
            SizedBox(width: 10, height: stacked ? 8 : 0),
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: const StadiumBorder(),
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                textStyle: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: onInstall,
              child: const Text('Install'),
            ),
          ],
        ),
      ),
    );
  }
}
