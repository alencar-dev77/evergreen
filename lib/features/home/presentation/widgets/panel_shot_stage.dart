import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../core/design/app_metrics.dart';
import '../../../../core/design/eg_tokens.dart';

/// O print de um painel sobre o palco que vai do preto ao verde da marca — o
/// da apresentação de boas-vindas e o das novidades.
///
/// O print entra pelo topo e **vaza pela base do palco**, em vez de ser
/// reduzido até caber inteiro. É o que mantém o texto do painel legível: o do
/// Pin tem 467px de altura, e espremê-lo num palco de 340 transformaria a
/// interface em textura. O que interessa está em cima de qualquer maneira — o
/// cabeçalho, o cronômetro, o campo de busca.
///
/// Só estas duas telas têm um gradiente feito para ser visto como gradiente —
/// ver `EgGradients.onboardingStage`.
class PanelShotStage extends StatelessWidget {
  const PanelShotStage({
    super.key,
    required this.image,
    required this.imageWidth,
    required this.imageHeight,
    required this.height,
  });

  final String image;

  /// O tamanho natural do print: o palco reduz, mas nunca amplia.
  final double imageWidth;
  final double imageHeight;

  final double height;

  static const width = 620.0;

  /// Respiro entre a borda do palco e o print. Assimétrico de propósito: o
  /// print encosta na base porque vaza por ela.
  static const _inset = EdgeInsets.only(
    left: AppSpacing.huge,
    right: AppSpacing.huge,
    top: AppSpacing.huge,
  );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: context.eg.shapes.panelAll,
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: context.eg.gradients.onboardingStage,
                ),
              ),
            ),
            Positioned(
              left: _inset.left,
              right: _inset.right,
              top: _topOf(width - _inset.horizontal),
              // Sem `bottom`: a imagem fica com a altura natural e o recorte do
              // palco corta o excedente.
              child: LayoutBuilder(
                builder: (context, constraints) => Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: math.min(imageWidth, constraints.maxWidth),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        // Vinte e dois, e não um token de raio: este canto é o
                        // do **print**, que já vem arredondado dentro do
                        // arquivo (o recorte usa o raio do painel no golden).
                        // A sombra precisa acompanhar aquele canto, não o que o
                        // tema em vigor usaria — ela é a sombra da imagem, não
                        // de um painel desenhado aqui.
                        borderRadius: const BorderRadius.all(
                          Radius.circular(22),
                        ),
                        boxShadow: context.eg.elevations.floatingPanel,
                      ),
                      child: Image.asset(
                        image,
                        fit: BoxFit.fitWidth,
                        alignment: Alignment.topCenter,
                        // O print é um retrato da interface, não conteúdo: o
                        // leitor de tela ouve o nome e a frase logo abaixo, que
                        // dizem a mesma coisa melhor.
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Onde o print começa dentro do palco.
  ///
  /// Cabendo de pé, ele é centralizado na sobra; não cabendo, encosta no topo e
  /// sangra pela base. É o que evita as duas feiuras opostas: um print curto
  /// colado no teto com um vazio verde embaixo, e um print alto reduzido até a
  /// interface virar textura.
  double _topOf(double available) {
    final escala = math.min(1.0, available / imageWidth);
    final altura = imageHeight * escala;
    final sobra = height - _inset.top - altura;
    return _inset.top + math.max(0.0, sobra / 2);
  }
}
