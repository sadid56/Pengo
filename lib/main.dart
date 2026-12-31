import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:pengo/app/app.dart';
import 'package:pengo/core/services/linux_bridge.dart';
import 'package:pengo/core/state/linux_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final controller = LinuxController(LinuxBridge());
  await controller.initialize();

  runApp(LinuxMobileApp(controller: controller));
}
