import 'package:shared_preferences/shared_preferences.dart';

/// Liga a apresentação de boas-vindas em **toda** abertura do Hub.
///
/// É uma alavanca de desenvolvimento, e nasce `false` de propósito: a
/// apresentação é para quem acabou de instalar, e roda uma vez só. Ligue aqui para trabalhar nela sem precisar apagar preferência
/// nenhuma; **não suba com `true`**.
///
/// Ligada, ela também impede que a apresentação se marque como vista — senão
/// desligá-la depois deixaria você sem conseguir vê-la de novo pelo caminho
/// normal.
const bool kAlwaysShowOnboarding = false;

/// Guarda se a apresentação de boas-vindas já foi vista.
///
/// **Uma vez por instalação**, e não por build como a abertura animada
/// (`HubIntroRepository`): quem atualiza já conhece os painéis, e o que mudou
/// é assunto das novidades (`ReleaseHighlight`). Para rever, a tela do
/// aplicativo tem um botão.
///
/// A chave é da época em que a régua era a build, e por isso guarda um
/// carimbo: ele diz em qual build a apresentação foi vista, mas o que decide é
/// a chave existir — é o que poupa quem já a viu em qualquer versão anterior.
class OnboardingRepository {
  OnboardingRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _seenBuildKey = 'app.onboarding_seen_build';

  bool get shouldShow =>
      kAlwaysShowOnboarding || !_prefs.containsKey(_seenBuildKey);

  /// Gravado quando a apresentação termina ou é pulada — os dois contam como
  /// "já vi". Pular é uma resposta, não um adiamento: quem fecha a apresentação
  /// está dizendo que não quer, e reabri-la sozinha seria não escutar.
  Future<void> markSeen(String stamp) async {
    if (kAlwaysShowOnboarding) return;
    await _prefs.setString(_seenBuildKey, stamp);
  }
}
