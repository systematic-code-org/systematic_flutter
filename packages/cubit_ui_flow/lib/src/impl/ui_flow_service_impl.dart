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

  /// Whether the message/state path ([handleMessage], [handleState]) holds
  /// one count. It lets those paths release only the count they took, so a
  /// non-loading message never ends another loader's overlay.
  bool _messageHoldsLoading = false;

  /// How many loaders are active right now. Never below zero.
  int get loadingCount => _loadingCount;

  @override
  void handleMessage(MessageKey key) {
    // Handle loading separately
    if (key.type == MessageType.loading) {
      _showForMessage();
      return;
    }

    // Release the loading this path started, if any
    _hideForMessage();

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

  void _showForMessage() {
    if (_messageHoldsLoading) return;
    _messageHoldsLoading = true;
    showLoading();
  }

  void _hideForMessage() {
    if (!_messageHoldsLoading) {
      // Nothing started here. With no loader active, still ask the overlay to
      // hide as before the counter; with others active, leave them alone.
      if (_loadingCount == 0) _loading.hide();
      return;
    }
    _messageHoldsLoading = false;
    hideLoading();
  }

  @override
  void handleState<S extends IUiFlowState>(
    S state,
    IStateMessageMapper<S> mapper,
  ) {
    // Handle loading state
    if (state.isLoading) {
      _showForMessage();
      return;
    }

    // Release the loading this path started, if any
    _hideForMessage();

    // Map state to message key
    final key = mapper.map(state);
    if (key != null) {
      handleMessage(key);
    }
  }
}
