import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/app/router/app_router.dart';
import 'package:habitflow/core/theme/app_theme.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/data/sync/sync_scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Root Material 3 application wired to Riverpod state and GoRouter navigation.
class HabitFlowApp extends ConsumerWidget {
  const HabitFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeControllerProvider);
    final router = ref.watch(appRouterProvider);
    ref.watch(syncControllerProvider);

    return MaterialApp.router(
      title: 'HabitFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
