import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/screens/server_sync_screen.dart';
import 'package:time_squirrel_client/screens/shop_screen.dart';
import 'package:time_squirrel_client/widgets/welcome_dialog.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = createTestDatabase();
  });

  Future<void> startApp(WidgetTester tester) =>
      pumpApp(tester, db: db, syncService: createTestSyncService(db), showWelcomeDialog: true);

  Future<void> tapNext(WidgetTester tester) async {
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
  }

  testScreen('is shown once on a fresh installation', (tester) async {
    await startApp(tester);

    expect(find.byType(WelcomeDialog), findsOneWidget);
    expect(find.text('Welcome to TimeSquirrel'), findsOneWidget);
    expect(await db.settingsDao.loadBool(SettingsKey.welcomeShown), isTrue);
    // The trial starts now, not before the welcome dialog creates the first project
    expect(await db.settingsDao.loadEncryptedInt(SettingsKey.existsSince), isNot(0));

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeDialog), findsNothing);
    expect(await db.projectDao.getAllProjects(), isEmpty);

    // Not again after a restart
    await tester.pumpWidget(const SizedBox());
    await startApp(tester);
    expect(find.byType(WelcomeDialog), findsNothing);
  });

  testScreen('is not shown if there are entries already', (tester) async {
    await db.projectDao.addProject(name: 'Existing', color: Colors.blue);
    await startApp(tester);

    expect(find.byType(WelcomeDialog), findsNothing);
    expect(await db.settingsDao.loadBool(SettingsKey.welcomeShown), isTrue);
  });

  testScreen('creates the first project and preselects it', (tester) async {
    await startApp(tester);

    await tapNext(tester);
    await tester.tap(find.text("I'm new to TimeSquirrel"));
    await tester.pumpAndSettle();
    expect(find.text('Create your first project'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Work');
    await tapNext(tester);
    await tapNext(tester);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeDialog), findsNothing);
    final projects = await db.projectDao.getAllProjects();
    expect(projects.map((project) => project.name), ['Work']);
    expect(await db.settingsDao.loadString(SettingsKey.lastRecordingProject), projects.single.syncIdHash);
  });

  testScreen('opens the sync settings for users of another device without creating a project', (tester) async {
    await startApp(tester);

    await tapNext(tester);
    await tester.tap(find.text('I already use it on another device'));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeDialog), findsNothing);
    expect(find.byType(ServerSyncScreen), findsOneWidget);
    expect(await db.projectDao.getAllProjects(), isEmpty);
  });

  testScreen('opens the shop', (tester) async {
    await startApp(tester);

    for (var i = 0; i < 4; i++) {
      await tapNext(tester);
    }
    await tester.tap(find.text('Support TimeSquirrel'));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeDialog), findsNothing);
    expect(find.byType(ShopScreen), findsOneWidget);
  });
}
