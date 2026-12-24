import 'dart:async';

import 'package:evergreen/app/providers.dart';
import 'package:evergreen/core/system/do_not_disturb_service.dart';
import 'package:evergreen/features/focus/data/focus_settings_repository.dart';
import 'package:evergreen/features/focus/models/focus_phase.dart';
import 'package:evergreen/features/focus/models/focus_settings.dart';
import 'package:evergreen/features/focus/presentation/viewmodels/focus_do_not_disturb_view_model.dart';
import 'package:evergreen/features/focus/presentation/viewmodels/focus_timer_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_do_not_disturb_service.dart';

/// Quando o Mac fica em silêncio, e quando volta a falar.
///
/// `testWidgets` pelo relógio falso: a nova tentativa com a tela bloqueada é de
/// quinze em quinze segundos.
void main() {
  late FakeDoNotDisturbService service;
  late SharedPreferences preferences;
  late FocusDoNotDisturbViewModel viewModel;

  Future<void> build([Map<String, Object> values = const {}]) async {
    SharedPreferences.setMockInitialValues(values);
    preferences = await SharedPreferences.getInstance();
    service = FakeDoNotDisturbService();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        doNotDisturbServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    viewModel = container.read(focusDoNotDisturbProvider.notifier);
  }

  FocusTimerState session(
    FocusStatus status, [
    FocusPhase phase = FocusPhase.focus,
  ]) => FocusTimerState(
    settings: const FocusSettings(),
    status: status,
    phase: phase,
  );

  Future<void> go(
    WidgetTester tester,
    FocusStatus status, [
    FocusPhase phase = FocusPhase.focus,
  ]) async {
    viewModel.follow(session(status, phase));
    await tester.pump();
    await viewModel.settled();
  }

  testWidgets('liga no foco, desliga no fim e não volta no descanso', (
    tester,
  ) async {
    await build();
    await go(tester, FocusStatus.idle);
    expect(service.calls, isEmpty);

    await go(tester, FocusStatus.running);
    expect(service.calls, ['on']);

    await go(tester, FocusStatus.finished);
    await go(tester, FocusStatus.running, FocusPhase.rest);
    expect(service.calls, ['on', 'off']);

    await go(tester, FocusStatus.finished, FocusPhase.rest);
    await go(tester, FocusStatus.running);
    expect(service.calls, ['on', 'off', 'on']);
  });

  testWidgets('os segundos da sessão não pedem de novo', (tester) async {
    await build();
    await go(tester, FocusStatus.running);
    await go(tester, FocusStatus.running);

    expect(service.calls, ['on']);
  });

  testWidgets('pausar mantém o silêncio', (tester) async {
    await build();
    await go(tester, FocusStatus.running);
    await go(tester, FocusStatus.paused);
    await go(tester, FocusStatus.running);

    expect(service.calls, ['on']);
  });

  testWidgets('com a opção, pausar desliga e retomar religa', (tester) async {
    await build({'focus.unsilence_on_pause': true});
    await go(tester, FocusStatus.running);
    await go(tester, FocusStatus.paused);
    await go(tester, FocusStatus.running);

    expect(service.calls, ['on', 'off', 'on']);
  });

  testWidgets('desligado no painel, não pede nada', (tester) async {
    await build();
    await viewModel.setEnabled(false);
    await go(tester, FocusStatus.running);
    await go(tester, FocusStatus.finished);

    expect(service.calls, isEmpty);
  });

  testWidgets('sem permissão, tenta uma vez por foco', (tester) async {
    await build();
    service.onResult = DoNotDisturbResult.accessibility;
    await go(tester, FocusStatus.running);
    await go(tester, FocusStatus.paused);
    await go(tester, FocusStatus.running);

    expect(service.calls, ['on']);
  });

  testWidgets('o que o macOS recusou fica dito até dar certo', (tester) async {
    await build();
    service.onResult = DoNotDisturbResult.unavailable;
    await go(tester, FocusStatus.running);
    await go(tester, FocusStatus.finished);
    expect(viewModel.state.issue, DoNotDisturbIssue.didNotTurnOn);

    service.onResult = DoNotDisturbResult.done;
    await go(tester, FocusStatus.running);
    expect(viewModel.state.issue, DoNotDisturbIssue.none);
  });

  testWidgets('encerrar enquanto ainda liga termina desligado', (tester) async {
    await build();
    final gate = Completer<void>();
    service.onGate = gate;
    viewModel.follow(session(FocusStatus.running));
    await tester.pump();
    expect(service.calls, ['on']);

    viewModel.follow(session(FocusStatus.finished));
    gate.complete();
    await tester.pump();
    await viewModel.settled();

    expect(service.calls, ['on', 'off']);
  });

  testWidgets('com a tela bloqueada, tenta desligar até conseguir', (
    tester,
  ) async {
    await build();
    await go(tester, FocusStatus.running);
    service.offResult = DoNotDisturbResult.locked;
    await go(tester, FocusStatus.finished);
    await tester.pump(FocusDoNotDisturbViewModel.retryInterval);
    expect(service.calls, ['on', 'off', 'off']);

    service.offResult = DoNotDisturbResult.done;
    await tester.pump(FocusDoNotDisturbViewModel.retryInterval);
    await tester.pump(FocusDoNotDisturbViewModel.retryInterval);
    expect(service.calls, ['on', 'off', 'off', 'off']);
  });

  testWidgets('recusado, desliga de novo até desistir, e o painel diz', (
    tester,
  ) async {
    await build();
    await go(tester, FocusStatus.running);
    service.offResult = DoNotDisturbResult.unavailable;
    await go(tester, FocusStatus.finished);
    expect(viewModel.state.issue, DoNotDisturbIssue.none);

    await tester.pump(FocusDoNotDisturbViewModel.retryInterval);
    await tester.pump(FocusDoNotDisturbViewModel.retryInterval);
    await tester.pump(FocusDoNotDisturbViewModel.retryInterval);
    expect(service.calls, ['on', 'off', 'off', 'off']);
    expect(viewModel.state.issue, DoNotDisturbIssue.didNotTurnOff);

    // O foco seguinte liga de verdade, sem supor que o anterior ficou.
    service.offResult = DoNotDisturbResult.done;
    await go(tester, FocusStatus.running);
    await go(tester, FocusStatus.finished);
    expect(service.calls, ['on', 'off', 'off', 'off', 'on', 'off']);
    expect(viewModel.state.issue, DoNotDisturbIssue.none);
  });

  testWidgets('na abertura com a tela bloqueada, espera por ela', (
    tester,
  ) async {
    await build();
    service.offResult = DoNotDisturbResult.locked;
    await viewModel.recover();
    service.offResult = DoNotDisturbResult.done;
    await tester.pump(FocusDoNotDisturbViewModel.retryInterval);
    await tester.pump(FocusDoNotDisturbViewModel.retryInterval);

    expect(service.calls, ['off', 'off']);
  });

  testWidgets('conta se a pessoa saiu enquanto o Mac era silenciado', (
    tester,
  ) async {
    await build();
    service.didClickAway = true;
    await go(tester, FocusStatus.running);

    expect(viewModel.state.clickedAway, isTrue);
    expect(viewModel.state.isApplying, isFalse);
  });

  testWidgets('quem espera não fica preso a uma resposta que não vem', (
    tester,
  ) async {
    await build();
    service.onGate = Completer<void>();
    viewModel.follow(session(FocusStatus.running));
    await tester.pump();

    var released = false;
    unawaited(viewModel.release().then((_) => released = true));
    await tester.pump(FocusDoNotDisturbViewModel.patience);

    expect(released, isTrue);
  });

  testWidgets('fechar o app no meio do foco desliga', (tester) async {
    await build();
    await go(tester, FocusStatus.running);
    await viewModel.release();

    expect(service.calls, ['on', 'off']);
  });

  testWidgets('o segundo que bate durante a saída não religa', (tester) async {
    await build();
    await go(tester, FocusStatus.running);
    final releasing = viewModel.release();
    viewModel.follow(session(FocusStatus.running));
    await releasing;
    await go(tester, FocusStatus.running);

    expect(service.calls, ['on', 'off']);

    // A atualização falhou e o app ficou: o foco seguinte volta a silenciar.
    await go(tester, FocusStatus.finished);
    await go(tester, FocusStatus.running);
    expect(service.calls, ['on', 'off', 'on']);
  });

  testWidgets('na abertura, desfaz o que uma queda deixou', (tester) async {
    await build();
    await viewModel.recover();

    expect(service.calls, ['off']);
  });

  test('mexer no Hub não desfaz a escolha do painel', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = FocusSettingsRepository(
      await SharedPreferences.getInstance(),
    );
    final openInHub = repository.load();
    expect(repository.loadDoNotDisturb(), isTrue);

    await repository.saveDoNotDisturb(false);
    await repository.save(openInHub.copyWith(focusMinutes: 45));

    expect(repository.loadDoNotDisturb(), isFalse);
  });
}
