import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';

void main() {
  group('resolveLayoutSizeClass', () {
    test('maps compact, medium, and expanded widths cleanly', () {
      expect(resolveLayoutSizeClass(360), LayoutSizeClass.compact);
      expect(resolveLayoutSizeClass(599), LayoutSizeClass.compact);
      expect(resolveLayoutSizeClass(600), LayoutSizeClass.medium);
      expect(resolveLayoutSizeClass(1023), LayoutSizeClass.medium);
      expect(resolveLayoutSizeClass(1024), LayoutSizeClass.expanded);
      expect(resolveLayoutSizeClass(1440), LayoutSizeClass.expanded);
    });
  });

  group('PlatformCapabilities', () {
    test('returns non-empty platform metadata and sync note', () {
      final capabilities = PlatformCapabilities.detect();
      expect(capabilities.platformName, isNotEmpty);
      expect(capabilities.backgroundSyncNote, isNotEmpty);
    });
  });

  group('AppFailure hierarchy', () {
    test('formats non-sensitive diagnostics clearly', () {
      const failure = SyncFailure(
        userMessage: 'Saved locally; sync will retry automatically.',
        debugCode: 'SYNC_TIMEOUT',
      );
      expect(failure.userMessage, contains('Saved locally'));
      expect(failure.toString(), contains('SYNC_TIMEOUT'));
    });
  });
}
