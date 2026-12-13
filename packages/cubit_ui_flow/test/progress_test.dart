import "package:flutter/widgets.dart";
import "package:flutter_bloc/flutter_bloc.dart";
import "package:flutter_test/flutter_test.dart";
import "package:cubit_ui_flow/cubit_ui_flow.dart";

void main() {
  overlappingListenerTests();
  group("UiFlowProgress", () {
    test("total 0 is indeterminate with null fraction", () {
      const p = UiFlowProgress(total: 0, current: 0);
      expect(p.isDeterminate, isFalse);
      expect(p.fraction, isNull);
    });

    test("total > 0 is determinate with a 0..1 fraction", () {
      const p = UiFlowProgress(label: "x", current: 3, total: 12);
      expect(p.isDeterminate, isTrue);
      expect(p.fraction, closeTo(0.25, 1e-9));
    });

    test("value equality over label/current/total", () {
      expect(const UiFlowProgress(label: "a", current: 1, total: 2),
          const UiFlowProgress(label: "a", current: 1, total: 2));
      expect(const UiFlowProgress(current: 1, total: 2),
          isNot(const UiFlowProgress(current: 2, total: 2)));
    });
  });

  group("listener progress drive", () {
    testWidgets("progress state shows bar and suppresses spinner", (tester) async {
      final loading = _FakeLoadingService();
      final progress = _FakeProgressService();
      final cubit = _ProgCubit();
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: UiFlowStateListener<_ProgCubit, _ProgState>(
          bloc: cubit,
          mapper: _NoopMapper(),
          uiService: _FakeUiFlowService(loading),
          progressService: progress,
          progressLabel: "Importing",
          child: const SizedBox(),
        ),
      ));

      cubit.push(const _ProgState(UiFlowStatus.loading, UiFlowProgress(current: 1, total: 10)));
      await tester.pump();
      cubit.push(const _ProgState(UiFlowStatus.loading, UiFlowProgress(current: 5, total: 10)));
      await tester.pump();
      cubit.push(const _ProgState(UiFlowStatus.success, null));
      await tester.pump();

      expect(progress.shown.length, 2);
      expect(progress.shown.first.label, "Importing");
      expect(progress.shown.last.current, 5);
      expect(progress.hides, greaterThanOrEqualTo(1));
      expect(loading.shows, 0);
    });

    testWidgets("loading without progress shows spinner", (tester) async {
      final loading = _FakeLoadingService();
      final progress = _FakeProgressService();
      final cubit = _ProgCubit();
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: UiFlowStateListener<_ProgCubit, _ProgState>(
          bloc: cubit,
          mapper: _NoopMapper(),
          uiService: _FakeUiFlowService(loading),
          progressService: progress,
          child: const SizedBox(),
        ),
      ));
      cubit.push(const _ProgState(UiFlowStatus.loading, null));
      await tester.pump();
      expect(loading.shows, 1);
      expect(progress.shown, isEmpty);
    });
  });
}

class _ProgState implements IUiFlowProgressState {
  @override
  final UiFlowStatus status;
  @override
  final UiFlowProgress? progress;
  const _ProgState(this.status, this.progress);
  @override
  Object? get error => null;
  @override
  _ProgState withLoading() => _ProgState(UiFlowStatus.loading, progress);
  @override
  _ProgState withError(Object error) =>
      _ProgState(UiFlowStatus.failure, progress);
  @override
  bool get isIdle => status == UiFlowStatus.idle;
  @override
  bool get isLoading => status == UiFlowStatus.loading;
  @override
  bool get isSuccess => status == UiFlowStatus.success;
  @override
  bool get isFailure => status == UiFlowStatus.failure;
  @override
  bool get hasError => false;
}

class _ProgCubit extends Cubit<_ProgState> {
  _ProgCubit() : super(const _ProgState(UiFlowStatus.idle, null));
  void push(_ProgState s) => emit(s);
}

class _FakeLoadingService implements ILoadingService {
  int shows = 0, hides = 0;
  @override
  void show() => shows++;
  @override
  void hide() => hides++;
}

class _FakeProgressService implements IProgressService {
  final List<UiFlowProgress> shown = [];
  int hides = 0;
  @override
  void show(UiFlowProgress p) => shown.add(p);
  @override
  void hide() => hides++;
}

class _NoopMapper implements IStateMessageMapper<_ProgState> {
  @override
  MessageKey? map(_ProgState state) => null;
}

class _FakeUiFlowService implements IUiFlowService {
  final _FakeLoadingService _loading;
  _FakeUiFlowService(this._loading);
  @override
  void showLoading() => _loading.show();
  @override
  void hideLoading() => _loading.hide();
  @override
  void handleMessage(MessageKey key) {}
  @override
  void handleState<S extends IUiFlowState>(S state, IStateMessageMapper<S> mapper) {}
}

/// Two listeners on two cubits share one service: the first to finish must
/// not hide the overlay while the second still runs.
class _CountingLoading implements ILoadingService {
  bool visible = false;
  @override
  void show() => visible = true;
  @override
  void hide() => visible = false;
}

class _NoFeedback implements IFeedbackService {
  @override
  void show(FeedbackMessage message) {}
}

class _KeyResolver implements LabelResolver {
  @override
  String resolve(Label label) => '';
}

void overlappingListenerTests() {
  group("overlapping loaders through listeners", () {
    testWidgets("overlay stays until both finish; error path decrements",
        (tester) async {
      final overlay = _CountingLoading();
      final service = UiFlowService(
        resolver: _KeyResolver(),
        feedback: _NoFeedback(),
        loading: overlay,
      );
      final a = _ProgCubit();
      final b = _ProgCubit();
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: [
          UiFlowStateListener<_ProgCubit, _ProgState>(
            bloc: a,
            mapper: _NoopMapper(),
            uiService: service,
            child: const SizedBox(),
          ),
          UiFlowStateListener<_ProgCubit, _ProgState>(
            bloc: b,
            mapper: _NoopMapper(),
            uiService: service,
            child: const SizedBox(),
          ),
        ]),
      ));

      a.push(const _ProgState(UiFlowStatus.loading, null));
      b.push(const _ProgState(UiFlowStatus.loading, null));
      await tester.pump();
      expect(service.loadingCount, 2);
      expect(overlay.visible, isTrue);

      a.push(const _ProgState(UiFlowStatus.success, null));
      await tester.pump();
      expect(overlay.visible, isTrue);
      expect(service.loadingCount, 1);

      // a second non-loading state for a does not take b's count
      a.push(const _ProgState(UiFlowStatus.failure, null));
      await tester.pump();
      expect(service.loadingCount, 1);

      b.push(const _ProgState(UiFlowStatus.failure, null));
      await tester.pump();
      expect(overlay.visible, isFalse);
      expect(service.loadingCount, 0);
    });
  });
}
