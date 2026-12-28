import 'package:flutter/foundation.dart';

/// Size-class buckets used by responsive layouts.
enum LayoutSizeClass { compact, medium, expanded }

/// Resolves [LayoutSizeClass] from an available viewport width.
LayoutSizeClass resolveLayoutSizeClass(double width) {
  if (width >= 1024) {
    return LayoutSizeClass.expanded;
  }
  if (width >= 600) {
    return LayoutSizeClass.medium;
  }
  return LayoutSizeClass.compact;
}

/// Describes platform capabilities cleanly without scattering OS checks across UI.
@immutable
class PlatformCapabilities {
  const PlatformCapabilities({
    required this.platformName,
    required this.isDesktop,
    required this.isMobile,
    required this.supportsWorkmanagerBackgroundSync,
    required this.backgroundSyncNote,
  });

  factory PlatformCapabilities.detect() {
    if (kIsWeb) {
      final mobileBrowser =
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS;
      return PlatformCapabilities(
        platformName: 'Web Browser',
        isDesktop: !mobileBrowser,
        isMobile: mobileBrowser,
        supportsWorkmanagerBackgroundSync: false,
        backgroundSyncNote: 'Foreground and connectivity-triggered sync while browser tab is open.',
      );
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return const PlatformCapabilities(
          platformName: 'Android',
          isDesktop: false,
          isMobile: true,
          supportsWorkmanagerBackgroundSync: true,
          backgroundSyncNote: 'Best-effort background sync via WorkManager; immediate sync on launch/resume.',
        );
      case TargetPlatform.iOS:
        return const PlatformCapabilities(
          platformName: 'iOS',
          isDesktop: false,
          isMobile: true,
          supportsWorkmanagerBackgroundSync: true,
          backgroundSyncNote: 'OS-throttled background refresh; immediate sync on app launch and foreground resume.',
        );
      case TargetPlatform.windows:
        return const PlatformCapabilities(
          platformName: 'Windows Desktop',
          isDesktop: true,
          isMobile: false,
          supportsWorkmanagerBackgroundSync: false,
          backgroundSyncNote: 'Foreground, launch, resume, and connectivity-triggered sync while running.',
        );
      case TargetPlatform.macOS:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        return PlatformCapabilities(
          platformName: defaultTargetPlatform.name,
          isDesktop: true,
          isMobile: false,
          supportsWorkmanagerBackgroundSync: false,
          backgroundSyncNote:
              'Foreground and connectivity-triggered sync while running.',
        );
    }
  }

  final String platformName;
  final bool isDesktop;
  final bool isMobile;
  final bool supportsWorkmanagerBackgroundSync;
  final String backgroundSyncNote;
}
