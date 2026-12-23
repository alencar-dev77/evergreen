import 'package:evergreen/core/window/hub_destination.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// O destino de uma abertura do Hub.
///
/// Ele atravessa dois engines pelo disco, e é **gasto ao ser lido**: é o pedido
/// de uma abertura, não uma preferência de onde o Hub abre. Sem isso, quem
/// fechasse uma reunião cairia no Echo pelo resto da instalação.
void main() {
  // O aviso pelo canal precisa do binding para ser **tentado** — e, sem lado
  // nativo, ele falha e é engolido, que é exatamente o caminho de quando o Hub
  // ainda não subiu.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('sem pedido, não há destino', () async {
    expect(await HubDestination.take(), isNull);
  });

  test('o destino pedido é lido uma vez, e some', () async {
    await HubDestination.request('echo');

    expect(await HubDestination.take(), (
      moduleId: 'echo',
      tab: null,
      itemId: null,
    ));
    expect(await HubDestination.take(), isNull);
  });

  test('a aba e o item vão junto com o módulo', () async {
    await HubDestination.request('echo', tab: 'Reuniões', itemId: 42);

    expect(await HubDestination.take(), (
      moduleId: 'echo',
      tab: 'Reuniões',
      itemId: 42,
    ));
  });

  test('só a aba, sem item', () async {
    await HubDestination.request('echo', tab: 'Ajustes');

    expect(await HubDestination.take(), (
      moduleId: 'echo',
      tab: 'Ajustes',
      itemId: null,
    ));
  });

  test('um item que não é número não derruba a abertura', () async {
    SharedPreferences.setMockInitialValues({
      'hub.pending_module': 'echo/Reuniões/x',
    });

    expect(await HubDestination.take(), (
      moduleId: 'echo',
      tab: 'Reuniões',
      itemId: null,
    ));
  });

  test('os destinos do aplicativo passam inteiros', () async {
    await HubDestination.request(HubDestination.uninstall);

    expect((await HubDestination.take())?.moduleId, HubDestination.uninstall);
  });

  test('o último pedido vence', () async {
    await HubDestination.request('echo');
    await HubDestination.request('focus');

    expect((await HubDestination.take())?.moduleId, 'focus');
  });
}
