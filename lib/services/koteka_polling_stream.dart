import 'dart:async';

/// Refresh only while a screen is subscribed; never overlap requests.
Stream<T> kotekaPollingStream<T>(
  Future<T> Function() fetch, {
  Duration interval = const Duration(seconds: 5),
}) {
  late final StreamController<T> controller;
  Timer? timer;
  var cancelled = false;
  var paused = false;
  var fetching = false;

  Future<void> refresh() async {
    if (cancelled || paused || fetching) return;
    fetching = true;
    try {
      final value = await fetch();
      if (!cancelled && !paused) controller.add(value);
    } catch (error, stack) {
      if (!cancelled && !paused) controller.addError(error, stack);
    } finally {
      fetching = false;
    }
  }

  void start() {
    timer?.cancel();
    if (cancelled) return;
    paused = false;
    unawaited(refresh());
    timer = Timer.periodic(interval, (_) => unawaited(refresh()));
  }

  controller = StreamController<T>(
    onListen: start,
    onPause: () {
      paused = true;
      timer?.cancel();
    },
    onResume: start,
    onCancel: () {
      cancelled = true;
      timer?.cancel();
    },
  );
  return controller.stream;
}
