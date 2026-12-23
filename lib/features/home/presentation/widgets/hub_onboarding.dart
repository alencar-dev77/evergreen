import 'package:flutter/widgets.dart';

import '../../../../core/design/app_metrics.dart';
import '../../../../core/design/eg_tokens.dart';
import '../../../../shared/widgets/eg_background.dart';
import '../../../../shared/widgets/eg_button.dart';
import '../../../../shared/widgets/eg_hint_bar.dart';
import '../../../../shared/widgets/eg_key_cap.dart';
import '../../models/onboarding_step.dart';
import 'panel_shot_stage.dart';

/// A apresentação de boas-vindas: um painel do Evergreen por vez, com o print
/// do painel de verdade sobre um palco que vai do preto ao verde da marca.
///
/// Roda uma vez por instalação, e quando alguém a pede de novo. Quem decide é o `OnboardingViewModel`; este
/// widget só desenha o passo que recebe e avisa quando alguém avança, volta ou
/// desiste.
class HubOnboarding extends StatelessWidget {
  const HubOnboarding({
    super.key,
    required this.step,
    required this.index,
    required this.total,
    required this.onNext,
    required this.onPrevious,
    required this.onSkip,
  });

  final OnboardingStep step;
  final int index;
  final int total;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onSkip;

  bool get _isLast => index == total - 1;

  @override
  Widget build(BuildContext context) {
    return EgBackground(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.xxxl,
                  horizontal: AppSpacing.huge,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PanelShotStage(
                      image: step.image,
                      imageWidth: step.imageWidth,
                      imageHeight: step.imageHeight,
                      height: 320,
                    ),
                    const SizedBox(height: AppSpacing.xxxl),
                    _title(context),
                    const SizedBox(height: AppSpacing.md),
                    _line(context),
                    const SizedBox(height: AppSpacing.xxxl),
                    _footer(context),
                  ],
                ),
              ),
            ),
          ),
          EgHintBar(
            hints: [
              const EgHint(keys: ['enter'], label: 'próximo'),
              if (index > 0)
                EgHint(keys: const ['←'], label: 'voltar', onTap: onPrevious),
            ],
            trailing: EgHint(
              keys: const ['esc'],
              label: 'pular',
              onTap: onSkip,
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(step.module.name, style: context.eg.text.display),
        const SizedBox(width: AppSpacing.md),
        EgKeyCap(step.shortcut),
      ],
    );
  }

  Widget _line(BuildContext context) {
    return SizedBox(
      width: 480,
      child: Text(
        step.line,
        textAlign: TextAlign.center,
        style: context.eg.text.body.copyWith(
          color: context.eg.colors.textSecondary,
        ),
      ),
    );
  }

  Widget _footer(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _dots(context),
        const SizedBox(height: AppSpacing.xxl),
        SizedBox(
          width: 200,
          child: EgButton(
            label: _isLast ? 'Começar' : 'Próximo',
            onPressed: onNext,
            expand: true,
            autofocus: true,
          ),
        ),
      ],
    );
  }

  /// Quantos passos faltam. Sem número escrito: numa sequência de seis, contar
  /// pontos é mais rápido que ler "3 de 6".
  Widget _dots(BuildContext context) {
    return Semantics(
      label: 'Passo ${index + 1} de $total',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < total; i++)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xxxs + 1,
              ),
              child: AnimatedContainer(
                duration: AppDurations.movement(context, AppDurations.fast),
                curve: AppDurations.curve,
                width: i == index ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == index
                      ? context.eg.colors.accent
                      : context.eg.colors.pressed,
                  borderRadius: const BorderRadius.all(Radius.circular(3)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
