import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../database/todo/todo_dao.dart';
import '../database/todo/todo_link_dao.dart';

/// Tables [ToDo] entries can be connected to
enum ToDoOwnerType { recording, timeblock }

typedef ToDoOwner = ({ToDoOwnerType type, int id});

ToDoLinkDao getToDoLinkDao(AppDatabase db, ToDoOwnerType type) {
  return switch (type) {
    ToDoOwnerType.recording => db.recordingToDoDao,
    ToDoOwnerType.timeblock => db.timeblockToDoDao,
  };
}

final toDosForOwnerProvider = StreamProvider.family<List<ToDo>, ToDoOwner>((ref, owner) {
  final db = ref.watch(AppDatabase.provider);
  return getToDoLinkDao(db, owner.type).watchToDosForOwner(owner.id);
});

ToDoDao getToDoDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.toDoDao;
}

ToDoLinkDao getToDoLinkDb(WidgetRef ref, ToDoOwnerType type) {
  final db = ref.read(AppDatabase.provider);
  return getToDoLinkDao(db, type);
}
