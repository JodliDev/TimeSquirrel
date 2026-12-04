import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/services/sync_service.dart';

Future<String> testDeviceName() async => 'Test device';

/// Shows [screen] with [db] and [syncService]
Future<void> pumpScreen(
  WidgetTester tester,
  AppDatabase db,
  SyncService syncService,
  Widget screen, {
  bool premium = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => db),
        syncServiceProvider.overrideWith((ref) => syncService),
        // Premium features would not react to user input otherwise
        if (premium) proProvider.overrideWith((ref) => Stream.value(ProState.pro)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Lets a dialog open or close while a progress indicator (which prevents pumpAndSettle) is shown
Future<void> pumpDialog(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// [testWidgets] that unmounts the screen at the end, so that the stream queries of drift are closed before the
/// pending timers are checked
void testScreen(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
