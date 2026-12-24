import 'package:evergreen/app/providers.dart';
import 'package:evergreen/features/focus/models/focus_session.dart';
import 'package:evergreen/features/focus/presentation/viewmodels/focus_history_view_model.dart';
import 'package:evergreen/features/track/data/track_summarizer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_focus_session_repository.dart';

/// Apagar o histórico do Focus leva junto o parágrafo do Track que o resume.
void main() {
  final now = DateTime(2026, 8, 19, 15);
  final today = DateTime(2026, 8, 19);
  final yesterday = DateTime(2026, 8, 18);
  const paragraph = TrackParagraph('Um dia de foco.', 'Modelo');

  late ProviderContainer container;
  late FakeFocusSessionRepository repository;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repository = FakeFocusSessionRepository();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        focusSessionRepositoryProvider.overrideWithValue(repository),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    final cache = container.read(trackSummaryCacheProvider);
    await cache.write(today, 's', paragraph);
    await cache.write(yesterday, 's', paragraph);
  });

  test('apagar uma sessão tira o parágrafo do dia dela', () {
    container
        .read(focusHistoryViewModelProvider.notifier)
        .delete(
          FocusSession(
            id: 1,
            startedAt: today.add(const Duration(hours: 9)),
            duration: const Duration(minutes: 25),
          ),
        );

    final cache = container.read(trackSummaryCacheProvider);
    expect(cache.read(today, 's'), isNull);
    expect(cache.read(yesterday, 's'), isNotNull);
  });

  test('limpar o histórico tira todos os parágrafos', () {
    container.read(focusHistoryViewModelProvider.notifier).clear();

    final cache = container.read(trackSummaryCacheProvider);
    expect(cache.read(today, 's'), isNull);
    expect(cache.read(yesterday, 's'), isNull);
  });
}
