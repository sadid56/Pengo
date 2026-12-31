import 'package:material_ui/material_ui.dart';

import 'package:pengo/design_system/design.dart';

import 'package:pengo/core/models/distro_profile.dart';
import 'package:pengo/core/models/system_stats.dart';
import 'package:pengo/features/workspace/widgets/distro_logo.dart';
import 'package:pengo/features/resources/widgets/resource_card.dart';

class InstalledDistrosCard extends StatelessWidget {
  const InstalledDistrosCard({
    super.key,
    required this.stats,
    required this.onRemove,
    required this.removingDistroId,
    this.removeDisabled = false,
    this.onSelect,
  });

  final SystemStats stats;
  final ValueChanged<String> onRemove;
  final String? removingDistroId;
  final bool removeDisabled;
  final ValueChanged<String>? onSelect;

  @override
  Widget build(BuildContext context) {
    final installed = stats.storage.installed;
    final canRemove = removingDistroId == null && !removeDisabled;
    return ResourceCard(
      icon: Icons.desktop_windows_rounded,
      title: 'Desktops',
      subtitle: installed.isEmpty
          ? 'No desktops installed'
          : (removeDisabled
              ? '${installed.length} installed · Removal disabled while installing'
              : '${installed.length} installed'),
      child: Column(
        children: [
          if (installed.isEmpty)
            const Text('Choose a desktop in Workspace to install it.'),
          for (final id in installed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: onSelect != null ? () => onSelect!(id) : null,
              leading:
                  DistroLogo(distroId: DistroProfile.byId(id).id, size: 36),
              title: Text(
                desktopDisplayName(id),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              trailing: removingDistroId == id
                  ? const ExpressiveLoadingIndicator(size: 20)
                  : IconButton.filledTonal(
                      tooltip: removeDisabled
                          ? 'Wait for installation to finish'
                          : 'Remove ${desktopDisplayName(id)}',
                      icon: const Icon(Icons.delete_outline_rounded, size: 19),
                      visualDensity: VisualDensity.compact,
                      onPressed: canRemove ? () => onRemove(id) : null,
                    ),
            ),
        ],
      ),
    );
  }
}
