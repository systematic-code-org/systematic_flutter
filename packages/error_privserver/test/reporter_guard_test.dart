import 'dart:async';

import 'package:flutter_error_privserver/flutter_error_privserver.dart';
import 'package:flutter_error_privserver/src/inbox.dart';
import 'package:flutter_error_privserver/testing.dart';
import 'package:flutter_test/flutter_test.dart';

class _ThrowingStorage extends InMemoryErrorBoxStorage {
  bool throwOnSave = true;
  int saveCalls = 0;
  @override
  Future<void> saveError(ErrorEntry error) async {
    saveCalls++;
    if (throwOnSave) throw StateError('disk full');
    await super.saveError(error);
  }

  @override
  Future<List<ErrorBoxEntry>> getUnsentErrors() async =>
      throw StateError('read failed');
}

/// A storage that reports its own failure back to the inbox, as a storage
/// built on a cubit would, then throws.
class _SelfReportingStorage extends InMemoryErrorBoxStorage {
  late ErrorInbox inbox;
  int saveCalls = 0;
  @override
  Future<void> saveError(ErrorEntry error) async {
    saveCalls++;
    final failure = StateError('storage broke');
    unawaited(inbox.record(failure, StackTrace.current, source: 'storage'));
    throw failure;
  }
}

ErrorInbox _inbox(ErrorBoxStorage s) =>
    ErrorInbox(s, const RetentionPolicy(), const BuildInfo());

void main() {
  tearDown(ErrorPrivserver.reset);

  test('a storage that throws does not propagate from record', () async {
    final storage = _ThrowingStorage();
    final inbox = _inbox(storage);
    await inbox.record(Exception('x'), StackTrace.current, source: 's');
    expect(storage.saveCalls, 1);
  });

  test('a storage that reports its own failure does not recurse', () async {
    final storage = _SelfReportingStorage();
    final inbox = _inbox(storage);
    storage.inbox = inbox;
    await inbox.record(Exception('x'), StackTrace.current, source: 's');
    await pumpEventQueue();
    expect(storage.saveCalls, 1);
  });

  test('normal reports still work after a failure', () async {
    final storage = _ThrowingStorage();
    final inbox = _inbox(storage);
    await inbox.record(Exception('x'), StackTrace.current, source: 'bad');
    storage.throwOnSave = false;
    await inbox.record(Exception('y'), StackTrace.current, source: 'good');
    expect(storage.entries.map((e) => e.errorData.source), ['good']);
  });

  test('ErrorPrivserver reads and send swallow storage and reporter failures',
      () async {
    ErrorPrivserver.configure(ErrorPrivserverConfig(
      storage: _ThrowingStorage(),
      reporter: (_) async => throw StateError('network'),
    ));
    expect(await ErrorPrivserver.getUnsentErrors(), isEmpty);
    expect(await ErrorPrivserver.sendError('id'), isFalse);
    expect(await ErrorPrivserver.sendAllErrors(), isEmpty);
    await ErrorPrivserver.captureError(Exception('x'), StackTrace.current,
        source: 's');
  });
}
