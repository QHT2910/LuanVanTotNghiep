import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/presentation/practice_page.dart';
import 'src/presentation/offline_app.dart';
import 'src/presentation/network_stage2_page.dart';
import 'src/presentation/figma_hub.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  if (const bool.fromEnvironment('LOCAL_MATCH')) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  runApp(
    const bool.fromEnvironment('NETWORK_STAGE2')
        ? const MaterialApp(home: NetworkStage2Page())
        : const bool.fromEnvironment('LOCAL_MATCH')
        ? const MaterialApp(debugShowCheckedModeBanner: false, home: FigmaHub())
        : OfflineApp(practiceBuilder: (_) => const PracticePage()),
  );
}
