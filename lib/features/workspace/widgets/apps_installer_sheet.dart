import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/models/linux_app_preset.dart';
import 'package:linux_mobile/core/state/linux_controller.dart';
import 'package:linux_mobile/design_system/design.dart';
import 'package:linux_mobile/design_system/sections.dart';

Future<void> showAppsInstallerSheet(
  BuildContext context,
  LinuxController controller, {
  required VoidCallback onOpenConsole,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => _AppsInstallerSheet(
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
  String _selectedCategory = 'All';
  bool _searchingRepo = false;
  String? _repoError;
  String _lastRepoQuery = '';
  List<LinuxPackageResult> _repoResults = const [];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _searchDistroRepo() async {
    final query = _searchController.text.trim();
    if (query.length < 2) {
      setState(() {
        _repoError = 'Type at least 2 characters to search distro packages.';
      });
      return;
    }
    setState(() {
      _searchingRepo = true;
      _repoError = null;
      _lastRepoQuery = query;
    });
    try {
      final results = await widget.controller.searchPackages(query);
      if (!mounted) return;
      setState(() {
        _repoResults = results;
        _searchingRepo = false;
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _repoResults = const [];
        _repoError = e.message ?? 'Could not search packages';
        _searchingRepo = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _repoResults = const [];
        _repoError = e.toString();
        _searchingRepo = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final distroName = widget.controller.activeProfile.name;
    final query = _searchController.text.trim();
    final filteredPresets = LinuxAppPreset.catalog.where((app) {
      final catOk =
          _selectedCategory == 'All' || app.category == _selectedCategory;
      return catOk && app.matches(query);
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
              child: Row(
                children: [
                  IconBadge(
                    icon: Icons.apps_rounded,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Linux Apps',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Presets & live package search for $distroName',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _searchDistroRepo(),
                      decoration: InputDecoration(
                        hintText: 'Search presets or $distroName packages…',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {
                                    _repoResults = const [];
                                    _repoError = null;
                                    _lastRepoQuery = '';
                                  });
                                },
                                icon: const Icon(Icons.clear_rounded, size: 18),
                              ),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: _searchingRepo ? null : _searchDistroRepo,
                    icon: _searchingRepo
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.primary,
                            ),
                          )
                        : const Icon(Icons.travel_explore_rounded, size: 18),
                    label: const Text('Repo'),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: LinuxAppPreset.categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final cat = LinuxAppPreset.categories[index];
                  final selected = cat == _selectedCategory;
                  return ChoiceChip(
                    label: Text(cat),
                    selected: selected,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedCategory = cat);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: AppLayout.page,
                children: [
                  if (_repoError != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        _repoError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ),
                  ],
                  if (_lastRepoQuery.isNotEmpty && !_searchingRepo) ...[
                    SectionHeading(
                      '$distroName repo results for "$_lastRepoQuery" (${_repoResults.length})',
                    ),
                    if (_repoResults.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'No matching packages found in $distroName.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      for (final pkg in _repoResults) ...[
                        SectionCard(
                          children: [
                            AppActionRow(
                              icon: Icons.inventory_2_outlined,
                              iconColor: scheme.secondary,
                              title: pkg.name,
                              subtitle: pkg.description.isEmpty
                                  ? '$distroName package'
                                  : pkg.description,
                              trailing: FilledButton.tonal(
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  Navigator.pop(context);
                                  widget.controller.installPackage(pkg.name);
                                  widget.onOpenConsole();
                                },
                                child: const Text('Install'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                    AppLayout.sectionGap,
                  ],
                  SectionHeading(
                    'Popular presets (${filteredPresets.length})',
                  ),
                  if (filteredPresets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'No preset matches "$query". Tap Repo to search all $distroName packages.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    for (final app in filteredPresets) ...[
                      SectionCard(
                        children: [
                          AppActionRow(
                            icon: app.icon,
                            iconColor: scheme.primary,
                            title: app.name,
                            subtitle: '${app.category} · ${app.description}',
                            trailing: FilledButton.tonal(
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                Navigator.pop(context);
                                widget.controller.installAppPreset(app);
                                widget.onOpenConsole();
                              },
                              child: const Text('Install'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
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
