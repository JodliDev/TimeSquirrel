import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/screens/shop_screen.dart';
import 'package:time_squirrel_client/widgets/trial_ended_dialog.dart';

import 'helpers/screen_test_helpers.dart';

/// [proBoughtStatusProvider] with a fixed value
class _FakeProStatus extends ProStatusNotifier {
  final bool bought;

  _FakeProStatus(this.bought);

  @override
  Future<bool> build() async => bought;
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = createTestDatabase();
  });

  /// Starts the app with a trial that started [trialStart] and with Pro [bought] or not
  Future<void> startApp(WidgetTester tester, {required DateTime trialStart, bool bought = false}) async {
    await db.settingsDao.saveEncryptedInt(SettingsKey.existsSince, trialStart.millisecondsSinceEpoch);
    await pumpApp(tester, db: db, syncService: createTestSyncService(db), showTrialEndedDialog: true, overrides: [
      proBoughtStatusProvider.overrideWith(() => _FakeProStatus(bought)),
    ]);
  }

  DateTime endedTrialStart() => DateTime.now().subtract(Duration(milliseconds: demoPeriod + 1000));

  testScreen('is shown once when the app starts after the trial ended', (tester) async {
    await startApp(tester, trialStart: endedTrialStart());

    expect(find.byType(TrialEndedDialog), findsOneWidget);
    expect(find.text('Thanks for trying Pro!'), findsOneWidget);
    expect(await db.settingsDao.loadBool(SettingsKey.trialEndedDialogShown), isTrue);

    await tester.tap(find.text('Thank you!'));
    await tester.pumpAndSettle();
    expect(find.byType(TrialEndedDialog), findsNothing);

    // Not again after a restart
    await tester.pumpWidget(const SizedBox());
    await startApp(tester, trialStart: endedTrialStart());
    expect(find.byType(TrialEndedDialog), findsNothing);
  });

  testScreen('opens the shop', (tester) async {
    await startApp(tester, trialStart: endedTrialStart());

    await tester.tap(find.text('Support TimeSquirrel'));
    await tester.pumpAndSettle();

    expect(find.byType(TrialEndedDialog), findsNothing);
    expect(find.byType(ShopScreen), findsOneWidget);
  });

  testScreen('is not shown during the trial', (tester) async {
    await startApp(tester, trialStart: DateTime.now());

    expect(find.byType(TrialEndedDialog), findsNothing);
    expect(await db.settingsDao.loadBool(SettingsKey.trialEndedDialogShown), isNull);
  });

  testScreen('is not shown if Pro was bought', (tester) async {
    await startApp(tester, trialStart: endedTrialStart(), bought: true);

    expect(find.byType(TrialEndedDialog), findsNothing);
    expect(await db.settingsDao.loadBool(SettingsKey.trialEndedDialogShown), isNull);
  });
}
