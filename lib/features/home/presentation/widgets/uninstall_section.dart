import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/system/do_not_disturb_service.dart';
import '../../../../shared/widgets/eg_button.dart';
import '../viewmodels/hub_presence_view_model.dart';
import '../../../../shared/widgets/eg_confirm_dialog.dart';
import '../../../../shared/widgets/eg_settings_card.dart';
import '../../../../shared/widgets/eg_settings_row.dart';

/// Desinstalar o Evergreen, no fim da tela do aplicativo.
///
/// Por último, e no cartão "Sem volta", pela ordem dos tópicos: ação
/// destrutiva vem depois de tudo o que se configura. A outra porta é o item do
/// menu da barra, que cai aqui com a pergunta já aberta — para quem quer tirar
/// o app sem procurar onde.
class UninstallSection extends ConsumerWidget {
  const UninstallSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return EgSettingsCard(
      title: 'Sem volta',
      tone: EgCardTone.destructive,
      children: [
        EgSettingsRow(
          label: 'Desinstalar o Evergreen',
          description:
              'Apaga tudo o que ele guardou, tira o app dos Ajustes do '
              'Sistema e manda ele para o Lixo.',
          trailing: EgButton.destructive(
            label: 'Desinstalar',
            onPressed: () => unawaited(confirmUninstall(context, ref)),
          ),
        ),
      ],
    );
  }
}

/// Pergunta e, com o sim, desinstala.
///
/// Fora do widget porque são duas as portas: o botão da seção e o destino do
/// Hub pedido pelo menu da barra (`HubDestination.uninstall`).
///
/// A mensagem lista o que vai, e não um "todos os dados": quem desinstala para
/// reinstalar precisa saber que os backups vão junto — eles moram na pasta do
/// aplicativo —, e é antes da pergunta que se guarda um.
Future<void> confirmUninstall(BuildContext context, WidgetRef ref) async {
  // Uma pergunta só, venha de qual porta vier: o botão com a pergunta aberta
  // e o item do menu clicado por cima empilhariam dois diálogos — e cancelar
  // pediria dois cliques.
  if (_asking) return;
  _asking = true;

  // Antes da pergunta: enquanto ela está aberta, um destino de módulo pode
  // tirar a tela do aplicativo da árvore, e um `ref.read` de widget
  // desmontado lança — o sim não desinstalaria nada.
  final service = ref.read(uninstallServiceProvider);
  final doNotDisturb = ref.read(doNotDisturbServiceProvider);
  final hub = ref.read(hubPresenceProvider.notifier);
  final navigator = Navigator.of(context, rootNavigator: true);
  try {
    final confirmed = await EgConfirmDialog.show(
      context,
      title: 'Desinstalar o Evergreen?',
      message:
          'O histórico do Pin, as sessões, as anotações, as reuniões, os '
          'backups e as preferências são apagados. O Evergreen sai dos itens '
          'de início e das permissões dos Ajustes do Sistema, vai para o Lixo '
          'e fecha. Para guardar um backup, copie a pasta antes.',
      confirmLabel: 'Desinstalar',
    );
    if (!confirmed) return;

    // Sem o app, ninguém mais desligaria o Não Perturbe que o Focus ligou.
    // A Central de Controle pode tirar o Evergreen da frente, e o Hub sairia
    // de cena levando o aviso abaixo.
    hub.waitForSystem();
    final silence = await doNotDisturb.turnOff();
    if (silence != DoNotDisturbResult.done) {
      if (!navigator.mounted) return;
      final anyway = await EgConfirmDialog.show(
        navigator.context,
        title: 'O Não Perturbe continua ligado',
        message:
            'O Focus o ligou, e o macOS não deixou o Evergreen desligar. '
            'Desligue na Central de Controle: sem o app, ele fica ligado até '
            'você mudar.',
        confirmLabel: 'Desinstalar assim mesmo',
      );
      if (!anyway) return;
    }
    await service.uninstall();
  } finally {
    hub.systemAnswered();
    _asking = false;
  }
}

/// A pergunta de desinstalar está na tela. Ver [confirmUninstall].
bool _asking = false;
