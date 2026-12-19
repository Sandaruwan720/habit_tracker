import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:habitflow/features/profile/presentation/widgets/user_avatar.dart';
import 'package:material_ui/material_ui.dart';

/// Responsive application shell adapting between Mobile Bottom Bar + Drawer,
/// Tablet Navigation Rail, and Windows/Desktop collapsible sidebar.
class AdaptiveAppShell extends ConsumerWidget {
  const AdaptiveAppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _selectBranch(BuildContext context, int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentDestination = appDestinations[navigationShell.currentIndex];
    final themeMode = ref.watch(themeModeControllerProvider);
    final syncStatus = ref.watch(foundationSyncStatusProvider);
    final validation = ref.watch(environmentValidationProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final sizeClass = resolveLayoutSizeClass(constraints.maxWidth);

        if (sizeClass == LayoutSizeClass.expanded) {
          return _DesktopShell(
            navigationShell: navigationShell,
            currentDestination: currentDestination,
            themeMode: themeMode,
            syncLabel: syncStatus.label,
            isConfigured: validation.isConfigured,
            onSelectBranch: (i) => _selectBranch(context, i),
          );
        }

        if (sizeClass == LayoutSizeClass.medium) {
          return _TabletShell(
            navigationShell: navigationShell,
            currentDestination: currentDestination,
            themeMode: themeMode,
            syncLabel: syncStatus.label,
            isConfigured: validation.isConfigured,
            onSelectBranch: (i) => _selectBranch(context, i),
          );
        }

        return _MobileShell(
          navigationShell: navigationShell,
          currentDestination: currentDestination,
          themeMode: themeMode,
          syncLabel: syncStatus.label,
          isConfigured: validation.isConfigured,
          onSelectBranch: (i) => _selectBranch(context, i),
        );
      },
    );
  }
}

class _DesktopShell extends ConsumerWidget {
  const _DesktopShell({
    required this.navigationShell,
    required this.currentDestination,
    required this.themeMode,
    required this.syncLabel,
    required this.isConfigured,
    required this.onSelectBranch,
  });

  final StatefulNavigationShell navigationShell;
  final AppDestination currentDestination;
  final ThemeMode themeMode;
  final String syncLabel;
  final bool isConfigured;
  final ValueChanged<int> onSelectBranch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collapsed = ref.watch(sidebarCollapsedProvider);
    final colors = context.flowColors;
    final reducedMotion = context.prefersReducedMotion;
    final sidebarWidth = collapsed ? 76.0 : 256.0;

