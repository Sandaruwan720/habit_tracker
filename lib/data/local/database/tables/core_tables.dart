import 'package:drift/drift.dart';

/// Account-scoped local profile cache mirroring `public.profiles`.
class LocalProfiles extends Table {
  @override
  String get tableName => 'local_profiles';

  TextColumn get id => text()();
  TextColumn get displayName => text()();
  TextColumn get avatarPath => text().nullable()();
  TextColumn get timezone => text().withDefault(const Constant('UTC'))();
  TextColumn get locale => text().withDefault(const Constant('en'))();
  IntColumn get weekStartsOn => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Account-scoped preferences mirroring `public.user_preferences`.
@TableIndex(name: 'idx_user_preferences_user_id', columns: {#userId})
class UserPreferencesTable extends Table {
  @override
  String get tableName => 'user_preferences';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get theme => text().withDefault(const Constant('system'))();
  TextColumn get dateFormat => text().withDefault(const Constant('MMM d, y'))();
  TextColumn get timeFormat => text().withDefault(const Constant('12h'))();
  BoolColumn get notificationsEnabled =>
      boolean().withDefault(const Constant(true))();
  TextColumn get quietHoursJson => text().nullable()();
  TextColumn get dailyReviewTime => text().nullable()();
  BoolColumn get gamificationEnabled =>
      boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId},
  ];
}

/// Habit categories owned by a specific user.
@TableIndex(name: 'idx_categories_user_updated', columns: {#userId, #updatedAt})
@TableIndex(name: 'idx_categories_user_deleted', columns: {#userId, #deletedAt})
class Categories extends Table {
  @override
  String get tableName => 'categories';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get icon => text()();
  IntColumn get color => integer()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Routine groups (Morning, Afternoon, Evening, or custom) owned by a user.
@TableIndex(name: 'idx_routines_user_updated', columns: {#userId, #updatedAt})
@TableIndex(name: 'idx_routines_user_deleted', columns: {#userId, #deletedAt})
class Routines extends Table {
  @override
  String get tableName => 'routines';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get timeOfDay => text().withDefault(const Constant('anytime'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
