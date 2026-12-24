import 'package:evergreen/app/providers.dart';
import 'package:evergreen/core/design/app_theme.dart';
import 'package:evergreen/features/pin/models/clipboard_item.dart';
import 'package:evergreen/features/pin/presentation/views/pin_settings_view.dart';
import 'package:evergreen/shared/widgets/eg_confirm_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../home/fake_module_settings_notifier.dart';
import 'fake_clipboard_repository.dart';
import 'fake_pin_image_store.dart';

void main() {
  late FakeClipboardRepository repository;
  late SharedPreferences preferences;
  late FakeModuleSettingsNotifier notifier;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();

    notifier = FakeModuleSettingsNotifier();
    repository = FakeClipboardRepository([
      ClipboardItem.capture('fixado').copyWith(id: 1, isPinned: true),
      ClipboardItem.capture('recente').copyWith(id: 2),
    ]);
  });

  Future<void> pumpSettings(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pinImageStoreProvider.overrideWithValue(FakePinImageStore()),
          clipboardRepositoryProvider.overrideWithValue(repository),
          sharedPreferencesProvider.overrideWithValue(preferences),
          moduleSettingsNotifierProvider.overrideWithValue(notifier),
        ],
        child: MaterialApp(
          theme: AppTheme.build(),
          home: const Scaffold(
            body: SingleChildScrollView(child: PinSettingsView()),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
  }

  testWidgets('limpar histórico pede confirmação antes de apagar', (
    tester,
  ) async {
    await pumpSettings(tester);

    // Em uma coluna a tela é mais alta que a janela do teste: o botão existe,
    // mas fora da dobra. Rolar até ele é o que a pessoa faria.
    await tester.ensureVisible(find.text('Apagar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apagar'));
    await tester.pumpAndSettle();

    expect(find.byType(EgConfirmDialog), findsOneWidget);
    // Nada foi apagado só por abrir o diálogo.
    expect(repository.loadAll(), hasLength(2));

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(find.byType(EgConfirmDialog), findsNothing);
    expect(repository.loadAll(), hasLength(2));
  });

  testWidgets('confirmar remove os não fixados e preserva os fixados', (
    tester,
  ) async {
    await pumpSettings(tester);

    // Em uma coluna a tela é mais alta que a janela do teste: o botão existe,
    // mas fora da dobra. Rolar até ele é o que a pessoa faria.
    await tester.ensureVisible(find.text('Apagar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apagar'));
    await tester.pumpAndSettle();

    // O rótulo "Limpar" existe no botão da linha e no diálogo; o do diálogo é o
    // último a entrar na árvore.
    await tester.tap(find.text('Apagar').last);
    await tester.pumpAndSettle();

    expect(find.byType(EgConfirmDialog), findsNothing);
    expect(repository.loadAll().map((item) => item.content), ['fixado']);
    // Os sigilosos estão na memória da janela 0, e é ela que os esquece.
    expect(notifier.pinHistoryClears, 1);
  });
}
