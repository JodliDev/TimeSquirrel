import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/screens/shop_screen.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import 'package:time_squirrel_client/widgets/shop_widget.dart';
import 'package:time_squirrel_client/widgets/transfer_domain_dialog.dart';

import 'helpers/fake_purchase_backend.dart';
import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  /// Paths and bodies of the requests to the server
  late List<(String, Map<String, dynamic>)> requests;

  /// What the server responds to api/payment/transferDomain
  late Map<String, dynamic> transferResponse;

  const currentDomain = 'sync.example.com:8443';
  final currentAppUserId = '$appUserIdTypeSync-${hashSecret('$currentDomain-42-abc')}';

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    requests = [];
    transferResponse = {'success': true, 'data': {'transferred': ['sync']}};
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pump(WidgetTester tester, FakeShop shop, {PurchaseOption plan = PurchaseOption.sync}) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = MockClient((request) async {
      requests.add((request.url.path, jsonDecode(request.body) as Map<String, dynamic>));
      if (request.url.path == '/api/payment/transferDomain') {
        if (transferResponse['success'] == true) {
          // The purchase of the old domain now belongs to the current domain
          shop.revenueCat.grant(currentAppUserId, PurchaseOption.sync, expiry: DateTime.now().add(const Duration(days: 30)));
        }
        return http.Response(jsonEncode(transferResponse), 200);
      }
      return http.Response(jsonEncode({'success': true}), 200);
    });
    final syncService = SyncService(db: db, web: WebService(client: client), autoInit: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          syncServiceProvider.overrideWith((ref) => syncService),
          purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao, ref.watch(accountAppUserIdsProvider))),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ShopScreen(initialPlan: plan),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> setUpSelfHosted() =>
      db.syncStates.saveConnection(url: 'https://$currentDomain', userId: 42, userToken: 'abc', token: 'token');

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.text('Transfer domain'));
    await tester.pumpAndSettle();
  }

  const confirmTitle = 'Is this domain correct?';

  /// Enters the domains and presses Transfer. The new domain is confirmed afterwards if [confirm] is true.
  Future<void> submit(WidgetTester tester, {String? oldDomain, String? newDomain, bool confirm = true}) async {
    if (oldDomain != null) await tester.enterText(find.byKey(const ValueKey('transferDomainOld')), oldDomain);
    if (newDomain != null) await tester.enterText(find.byKey(const ValueKey('transferDomainNew')), newDomain);
    await tester.tap(find.widgetWithText(TextButton, 'Transfer'));
    await tester.pumpAndSettle();
    if (confirm && find.text(confirmTitle).evaluate().isNotEmpty) {
      // The button of the confirmation dialog, which is shown above the first one
      await tester.tap(find.widgetWithText(TextButton, 'Transfer').last);
      await tester.pumpAndSettle();
    }
  }

  testScreen('Moves the purchases of the old domain of a self hosted server to the current one', (tester) async {
    await setUpSelfHosted();
    await pump(tester, FakeShop());
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Transfer domain'), findsOneWidget);

    await openDialog(tester);
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields.map((field) => field.controller!.text), [currentDomain, currentDomain]);

    await submit(tester, oldDomain: ' https://Old.example.com/ ');

    expect(requests.map((r) => r.$1), ['/api/payment/transferDomain']);
    expect(requests.single.$2, {'userId': 42, 'token': 'token', 'oldDomain': 'old.example.com', 'newDomain': currentDomain});
    expect(find.text('Your purchases were moved to $currentDomain'), findsOneWidget);
    // The purchases were loaded again
    expect(find.text('Yearly'), findsNothing);
    expect(find.text('Transfer domain'), findsOneWidget);
  });

  testScreen('Warns that the new domain has to be remembered exactly', (tester) async {
    await setUpSelfHosted();
    await pump(tester, FakeShop());
    await openDialog(tester);

    expect(find.textContaining('Neither domain has to be the domain of this server'), findsOneWidget);
  });

  testScreen('Asks to confirm the new domain and lets the user change it', (tester) async {
    await setUpSelfHosted();
    await pump(tester, FakeShop());
    await openDialog(tester);

    await submit(tester, newDomain: 'typo.example.com', confirm: false);
    expect(find.text(confirmTitle), findsOneWidget);
    final copyRow = find.byType(CopyableTextRow);
    expect(find.descendant(of: copyRow, matching: find.text('typo.example.com')), findsOneWidget);
    expect(find.descendant(of: copyRow, matching: find.byTooltip('Copy')), findsOneWidget);
    expect(requests, isEmpty);

    // Back to the first dialog with the entered domains
    await tester.tap(find.widgetWithText(TextButton, 'Change'));
    await tester.pumpAndSettle();
    expect(find.text(confirmTitle), findsNothing);
    expect(find.byKey(const ValueKey('transferDomainNew')), findsOneWidget);
    expect(requests, isEmpty);

    await submit(tester, newDomain: 'new.example.com');
    expect(requests.single.$2, containsPair('newDomain', 'new.example.com'));
  });

  testScreen('Is offered for team purchases as well', (tester) async {
    await setUpSelfHosted();
    await db.teamStates.saveTeamToken('teamToken');
    await db.teamStates.saveTeam(teamId: 7, permissions: null);
    await pump(tester, FakeShop(), plan: PurchaseOption.team);
    expect(find.text('Transfer domain'), findsOneWidget);
  });

  testScreen('Is not offered for the cloud server', (tester) async {
    await db.syncStates.saveConnection(cloudSync: true, userId: 42, userToken: 'abc', token: 'token');
    await pump(tester, FakeShop(), plan: PurchaseOption.cloud);
    expect(find.text('Transfer domain'), findsNothing);
  });

  testScreen('Is not offered without sync', (tester) async {
    await pump(tester, FakeShop());
    expect(find.text('Transfer domain'), findsNothing);
  });

  testScreen('Refuses to move the purchases to the same domain', (tester) async {
    await setUpSelfHosted();
    await pump(tester, FakeShop());
    await openDialog(tester);

    await submit(tester, newDomain: 'https://$currentDomain/');

    expect(find.text('The old and the new domain are the same'), findsOneWidget);
    expect(requests, isEmpty);
  });

  testScreen('Shows errors of the server', (tester) async {
    await setUpSelfHosted();
    transferResponse = {'success': false, 'message': 'errorNoSubscriptionToTransfer'};
    await pump(tester, FakeShop());
    await openDialog(tester);

    await submit(tester, oldDomain: 'old.example.com');

    expect(requests.single.$2, containsPair('oldDomain', 'old.example.com'));
    expect(requests.single.$2, containsPair('newDomain', currentDomain));
    final message = find.widgetWithText(AlertDialog, 'There are no purchases for the old domain');
    expect(message, findsOneWidget);

    await tester.tap(find.descendant(of: message, matching: find.widgetWithText(TextButton, 'Close')));
    await tester.pumpAndSettle();
    expect(message, findsNothing);
  });

  test('normalizes domains like the app user ids', () {
    expect(TransferDomainDialog.normalize('example.com'), 'example.com');
    expect(TransferDomainDialog.normalize('Example.com:8080'), 'example.com:8080');
    expect(TransferDomainDialog.normalize('http://example.com:80/'), 'example.com');
    expect(TransferDomainDialog.normalize('https://example.com:8443/sync'), 'example.com:8443');
  });
}
