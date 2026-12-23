import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design/app_metrics.dart';
import '../../../../shared/widgets/eg_button.dart';
import '../../../../shared/widgets/eg_settings_row.dart';
import '../../../pin/presentation/viewmodels/accessibility_permission_view_model.dart';
import '../viewmodels/focus_do_not_disturb_view_model.dart';

/// O Não Perturbe da próxima sessão, na partida do painel do Focus.
///
/// Sem a permissão de Acessibilidade, a linha é também o convite para dá-la —
/// que se dispensa desligando o interruptor. A sessão começa do mesmo jeito.
class FocusDoNotDisturbRow extends ConsumerWidget {
  const FocusDoNotDisturbRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (isEnabled, issue) = ref.watch(
      focusDoNotDisturbProvider.select(
        (state) => (state.isEnabled, state.issue),
      ),
    );
    final isMissingPermission =
        isEnabled && !ref.watch(accessibilityPermissionProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EgSettingsRow.toggle(
          label: 'Não Perturbe',
          description: switch (issue) {
            // Primeiro o que ficou ligado: é o que ainda está acontecendo.
            DoNotDisturbIssue.didNotTurnOff =>
              'Não desligou da última vez. Desligue na Central de Controle.',
            _ when isMissingPermission =>
              'O macOS pede a permissão de Acessibilidade para o Evergreen '
                  'ligá-lo.',
            DoNotDisturbIssue.didNotTurnOn =>
              'Não ligou da última vez. Confira se o Foco está na Central de '
                  'Controle.',
            DoNotDisturbIssue.none =>
              'Cala as notificações do Mac durante o foco.',
          },
          value: isEnabled,
          onChanged: ref.read(focusDoNotDisturbProvider.notifier).setEnabled,
        ),
        if (isMissingPermission) ...[
          const SizedBox(height: AppSpacing.md),
          EgButton.secondary(
            label: 'Permitir',
            expand: true,
            // O pedido é do sistema, e esperar por ele não é trabalho — ver
            // `EchoPermissionRow`.
            onPressed: () => unawaited(
              ref.read(accessibilityPermissionProvider.notifier).request(),
            ),
          ),
        ],
      ],
    );
  }
}
