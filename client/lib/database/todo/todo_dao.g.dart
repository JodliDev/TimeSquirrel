// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'todo_dao.dart';

// ignore_for_file: type=lint
mixin _$ToDoDaoMixin on DatabaseAccessor<AppDatabase> {
  $ToDosTable get toDos => attachedDatabase.toDos;
  ToDoDaoManager get managers => ToDoDaoManager(this);
}

class ToDoDaoManager {
  final _$ToDoDaoMixin _db;
  ToDoDaoManager(this._db);
  $$ToDosTableTableManager get toDos =>
      $$ToDosTableTableManager(_db.attachedDatabase, _db.toDos);
}
