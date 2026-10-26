import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/screens/projects_screen.dart';
import 'package:time_squirrel_client/widgets/project_dialog.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);
  });

  tearDown(() => database.close());

  Widget createTestWidget() {
    return ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => database),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProjectsScreen(),
      ),
    );
  }

  testWidgets('ProjectsScreen renders empty state and allows adding a project', (tester) async {
    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('No projects yet'), findsOneWidget);
    expect(find.text('Add Project'), findsOneWidget);

    // Tap Add Project FAB
    await tester.tap(find.text('Add Project'));
    await tester.pumpAndSettle();

    expect(find.byType(ProjectDialog), findsOneWidget);

    // Enter project name
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Project Name'),
      'Work Tasks',
    );
    await tester.pumpAndSettle();

    // Select color (e.g. green)
    await tester.tap(find.byType(CircleAvatar).at(2)); // index 2 is green
    await tester.pumpAndSettle();

    // Tap Add in dialog
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    // Verify project appears in list
    expect(find.text('Work Tasks'), findsOneWidget);
    final projects = await database.projectDao.getAllProjects();
    expect(projects.length, 1);
    expect(projects.first.name, 'Work Tasks');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Can edit and delete a project from ProjectsScreen', (tester) async {
    final id = await database.projectDao.insertProject(
      ProjectsCompanion.insert(
        name: 'Personal Projects',
        color: const Color(0xFF2196F3),
      ),
    );
    expect(id, isPositive);

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    expect(find.text('Personal Projects'), findsOneWidget);

    // Tap on the edit button of the project
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Edit Project'), findsOneWidget);

    // Change name
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Project Name'),
      'Personal & Home',
    );
    await tester.pumpAndSettle();

    // Save
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Personal & Home'), findsOneWidget);
    var projects = await database.projectDao.getAllProjects();
    expect(projects.first.name, 'Personal & Home');

    // Tap again to delete
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();

    expect(find.text('No projects yet'), findsOneWidget);
    projects = await database.projectDao.getAllProjects();
    expect(projects, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
