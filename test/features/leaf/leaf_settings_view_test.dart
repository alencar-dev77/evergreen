import 'package:evergreen/app/providers.dart';
import 'package:evergreen/core/design/app_theme.dart';
import 'package:evergreen/features/leaf/models/leaf_note.dart';
import 'package:evergreen/features/leaf/presentation/views/leaf_settings_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/fake_notification_service.dart';
import '../home/fake_module_settings_notifier.dart';
import 'fake_leaf_repository.dart';

void main() {
  testWidgets('esvaziar a parede avisa a janela 0', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final notifier = FakeModuleSettingsNotifier();
    final repository = FakeLeafRepository([
      LeafNote(
        id: 1,
        slot: 1,
        content: 'recado',
        createdAt: DateTime(2026, 8, 4),
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          leafRepositoryProvider.overrideWithValue(repository),
          notificationServiceProvider.overrideWithValue(
            FakeNotificationService(),
          ),
          sharedPreferencesProvider.overrideWithValue(preferences),
          moduleSettingsNotifierProvider.overrideWithValue(notifier),
        ],
        child: MaterialApp(
          theme: AppTheme.build(),
          home: const Scaffold(
            body: SingleChildScrollView(child: LeafSettingsView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Esvaziar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Esvaziar'));
    await tester.pumpAndSettle();
    expect(notifier.leafWallReplacements, 0);

    await tester.tap(find.text('Esvaziar').last);
    await tester.pumpAndSettle();

    expect(repository.loadAll(), isEmpty);
    expect(notifier.leafWallReplacements, 1);
  });
}
