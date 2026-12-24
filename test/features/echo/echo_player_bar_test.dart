import 'package:evergreen/core/design/app_theme.dart';
import 'package:evergreen/features/echo/presentation/widgets/echo_player_bar.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A barra de tempo para quem usa o leitor de tela: um controle deslizante, com
/// a posição lida e as ações de avançar e voltar.
void main() {
  late List<int> seeks;

  setUp(() => seeks = []);

  Future<void> pump(
    WidgetTester tester, {
    required int positionMs,
    int durationMs = 45 * 60 * 1000,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(),
      home: Scaffold(
        body: EchoScrubber(
          positionMs: positionMs,
          durationMs: durationMs,
          onSeek: seeks.add,
        ),
      ),
    ),
  );

  void perform(WidgetTester tester, SemanticsAction action) {
    final node = tester.getSemantics(find.byType(EchoScrubber));
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: action,
        viewId: tester.view.viewId,
        nodeId: node.id,
      ),
    );
  }

  testWidgets(
    'diz a posição e a duração, sem o clique que voltaria ao começo',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, positionMs: 724000);

      expect(
        tester.getSemantics(find.byType(EchoScrubber)),
        isSemantics(
          label: 'Posição do áudio',
          value: '12:04 de 45:00',
          increasedValue: '12:14 de 45:00',
          decreasedValue: '11:54 de 45:00',
          isSlider: true,
          hasIncreaseAction: true,
          hasDecreaseAction: true,
          hasTapAction: false,
        ),
      );

      handle.dispose();
    },
  );

  testWidgets('aumentar e diminuir andam dez segundos', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, positionMs: 60000);

    perform(tester, SemanticsAction.increase);
    perform(tester, SemanticsAction.decrease);

    expect(seeks, [70000, 50000]);
    handle.dispose();
  });

  testWidgets('nas pontas, não passa do começo nem do fim', (tester) async {
    final handle = tester.ensureSemantics();

    await pump(tester, positionMs: 4000, durationMs: 8000);
    perform(tester, SemanticsAction.decrease);
    perform(tester, SemanticsAction.increase);

    expect(seeks, [0, 8000]);
    handle.dispose();
  });

  testWidgets('sem duração, não oferece ação', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, positionMs: 0, durationMs: 0);

    expect(
      tester.getSemantics(find.byType(EchoScrubber)),
      isSemantics(
        label: 'Posição do áudio',
        hasIncreaseAction: false,
        hasDecreaseAction: false,
      ),
    );
    handle.dispose();
  });
}