    return Scaffold(
      body: Row(
        children: [
          AnimatedContainer(
            duration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: sidebarWidth,
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(right: BorderSide(color: colors.borderSubtle)),
            ),
            child: LayoutBuilder(
              builder: (context, sidebarConstraints) {
                final effectiveCollapsed =
                    collapsed || sidebarConstraints.maxWidth < 180;
                return Column(
                  children: [
                    SizedBox(
                      height: 64,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                        child: Row(
                          mainAxisAlignment: effectiveCollapsed
                              ? MainAxisAlignment.center
                              : MainAxisAlignment.start,
                          children: [
                            if (effectiveCollapsed)
                              const _BrandMark(compact: true)
                            else ...[
                              const Expanded(child: _BrandMark(compact: false)),
                              IconButton(
                                tooltip: 'Collapse sidebar',
                                onPressed: () => ref
                                    .read(sidebarCollapsedProvider.notifier)
                                    .toggle(),
                                icon: const Icon(Icons.menu_open_rounded),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (effectiveCollapsed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: IconButton(
                          tooltip: 'Expand sidebar',
                          onPressed: () => ref
                              .read(sidebarCollapsedProvider.notifier)
                              .toggle(),
                          icon: const Icon(Icons.menu_rounded),
                        ),
                      ),
                    Divider(color: colors.borderSubtle),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        itemCount: appDestinations.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.xxs),
                        itemBuilder: (context, index) {
                          final dest = appDestinations[index];
                          final selected =
                              navigationShell.currentIndex == index;
                          return _SidebarItem(
                            destination: dest,
                            selected: selected,
                            collapsed: effectiveCollapsed,
                            onTap: () => onSelectBranch(index),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Expanded(
            child: Column(
              children: [
                _TopHeaderBar(
                  title: currentDestination.label,
                  themeMode: themeMode,
                  syncLabel: syncLabel,
                  isConfigured: isConfigured,
                  onToggleTheme: () => ref
                      .read(themeModeControllerProvider.notifier)
                      .cycleThemeMode(),
                  onOpenProfile: () {
                    final isAuth = ref
                        .read(currentAuthStateProvider)
                        .isAuthenticated;
                    context.go(
                      isAuth ? AppRoutes.settingsProfile : AppRoutes.login,
                    );
                  },
                ),
                Expanded(child: navigationShell),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabletShell extends ConsumerWidget {
  const _TabletShell({
    required this.navigationShell,
    required this.currentDestination,
    required this.themeMode,
    required this.syncLabel,
    required this.isConfigured,
    required this.onSelectBranch,
  });

  final StatefulNavigationShell navigationShell;
  final AppDestination currentDestination;
  final ThemeMode themeMode;
  final String syncLabel;
  final bool isConfigured;
  final ValueChanged<int> onSelectBranch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.flowColors;

    return Scaffold(
      body: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(right: BorderSide(color: colors.borderSubtle)),
            ),
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: MediaQuery.sizeOf(context).height,
                ),
                child: IntrinsicHeight(
                  child: NavigationRail(
                    selectedIndex: navigationShell.currentIndex,
                    onDestinationSelected: onSelectBranch,
                    labelType: NavigationRailLabelType.all,
                    leading: const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                      child: _BrandMark(compact: true),
                    ),
                    destinations: [
                      for (final dest in appDestinations)
                        NavigationRailDestination(
                          icon: Icon(dest.icon),
                          selectedIcon: Icon(dest.selectedIcon),
                          label: Text(dest.label),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                _TopHeaderBar(
                  title: currentDestination.label,
                  themeMode: themeMode,
                  syncLabel: syncLabel,
                  isConfigured: isConfigured,
                  onToggleTheme: () => ref
                      .read(themeModeControllerProvider.notifier)
                      .cycleThemeMode(),
                  onOpenProfile: () {
                    final isAuth = ref
                        .read(currentAuthStateProvider)
                        .isAuthenticated;
                    context.go(
                      isAuth ? AppRoutes.settingsProfile : AppRoutes.login,
                    );
                  },
                ),
                Expanded(child: navigationShell),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileShell extends ConsumerWidget {
  const _MobileShell({
    required this.navigationShell,
    required this.currentDestination,
    required this.themeMode,
    required this.syncLabel,
    required this.isConfigured,
    required this.onSelectBranch,
  });

  final StatefulNavigationShell navigationShell;
  final AppDestination currentDestination;
  final ThemeMode themeMode;
  final String syncLabel;
  final bool isConfigured;
  final ValueChanged<int> onSelectBranch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final primaryTabs = appDestinations
        .where((d) => d.isPrimaryMobileTab)
        .toList(growable: false);
    final secondaryTabs = appDestinations
        .where((d) => !d.isPrimaryMobileTab)
        .toList(growable: false);

    final primaryPosition = primaryTabs.indexWhere(
      (d) => d.branchIndex == navigationShell.currentIndex,
    );
    final selectedBottomIndex = primaryPosition >= 0 ? primaryPosition : 4;

    return Scaffold(
      appBar: AppBar(
        title: Text(currentDestination.label),
        actions: [
          IconButton(
            tooltip: _themeTooltip(themeMode),
            onPressed: () =>
                ref.read(themeModeControllerProvider.notifier).cycleThemeMode(),
            icon: Icon(_themeIcon(themeMode)),
          ),
          _HeaderAvatarButton(
            onPressed: () {
              final isAuth = ref.read(currentAuthStateProvider).isAuthenticated;
              context.go(isAuth ? AppRoutes.settingsProfile : AppRoutes.login);
            },
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: _BrandMark(compact: false),
              ),
              const Divider(),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  children: [
                    for (final dest in appDestinations)
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.md),
                        ),
                        selected:
                            dest.branchIndex == navigationShell.currentIndex,
                        leading: Icon(
                          dest.branchIndex == navigationShell.currentIndex
                              ? dest.selectedIcon
                              : dest.icon,
                        ),
                        title: Text(dest.label),
                        onTap: () {
                          Navigator.of(context).pop();
                          onSelectBranch(dest.branchIndex);
                        },
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: StatusBadge(
                  label: syncLabel,
                  icon: isConfigured
                      ? Icons.cloud_done_outlined
                      : Icons.offline_pin_outlined,
                  tone: isConfigured ? StatusTone.brand : StatusTone.info,
                ),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(top: false, child: navigationShell),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedBottomIndex,
        onDestinationSelected: (index) {
          if (index < primaryTabs.length) {
            onSelectBranch(primaryTabs[index].branchIndex);
            return;
          }
          _showMoreSheet(context, secondaryTabs);
        },
        destinations: [
          for (final dest in primaryTabs)
            NavigationDestination(
              icon: Icon(dest.icon),
              selectedIcon: Icon(dest.selectedIcon),
              label: dest.label,
            ),
          const NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'More',
          ),
        ],
      ),
    );
  }

  Future<void> _showMoreSheet(
    BuildContext context,
    List<AppDestination> secondaryTabs,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  child: Text(
                    'More Sections',
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
                for (final dest in secondaryTabs)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                    ),
                    selected: dest.branchIndex == navigationShell.currentIndex,
                    leading: Icon(
                      dest.branchIndex == navigationShell.currentIndex
                          ? dest.selectedIcon
                          : dest.icon,
                    ),
                    title: Text(dest.label),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onSelectBranch(dest.branchIndex);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TopHeaderBar extends StatelessWidget {
  const _TopHeaderBar({
    required this.title,
    required this.themeMode,
    required this.syncLabel,
    required this.isConfigured,
    required this.onToggleTheme,
    required this.onOpenProfile,
  });

  final String title;
  final ThemeMode themeMode;
  final String syncLabel;
  final bool isConfigured;
  final VoidCallback onToggleTheme;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.borderSubtle)),
      ),
      child: Row(
        children: [
          Text(title, style: context.textTheme.titleLarge),
          const Spacer(),
          StatusBadge(
            label: syncLabel,
            icon: isConfigured
                ? Icons.verified_outlined
                : Icons.offline_pin_outlined,
            tone: isConfigured ? StatusTone.brand : StatusTone.info,
          ),
          const SizedBox(width: AppSpacing.sm),
          IconButton(
            tooltip: _themeTooltip(themeMode),
            onPressed: onToggleTheme,
            icon: Icon(_themeIcon(themeMode)),
          ),
          _HeaderAvatarButton(onPressed: onOpenProfile),
        ],
      ),
    );
  }
}

class _HeaderAvatarButton extends ConsumerWidget {
  const _HeaderAvatarButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(currentAuthStateProvider);
    final profileState = ref.watch(profileControllerProvider).asData?.value;
    final profile = profileState?.profile;

    if (!authState.isAuthenticated || profile == null) {
      return IconButton(
        tooltip: authState.isAuthenticated ? 'Profile & Account' : 'Sign In',
        onPressed: onPressed,
        icon: const Icon(Icons.account_circle_outlined),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: Tooltip(
        message: 'Profile (${profile.effectiveDisplayName})',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: UserAvatar(
              initials: profile.initials,
              imageUrl: profileState?.avatarUrl,
              radius: 16,
              semanticLabel: 'Open profile for ${profile.effectiveDisplayName}',
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.destination,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final AppDestination destination;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final bg = selected ? colors.brandAccentSoft : Colors.transparent;
    final fg = selected ? colors.brandAccent : colors.textSecondary;

    final item = Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: collapsed ? AppSpacing.sm : AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisAlignment: collapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Icon(
                selected ? destination.selectedIcon : destination.icon,
                color: fg,
                size: 20,
              ),
              if (!collapsed) ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    destination.label,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.labelLarge?.copyWith(color: fg),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (!collapsed) {
      return item;
    }
    return Tooltip(message: destination.label, child: item);
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: colors.brandAccent,
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          child: const Icon(
            Icons.track_changes_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
        if (!compact) ...[
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              'HabitFlow',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.titleLarge,
            ),
          ),
        ],
      ],
    );
  }
}

IconData _themeIcon(ThemeMode mode) => switch (mode) {
  ThemeMode.system => Icons.brightness_auto_outlined,
  ThemeMode.light => Icons.light_mode_outlined,
  ThemeMode.dark => Icons.dark_mode_outlined,
};

String _themeTooltip(ThemeMode mode) => switch (mode) {
  ThemeMode.system => 'Theme: System (tap to switch)',
  ThemeMode.light => 'Theme: Light (tap to switch)',
  ThemeMode.dark => 'Theme: Dark (tap to switch)',
};
