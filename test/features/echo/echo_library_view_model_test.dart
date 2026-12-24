import 'package:evergreen/app/providers.dart';
import 'package:evergreen/core/storage/app_database.dart';
import 'package:evergreen/features/echo/data/echo_repository.dart';
import 'package:evergreen/features/echo/models/meeting.dart';
import 'package:evergreen/features/echo/models/transcription_language.dart';
import 'package:evergreen/features/echo/presentation/viewmodels/echo_library_view_model.dart';
import 'package:evergreen/features/track/data/track_summarizer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import '../home/fake_module_settings_notifier.dart';
import 'fake_echo_channel.dart';
import 'fake_export_service.dart';

/// Apagar pelo Hub avisa a janela 0, que é quem tira o áudio do disco.
void main() {
  late Database db;
  late EchoRepository repository;
  late FakeModuleSettingsNotifier notifier;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    db = sqlite3.openInMemory();
    AppDatabase.migrate(db);
    repository = SqliteEchoRepository(db);
    notifier = FakeModuleSettingsNotifier();

    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        echoChannelProvider.overrideWithValue(FakeEchoChannel()),
        echoRepositoryProvider.overrideWithValue(repository),
        exportServiceProvider.overrideWithValue(FakeExportService()),
        moduleSettingsNotifierProvider.overrideWithValue(notifier),
        clockProvider.overrideWithValue(() => DateTime(2026, 8, 19)),
      ],
    );
  });

  tearDown(() {
    container.dispose();
    db.close();
  });

  Meeting insert() => repository.insert(
    Meeting(
      title: 'R',
      startedAt: DateTime(2026, 8, 18),
      durationMs: 60000,
      language: TranscriptionLanguage.ptBR,
      segments: const [],
    ),
  );

  test('apagar uma reunião avisa a janela 0', () {
    final meeting = insert();

    container.read(echoLibraryViewModelProvider.notifier).delete(meeting.id!);

    expect(repository.loadAll(), isEmpty);
    expect(notifier.echoMeetingsRemovals, 1);
  });

  test('apagar a reunião tira o parágrafo do dia dela, e só ele', () async {
    final cache = container.read(trackSummaryCacheProvider);
    const paragraph = TrackParagraph('Uma reunião.', 'Modelo');
    await cache.write(DateTime(2026, 8, 18), 's', paragraph);
    await cache.write(DateTime(2026, 8, 17), 's', paragraph);
    final meeting = insert();
    final library = container.read(echoLibraryViewModelProvider.notifier);

    library.delete(meeting.id!);
    expect(cache.read(DateTime(2026, 8, 18), 's'), isNull);
    expect(cache.read(DateTime(2026, 8, 17), 's'), isNotNull);

    library.clear();
    expect(cache.read(DateTime(2026, 8, 17), 's'), isNull);
  });

  test('limpar o histórico avisa a janela 0', () {
    insert();

    container.read(echoLibraryViewModelProvider.notifier).clear();

    expect(repository.loadAll(), isEmpty);
    expect(notifier.echoMeetingsRemovals, 1);
  });
}
