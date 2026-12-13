import 'package:flutter_error_privserver/flutter_error_privserver.dart';
import 'package:flutter_error_privserver/testing.dart';
import 'package:flutter_test/flutter_test.dart';

ErrorPrivserverConfig _config(ErrorBoxStorage storage) => ErrorPrivserverConfig(
      storage: storage,
      reporter: (_) async => true,
    );

class _ErrorA implements Exception {}

class _ErrorB implements Exception {}

class _ErrorC implements Exception {}

void main() {
  setUp(ErrorPrivserver.reset);
  tearDown(ErrorPrivserver.reset);

  test('errors reported before configure are kept and stored in order',
      () async {
    await ErrorPrivserver.captureError(_ErrorA(), StackTrace.current,
        source: 'first');
    await ErrorPrivserver.captureError(_ErrorB(), StackTrace.current,
        source: 'second');
    await ErrorPrivserver.captureError(_ErrorC(), StackTrace.current,
        source: 'third');
    expect(ErrorPrivserverMixin.earlyBufferedCount, 3);

    final storage = InMemoryErrorBoxStorage();
    ErrorPrivserver.configure(_config(storage));
    await pumpEventQueue();

    expect(ErrorPrivserverMixin.earlyBufferedCount, 0);
    expect(storage.entries.map((e) => e.errorData.source),
        ['first', 'second', 'third']);
  });

  test('a buffered error keeps the time it happened', () async {
    final before = DateTime.now();
    await ErrorPrivserver.captureError(_ErrorA(), StackTrace.current,
        source: 'early');
    final after = DateTime.now();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final storage = InMemoryErrorBoxStorage();
    ErrorPrivserver.configure(_config(storage));
    await pumpEventQueue();

    final t = storage.entries.single.errorData.timestamp;
    expect(t.isBefore(before), isFalse);
    expect(t.isAfter(after), isFalse);
  });

  test('the buffer is capped and drops the oldest', () async {
    const cap = ErrorPrivserverMixin.earlyBufferCap;
    // Distinct stack traces so rows do not merge by fingerprint.
    for (var i = 0; i < cap + 5; i++) {
      await ErrorPrivserver.captureError(
          _ErrorA(), StackTrace.fromString('#0 frame$i (file:///f.dart:$i:1)'),
          source: 'e$i');
    }
    expect(ErrorPrivserverMixin.earlyBufferedCount, cap);

    final storage = InMemoryErrorBoxStorage();
    ErrorPrivserver.configure(_config(storage));
    await pumpEventQueue();

    final sources = storage.entries.map((e) => e.errorData.source).toList();
    expect(sources.length, cap);
    expect(sources.first, 'e5');
    expect(sources.last, 'e${cap + 4}');
  });

  test('nothing is lost or stored twice after configure', () async {
    await ErrorPrivserver.captureError(_ErrorA(), StackTrace.current,
        source: 'early');
    final storage = InMemoryErrorBoxStorage();
    ErrorPrivserver.configure(_config(storage));
    await ErrorPrivserver.captureError(_ErrorB(), StackTrace.current,
        source: 'late');
    await pumpEventQueue();

    expect(ErrorPrivserverMixin.earlyBufferedCount, 0);
    expect(storage.entries.map((e) => e.errorData.source), ['early', 'late']);

    // A second configure has nothing left to flush.
    final second = InMemoryErrorBoxStorage();
    ErrorPrivserver.configure(_config(second));
    await pumpEventQueue();
    expect(second.entries, isEmpty);
  });

  test('reset drops the buffer', () async {
    await ErrorPrivserver.captureError(_ErrorA(), StackTrace.current,
        source: 'early');
    ErrorPrivserver.reset();
    expect(ErrorPrivserverMixin.earlyBufferedCount, 0);
  });
}
