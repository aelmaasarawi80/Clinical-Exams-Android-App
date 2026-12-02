import 'package:flutter/material.dart';

import 'data/app_settings.dart';
import 'state/app_controller.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/login_screen.dart';
import 'ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load();
  final controller = AppController(settings: settings);
  await controller.initialize();
  runApp(MsaEndoRubricApp(controller: controller));
}

class MsaEndoRubricApp extends StatelessWidget {
  final AppController controller;

  const MsaEndoRubricApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'MSA Endodontics Rubric',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          builder: (context, child) {
            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: controller.isLoading
              ? const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                )
              : (controller.currentStaff == null
                  ? LoginScreen(controller: controller)
                  : HomeShell(controller: controller)),
        );
      },
    );
  }
}
