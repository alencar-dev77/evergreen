import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'hub_detail_view_model.dart';
import 'hub_intro_view_model.dart';
import 'onboarding_view_model.dart';
import 'release_highlights_view_model.dart';
import 'updates_view_model.dart';

/// Se o Hub sai de cena quando o Evergreen sai da frente (#194).
///
/// Preferência é de passagem, como os painéis: quem foi para outro aplicativo
/// não quer reencontrar a janela aberta atrás das outras depois. Fica quando
/// ela ainda está servindo para alguma coisa — ver [canLeave].
///
/// O estado é uma coisa só: o macOS foi chamado a pedir uma permissão, e a
/// resposta ainda não veio.
final hubPresenceProvider = NotifierProvider<HubPresenceViewModel, bool>(
  HubPresenceViewModel.new,
);

class HubPresenceViewModel extends Notifier<bool> {
  Timer? _expiry;

  @override
  bool build() {
    ref.onDispose(() => _expiry?.cancel());
    return false;
  }

  /// Uma permissão vai ser pedida: sair agora é ir respondê-la.
  ///
  /// Marcado no pedido, e não pela duração dele: a Gravação de Tela e a
  /// Acessibilidade respondem na hora, com a pessoa ainda a caminho dos
  /// Ajustes — e é ao voltar de lá que ela precisa encontrar a tela.
  ///
  /// [atMost] é para quem não tem como saber se o macOS vai perguntar: sem
  /// pergunta, a espera sem prazo seguraria a janela na saída seguinte.
  void waitForSystem({Duration? atMost}) {
    _expiry?.cancel();
    _expiry = atMost == null ? null : Timer(atMost, systemAnswered);
    state = true;
  }

  /// A permissão já estava dada, ou a pessoa voltou a mexer no Hub.
  ///
  /// Mexer, e não só o Evergreen voltar para a frente: o mouse passando por
  /// cima do Hub já o ativa, e quem está nos Ajustes passa por ele sem querer.
  void systemAnswered() {
    _expiry?.cancel();
    _expiry = null;
    state = false;
  }

  /// Nada no Hub pede que ele continue na tela.
  ///
  /// Ficam: a leitura aberta (consultar a reunião enquanto se escreve noutro
  /// aplicativo é o uso dela), a abertura, a apresentação e as novidades, que
  /// ainda não terminaram, a versão nova, que pode estar baixando, e a permissão em
  /// andamento. Diálogo por cima é a tela que sabe: ele é uma rota.
  bool get canLeave =>
      !state &&
      ref.read(hubDetailProvider) == null &&
      ref.read(appDetailProvider) == null &&
      !ref.read(hubIntroViewModelProvider) &&
      !ref.read(onboardingViewModelProvider).visible &&
      ref.read(releaseHighlightsViewModelProvider).isEmpty &&
      !ref.read(updatePresentationProvider);
}
