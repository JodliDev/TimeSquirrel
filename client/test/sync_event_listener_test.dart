import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/services/server_client.dart';
import 'package:time_squirrel_client/services/sync_event_listener.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';

import 'helpers/fake_server.dart';
import 'helpers/test_database.dart';

const eventsPath = '/api/sync/events';

/// An event stream that was opened by a [_StreamingClient]
class _OpenStream {
  final controller = StreamController<List<int>>();
  final Map<String, dynamic> body;
  bool aborted = false;

  _OpenStream(this.body);

  void send(String text) => controller.add(utf8.encode(text));

  void sendSync([Map<String, dynamic> data = const {}]) => send('event: sync\ndata: ${jsonEncode(data)}\n\n');

  Future<void> close() => controller.close();
}

/// Answers requests to [eventsPath] with a stream that the test controls (or [eventsStatus]) and sends all other
/// requests to [server]
class _StreamingClient extends http.BaseClient {
  final FakeServer server;
  final List<_OpenStream> streams = [];
  int eventsStatus = 200;

  _StreamingClient(this.server);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path != eventsPath) {
      return server.client.send(request);
    }
    final body = jsonDecode(await request.finalize().bytesToString()) as Map<String, dynamic>;
    if (eventsStatus != 200) {
      return http.StreamedResponse(Stream.value(utf8.encode('{"success":false}')), eventsStatus);
    }
    final stream = _OpenStream(body);
    streams.add(stream);
    if (request case http.Abortable(:final abortTrigger?)) {
      unawaited(abortTrigger.whenComplete(() {
        stream.aborted = true;
        if (!stream.controller.isClosed) {
          stream.controller.addError(http.RequestAbortedException(request.url));
          stream.controller.close();
        }
      }));
    }
    return http.StreamedResponse(stream.controller.stream, 200);
  }
}

/// Lets timers and pending futures run
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  late AppDatabase db;
  late FakeServer server;
  late _StreamingClient client;
  late SyncService service;
  late SyncEventListener listener;

  setUp(() async {
    db = createTestDatabase();
    server = FakeServer((request) => {'cursor': 10, 'hasMore': false});
    client = _StreamingClient(server);
    service = SyncService(
      db: db,
      server: ServerClient(web: WebService(client: client)),
      autoInit: false,
    );
    listener = SyncEventListener(
      service,
      maxJitter: Duration.zero,
      minRetryDelay: const Duration(milliseconds: 10),
      maxRetryDelay: const Duration(milliseconds: 40),
    );
    addTearDown(() async {
      listener.dispose();
      service.dispose();
      await db.close();
    });
    await db.syncStates.saveConnection(url: 'http://testserver.com', userId: 42, token: 'token-abc');
  });

  int syncCount() => server.bodiesOf('/api/sync').length;

  group('parseServerSentEvents', () {
    test('parses events and skips comments', () async {
      final input = Stream.value(utf8.encode(': connected\n\nevent: sync\ndata: {"cursor":5}\n\n:\n\ndata: a\ndata: b\n\n'));
      final events = await parseServerSentEvents(input).toList();
      expect(events, [
        (event: 'sync', data: '{"cursor":5}'),
        (event: 'message', data: 'a\nb'),
      ]);
    });

    test('handles events that are split between chunks', () async {
      final input = Stream.fromIterable(['event: sy', 'nc\ndata: {}', '\n', '\n'].map(utf8.encode));
      expect(await parseServerSentEvents(input).toList(), [(event: 'sync', data: '{}')]);
    });
  });

  test('opens the stream with the credentials and syncs once it is open', () async {
    listener.resume();
    await settle();

    expect(client.streams.single.body, containsPair('userId', 42));
    expect(client.streams.single.body, containsPair('token', 'token-abc'));
    // Changes before the stream was open do not cause events
    expect(syncCount(), 1);
  });

  test('syncs for events with a newer cursor and ignores events of changes it already has', () async {
    listener.resume();
    await settle();
    expect(syncCount(), 1);
    expect((await db.syncStates.getSyncState())!.syncCursor, 10);

    client.streams.single.sendSync({'cursor': 10});
    await settle();
    expect(syncCount(), 1);

    client.streams.single.sendSync({'cursor': 11});
    await settle();
    expect(syncCount(), 2);
  });

  test('always syncs for events without cursor', () async {
    listener.resume();
    await settle();

    client.streams.single.sendSync();
    await settle();
    expect(syncCount(), 2);
  });

  test('does not connect without enabled sync', () async {
    await db.syncStates.setEnabled(false);
    listener.resume();
    await settle();
    expect(client.streams, isEmpty);
  });

  test('closes the stream when paused and opens it again when resumed', () async {
    listener.resume();
    await settle();
    listener.pause();
    await settle();
    expect(client.streams.single.aborted, isTrue);
    expect(listener.isConnected, isFalse);

    listener.resume();
    await settle();
    expect(client.streams, hasLength(2));
    expect(syncCount(), 2);
  });

  test('reconnects after the server closed the stream', () async {
    listener.resume();
    await settle();

    await client.streams.single.close();
    await settle();
    expect(client.streams, hasLength(2));
    expect(syncCount(), 2);
  });

  test('does not ask servers without the stream again', () async {
    client.eventsStatus = 404;
    listener.resume();
    await settle();
    await service.sync();
    await settle();
    expect(server.paths, everyElement(isNot(eventsPath)));
    expect(listener.isConnected, isFalse);
  });

  test('connects again after the next successful sync if the server refused the stream', () async {
    client.eventsStatus = 402;
    listener.resume();
    await settle();
    expect(client.streams, isEmpty);
    expect(syncCount(), 0);

    client.eventsStatus = 200;
    await service.sync();
    await settle();
    expect(client.streams, hasLength(1));
  });
}
