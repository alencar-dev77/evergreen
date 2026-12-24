import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/system/do_not_disturb_service.dart';
import '../../data/focus_settings_repository.dart';
import 'focus_timer_state.dart';

final focusDoNotDisturbProvider =
    NotifierProvider<FocusDoNotDisturbViewModel, FocusDoNotDisturbState>(
      FocusDoNotDisturbViewModel.new,
    );

/// O que o macOS não deixou fazer da última vez. Sem isto, o painel prometeria
/// um silêncio que não houve, ou esconderia um que ficou.
enum DoNotDisturbIssue { none, didNotTurnOn, didNotTurnOff }

@immutable
class FocusDoNotDisturbState {
  const FocusDoNotDisturbState({
    required this.isEnabled,
    this.isApplying = false,
    this.clickedAway = false,
    this.issue = DoNotDisturbIssue.none,
  });

  /// O interruptor do painel.
  final bool isEnabled;

  /// A Central de Controle está sendo operada agora. Ela toma o teclado do
  /// painel por um instante, e isso não é a pessoa indo embora.
  final bool isApplying;

  /// Durante a última operação, a pessoa clicou em outro app.
  final bool clickedAway;

  final DoNotDisturbIssue issue;

  FocusDoNotDisturbState copyWith({
    bool? isEnabled,
    bool? isApplying,
    bool? clickedAway,
    DoNotDisturbIssue? issue,
  }) => FocusDoNotDisturbState(
    isEnabled: isEnabled ?? this.isEnabled,
    isApplying: isApplying ?? this.isApplying,
    clickedAway: clickedAway ?? this.clickedAway,
    issue: issue ?? this.issue,
  );
}

/// Liga o Não Perturbe do macOS quando o foco começa e o desliga quando acaba.
///
/// Vive no engine da janela 0, como o cronômetro. Quem lhe conta as mudanças da
/// sessão é o `EvergreenBootstrap`; o que elas querem dizer é decidido aqui.
///
/// **Um pedido por vez, e vale o último.** Operar a Central de Controle leva um
/// ou dois segundos, tempo de sobra para alguém iniciar, pausar e retomar.
/// Enquanto um pedido corre, os outros só marcam que é preciso olhar de novo.
class FocusDoNotDisturbViewModel extends Notifier<FocusDoNotDisturbState> {
  /// De quanto em quanto se tenta desligar de novo.
  static const retryInterval = Duration(seconds: 15);

  /// Quantas vezes se tenta desligar antes de desistir e avisar no painel: cada
  /// uma abre a Central de Controle na frente de quem está trabalhando.
  ///
  /// Com a tela bloqueada — o foco que acaba com a pessoa longe do Mac — não
  /// conta: ali nada se abre, e a espera é até ela voltar.
  static const maxAttempts = 3;

  /// Quanto alguém espera por aqui antes de seguir sem a resposta.
  static const patience = Duration(seconds: 5);

  late final FocusSettingsRepository _settings;
  late final DoNotDisturbService _service;

  FocusTimerState? _session;

  /// O que está valendo no sistema por nossa conta. `null` é não saber: o
  /// desligar falhou, ou o app acabou de abrir.
  bool? _applied = false;

  int _failedAttempts = 0;

  /// O app vai fechar. O cronômetro ainda bate enquanto a saída acontece, e
  /// esses segundos não podem religar o que se desligou.
  ///
  /// Vale até a sessão mudar de verdade: uma atualização que falha não fecha o
  /// app, e o foco seguinte volta a silenciar o Mac.
  bool _isReleased = false;

  bool _isStale = false;
  Future<void>? _running;
  Timer? _retry;

  @override
  FocusDoNotDisturbState build() {
    _settings = ref.watch(focusSettingsRepositoryProvider);
    _service = ref.watch(doNotDisturbServiceProvider);
    ref.onDispose(() => _retry?.cancel());

    return FocusDoNotDisturbState(isEnabled: _settings.loadDoNotDisturb());
  }

  Future<void> setEnabled(bool value) async {
    state = state.copyWith(isEnabled: value, issue: DoNotDisturbIssue.none);
    await _settings.saveDoNotDisturb(value);
  }

  /// A sessão mudou. Chamado a cada segundo dela; só a troca de fase ou de
  /// estado interessa.
  void follow(FocusTimerState session) {
    final previous = _session;
    _session = session;
    if (previous?.status == session.status &&
        previous?.phase == session.phase) {
      return;
    }
    _isReleased = false;
    _reconcile();
  }

  /// Desliga o que ficou ligado de uma abertura que não terminou direito.
  ///
  /// Pelo mesmo caminho do fim do foco, com as mesmas tentativas: no login a
  /// tela pode estar bloqueada, ou a Central de Controle ainda não ter subido.
  Future<void> recover() {
    _applied = null;
    _reconcile();
    return settled();
  }

  /// O app vai fechar: desliga, sem segurar a saída por mais que [patience].
  Future<void> release() {
    _isReleased = true;
    _reconcile();
    return settled();
  }

  /// Espera o pedido em curso, até [patience].
  Future<void> settled() async {
    await _running?.timeout(patience, onTimeout: () {});
  }

  void _reconcile() {
    _isStale = true;
    _running ??= _run();
  }

  Future<void> _run() async {
    // Uma volta do laço de eventos antes de começar: sem ela, `_running` seria
    // zerado por uma execução que terminasse antes de ele ser atribuído.
    await null;
    try {
      while (_isStale) {
        _isStale = false;
        final wanted = await _wanted();
        if (_isStale || wanted == _applied) continue;
        await _apply(wanted);
      }
    } finally {
      _running = null;
    }
  }

  Future<void> _apply(bool wanted) async {
    _retry?.cancel();
    state = state.copyWith(isApplying: true, clickedAway: false);
    var clickedAway = false;
    try {
      if (wanted) {
        await _turnOn();
      } else {
        await _turnOff();
      }
      clickedAway = await _service.clickedAway();
    } finally {
      state = state.copyWith(isApplying: false, clickedAway: clickedAway);
    }
  }

  Future<void> _turnOn() async {
    final result = await _service.turnOn();
    // Mesmo sem sucesso: tenta-se uma vez por foco, e não a cada retomada.
    _applied = true;
    _failedAttempts = 0;
    state = state.copyWith(
      issue: result == DoNotDisturbResult.unavailable
          ? DoNotDisturbIssue.didNotTurnOn
          : DoNotDisturbIssue.none,
    );
  }

  Future<void> _turnOff() async {
    final result = await _service.turnOff();
    if (result == DoNotDisturbResult.done) {
      _applied = false;
      _failedAttempts = 0;
      if (state.issue == DoNotDisturbIssue.didNotTurnOff) {
        state = state.copyWith(issue: DoNotDisturbIssue.none);
      }
      return;
    }

    _applied = null;
    if (result != DoNotDisturbResult.locked &&
        ++_failedAttempts >= maxAttempts) {
      _failedAttempts = 0;
      state = state.copyWith(issue: DoNotDisturbIssue.didNotTurnOff);
      return;
    }
    _retry = Timer(retryInterval, _reconcile);
  }

  /// O Mac deveria estar em silêncio agora?
  Future<bool> _wanted() async {
    final session = _session;
    if (_isReleased ||
        session == null ||
        !session.isActive ||
        !session.phase.isFocus) {
      return false;
    }

    // A opção do Pausar é mudada no Hub, que é outro engine.
    await _settings.reload();
    if (!_settings.loadDoNotDisturb()) return false;

    return session.status == FocusStatus.running ||
        !_settings.load().unsilenceOnPause;
  }
}
