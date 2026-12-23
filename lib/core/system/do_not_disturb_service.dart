import 'package:flutter/services.dart';

import '../diagnostics/app_log.dart';

/// Em que deu ligar ou desligar o Não Perturbe do macOS.
enum DoNotDisturbResult {
  /// Feito: ligado por nós, ou nada nosso ligado.
  done,

  /// Já havia um Foco ligado, e ele é de quem usa: nada mudou.
  alreadyOn,

  /// Falta a permissão de Acessibilidade.
  accessibility,

  /// A tela está bloqueada, e a Central de Controle não abre. Dá para tentar
  /// de novo depois.
  locked,

  /// O macOS não deixou, ou não há lado nativo (em teste).
  unavailable,
}

/// O Não Perturbe do macOS.
///
/// Interface pelo motivo da `KeyboardLockService`: quando ligar e desligar é
/// verificado em teste sem mexer nas notificações de quem roda a suíte.
abstract interface class DoNotDisturbService {
  Future<DoNotDisturbResult> turnOn();

  /// Desliga **só** o que o [turnOn] ligou, mesmo que tenha sido noutra
  /// abertura do app. Sem nada nosso ligado, não faz nada.
  Future<DoNotDisturbResult> turnOff();

  /// Se a pessoa clicou em outro app enquanto a última das duas corria: o
  /// painel que perdeu o teclado nesse meio não deve tomá-lo de volta.
  Future<bool> clickedAway();
}

/// Implementação real, sobre o canal `do_not_disturb` do Runner
/// (`DoNotDisturbChannel.swift`).
class NativeDoNotDisturbService implements DoNotDisturbService {
  NativeDoNotDisturbService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const _channelName = 'do_not_disturb';

  final MethodChannel _channel;

  @override
  Future<DoNotDisturbResult> turnOn() => _invoke('turnOn');

  @override
  Future<DoNotDisturbResult> turnOff() => _invoke('turnOff');

  @override
  Future<bool> clickedAway() async {
    try {
      return await _channel.invokeMethod<bool>('clickedAway') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      AppLog.channelError(_channelName, 'clickedAway', error);
      return false;
    }
  }

  Future<DoNotDisturbResult> _invoke(String method) async {
    try {
      final answer = await _channel.invokeMethod<String>(method);
      final result = switch (answer) {
        'on' || 'off' => DoNotDisturbResult.done,
        'already' => DoNotDisturbResult.alreadyOn,
        'accessibility' => DoNotDisturbResult.accessibility,
        'locked' => DoNotDisturbResult.locked,
        _ => DoNotDisturbResult.unavailable,
      };
      // Uma versão do macOS que mude a Central de Controle falha aqui, em
      // silêncio para quem usa: o registro é o único lugar em que aparece.
      if (result == DoNotDisturbResult.unavailable) {
        // `answer` é o passo em que parou (`unavailable:icon`).
        AppLog.info(_channelName, '$method: $answer');
      }
      return result;
    } on MissingPluginException {
      return DoNotDisturbResult.unavailable;
    } on PlatformException catch (error) {
      AppLog.channelError(_channelName, method, error);
      return DoNotDisturbResult.unavailable;
    }
  }
}
