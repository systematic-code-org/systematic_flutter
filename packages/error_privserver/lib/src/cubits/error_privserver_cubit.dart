import 'dart:async';
import 'package:cubit_ui_flow/cubit_ui_flow.dart';
import '../config/error_privserver_config.dart';
import '../inbox.dart';

mixin ErrorPrivserverMixin<S extends IUiFlowState> on TryOperationCubit<S> {
  static ErrorPrivserverConfig? _config;
  static ErrorInbox? _inbox;
  /// Most errors held in memory before [configure] runs. When more arrive,
  /// the oldest are dropped.
  static const int earlyBufferCap = 50;

  static final List<_EarlyError> _early = <_EarlyError>[];

  /// How many errors are waiting for [configure].
  static int get earlyBufferedCount => _early.length;

  /// Sets up capture and then stores, in the order they happened, any errors
  /// reported before this call (at most [earlyBufferCap]; see [record]).
  static void configure(ErrorPrivserverConfig config) {
    _config = config;
    final inbox = ErrorInbox(config.storage, config.retention, config.buildInfo);
    _inbox = inbox;
    final waiting = List<_EarlyError>.of(_early);
    _early.clear();
    for (final e in waiting) {
      unawaited(inbox.record(e.error, e.stack,
          source: e.source, timestamp: e.timestamp));
    }
  }

  static ErrorPrivserverConfig? get config => _config;
  static Future<void> record(Object error, StackTrace stack,
      {required String source}) async {
    final inbox = _inbox;
    if (inbox != null) {
      await inbox.record(error, stack, source: source);
    } else {
      _buffer(error, stack, source);
    }
  }

  /// Holds an error reported before [configure]; drops the oldest at the cap.
  static void _buffer(Object error, StackTrace stack, String source) {
    if (_early.length >= earlyBufferCap) _early.removeAt(0);
    _early.add(_EarlyError(error, stack, source, DateTime.now()));
  }

  static void reset() {
    _early.clear();
    _config = null;
    _inbox?.reset();
    _inbox = null;
  }

  @override
  void onOperationError(Object error, StackTrace stackTrace) {
    super.onOperationError(error, stackTrace);
    final inbox = _inbox;
    if (inbox != null) {
      unawaited(
          inbox.record(error, stackTrace, source: runtimeType.toString()));
    } else {
      _buffer(error, stackTrace, runtimeType.toString());
    }
  }
}

class _EarlyError {
  const _EarlyError(this.error, this.stack, this.source, this.timestamp);
  final Object error;
  final StackTrace stack;
  final String source;
  final DateTime timestamp;
}
