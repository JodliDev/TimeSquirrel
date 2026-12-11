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

import 'helpers/fake_purchase_backend.dart';
import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  /// Paths and bodies of the requests to the server
  late List<(String, Map<String, dynamic>)> requests;

  /// What the server reports after team/confirmPayment
  late Map<String, dynamic> confirmResponse;

  final cloudTeamId = '$appUserIdTypeTeam-${hashSecret('cloud-7-teamToken')}';

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    requests = [];
    confirmResponse = {'hasTeamPayment': true, 'paymentExpiresDate': 0};
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pump(WidgetTester tester, FakeShop shop, {PurchaseOption? initialPlan}) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = MockClient((request) async {
      requests.add((request.url.path, jsonDecode(request.body) as Map<String, dynamic>));
      final data = request.url.path == '/api/team/confirmPayment' ? confirmResponse : null;
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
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
          home: ShopScreen(initialPlan: initialPlan),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> setUpSync({bool cloudSync = true}) => db.syncStates.saveConnection(
        url: cloudSync ? null : 'https://sync.example.com',
        cloudSync: cloudSync,
        userId: 42,
        userToken: 'abc',
        token: 'token',
      );

  Future<void> joinTeam() async {
    await db.teamStates.saveTeamToken('teamToken');
    await db.teamStates.saveTeam(teamId: 7, permissions: null);
  }

  bool isSelected(WidgetTester tester, String title) => tester.widget<ListTile>(find.widgetWithText(ListTile, title)).selected;

  const cloudActive = 'Cloud sync and Pro are unlocked for every member of your team';

  testScreen('Asks to set up sync first', (tester) async {
    await pump(tester, FakeShop(), initialPlan: PurchaseOption.team);

    expect(find.textContaining('Please enable sync first'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Set up sync'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Asks to join a team', (tester) async {
    await setUpSync();
    await pump(tester, FakeShop(), initialPlan: PurchaseOption.team);

    expect(find.text('Create or join a team to unlock Pro for all of its members.'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Open team'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Is selected for team members and buys for the team and lets the server confirm it', (tester) async {
    await setUpSync();
    await joinTeam();
    final shop = FakeShop();
    await pump(tester, shop);

    expect(isSelected(tester, 'Whole team'), isTrue);
    expect(find.textContaining('Unlocks Cloud sync and Pro for every member'), findsOneWidget);
    expect(find.textContaining('Only valid for the team'), findsNothing);
    expect(requests, isEmpty);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();

    expect(shop.purchases, [(PurchaseOption.team, PurchasePackageType.monthly)]);
    expect(shop.revenueCat.entitlements.keys, [cloudTeamId]);
    expect(requests.map((r) => r.$1), ['/api/team/confirmPayment']);
    expect(requests.first.$2, containsPair('shop', 'test'));
    expect(find.textContaining(cloudActive), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    // Device, sync and cloud plan
    expect(find.text('Included'), findsNWidgets(3));
  });

  testScreen('Tells the user if the server did not find the team subscription', (tester) async {
    await setUpSync();
    await joinTeam();
    confirmResponse = {'hasTeamPayment': false, 'paymentExpiresDate': 0};
    await pump(tester, FakeShop());

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();

    expect(find.textContaining('could not be confirmed'), findsOneWidget);
  });

  testScreen('Binds purchases of self hosted servers to their domain and does not contact the server', (tester) async {
    await setUpSync(cloudSync: false);
    await joinTeam();
    final shop = FakeShop();
    await pump(tester, shop);

    expect(isSelected(tester, 'Whole team'), isTrue);
    // Teams of self hosted servers do not get the cloud sync, so only the device and sync plan are included
    expect(find.byIcon(Icons.done), findsNWidgets(2));
    expect(find.textContaining('Unlocks Pro for every member'), findsOneWidget);
    expect(find.text('Only valid for the team on sync.example.com.'), findsOneWidget);

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();

    expect(shop.revenueCat.entitlements.keys, ['$appUserIdTypeTeam-${hashSecret('sync.example.com-7-teamToken')}']);
    expect(requests, isEmpty);
    expect(find.textContaining('Pro is active for every member of your team'), findsOneWidget);
  });
}
