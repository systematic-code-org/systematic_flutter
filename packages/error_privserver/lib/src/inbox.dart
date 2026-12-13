import 'dart:async';
import 'dart:developer' as developer;
import 'package:systematic_failure/systematic_failure.dart';
import 'build_info.dart';
import 'models/error_entry.dart';
import 'retention_policy.dart';
import 'storage/error_box_storage.dart';

/// The one capture path: classify, store, prune, serialized so concurrent
/// failures lose no rows. Stores type names only, never error text.
///
/// The inbox never reports its own failures. A failure in the storage (a write
/// throws, a prune read throws) is swallowed and logged once, and a [record]
/// call made while the inbox is already working on the same call stack (for
/// example storage built on a cubit that reports its own error) is dropped, so
/// a failing storage cannot loop.
class ErrorInbox {
  ErrorInbox(this.storage, this.retention, this.buildInfo);
  final ErrorBoxStorage storage;
  final RetentionPolicy retention;
  final BuildInfo buildInfo;
  Future<void> _tail = Future<void>.value();

  static final Object _insideInbox = Object();
  static bool _loggedFailure = false;

  /// Stores one error. [timestamp] is when the error happened; it defaults to
  /// now (a buffered early error passes its original time).
  Future<void> record(Object error, StackTrace stack,
      {required String source, DateTime? timestamp}) {
    // Re-entrancy guard: a report raised from inside the inbox's own work
    // (the zone is inherited by every async continuation) is dropped.
    if (Zone.current[_insideInbox] == true) return Future<void>.value();
    final job = _tail.then((_) => runZoned(() async {
      try {
        final failure = classify(error);
        final entry = ErrorEntry.fromFailure(failure,
            errorType: error.runtimeType.toString(),
            source: source,
            stackTrace: stack.toString(),
            timestamp: timestamp ?? DateTime.now(),
            buildInfo: buildInfo);
        await storage.saveError(entry);
        final all = await storage.getAll();
        final ids = idsToPrune(all, retention, DateTime.now());
        if (ids.isNotEmpty) await storage.deleteErrors(ids);
      } catch (e) {
        logFailureOnce(e);
      }
    }, zoneValues: {_insideInbox: true}));
    _tail = job.catchError((_) {});
    return job;
  }

  /// Logs the first failure of the reporter machinery, type name only.
  static void logFailureOnce(Object e) {
    if (_loggedFailure) return;
    _loggedFailure = true;
    // Type name only: error text may hold user data.
    developer.log('error inbox failed (${e.runtimeType}); further failures '
        'are swallowed silently',
        name: 'flutter_error_privserver');
  }

  void reset() {
    _tail = Future<void>.value();
  }
}
