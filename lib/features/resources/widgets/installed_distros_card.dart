import 'package:material_ui/material_ui.dart';

import 'package:linux_mobile/core/models/distro_profile.dart';
import 'package:linux_mobile/core/models/system_stats.dart';
import 'package:linux_mobile/features/workspace/widgets/distro_logo.dart';
import 'package:linux_mobile/features/resources/widgets/resource_card.dart';

class InstalledDistrosCard extends StatelessWidget {
  const InstalledDistrosCard({
    super.key,
    required this.stats,
    required this.onRemove,
    required this.removingDistroId,
  });

  final SystemStats stats;
  final ValueChanged<String> onRemove;
  final String? removingDistroId;

  @override
  Widget build(BuildContext context) {
    final installed = stats.storage.installed;
    return ResourceCard(
      icon: Icons.desktop_windows_rounded,
      title: 'Desktops',
      subtitle: installed.isEmpty
          ? 'No desktops installed'
          : '${installed.length} installed',
      child: Column(
        children: [
          if (installed.isEmpty)
            const Text('Choose a desktop in Workspace to install it.'),
          for (final id in installed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading:
                  DistroLogo(distroId: DistroProfile.byId(id).id, size: 36),
              title: Text(
                desktopDisplayName(id),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              trailing: removingDistroId == id
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : IconButton(
                      tooltip: 'Remove ${desktopDisplayName(id)}',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed:
                          removingDistroId == null ? () => onRemove(id) : null,
                    ),
            ),
        ],
      ),
    );
  }
}
