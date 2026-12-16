/// SodaPulse iOS — app entry point.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app_state.dart';
import 'core/theme.dart';
import 'services/native_bridge.dart';
import 'services/storage_service.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await NativeBridge.instance.init();
  await StorageService.instance.restoreSettings();

  final state = AppState.instance;
  await state.bootstrap();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: SodaTheme.surface,
    ),
  );

  runApp(const SodaPulseApp());
}

class SodaPulseApp extends StatelessWidget {
  const SodaPulseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SodaPulse',
      debugShowCheckedModeBanner: false,
      theme: SodaTheme.dark(),
      home: const HomeShell(),
    );
  }
}
