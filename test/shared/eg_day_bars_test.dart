import 'package:evergreen/core/design/app_theme.dart';
import 'package:evergreen/shared/widgets/eg_day_bars.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('cada barra diz o dia e o tempo ao leitor de tela', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(
          body: EgDayBars(
            values: const [Duration(hours: 1, minutes: 20), Duration.zero],
            labels: const ['seg', 'ter'],
            highlight: 0,
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('seg, 1h 20min'), findsOneWidget);
    expect(find.bySemanticsLabel('ter, 0 min'), findsOneWidget);
    // A sigla desenhada não é lida uma segunda vez.
    expect(find.bySemanticsLabel('seg'), findsNothing);

    handle.dispose();
  });
}
