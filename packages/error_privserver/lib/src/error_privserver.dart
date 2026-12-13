import 'config/error_privserver_config.dart';
import 'cubits/error_privserver_cubit.dart';
import 'inbox.dart';
import 'models/error_entry.dart';

class ErrorPrivserver {
  static void configure(ErrorPrivserverConfig config) =>
      ErrorPrivserverMixin.configure(config);
  static void reset() => ErrorPrivserverMixin.reset();
  static bool get isConfigured => ErrorPrivserverMixin.config != null;
  // The reads and the send below never throw: a failing storage or reporter
  // gives the empty answer (0, empty list, false) and is not reported as an
  // error of its own, so it cannot start a loop. The first such failure is
  // logged (type name only).

  static Future<int> getUnsentCount() async {
    final c = ErrorPrivserverMixin.config;
    if (c == null) return 0;
    try {
      return await c.storage.getUnsentCount();
    } catch (e) {
      ErrorInbox.logFailureOnce(e);
      return 0;
    }
  }

  static Future<List<ErrorBoxEntry>> getUnsentErrors() async {
    final c = ErrorPrivserverMixin.config;
    if (c == null) return <ErrorBoxEntry>[];
    try {
      return await c.storage.getUnsentErrors();
    } catch (e) {
      ErrorInbox.logFailureOnce(e);
      return <ErrorBoxEntry>[];
    }
  }

  static Future<bool> sendError(String id) async {
    final c = ErrorPrivserverMixin.config;
    if (c == null) return false;
    try {
      final e = await c.storage.getErrorById(id);
      return e != null && await c.reporter(e.errorData);
    } catch (e) {
      ErrorInbox.logFailureOnce(e);
      return false;
    }
  }

  static Future<void> captureError(Object error, StackTrace stack,
      {required String source}) async {
    // Before configure the error is held in memory (see
    // ErrorPrivserverMixin.earlyBufferCap) and stored once configure runs.
    await ErrorPrivserverMixin.record(error, stack, source: source);
  }

  static Future<List<String>> sendAllErrors() async {
    final sent = <String>[];
    for (final e in await getUnsentErrors()) {
      if (await sendError(e.id)) {
        sent.add(e.id);
      } else {
        break;
      }
    }
    return sent;
  }
}
