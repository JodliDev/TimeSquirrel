import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/widgets/sync_indicator.dart';

void main() {
  late StreamController<SyncStatus?> statusController;

  setUp(() {
    statusController = StreamController<SyncStatus?>();
  });

  // Not awaited: closing waits until a listener received the done event, which never happens without a listener
  tearDown(() => unawaited(statusController.close()));

  Future<void> pumpIndicator(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [syncStatusProvider.overrideWith((ref) => statusController.stream)],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SyncIndicator()),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> emit(WidgetTester tester, SyncStatus status) async {
    statusController.add(status);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('shows a spinner while syncing and a checkmark for three seconds after success', (tester) async {
    await pumpIndicator(tester);
    expect(find.text('Syncing…'), findsNothing);

    await emit(tester, const SyncStatus(SyncStatusType.syncing));
    expect(find.text('Syncing…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await emit(tester, const SyncStatus(SyncStatusType.success));
    expect(find.text('Synced'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pump(syncSuccessDisplayDuration - const Duration(milliseconds: 500));
    expect(find.text('Synced'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Synced'), findsNothing);
  });

  testWidgets('shows the error message for a minute after a failure', (tester) async {
    await pumpIndicator(tester);

    await emit(tester, const SyncStatus(SyncStatusType.syncing));
    await emit(tester, const SyncStatus(SyncStatusType.failed, 'Server unreachable'));
    expect(find.text('Server unreachable'), findsOneWidget);
    expect(find.byIcon(Icons.error), findsOneWidget);

    await tester.pump(const Duration(seconds: 59));
    expect(find.text('Server unreachable'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Server unreachable'), findsNothing);
  });

  testWidgets('a new sync replaces a shown error', (tester) async {
    await pumpIndicator(tester);

    await emit(tester, const SyncStatus(SyncStatusType.failed, 'Server unreachable'));
    await emit(tester, const SyncStatus(SyncStatusType.syncing));
    expect(find.text('Server unreachable'), findsNothing);
    expect(find.text('Syncing…'), findsOneWidget);

    // The timer of the error must not hide the running sync
    await tester.pump(syncErrorDisplayDuration);
    expect(find.text('Syncing…'), findsOneWidget);
  });

  testWidgets('tapping an error dismisses it', (tester) async {
    await pumpIndicator(tester);

    await emit(tester, const SyncStatus(SyncStatusType.failed, 'Server unreachable'));
    await tester.tap(find.text('Server unreachable'));
    await tester.pumpAndSettle();
    expect(find.text('Server unreachable'), findsNothing);
  });
}
