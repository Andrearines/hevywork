import 'package:drift/drift.dart';

class UserConsents extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get localUserId => text()();

  TextColumn get consentKey => text().withLength(min: 1, max: 10)();

  IntColumn get granted => integer().withDefault(const Constant(0)).customConstraint(
        'NOT NULL CHECK(granted IN (0, 1))',
      )();

  IntColumn get grantedAt => integer().nullable()();

  IntColumn get revokedAt => integer().nullable()();

  TextColumn get version => text().withLength(min: 1, max: 50).customConstraint(
        "NOT NULL CHECK(length(trim(version)) > 0)",
      )();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {localUserId, consentKey},
      ];
}