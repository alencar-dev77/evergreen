import 'dart:async';

import 'package:evergreen/app/providers.dart';
import 'package:evergreen/core/storage/app_database.dart';
import 'package:evergreen/features/echo/data/echo_channel.dart';
import 'package:evergreen/features/echo/data/echo_repository.dart';
import 'package:evergreen/features/echo/models/echo_capabilities.dart';
import 'package:evergreen/features/echo/models/meeting.dart';
import 'package:evergreen/features/echo/models/meeting_segment.dart';
import 'package:evergreen/features/echo/models/voice_separation.dart';
import 'package:evergreen/features/echo/presentation/viewmodels/echo_recorder_state.dart';
import 'package:evergreen/features/echo/presentation/viewmodels/echo_recorder_view_model.dart';
import 'package:evergreen/features/home/presentation/viewmodels/hub_presence_view_model.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import '../home/backup_fixture.dart';
import 'fake_echo_channel.dart';
import 'fake_echo_audio.dart';

void main() {
  late Database db;
  late FakeEchoChannel channel;
  late SharedPreferences preferences;
  late ProviderContainer container;
  late FakeEchoAudioStore audio;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();

    db = sqlite3.openInMemory();
    AppDatabase.migrate(db);

    channel = FakeEchoChannel(
      segments: const [
        MeetingSegment(
          speaker: Speaker.me,
          startMs: 0,
          endMs: 1000,
          text: 'oi',
        ),
        MeetingSegment(
          speaker: Speaker.others,
          startMs: 1200,
          endMs: 3000,
          text: 'vamos fechar o escopo',
        ),
      ],
    );

    container = ProviderContainer(
      overrides: [
        echoChannelProvider.overrideWithValue(channel),
        sharedPreferencesProvider.overrideWithValue(preferences),
        echoAudioStoreProvider.overrideWithValue(audio = FakeEchoAudioStore()),
        echoPlayerProvider.overrideWithValue(FakeEchoPlayer()),
        echoRepositoryProvider.overrideWithValue(SqliteEchoRepository(db)),
        backupServiceProvider.overrideWithValue(
          temporaryBackupService(database: db),
        ),
        clockProvider.overrideWithValue(DateTime.now),
      ],
    );
  });

  tearDown(() {
    container.dispose();
    db.close();
  });

  EchoRecorderViewModel viewModel() =>
      container.read(echoRecorderViewModelProvider.notifier);

  EchoRecorderState state() => container.read(echoRecorderViewModelProvider);

  test('gravar leva o painel para o estado de gravação', () async {
    await viewModel().prepareForOpen();
    await viewModel().start();

    expect(channel.didStart, isTrue);
    expect(state().phase, EchoPhase.recording);
  });

  test(
    'o vocabulário das preferências chega ao gravar e ao transcrever',
    () async {
      // As duas pontas, e não só uma: gravar leva a lista para a transcrição ao
      // vivo, transcrever leva para a do arquivo — que é a que vira a reunião.
      await preferences.setString('echo.vocabulary', 'Riverpod, Diletta');

      await viewModel().start();
      await viewModel().stopAndTranscribe();

      expect(channel.startedWithVocabulary, ['Riverpod', 'Diletta']);
      expect(channel.transcribedWithVocabulary, ['Riverpod', 'Diletta']);
    },
  );

  test('parar transcreve, guarda e só então apaga o áudio', () async {
    await viewModel().start();
    await viewModel().stopAndTranscribe();

    expect(state().phase, EchoPhase.done);

    final meeting = state().lastMeeting!;
    expect(meeting.id, isNotNull);
    expect(meeting.segments, hasLength(2));
    expect(meeting.durationMs, 90000);

    // A ordem é a regra: o áudio só é apagado depois de a transcrição estar no
    // banco, e as duas faixas vão juntas.
    expect(channel.deletedAudio, ['/tmp/mic.caf', '/tmp/sistema.caf']);
    expect(SqliteEchoRepository(db).loadAll(), hasLength(1));
  });

  test('transcrição que falha explica, sem prometer o áudio', () async {
    await viewModel().start();
    channel.failWith = const EchoException('transcription_failed', 'Deu ruim.');

    await viewModel().stopAndTranscribe();

    expect(state().phase, EchoPhase.failed);
    // As faixas cruas saem ali mesmo, e nenhum caminho as transcreve de novo:
    // prometer o áudio seria mentir.
    expect(state().errorMessage, contains('não fica guardado'));
    expect(channel.deletedAudio, ['/tmp/mic.caf', '/tmp/sistema.caf']);
    expect(SqliteEchoRepository(db).loadAll(), isEmpty);
  });

  test('um erro qualquer ao transcrever não prende a fase', () async {
    await viewModel().start();
    channel.transcribeThrows = StateError('banco fora do ar');

    await viewModel().stopAndTranscribe();

    expect(state().phase, EchoPhase.failed);
    expect(state().isBusy, isFalse);
    expect(channel.deletedAudio, ['/tmp/mic.caf', '/tmp/sistema.caf']);

    // E dá para gravar de novo.
    channel.transcribeThrows = null;
    await viewModel().start();
    expect(state().phase, EchoPhase.recording);
  });

  test(
    'o que falha depois de guardar não faz a reunião parecer perdida',
    () async {
      await viewModel().start();
      channel.deleteAudioFailWith = const EchoException('delete_failed', 'x');

      await viewModel().stopAndTranscribe();

      expect(SqliteEchoRepository(db).loadAll(), hasLength(1));
      expect(state().phase, EchoPhase.done);
      expect(state().lastMeeting?.id, isNotNull);
      expect(state().errorMessage, isNull);
    },
  );

  test('parar durante o início espera a gravação subir e a para', () async {
    channel.startGate = Completer<void>();

    final starting = viewModel().start();
    await Future<void>.delayed(Duration.zero);

    // Como o desligar do módulo faz: pede o fim com o início ainda no ar.
    final stopping = viewModel().stopAndTranscribe();
    channel.startGate!.complete();
    await starting;
    await stopping;

    expect(state().isRecording, isFalse);
    expect(state().phase, EchoPhase.done);
  });

  // O Mac desligou, ou o app caiu, com a reunião em curso (#239).
  group('reunião interrompida', () {
    final startedAt = DateTime(2026, 12, 20, 10);
    List<Meeting> meetings() => SqliteEchoRepository(db).loadAll();

    setUp(() {
      channel
        ..orphans = [startedAt]
        ..onArchive = (destination) =>
            audio.files.add(destination.split('/').last);
    });

    test(
      'é transcrita na abertura, com a hora dela, e as faixas saem',
      () async {
        await viewModel().initialize();

        final meeting = meetings().single;
        expect(meeting.startedAt, startedAt);
        expect(meeting.durationMs, 60000);
        expect(meeting.segments, hasLength(2));
        expect(meeting.hasAudio, isTrue);
        expect(channel.deletedAudio, channel.recovered.paths);
        // O painel fica livre, e o Hub fica sabendo.
        expect(state().phase, EchoPhase.idle);
        expect(state().lastMeeting, isNull);
        expect(state().recoveredCount, 1);
      },
    );

    test('a que já estava guardada não vira duas', () async {
      channel.stopped = RecordingFiles(
        micPath: '/tmp/mic.caf',
        systemPath: '/tmp/sistema.caf',
        durationMs: 90000,
        startedAt: startedAt,
      );
      // A queda veio depois de guardar, antes de as faixas saírem.
      channel.deleteAudioFailWith = const EchoException('x', 'caiu');
      await viewModel().start();
      await viewModel().stopAndTranscribe();
      expect(meetings(), hasLength(1));

      channel.deleteAudioFailWith = null;
      await viewModel().initialize();

      expect(meetings(), hasLength(1));
      expect(channel.deletedAudio, channel.recovered.paths);
    });

    test('dá para gravar enquanto ela é transcrita', () async {
      channel.transcribeGate = Completer<void>();
      final opening = viewModel().initialize();
      await Future<void>.delayed(Duration.zero);

      await viewModel().start();
      expect(state().phase, EchoPhase.recording);

      channel.transcribeGate!.complete();
      await opening;
      expect(state().phase, EchoPhase.recording);
      expect(meetings(), hasLength(1));

      await viewModel().stopAndTranscribe();
      expect(meetings(), hasLength(2));
    });

    test('com uma gravação em curso, a próxima da fila espera o fim', () async {
      channel
        ..orphans = [startedAt, startedAt.add(const Duration(hours: 1))]
        ..transcribeGate = Completer<void>();
      final opening = viewModel().initialize();
      await Future<void>.delayed(Duration.zero);
      await viewModel().start();
      channel.transcribeGate!.complete();
      await opening;
      expect(meetings(), hasLength(1));

      await viewModel().stopAndTranscribe();
      await pumpEventQueue();
      expect(meetings(), hasLength(3));
    });

    test('sem fala nenhuma, sai sem criar reunião', () async {
      channel.segments = const [];
      await viewModel().initialize();

      expect(meetings(), isEmpty);
      expect(channel.deletedAudio, channel.recovered.paths);
      expect(state().phase, EchoPhase.idle);

      await viewModel().prepareForOpen();
      expect(state().errorMessage, contains('não tinha fala'));
    });

    test(
      'a que ficou guardada vazia é transcrita de novo, e é uma só',
      () async {
        final spoken = channel.segments;
        channel
          ..stopped = RecordingFiles(
            micPath: '/tmp/mic.caf',
            systemPath: '/tmp/sistema.caf',
            durationMs: 90000,
            startedAt: startedAt,
          )
          ..segments = const [];
        await viewModel().start();
        await viewModel().stopAndTranscribe();
        expect(meetings().single.segments, isEmpty);

        channel.segments = spoken;
        await viewModel().initialize();

        expect(meetings().single.segments, hasLength(2));
      },
    );

    test('encerrar no meio não gasta a tentativa', () async {
      channel.transcribeGate = Completer<void>();
      final opening = viewModel().initialize();
      await Future<void>.delayed(Duration.zero);

      await viewModel().postponeRecovery();
      expect(channel.postponed, [startedAt]);

      channel.transcribeGate!.complete();
      await opening;
      await viewModel().postponeRecovery();
      expect(channel.postponed, hasLength(1));
    });

    test('a falha passageira é tentada de novo', () {
      fakeAsync((async) {
        channel.failWith = const EchoException('transcription_failed', 'rede');
        unawaited(viewModel().initialize());
        async.elapse(const Duration(seconds: 30));
        expect(channel.deletedAudio, isEmpty);

        channel.failWith = null;
        async.elapse(const Duration(minutes: 1));
        expect(meetings(), hasLength(1));
      });
    });

    test('a que não sai fica para a próxima, e o painel diz isso uma vez', () {
      fakeAsync((async) {
        channel.failWith = const EchoException('transcription_failed', 'x');
        unawaited(viewModel().initialize());
        async.elapse(const Duration(minutes: 7));

        expect(meetings(), isEmpty);
        expect(channel.deletedAudio, isEmpty);
        expect(state().phase, EchoPhase.idle);

        unawaited(viewModel().prepareForOpen());
        async.flushMicrotasks();
        // Em repouso, e não em falha: o Enter daqui grava.
        expect(state().phase, EchoPhase.idle);
        expect(state().errorMessage, contains('tenta de novo'));
        expect(state().capabilities.canRecord, isTrue);

        unawaited(viewModel().prepareForOpen());
        async.flushMicrotasks();
        expect(state().errorMessage, isNull);
      });
    });

    test('a que esgotou as tentativas também é dita', () async {
      channel.recovered = const RecordingFiles(durationMs: 0, gaveUp: true);
      await viewModel().initialize();
      await viewModel().prepareForOpen();

      expect(meetings(), isEmpty);
      expect(state().errorMessage, contains('não fica guardado'));
    });

    test('a faixa que não abriu não some calada', () async {
      channel.recovered = const RecordingFiles(
        durationMs: 0,
        isUnreadable: true,
      );
      await viewModel().initialize();
      await viewModel().prepareForOpen();

      expect(state().errorMessage, contains('tenta de novo'));
    });

    test('a falha não cobre a gravação que acabou de dar certo', () {
      fakeAsync((async) {
        channel.failWith = const EchoException('transcription_failed', 'x');
        unawaited(viewModel().initialize());
        async.elapse(const Duration(seconds: 1));

        channel.failWith = null;
        unawaited(viewModel().start());
        async.flushMicrotasks();
        unawaited(viewModel().stopAndTranscribe());
        async.flushMicrotasks();
        expect(state().phase, EchoPhase.done);
        final fresh = state().lastMeeting;

        channel.failWith = const EchoException('transcription_failed', 'x');
        async.elapse(const Duration(minutes: 7));
        expect(state().phase, EchoPhase.done);
        expect(state().lastMeeting, fresh);
      });
    });

    test('se a gravação nova não sobe, a fila continua', () async {
      channel
        ..orphans = [startedAt, startedAt.add(const Duration(hours: 1))]
        ..transcribeGate = Completer<void>()
        ..startGate = Completer<void>();
      final opening = viewModel().initialize();
      await Future<void>.delayed(Duration.zero);
      final starting = viewModel().start();
      channel.transcribeGate!.complete();
      await opening;
      expect(meetings(), hasLength(1));

      channel.failWith = const EchoException('denied', 'sem permissão');
      channel.startGate!.complete();
      await starting;
      channel.failWith = null;
      await pumpEventQueue();
      expect(state().phase, EchoPhase.failed);
      expect(meetings(), hasLength(2));
    });
  });

  group('encerrar o app', () {
    test('sem reunião em curso, pode fechar na hora', () async {
      expect(await viewModel().finishBeforeQuit(), isTrue);
      expect(state().phase, EchoPhase.idle);
    });

    test('gravando, para, transcreve e guarda antes de fechar', () async {
      channel.transcribeGate = Completer<void>();
      await viewModel().start();

      var answered = false;
      final closing = viewModel().finishBeforeQuit().then((canQuit) {
        answered = true;
        return canQuit;
      });
      await Future<void>.delayed(Duration.zero);
      expect(answered, isFalse);
      expect(state().phase, EchoPhase.transcribing);
      expect(state().isQuitting, isTrue);

      channel.transcribeGate!.complete();
      expect(await closing, isTrue);
      expect(SqliteEchoRepository(db).loadAll(), hasLength(1));
      expect(state().isQuitting, isFalse);
    });

    test('transcrevendo, espera a transcrição que já corria', () async {
      channel.transcribeGate = Completer<void>();
      await viewModel().start();
      final stopping = viewModel().stopAndTranscribe();
      await Future<void>.delayed(Duration.zero);

      final closing = viewModel().finishBeforeQuit();
      channel.transcribeGate!.complete();

      expect(await closing, isTrue);
      expect(SqliteEchoRepository(db).loadAll(), hasLength(1));
      await stopping;
    });

    test('a reunião que não saiu segura o app aberto', () async {
      await viewModel().start();
      channel.transcribeThrows = StateError('disco cheio');

      expect(await viewModel().finishBeforeQuit(), isFalse);
      expect(state().phase, EchoPhase.failed);

      // O painel que abre em seguida mostra o motivo; o de depois recomeça.
      await viewModel().prepareForOpen();
      expect(state().errorMessage, isNotNull);

      // O motivo já foi dito: pedir de novo fecha.
      expect(await viewModel().finishBeforeQuit(), isTrue);

      await viewModel().prepareForOpen();
      expect(state().phase, EchoPhase.idle);
    });

    test(
      'a reunião que saiu vazia segura o app aberto, e diz por quê',
      () async {
        channel
          ..segments = const []
          ..stopped = const RecordingFiles(
            micPath: '/tmp/mic.caf',
            systemPath: '/tmp/system.caf',
            durationMs: 60000,
          );
        await viewModel().start();

        expect(await viewModel().finishBeforeQuit(), isFalse);
        await viewModel().prepareForOpen();
        expect(state().errorMessage, contains('Nenhuma das faixas gravou som'));

        // O motivo já foi dito: pedir de novo fecha.
        expect(await viewModel().finishBeforeQuit(), isTrue);
      },
    );
  });

  test('gravar duas vezes antes da resposta pede uma gravação só', () async {
    channel.startGate = Completer<void>();

    final first = viewModel().start();
    await Future<void>.delayed(Duration.zero);
    expect(state().isStarting, isTrue);
    expect(state().isBusy, isTrue);

    await viewModel().start();
    channel.startGate!.complete();
    await first;

    expect(channel.startCount, 1);
    expect(state().phase, EchoPhase.recording);
    expect(state().isStarting, isFalse);
  });

  test('o início que falha solta a trava de início', () async {
    channel.failWith = const EchoException('already_recording', 'Já existe.');

    await viewModel().start();

    expect(state().phase, EchoPhase.failed);
    expect(state().isStarting, isFalse);
    expect(state().isBusy, isFalse);
  });

  test('pausar duas vezes antes da resposta pede uma pausa só', () async {
    await viewModel().start();
    channel.pauseGate = Completer<void>();

    final first = viewModel().pause();
    await viewModel().pause();
    channel.pauseGate!.complete();
    await first;

    expect(channel.pauseCount, 1);
    expect(state().isPaused, isTrue);
    expect(state().errorMessage, isNull);
  });

  test('desistir joga o áudio fora e não guarda reunião', () async {
    await viewModel().start();
    await viewModel().cancel();

    expect(channel.didCancel, isTrue);
    expect(state().phase, EchoPhase.idle);
    expect(SqliteEchoRepository(db).loadAll(), isEmpty);
  });

  test('sem permissão, o painel não deixa gravar', () async {
    channel.capabilitiesValue = const EchoCapabilities(
      microphone: PermissionStatus.notDetermined,
      screenRecording: PermissionStatus.notDetermined,
    );

    await viewModel().prepareForOpen();

    expect(state().capabilities.canRecord, isFalse);
  });

  test('as duas permissões são pedidas em separado', () async {
    // Uma pode estar concedida enquanto a outra não, e cada uma é pedida por
    // uma API diferente — um pedido único não teria como resolver as duas.
    channel.capabilitiesValue = const EchoCapabilities(
      microphone: PermissionStatus.notDetermined,
      screenRecording: PermissionStatus.denied,
    );
    await viewModel().prepareForOpen();

    await viewModel().requestMicrophone();
    expect(channel.requested, ['microphone']);
    expect(state().capabilities.microphone, PermissionStatus.granted);
    expect(state().capabilities.canRecord, isFalse);

    await viewModel().requestScreenRecording();
    expect(channel.requested, ['microphone', 'screenRecording']);
    expect(state().capabilities.canRecord, isTrue);
  });

  test('o Hub espera na tela enquanto a permissão não é dada', () async {
    // O sistema responde "ainda não" na hora, com a pessoa a caminho dos
    // Ajustes: sair do Evergreen ali não pode levar a janela junto (#194).
    channel.answer = PermissionStatus.denied;
    await viewModel().requestScreenRecording();
    expect(container.read(hubPresenceProvider), isTrue);

    channel.answer = PermissionStatus.granted;
    await viewModel().requestMicrophone();
    expect(container.read(hubPresenceProvider), isFalse);
  });

  test('permissão negada muda o verbo do botão para os Ajustes', () {
    // Depois de um "não", pedir de novo não abre diálogo nenhum — o único
    // caminho é os Ajustes, e o botão precisa dizer isso.
    expect(PermissionStatus.notDetermined.actionLabel, 'Permitir');
    expect(PermissionStatus.denied.actionLabel, 'Abrir Ajustes');
  });

  test('a barra de menus só mostra a contagem enquanto grava', () async {
    expect(state().menuBarLabel, isNull);

    await viewModel().start();
    expect(state().menuBarLabel, '00:00');

    await viewModel().stopAndTranscribe();
    expect(state().menuBarLabel, isNull);
  });

  test('a gravação nasce sem transcrição ao vivo', () async {
    // O padrão é desligado, e de propósito: transcrever ao vivo custa
    // processador exatamente enquanto a chamada de vídeo já está consumindo a
    // máquina.
    await viewModel().start();

    expect(channel.startedWithLiveTranscription, isFalse);
    expect(channel.startedWithLocale, 'pt-BR');
  });

  test('a transcrição ao vivo ligada chega ao canal', () async {
    // As preferências são editadas no Hub, que roda em outro engine — daí o
    // `reload` antes de gravar. Sem ele a gravação sairia no modo de ontem, e
    // nada no Dart denunciaria: o ao vivo simplesmente não aconteceria.
    await preferences.setBool('echo.liveTranscription', true);
    await preferences.setString('echo.language', 'en-US');

    await viewModel().start();

    expect(channel.startedWithLiveTranscription, isTrue);
    expect(channel.startedWithLocale, 'en-US');
    // A gravação guarda o que pediu: é a pergunta da ilha do notch.
    expect(state().isTranscribingLive, isTrue);
  });

  test('sem transcrição ao vivo, a gravação diz que não transcreve', () async {
    await viewModel().start();

    expect(state().isTranscribingLive, isFalse);
  });

  test('o texto ao vivo não passa dos últimos trechos', () async {
    // É o `initialize` que assina o canal — sem ele, não há transcrição ao vivo
    // chegando de lugar nenhum.
    await viewModel().initialize();
    await viewModel().start();

    for (var i = 0; i < 10; i++) {
      channel.emitLive('trecho $i');
      await Future<void>.delayed(Duration.zero);
    }

    expect(state().liveText, hasLength(6));
    expect(state().liveText.last, 'trecho 9');
  });

  test('o equalizador mostra a medida do instante, não a fila delas', () async {
    await viewModel().initialize();
    await viewModel().start();

    channel.emitLevels(const [0.1, 0.2], const [0.3, 0.4]);
    await Future<void>.delayed(Duration.zero);
    channel.emitLevels(const [0.7, 0.8], const [0.9, 1.0]);
    await Future<void>.delayed(Duration.zero);

    // A anterior não fica guardada: o painel responde "agora", e uma fila de
    // instantes seria a fita passando que o equalizador substituiu.
    expect(state().spectrum?.mic, const [0.7, 0.8]);
    expect(state().spectrum?.system, const [0.9, 1.0]);
  });

  group('vozes da reunião', () {
    const conversa = [
      MeetingSegment(
        speaker: Speaker.others,
        startMs: 0,
        endMs: 2000,
        text: 'quem fica com a proposta?',
      ),
      MeetingSegment(
        speaker: Speaker.me,
        startMs: 2500,
        endMs: 3500,
        text: 'eu posso',
      ),
      MeetingSegment(
        speaker: Speaker.others,
        startMs: 4000,
        endMs: 6000,
        text: 'então até sexta',
      ),
    ];

    const duasVozes = [
      VoiceTurn(voice: 'S1', startMs: 0, endMs: 2000),
      VoiceTurn(voice: 'S2', startMs: 4000, endMs: 6000),
    ];

    test('separa o outro lado e guarda a voz no banco', () async {
      channel
        ..segments = conversa
        ..voiceTurns = duasVozes;

      await viewModel().start();
      await viewModel().stopAndTranscribe();

      // Só a faixa do computador vai para a diarização.
      expect(channel.diarizedPath, '/tmp/sistema.caf');

      final stored = SqliteEchoRepository(
        db,
      ).findById(state().lastMeeting!.id!)!;
      expect(stored.segments.map((segment) => segment.voice), [1, null, 2]);
      expect(stored.segments.map((segment) => segment.labelFor('Lucas')), [
        'Pessoa 1',
        'Lucas',
        'Pessoa 2',
      ]);
      expect(state().isSeparatingVoices, isFalse);
    });

    test('o painel diz que está separando, e só enquanto separa', () async {
      // Na primeira reunião a etapa baixa o modelo: sem dizer o que está
      // acontecendo, o "Transcrevendo" parado um minuto a mais parece travado.
      final gate = Completer<void>();
      channel
        ..segments = conversa
        ..voiceTurns = duasVozes
        ..diarizeGate = gate;

      await viewModel().start();
      final stopping = viewModel().stopAndTranscribe();
      await pumpEventQueue();

      expect(state().phase, EchoPhase.transcribing);
      expect(state().isSeparatingVoices, isTrue);

      gate.complete();
      await stopping;

      expect(state().phase, EchoPhase.done);
      expect(state().isSeparatingVoices, isFalse);
    });

    test('a separação que falha não derruba a reunião nem avisa', () async {
      // Sem rede na primeira vez, o modelo não baixa — e a reunião é
      // guardada como sempre foi, com o outro lado inteiro em "Reunião".
      channel
        ..segments = conversa
        ..diarizeFailWith = const EchoException(
          'diarization_failed',
          'Sem rede.',
        );

      await viewModel().start();
      await viewModel().stopAndTranscribe();

      expect(state().phase, EchoPhase.done);
      expect(state().errorMessage, isNull);
      expect(state().isSeparatingVoices, isFalse);
      expect(state().lastMeeting!.segments, hasLength(3));
      expect(state().lastMeeting!.voiceCount, 0);
      expect(channel.deletedAudio, isNotEmpty);
    });

    test('a separação que não responde não prende a reunião', () {
      // Rede lenta no primeiro download: o modelo pode levar minutos, e a
      // reunião sai sem vozes em vez de ficar em "Transcrevendo".
      fakeAsync((async) {
        channel
          ..segments = conversa
          ..voiceTurns = duasVozes
          ..diarizeGate = Completer<void>();

        viewModel().start();
        async.flushMicrotasks();
        viewModel().stopAndTranscribe();
        async.elapse(const Duration(minutes: 2));
        expect(state().phase, EchoPhase.transcribing);

        async.elapse(const Duration(minutes: 2));
        expect(state().phase, EchoPhase.done);
        expect(state().isSeparatingVoices, isFalse);
        expect(state().lastMeeting!.voiceCount, 0);
      });
    });

    group('o eco no texto', () {
      // A mesma fala nas duas faixas, ao mesmo tempo.
      const repetida = [
        MeetingSegment(
          speaker: Speaker.others,
          startMs: 1000,
          endMs: 3000,
          text: 'vamos fechar o escopo hoje',
        ),
        MeetingSegment(
          speaker: Speaker.me,
          startMs: 1050,
          endMs: 3050,
          text: 'vamos fechar o escopo hoje',
        ),
      ];

      test('sai quando o som não soube dizer', () async {
        channel.segments = repetida;

        await viewModel().start();
        await viewModel().stopAndTranscribe();

        expect(
          state().lastMeeting!.segments.map((segment) => segment.speaker),
          [Speaker.others],
        );
      });

      test('fica quando o som mediu que não havia eco', () async {
        // De fone: o que coincide é conversa, e não caixa de som.
        channel
          ..segments = repetida
          ..stopped = const RecordingFiles(
            micPath: '/tmp/mic.caf',
            systemPath: '/tmp/sistema.caf',
            durationMs: 90000,
            echoFound: false,
          );

        await viewModel().start();
        await viewModel().stopAndTranscribe();

        expect(
          state().lastMeeting!.segments.map((segment) => segment.speaker),
          [Speaker.others, Speaker.me],
        );
      });
    });

    test('sem fala do outro lado, nem pergunta', () async {
      channel.segments = const [
        MeetingSegment(
          speaker: Speaker.me,
          startMs: 0,
          endMs: 1000,
          text: 'anotação sozinho',
        ),
      ];

      await viewModel().start();
      await viewModel().stopAndTranscribe();

      expect(channel.diarizedPath, isNull);
    });

    test('o vocabulário corrige depois de a voz ser decidida', () async {
      // A troca reescreve o trecho inteiro — e não pode levar a voz junto.
      await preferences.setString('echo.vocabulary', 'proposta -> Proposta');
      channel
        ..segments = conversa
        ..voiceTurns = duasVozes;

      await viewModel().start();
      await viewModel().stopAndTranscribe();

      final first = state().lastMeeting!.segments.first;
      expect(first.text, 'quem fica com a Proposta?');
      expect(first.voice, 1);
    });
  });

  group('pausar', () {
    test('suspende a captura e zera o medidor', () async {
      await viewModel().initialize();
      await viewModel().start();

      channel.emitLevels(const [0.4, 0.4], const [0.4, 0.4]);
      await Future<void>.delayed(Duration.zero);
      expect(state().spectrum, isNotNull);

      await viewModel().pause();

      expect(channel.didPause, isTrue);
      expect(state().isPaused, isTrue);
      expect(state().isRecording, isTrue, reason: 'pausada, não encerrada');
      expect(state().isCapturing, isFalse);
      // Parado não tem o que medir: barras congeladas diriam que ainda entra
      // som.
      expect(state().spectrum, isNull);
    });

    test('pausada, a medida que chega é ignorada', () async {
      await viewModel().initialize();
      await viewModel().start();
      await viewModel().pause();

      channel.emitLevels(const [0.9, 0.9], const [0.9, 0.9]);
      await Future<void>.delayed(Duration.zero);

      expect(state().spectrum, isNull);
    });

    test('retomar volta a capturar', () async {
      await viewModel().initialize();
      await viewModel().start();
      await viewModel().pause();
      await viewModel().resume();

      expect(channel.didResume, isTrue);
      expect(state().isPaused, isFalse);
      expect(state().isCapturing, isTrue);
    });

    test('não pausa o que não está gravando', () async {
      await viewModel().pause();

      expect(channel.didPause, isFalse);
      expect(state().isPaused, isFalse);
    });
  });

  group('áudio para ouvir', () {
    test(
      'a reunião guarda a cópia comprimida e solta as faixas cruas',
      () async {
        channel.onArchive = (destination) =>
            audio.files.add(destination.split('/').last);

        await viewModel().start();
        await viewModel().stopAndTranscribe();

        final meeting = state().lastMeeting!;
        expect(meeting.audioFile, startsWith('reuniao-'));
        expect(meeting.audioFile, endsWith('.m4a'));
        expect(channel.archivedTo, audio.pathOf(meeting.audioFile!));
        expect(channel.deletedAudio, ['/tmp/mic.caf', '/tmp/sistema.caf']);

        // E o nome foi para o banco, não só para o estado.
        final stored = SqliteEchoRepository(db).findById(meeting.id!);
        expect(stored!.audioFile, meeting.audioFile);
      },
    );

    test('apagada com o app aberto, a reunião leva o áudio na hora', () async {
      channel.onArchive = (destination) =>
          audio.files.add(destination.split('/').last);
      await viewModel().start();
      await viewModel().stopAndTranscribe();
      expect(audio.files, hasLength(1));

      SqliteEchoRepository(db).delete(state().lastMeeting!.id!);
      viewModel().sweepAudio();

      expect(audio.files, isEmpty);
    });

    test('varrer durante a transcrição espera ela acabar', () async {
      audio.files.add('orfa.m4a');
      channel.onArchive = (destination) {
        audio.files.add(destination.split('/').last);
        // O arquivo já existe e a linha ainda não aponta para ele.
        viewModel().sweepAudio();
      };

      await viewModel().start();
      await viewModel().stopAndTranscribe();

      expect(audio.files, {state().lastMeeting!.audioFile});
    });

    test('o áudio vence com o app aberto', () {
      var now = DateTime(2026, 8, 5, 10);
      final timed = ProviderContainer(
        overrides: [
          echoChannelProvider.overrideWithValue(channel),
          sharedPreferencesProvider.overrideWithValue(preferences),
          echoAudioStoreProvider.overrideWithValue(audio),
          echoRepositoryProvider.overrideWithValue(SqliteEchoRepository(db)),
          backupServiceProvider.overrideWithValue(
            temporaryBackupService(database: db),
          ),
          clockProvider.overrideWithValue(() => now),
        ],
      );
      addTearDown(timed.dispose);
      channel.onArchive = (destination) =>
          audio.files.add(destination.split('/').last);

      fakeAsync((async) {
        final recorder = timed.read(echoRecorderViewModelProvider.notifier);
        unawaited(recorder.initialize());
        unawaited(recorder.start());
        async.flushMicrotasks();
        unawaited(recorder.stopAndTranscribe());
        async.flushMicrotasks();
        expect(audio.files, hasLength(1));

        now = DateTime(2026, 8, 18, 23);
        async.elapse(const Duration(hours: 1));
        expect(audio.files, hasLength(1));

        now = DateTime(2026, 8, 19, 1);
        async.elapse(const Duration(hours: 1));
        expect(audio.files, isEmpty);
        expect(SqliteEchoRepository(db).loadAll(), hasLength(1));

        timed.dispose();
      });
    });

    test('a cópia que falha não derruba a reunião', () async {
      channel.failArchive = true;

      await viewModel().start();
      await viewModel().stopAndTranscribe();

      expect(state().phase, EchoPhase.done);
      expect(state().lastMeeting!.hasAudio, isFalse);
      expect(channel.deletedAudio, isNotEmpty);
    });

    test('sem fala reconhecida, nada é guardado e as faixas saem', () async {
      channel.segments = const [];

      await viewModel().start();
      await viewModel().stopAndTranscribe();

      expect(channel.archivedTo, isNull);
      expect(channel.deletedAudio, ['/tmp/mic.caf', '/tmp/sistema.caf']);
    });
  });
}
