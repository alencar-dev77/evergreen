import 'dart:async';

import 'package:evergreen/core/system/do_not_disturb_service.dart';

/// Um Não Perturbe que só anota o que lhe pediram.
class FakeDoNotDisturbService implements DoNotDisturbService {
  final calls = <String>[];

  DoNotDisturbResult onResult = DoNotDisturbResult.done;
  DoNotDisturbResult offResult = DoNotDisturbResult.done;

  bool didClickAway = false;

  /// Segura o `turnOn` até o teste soltar — a Central de Controle demora.
  Completer<void>? onGate;

  @override
  Future<DoNotDisturbResult> turnOn() async {
    calls.add('on');
    await onGate?.future;
    return onResult;
  }

  @override
  Future<DoNotDisturbResult> turnOff() async {
    calls.add('off');
    return offResult;
  }

  @override
  Future<bool> clickedAway() async => didClickAway;
}
