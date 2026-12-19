// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'organization_dao.dart';

// ignore_for_file: type=lint
mixin _$OrganizationDaoMixin on DatabaseAccessor<AppDatabase> {
  $CategoriesTable get categories => attachedDatabase.categories;
  $RoutinesTable get routines => attachedDatabase.routines;
  OrganizationDaoManager get managers => OrganizationDaoManager(this);
}

class OrganizationDaoManager {
  final _$OrganizationDaoMixin _db;
  OrganizationDaoManager(this._db);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db.attachedDatabase, _db.categories);
  $$RoutinesTableTableManager get routines =>
      $$RoutinesTableTableManager(_db.attachedDatabase, _db.routines);
}
