import 'package:drift/drift.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/tables/core_tables.dart';

part 'organization_dao.g.dart';

@DriftAccessor(tables: [Categories, Routines])
class OrganizationDao extends DatabaseAccessor<AppDatabase>
    with _$OrganizationDaoMixin {
  OrganizationDao(super.db);

  Stream<List<Category>> watchActiveCategories(String userId) {
    return (select(categories)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .watch();
  }

  Future<Category?> getCategory(String userId, String categoryId) {
    return (select(categories)
          ..where((t) => t.userId.equals(userId) & t.id.equals(categoryId)))
        .getSingleOrNull();
  }

  Future<void> upsertCategory(CategoriesCompanion companion) async {
    await into(categories).insertOnConflictUpdate(companion);
  }

  Stream<List<Routine>> watchActiveRoutines(String userId) {
    return (select(routines)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .watch();
  }

  Future<Routine?> getRoutine(String userId, String routineId) {
    return (select(routines)
          ..where((t) => t.userId.equals(userId) & t.id.equals(routineId)))
        .getSingleOrNull();
  }

  Future<void> upsertRoutine(RoutinesCompanion companion) async {
    await into(routines).insertOnConflictUpdate(companion);
  }
}
