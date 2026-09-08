import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';

final allProjectsProvider = StreamProvider<List<Project>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.watchAllProjects();
});

class ProjectsNotifier {
  final AppDatabase db;

  ProjectsNotifier(this.db);

  Future<int> addProject({
    required String name,
    required Color color,
  }) async {
    return db.insertProject(
      ProjectsCompanion.insert(
        name: name,
        color: color,
      ),
    );
  }

  Future<bool> updateProject(Project project) async {
    return db.updateProject(project);
  }

  Future<int> deleteProject(int id) async {
    return db.deleteProject(id);
  }
}

final projectsNotifierProvider = Provider<ProjectsNotifier>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return ProjectsNotifier(db);
});
