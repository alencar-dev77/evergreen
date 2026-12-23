import 'package:flutter/widgets.dart';

import '../../../../core/design/app_metrics.dart';
import '../../../../core/design/eg_tokens.dart';
import '../../../../shared/widgets/eg_background.dart';
import '../../../../shared/widgets/eg_button.dart';
import '../../../../shared/widgets/eg_hint_bar.dart';
import '../../models/release_highlight.dart';
import 'panel_shot_stage.dart';

/// As novidades, na primeira abertura do Hub depois de atualizar.
///
/// Uma tela só, com tudo à vista, e não um passo por destaque: quem atualizou
/// já usa o app e quer saber o que mudou, não ser conduzido. Quem decide o que
/// aparece é o `ReleaseHighlightsViewModel`.
class HubHighlights extends StatelessWidget {
  const HubHighlights({
    super.key,
    required this.highlights,
    required this.version,
    required this.onClose,
  });

  final List<ReleaseHighlight> highlights;

  /// A versão instalada, já escrita como na interface ("v1.8.0").
  final String version;

  final Future<void> Function() onClose;

  @override
  Widget build(BuildContext context) {
    final eg = context.eg;

    return EgBackground(
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.xxxl,
                  horizontal: AppSpacing.huge,
                ),
                child: SizedBox(
                  width: PanelShotStage.width,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('O que há de novo', style: eg.text.display),
                      if (version.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          version,
                          style: eg.text.monoSmall.copyWith(
                            color: eg.colors.textTertiary,
                          ),
                        ),
                      ],
                      for (final highlight in highlights) ...[
                        const SizedBox(height: AppSpacing.xxl),
                        _Highlight(highlight),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Fora da rolagem: com muitos destaques, a saída continua à vista.
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
            child: SizedBox(
              width: 200,
              child: EgButton(
                label: 'Continuar',
                onPressed: onClose,
                expand: true,
                autofocus: true,
              ),
            ),
          ),
          EgHintBar(
            hints: const [
              EgHint(keys: ['enter'], label: 'continuar'),
            ],
            trailing: EgHint(
              keys: const ['esc'],
              label: 'fechar',
              onTap: onClose,
            ),
          ),
        ],
      ),
    );
  }
}

class _Highlight extends StatelessWidget {
  const _Highlight(this.highlight);

  final ReleaseHighlight highlight;

  @override
  Widget build(BuildContext context) {
    final eg = context.eg;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (highlight.image case final image?) ...[
          PanelShotStage(
            image: image.asset,
            imageWidth: image.width,
            imageHeight: image.height,
            height: 224,
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
        Text(highlight.title, style: eg.text.bodyStrong),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          highlight.line,
          style: eg.text.body.copyWith(color: eg.colors.textSecondary),
        ),
      ],
    );
  }
}
