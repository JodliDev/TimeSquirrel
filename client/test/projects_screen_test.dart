import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/screens/projects_screen.dart';
import 'package:time_squirrel_client/widgets/project_dialog.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = createTestDatabase();
  });

  testScreen('ProjectsScreen renders empty state and allows adding a project', (tester) async {
    await pumpScreen(tester, const ProjectsScreen(), db: db);

    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('No projects yet'), findsOneWidget);

    await tester.tap(find.text('Add Project'));
    await tester.pumpAndSettle();
    expect(find.byType(ProjectDialog), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Project Name'), 'Work Tasks');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.text('Work Tasks'), findsOneWidget);
    final projects = await db.projectDao.getAllProjects();
    expect(projects.map((project) => project.name), ['Work Tasks']);
  });

  testScreen('Can edit and delete a project from ProjectsScreen', (tester) async {
    await addTestProject(db, name: 'Personal Projects', color: const Color(0xFF2196F3));
    await pumpScreen(tester, const ProjectsScreen(), db: db);
    expect(find.text('Personal Projects'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Edit Project'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Project Name'), 'Personal & Home');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Personal & Home'), findsOneWidget);
    expect((await db.projectDao.getAllProjects()).single.name, 'Personal & Home');

    // Delete it, which has to be confirmed
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();

    expect(find.text('No projects yet'), findsOneWidget);
    expect(await db.projectDao.getAllProjects(), isEmpty);
  });
}
