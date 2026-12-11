import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Um lugar da tela do aplicativo que outra tela do Hub pediu para mostrar.
enum AppScreenTarget {
  /// O cartão "Modelo local" — onde mora o "Ligar" do LM Studio.
  localModel,
}

final appScreenRequestProvider =
    NotifierProvider<AppScreenRequest, AppScreenTarget?>(AppScreenRequest.new);

/// O pedido de ir para a tela do aplicativo, num ponto dela.
///
/// Fica de pé até a tela do aplicativo o atender: quem pede está noutra tela,
/// e a do aplicativo só nasce **depois** de o Hub trocar para ela — um aviso
/// que passasse na hora chegaria antes de haver quem o ouvisse.
///
/// Existe para o "Resumir" do Echo com o LM Studio desligado: o "Ligar" é um
/// ponto só no aplicativo inteiro (é o único lugar em que o Evergreen abre o
/// processo de outro programa), então quem precisa dele é levado até lá, em
/// vez de ganhar um segundo botão.
class AppScreenRequest extends Notifier<AppScreenTarget?> {
  @override
  AppScreenTarget? build() => null;

  void show(AppScreenTarget target) => state = target;

  /// Devolve o pedido em aberto e o dá por atendido.
  AppScreenTarget? take() {
    final target = state;
    state = null;
    return target;
  }
}
