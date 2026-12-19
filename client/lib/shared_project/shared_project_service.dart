import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../database/database.dart';
import '../services/server_client.dart';
import '../services/sync_service.dart' show maxUploadEntries;
import '../services/web_service.dart';
import 'project_share.dart';

/// The project of a share link and the permissions of the link
class SharedProject {
  final Project project;
  final SharePermissions permissions;

  const SharedProject({required this.project, required this.permissions});
}

/// Loads the project and tasks of the share link [token] into [db] (an in-memory database, see shared_project_app.dart)
/// and uploads every change of the tasks right away. There is no live sync: changes of others are only received by [load].
///
/// Changes are made with the normal [TaskDao] (which marks them with needsUpload and stores deletions), and the
/// payloads are read and written like the sync does (see [SyncableDao]), so the task widgets of the app work as they are.
class SharedProjectService {
  final AppDatabase db;
  final ServerClient server;

  /// Url of the server, e.g. `https://example.com`
  final String baseUrl;
  final String token;

  final _uploadErrors = StreamController<Object>.broadcast();
  StreamSubscription<void>? _changesSubscription;
  bool _isUploading = false;
  bool _uploadAgain = false;

  SharedProjectService({required this.db, required this.server, required this.baseUrl, required this.token});

  /// Errors of uploads ([ServerException]s, or others if the server could not be reached).
  /// Changes that could not be sent stay in [db] and are uploaded again with the next change or [upload].
  /// If the server refused a change (`errorNoEntryPermission`), nothing of the upload was saved and the project
  /// should be loaded again (see [load]), since the permissions of the link were probably changed.
  Stream<Object> get uploadErrors => _uploadErrors.stream;

  /// Replaces the content of [db] with the project and tasks of the link (discarding changes that were not uploaded)
  /// and starts uploading changes. Throws a [ServerException] if the link does not exist (anymore) or is expired.
  Future<SharedProject> load() async {
    final data = Map<String, dynamic>.from(await server.send(baseUrl, '/api/share/load', {'token': token}) as Map);
    final permissions = SharePermissions.fromJson(Map<String, dynamic>.from(data['permissions'] as Map));

    final project = await db.transaction(() async {
      // Deleting the projects deletes their tasks as well (see triggers.drift)
      await db.delete(db.projects).go();
      await db.delete(db.tasks).go();
      await db.deletionDao.deleteAllDeletions();
      final project = await db.projectDao.upsertServerJson(jsonDecode(data['project'] as String) as Map<String, dynamic>);
      for (final task in data['tasks'] as List<dynamic>) {
        final payload = (task as Map)['payload'] as String;
        try {
          await db.taskDao.upsertServerJson(jsonDecode(payload) as Map<String, dynamic>);
        } catch (e) {
          // Like the sync does
          debugPrint('JSON is malformed: \n$payload\n$e');
        }
      }
      return project;
    });

    _changesSubscription ??= db
        .tableUpdates(TableUpdateQuery.onAllTables([db.tasks, db.deletions]))
        .listen((_) => unawaited(upload()));
    return SharedProject(project: project, permissions: permissions);
  }

  /// Uploads all changed and deleted tasks. Changes that are made during an upload are uploaded right after it.
  Future<void> upload() async {
    if (_isUploading) {
      _uploadAgain = true;
      return;
    }
    _isUploading = true;
    try {
      do {
        _uploadAgain = false;
        if (!await _uploadPending()) break;
      } while (_uploadAgain);
    } finally {
      _isUploading = false;
    }
  }

  /// Uploads the pending changes in requests of up to [maxUploadEntries] changes (the limit of the server).
  /// Returns false if an upload failed.
  Future<bool> _uploadPending() async {
    while (true) {
      final tasks = (await db.taskDao.getEntriesToUpload()).take(maxUploadEntries).toList();
      final deletions = (await db.deletionDao.getAllDeletions())
          .where((deletion) => deletion.table == tasksTable)
          .take(maxUploadEntries - tasks.length)
          .toList();
      if (tasks.isEmpty && deletions.isEmpty) return true;

      try {
        await server.send(baseUrl, '/api/share/change', {
          'token': token,
          'updates': [for (final task in tasks) await db.taskDao.toServerJson(task)],
          'deletions': [for (final deletion in deletions) deletion.toJson()],
        });
      } catch (e) {
        _uploadErrors.add(e);
        return false;
      }
      // Like the sync does: entries that were changed again since they were sent are uploaded again
      for (final task in tasks) {
        await db.taskDao.markUploaded(task);
      }
      await db.deletionDao.deleteDeletionsByIds([for (final deletion in deletions) deletion.id]);
    }
  }

  Future<void> dispose() async {
    await _changesSubscription?.cancel();
    await _uploadErrors.close();
  }
}
