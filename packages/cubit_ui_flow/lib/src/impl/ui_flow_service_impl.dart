import 'dart:collection';

import 'package:l10n_key_resolver/runtime.dart';

import '../contracts/all_contracts.dart';

/// Default implementation of [IUiFlowService].
///
/// This service orchestrates:
/// - Resolving message labels to localized strings
/// - Showing/hiding loading overlays
/// - Displaying feedback messages
///
/// Example:
/// ```dart
/// final uiService = UiFlowService(
///   resolver: L10nKeyResolver(l10n),
///   feedback: OverlayFeedbackService(navigatorKey),
///   loading: OverlayLoadingService(navigatorKey),
/// );
/// ```
class UiFlowService implements IUiFlowService {
  final LabelResolver _resolver;
  final IFeedbackService _feedback;
  final ILoadingService _loading;

  UiFlowService({
    required LabelResolver resolver,
    required IFeedbackService feedback,
    required ILoadingService loading,
  })  : _resolver = resolver,
        _feedback = feedback,
        _loading = loading;

  /// Number of loaders that called [showLoading] and have not yet called
  /// [hideLoading]. The overlay is shown while this is above zero.
  int _loadingCount = 0;

  /// The sources that hold one count through the message/state path
  /// ([handleMessage], [handleState]), compared by identity. Each source
  /// releases only its own count, so one finishing never ends another
  /// source's overlay.
  final Set<Object> _holders = HashSet<Object>.identity();

  /// Source used by [handleMessage] when the caller gives none.
  static final Object _sharedSource = Object();

  /// How many loaders are active right now. Never below zero.
  int get loadingCount => _loadingCount;

  /// Shows or clears a message. A loading message holds one count for
  /// [source]; any other message releases that source's count.
  ///
  /// [source] names who is loading (for example the cubit). Callers that pass
  /// none share one source, so two of them loading through [handleMessage]
  /// count once; pass a distinct [source] per loader to overlap them.
  @override
  void handleMessage(MessageKey key, {Object? source}) {
    final owner = source ?? _sharedSource;
    // Handle loading separately
    if (key.type == MessageType.loading) {
      _showForMessage(owner);
      return;
    }

    // Release the loading this path started, if any
    _hideForMessage(owner);

    // Translate and show feedback
    final message = _resolver.resolve(key.label);
    _feedback.show(FeedbackMessage(message: message, type: key.type));
  }

  /// Starts one loader. The overlay is shown on the first one and stays shown
  /// until every started loader has called [hideLoading].
  @override
  void showLoading() {
    _loadingCount++;
    if (_loadingCount == 1) _loading.show();
  }

  /// Ends one loader. The overlay is hidden when the count reaches zero. A
  /// call with nothing started keeps the count at zero and still asks the
  /// overlay to hide, as it did before the counter.
  @override
  void hideLoading() {
    if (_loadingCount > 1) {
      _loadingCount--;
      return;
    }
    _loadingCount = 0;
    _loading.hide();
  }

  void _showForMessage(Object owner) {
    if (!_holders.add(owner)) return;
    showLoading();
  }

  void _hideForMessage(Object owner) {
    if (!_holders.remove(owner)) {
      // Nothing started here. With no loader active, still ask the overlay to
      // hide as before the counter; with others active, leave them alone.
      if (_loadingCount == 0) _loading.hide();
      return;
    }
    hideLoading();
  }

  /// Handles one state. The loading it starts belongs to [source], which
  /// defaults to [mapper] (one mapper per cubit keeps loaders apart; give a
  /// distinct [source] when cubits share a mapper).
  @override
  void handleState<S extends IUiFlowState>(
    S state,
    IStateMessageMapper<S> mapper, {
    Object? source,
  }) {
    final owner = source ?? mapper;
    // Handle loading state
    if (state.isLoading) {
      _showForMessage(owner);
      return;
    }

    // Release the loading this path started, if any
    _hideForMessage(owner);

    // Map state to message key
    final key = mapper.map(state);
    if (key != null) {
      handleMessage(key, source: owner);
    }
  }
}
