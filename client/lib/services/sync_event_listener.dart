import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import 'sync_service.dart';

/// An event of a server-sent event stream
typedef ServerSentEvent = ({String event, String data});

/// Parses the server-sent events of [bytes] (see https://html.spec.whatwg.org/multipage/server-sent-events.html).
/// Comments (e.g. heartbeats) are skipped. Only the fields `event` and `data` are supported.
Stream<ServerSentEvent> parseServerSentEvents(Stream<List<int>> bytes) async* {
  var event = 'message';
  final data = <String>[];
  await for (final line in const LineSplitter().bind(utf8.decoder.bind(bytes))) {
    if (line.isEmpty) {
      if (data.isNotEmpty) {
        yield (event: event, data: data.join('\n'));
      }
      event = 'message';
      data.clear();
      continue;
    }
    if (line.startsWith(':')) {
      continue;
    }
    final colon = line.indexOf(':');
    final field = colon == -1 ? line : line.substring(0, colon);
    var value = colon == -1 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) {
      value = value.substring(1);
    }
    switch (field) {
      case 'event':
        event = value;
      case 'data':
        data.add(value);
    }
  }
}

/// Keeps the event stream of the sync server (`/api/sync/events`) open and syncs whenever the server reports changes
/// of other devices or team members. The server only says that something changed, the changes are always loaded by
/// a normal sync of [syncService].
///
/// Only connected between [resume] and [pause], so mobile apps do not keep a connection open in the background.
/// After every successful sync, it connects again if it is not connected (e.g. after the server refused the stream
/// because the payment expired). Servers without the stream (older versions) are not asked again until the app restarts.
class SyncEventListener {
  final SyncService syncService;

  /// The sync after an event is delayed by up to this long, so not all devices of a team sync at the same time
  final Duration maxJitter;

  /// Delay before the first reconnect after the stream failed. Doubled after every failed attempt
  final Duration minRetryDelay;
  final Duration maxRetryDelay;

  /// A stream that was open this long counts as working, so the retry delay starts from [minRetryDelay] again
  final Duration stableConnection;

  final Random _random;

  bool _active = false;

  /// Completed to close the current stream, null while not connected
  Completer<void>? _abort;
  Timer? _retryTimer;
  Timer? _syncTimer;
  late Duration _retryDelay = minRetryDelay;
  StreamSubscription<SyncStatus>? _statusSubscription;

  /// The url of a server that does not support the stream
  String? _unsupportedUrl;

  SyncEventListener(
    this.syncService, {
    this.maxJitter = const Duration(milliseconds: 1500),
    this.minRetryDelay = const Duration(seconds: 2),
    this.maxRetryDelay = const Duration(minutes: 5),
    this.stableConnection = const Duration(minutes: 1),
    Random? random,
  }) : _random = random ?? Random();

  /// Whether the stream is currently open (or being opened)
  bool get isConnected => _abort != null;

  /// Opens the stream and keeps it open until [pause] is called
  void resume() {
    if (_active) {
      return;
    }
    _active = true;
    _statusSubscription = syncService.statusStream.listen((status) {
      // While a reconnect is scheduled, it is not done earlier: a server that closes the stream right away would
      // otherwise be asked again after every sync, which the stream itself starts
      if (status.type == SyncStatusType.success && _retryTimer == null) {
        unawaited(_connect());
      }
    });
    unawaited(_connect());
  }

  /// Closes the stream until [resume] is called again
  void pause() {
    _active = false;
    _statusSubscription?.cancel();
    _statusSubscription = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    _abort?.complete();
    _abort = null;
  }

  void dispose() => pause();

  Future<void> _connect() async {
    if (!_active || _abort != null) {
      return;
    }
    _retryTimer?.cancel();
    _retryTimer = null;
    final abort = Completer<void>();
    _abort = abort;

    var retry = false;
    final connectedAt = clock.now();
    try {
      final state = await syncService.getSyncState();
      final userId = state?.userId;
      final token = state?.token;
      if (state == null || !state.enabled || state.url.trim().isEmpty || userId == null || token == null ||
          (state.payment?.paymentExpired ?? false)) {
        // Connected after the next successful sync
        return;
      }
      final url = '${cleanServerUrl(state.url)}/api/sync/events';
      if (url == _unsupportedUrl || abort.isCompleted) {
        return;
      }

      final response = await syncService.web.openStream(
        url,
        {'userId': userId, 'token': token},
        abortTrigger: abort.future,
      );
      if (response.statusCode == 404) {
        _unsupportedUrl = url;
        return;
      }
      if (response.statusCode >= 400 && response.statusCode < 500) {
        // The session is invalid or the payment expired. Connected again after the next successful sync
        return;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        retry = true;
        return;
      }

      // Changes that were made before the stream was open do not cause an event
      _scheduleSync(Duration.zero);
      await for (final event in parseServerSentEvents(response.stream)) {
        if (event.event == 'sync') {
          await _onSyncEvent(event.data);
        }
      }
      // The server closed the stream (e.g. because it restarted)
      retry = true;
    } catch (e) {
      if (!abort.isCompleted) {
        debugPrint('Sync event stream failed: $e');
        retry = true;
      }
    } finally {
      if (!abort.isCompleted) {
        abort.complete();
      }
      if (_abort == abort) {
        _abort = null;
      }
    }

    if (retry && _active) {
      if (clock.now().difference(connectedAt) >= stableConnection) {
        _retryDelay = minRetryDelay;
      }
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    final delay = _retryDelay;
    _retryDelay = delay * 2 > maxRetryDelay ? maxRetryDelay : delay * 2;
    // Up to 50% longer, so devices do not reconnect all at once after the server restarted
    final jittered = delay + delay * (_random.nextDouble() / 2);
    _retryTimer?.cancel();
    _retryTimer = Timer(jittered, () {
      _retryTimer = null;
      unawaited(_connect());
    });
  }

  Future<void> _onSyncEvent(String data) async {
    int? cursor;
    try {
      final json = jsonDecode(data);
      cursor = json is Map ? (json['cursor'] as num?)?.toInt() : null;
    } catch (e) {
      debugPrint('Malformed sync event: $data');
    }
    if (cursor != null) {
      // E.g. the changes of this device, which it already has
      final state = await syncService.getSyncState();
      if ((state?.syncCursor ?? 0) >= cursor) {
        return;
      }
    }
    _scheduleSync(maxJitter * _random.nextDouble());
  }

  void _scheduleSync(Duration delay) {
    if (_syncTimer?.isActive ?? false) {
      return;
    }
    _syncTimer = Timer(delay, () {
      _syncTimer = null;
      if (_active) {
        unawaited(syncService.syncAfterCurrent());
      }
    });
  }
}
