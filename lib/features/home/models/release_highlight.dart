/// Um destaque das novidades: o que mudou no Evergreen e aparece para quem
/// atualizou, uma vez.
///
/// Escrito à mão, na PR da mudança, e só para o que quem usa **vê**. O resto
/// já está no `CHANGELOG.md`, que o cartão de atualização mostra antes de
/// instalar; aqui, depois, cabe o que vale parar para olhar.
class ReleaseHighlight {
  const ReleaseHighlight({
    required this.id,
    required this.title,
    required this.line,
    this.image,
  });

  /// O que diz se a pessoa já viu este destaque — fixo, e nunca reaproveitado.
  ///
  /// Não é a versão porque a PR não sabe a dela: quem a decide é o bump, no
  /// merge. E quem pula versões vê o que perdeu sem ninguém comparar número.
  final String id;

  final String title;

  /// Uma ou duas frases. Diz onde a mudança está, e não como foi feita.
  final String line;

  /// Só para recurso novo ou mudança grande de layout; ajuste vai em texto.
  final HighlightImage? image;

  /// Do mais novo para o mais antigo, que é a ordem da tela.
  ///
  /// Tirar os antigos daqui é seguro: o que não está na lista não aparece para
  /// ninguém.
  static const all = <ReleaseHighlight>[
    ReleaseHighlight(
      id: 'pin-sigiloso',
      title: 'Senhas cobertas no Pin',
      line:
          'O que o seu gerenciador de senhas marca como sigiloso aparece '
          'coberto, com um olho para mostrar, e não é mais gravado no Mac.',
    ),
    ReleaseHighlight(
      id: 'focus-nao-perturbe',
      title: 'Não Perturbe durante o foco',
      line:
          'O Focus liga o Não Perturbe do Mac quando a sessão começa e o '
          'desliga no fim. O interruptor fica no painel, acima de "Iniciar '
          'foco".',
      image: HighlightImage(
        asset: 'assets/highlights/focus-nao-perturbe.png',
        width: 378,
        height: 224,
      ),
    ),
    ReleaseHighlight(
      id: 'echo-abrir-reuniao',
      title: 'Da gravação direto para a reunião',
      line:
          'No Echo, "Abrir no Hub" mostra a reunião que acabou de terminar, e '
          '"Ver reuniões" leva à lista de todas.',
    ),
    ReleaseHighlight(
      id: 'hub-sai-de-cena',
      title: 'As preferências saem da frente',
      line:
          'Ao passar para outro aplicativo, esta janela se esconde. Com uma '
          'reunião aberta para ler, ela fica.',
    ),
  ];
}

/// O print de um destaque: um recorte do painel, com dados de exemplo.
class HighlightImage {
  const HighlightImage({
    required this.asset,
    required this.width,
    required this.height,
  });

  final String asset;

  /// O tamanho em que o recorte aparece, em pontos. O arquivo tem o dobro, para
  /// a tela Retina.
  final double width;
  final double height;
}
