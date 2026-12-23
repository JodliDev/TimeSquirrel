import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/background_sync/background_sync.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';

import 'helpers/fake_server.dart';
import 'helpers/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppDatabase db;
  late FakeServer server;

  void mockChannel(String name, Future<Object?> Function(MethodCall call) handler) {
    final channel = MethodChannel(name);
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  setUp(() {
    db = createTestDatabase();
    server = FakeServer();
  });

  Future<void> connect() => db.syncStates.saveConnection(url: 'http://testserver.com', userId: 1, token: 'token');

  group('schedule', () {
    late List<String> calls;

    setUp(() {
      calls = [];
      mockChannel('at.jodlidev.timesquirrel/background_sync', (call) async {
        calls.add(call.method);
        return null;
      });
    });

    Future<void> watchSchedule() async {
      final container = ProviderContainer(overrides: [AppDatabase.provider.overrideWith((_) => db)]);
      addTearDown(container.dispose);
      container.listen(backgroundSyncScheduleProvider, (_, __) {});
      await pumpEventQueue();
    }

    test('follows whether syncing is set up and enabled', () async {
      await watchSchedule();
      expect(calls, ['cancel']);

      await connect();
      await pumpEventQueue();
      expect(calls, ['cancel', 'schedule']);

      // Every sync changes the state, but does not schedule it again
      await db.syncStates.updateSyncCursor(5);
      await pumpEventQueue();
      expect(calls, ['cancel', 'schedule']);

      await db.syncStates.setEnabled(false);
      await pumpEventQueue();
      expect(calls, ['cancel', 'schedule', 'cancel']);
    });

    test('is not used on desktop platforms', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await connect();
      await watchSchedule();
      expect(calls, isEmpty);
    });
  });

  group('sync', () {
    late List<String> snapshots;

    setUp(() {
      snapshots = [];
      mockChannel('home_widget', (call) async {
        if (call.method == 'saveWidgetData') snapshots.add((call.arguments as Map)['data'] as String);
        return true;
      });
    });

    Future<bool> sync() {
      final service = createTestSyncService(db, server);
      addTearDown(service.dispose);
      return backgroundSync(db, service);
    }

    test('updates the widgets with the received changes', () async {
      await connect();
      server.handler = (_) => {
            'updates': {
              'projects': [
                jsonEncode({
                  'id': 1,
                  'syncIdHash': 'hash',
                  'name': 'From another device',
                  'color': 4282550186,
                  'defaultPaymentType': paymentTypeNone,
                  'lastChange': DateTime(2026, 1, 1).toIso8601String(),
                  'isTeam': false,
                }),
              ],
            },
          };

      expect(await sync(), isTrue);
      final projects = (jsonDecode(snapshots.single) as Map)['projects'] as List;
      expect(projects.single['name'], 'From another device');
    });

    test('reports a failed sync', () async {
      await connect();
      server.handler = (_) => const FakeServerError('errorUnknown');
      expect(await sync(), isFalse);
    });

    test('does nothing if syncing is disabled', () async {
      await connect();
      await db.syncStates.setEnabled(false);
      expect(await sync(), isTrue);
      expect(server.requests, isEmpty);
      expect(snapshots, isEmpty);
    });
  });
}
