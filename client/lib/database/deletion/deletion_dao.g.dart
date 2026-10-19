// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'deletion_dao.dart';

// ignore_for_file: type=lint
mixin _$DeletionDaoMixin on DatabaseAccessor<AppDatabase> {
  $DeletionsTable get deletions => attachedDatabase.deletions;
  DeletionDaoManager get managers => DeletionDaoManager(this);
}

class DeletionDaoManager {
  final _$DeletionDaoMixin _db;
  DeletionDaoManager(this._db);
  $$DeletionsTableTableManager get deletions =>
      $$DeletionsTableTableManager(_db.attachedDatabase, _db.deletions);
}
