import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:material_ui/material_ui.dart';

/// Unmounts the widget tree so Riverpod disposes active Drift stream queries,
/// pumps the pending zero-duration Drift cleanup timer inside `FakeAsync`,
/// and closes [db] cleanly before `testWidgets` finishes.
Future<void> cleanupWidgetTestDb(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 50));
  await db.close();
  await tester.pump(Duration.zero);
}
