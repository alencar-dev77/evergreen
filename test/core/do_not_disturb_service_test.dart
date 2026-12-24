import 'package:evergreen/core/system/do_not_disturb_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// O canal de verdade, com o lado nativo imitado.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('do_not_disturb');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answer(Object? Function(MethodCall call) handler) => messenger
      .setMockMethodCallHandler(channel, (call) async => handler(call));

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('cada resposta do nativo vira o resultado certo', () async {
    for (final (text, result) in [
      ('on', DoNotDisturbResult.done),
      ('already', DoNotDisturbResult.alreadyOn),
      ('accessibility', DoNotDisturbResult.accessibility),
      ('locked', DoNotDisturbResult.locked),
      ('unavailable:icon', DoNotDisturbResult.unavailable),
    ]) {
      answer((_) => text);
      expect(await NativeDoNotDisturbService().turnOn(), result);
    }
  });

  test('ligar e desligar chamam métodos diferentes', () async {
    final calls = <String>[];
    answer((call) {
      calls.add(call.method);
      return 'off';
    });
    final service = NativeDoNotDisturbService();

    await service.turnOn();
    expect(await service.turnOff(), DoNotDisturbResult.done);

    expect(calls, ['turnOn', 'turnOff']);
  });

  test('falha do canal e falta do lado nativo não estouram', () async {
    expect(
      await NativeDoNotDisturbService().turnOn(),
      DoNotDisturbResult.unavailable,
    );
    expect(await NativeDoNotDisturbService().clickedAway(), isFalse);

    answer((_) => throw PlatformException(code: 'x'));
    expect(
      await NativeDoNotDisturbService().turnOff(),
      DoNotDisturbResult.unavailable,
    );
  });
}
