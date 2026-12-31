import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pengo/design_system/theme.dart';
import 'package:pengo/core/services/linux_bridge.dart';
import 'package:pengo/core/state/linux_controller.dart';
import 'package:pengo/features/workspace/install_setup_screen.dart';
import 'package:pengo/features/workspace/widgets/apps_installer_sheet.dart';
import 'package:pengo/features/settings/settings_screen.dart';
import 'package:pengo/features/console/running_terminals_sheet.dart';
import 'package:pengo/features/workspace/widgets/de_picker_sheet.dart';
import 'package:pengo/features/settings/widgets/performance_picker_sheet.dart';
import 'package:pengo/features/workspace/widgets/downloads_sheet.dart';
import 'package:pengo/features/settings/widgets/sudo_password_dialog.dart';

class _Bridge extends LinuxBridge {
  @override
  Future<void> setLinuxAccount(
      {required String distroId,
      required String username,
      String? password}) async {
    throw PlatformException(code: 'failed', message: 'Cannot save');
  }

  @override
  Future<void> cancelInstall(String distroId) async {
    throw PlatformException(code: 'failed', message: 'Cannot cancel');
  }

  @override
  Future<List<Map<String, String>>> searchPackages(
      {required String distroId, required String query}) async {
    await Future.delayed(
        Duration(milliseconds: query.startsWith('old') ? 900 : 20));
    return [
      {'name': query.isEmpty ? 'default' : query, 'description': 'Result'}
    ];
  }
}

DownloadJob _job() => DownloadJob(
    containerId: 'debian-openbox',
    distroId: 'debian',
    distroName: 'Debian',
    deLabel: 'Openbox',
    rootfsUrl: '',
    status: DownloadJobStatus.active);
void main() {
  test('Cancellation failure preserves the job', () {
    final c = LinuxController(_Bridge())..downloadQueue.add(_job());
    return c.cancelInstall().then((ok) {
      expect(ok, isFalse);
      expect(c.errorMessage, 'Cannot cancel');
      expect(c.hasActiveDownloads, isTrue);
      c.dispose();
    });
  });
  testWidgets('Settings filters sections and clears search', (t) async {
    final c = LinuxController(_Bridge());
    await t.pumpWidget(MaterialApp(
        theme: AppTheme.light(), home: SettingsScreen(controller: c)));
    await t.tap(find.byTooltip('Search settings'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'pulseaudio');
    await t.pumpAndSettle();
    expect(find.text('PulseAudio bridge'), findsOneWidget);
    expect(find.text('Appearance'), findsNothing);
    await t.tap(find.byTooltip('Close search'));
    await t.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
  });
  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    for (final sheet in [
      'setup',
      'apps',
      'desktop',
      'performance',
      'downloads',
      'terminals',
      'password'
    ]) {
      testWidgets('$sheet at $width scale $scale', (t) async {
        t.view.physicalSize = Size(width, 568);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final c = LinuxController(_Bridge());
        bool? success;
        await t.pumpWidget(MaterialApp(
            theme: AppTheme.light(),
            builder: (ctx, w) => MediaQuery(
                data: MediaQuery.of(ctx)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: w!),
            home: Scaffold(
                body: Builder(
                    builder: (ctx) => TextButton(
                        onPressed: () async {
                          switch (sheet) {
                            case 'apps':
                              await showAppsInstallerSheet(ctx, c,
                                  onOpenConsole: () {});
                            case 'setup':
                              success = await openInstallSetupPage(ctx, c);
                            case 'desktop':
                              await showDesktopEnvironmentPicker(ctx,
                                  distro: c.activeProfile,
                                  current: c.displayConfig.desktopEnvironment,
                                  installed: Future.value([]));
                            case 'performance':
                              await showPerformanceProfilePicker(ctx,
                                  current: c.displayConfig.profile);
                            case 'downloads':
                              c.downloadQueue.add(_job()..progress = .3);
                              await showDownloadsSheet(ctx, c);
                            case 'terminals':
                              await showRunningTerminalsSheet(ctx, c,
                                  onSelectContainer: (_) async {});
                            case 'password':
                              await showSudoPasswordDialog(ctx, c);
                          }
                        },
                        child: const Text('Go'))))));
        await t.tap(find.text('Go'));
        await t.pumpAndSettle();
        if (sheet == 'setup') {
          await t.ensureVisible(find.text('Continue'));
          await t.pumpAndSettle();
          await t.tap(find.text('Continue'));
          await t.pumpAndSettle();
          expect(success, isNull);
          expect(find.text('Cannot save'), findsOneWidget);
        } else if (sheet == 'apps') {
          final field = find.byType(TextField).first;
          for (final q in ['old$width', 'new$width']) {
            await t.enterText(field, q);
            await t.pump(const Duration(milliseconds: 350));
            await t.pump(const Duration(milliseconds: 40));
          }
          await t.pump(const Duration(seconds: 1));
          await t.pumpAndSettle();
          await t.scrollUntilVisible(find.text('Install'), 150,
              scrollable: find.byType(Scrollable).first);
          expect(
              find.byWidgetPredicate((w) => w is Text && w.data == 'new$width'),
              findsOneWidget);
          expect(find.text('old$width'), findsNothing);
          t.view.viewInsets = const FakeViewPadding(bottom: 280);
          await t.pumpAndSettle();
        }
        await t.pumpWidget(const SizedBox());
        c.dispose();
      });
    }
  }
}
