import 'package:flutter_riverpod/flutter_riverpod.dart';

const demoPeriod = 1000 * 60 * 60 * 24 * 60;

enum PremiumState { demo, premium, free }

class PremiumStateNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setState(bool status) {
    state = status;
  }
}

class InitialTimestampNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setInitialTimestamp(int status) {
    state = status;
  }
}


final premiumStateProvider = NotifierProvider<PremiumStateNotifier, bool>(PremiumStateNotifier.new);
final initialTimestampProvider = NotifierProvider<InitialTimestampNotifier, int>(InitialTimestampNotifier.new);
final demoEndDateProvider = Provider<DateTime>((ref) {
  final initialTimestamp = ref.watch(initialTimestampProvider);
  return DateTime.fromMillisecondsSinceEpoch(initialTimestamp + demoPeriod);
});
final premiumProvider = StreamProvider<PremiumState>((ref) async* {
  final premiumState = ref.watch(premiumStateProvider);
  if (premiumState) {
    yield PremiumState.premium;
  }
  final endDate = ref.watch(demoEndDateProvider);
  final now = DateTime.now();
  if (endDate.isBefore(now)) {
    yield PremiumState.free;
  }
  else {
    yield PremiumState.demo;
  }
});
