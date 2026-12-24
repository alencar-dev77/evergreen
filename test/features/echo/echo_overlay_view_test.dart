import 'dart:async';

import 'package:evergreen/app/providers.dart';
import 'package:evergreen/core/design/app_theme.dart';
import 'package:evergreen/core/storage/app_database.dart';
import 'package:evergreen/core/window/hub_destination.dart';
import 'package:evergreen/core/window/overlay_window.dart';
import 'package:evergreen/features/echo/data/echo_channel.dart';
import 'package:evergreen/features/echo/data/echo_repository.dart';
import 'package:evergreen/features/echo/models/echo_tab.dart';
import 'package:evergreen/features/echo/models/meeting_segment.dart';
import 'package:evergreen/features/echo/presentation/viewmodels/echo_recorder_state.dart';
import 'package:evergreen/features/echo/presentation/viewmodels/echo_recorder_view_model.dart';
import 'package:evergreen/features/echo/presentation/views/echo_overlay_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import 'fake_echo_channel.dart';
import 'fake_export_service.dart';
import 'fake_echo_audio.dart';

void main() {
  late SharedPreferences preferences;
  late Database db;

  setUp(() async {
    OverlayWindow.instance.resetForTest();
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = sqlite3.openInMemory();
    AppDatabase.migrate(db);
  });

  tearDown(() => db.close());

  Future<void> pumpPanel(
    WidgetTester tester, {
    FakeEchoChannel? channel,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          echoChannelProvider.overrideWithValue(channel ?? FakeEchoChannel()),
          exportServiceProvider.overrideWithValue(FakeExportService()),
          echoAudioStoreProvider.overrideWithValue(FakeEchoAudioStore()),
          echoPlayerProvider.overrideWithValue(FakeEchoPlayer()),
          echoRepositoryProvider.overrideWithValue(SqliteEchoRepository(db)),
          sharedPreferencesProvider.overrideWithValue(preferences),
        ],
        child: MaterialApp(
          theme: AppTheme.build(),
          home: const EchoOverlayView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// `OverlayWindow.hide` começa avisando o lado nativo (`beginHide`), então é
  /// essa chamada que diz "o painel está indo embora" sem precisar de janela de
  /// verdade no ambiente de teste.
  List<String> watchClosing() {
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('previous_app_focus');

    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    return calls;
  }

  /// Entrega à casca um evento de janela como o lado nativo entregaria.
  ///
  /// É por aqui que o painel descobre que ganhou o foco (e recarrega as
  /// permissões, em `onShow`) e que o perdeu.
  Future<void> sendWindowEvent(WidgetTester tester, String event) async {
    const channel = MethodChannel('window_manager');

    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('onEvent', {'eventName': event}),
          ),
          null,
        );
    await tester.pumpAndSettle();
  }

  /// Responde à pergunta que o fechamento por blur faz antes de fechar
  /// ("o foco voltou?") com um "não" — o caminho que de fato fecharia.
  void answerWindowManager() {
    const channel = MethodChannel('window_manager');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'isFocused') return false;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  testWidgets('Esc fecha o painel', (tester) async {
    final closing = watchClosing();
    await pumpPanel(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(closing, contains('beginHide'));
  });

  /// O Echo não tem campo de texto — quem segura o teclado é o próprio painel
  /// —, então o clique não tem como levar o foco embora. O teste prende isso
  /// com um teste, e não com herança de casca, como nos outros quatro painéis.
  testWidgets('clicar no painel não emudece o Esc', (tester) async {
    final closing = watchClosing();
    await pumpPanel(tester);

    await tester.tapAt(tester.getCenter(find.text('Antes de gravar')));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(closing, contains('beginHide'));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('separando as vozes, o painel diz o que está fazendo', (
    tester,
  ) async {
    final gate = Completer<void>();
    final channel = FakeEchoChannel(
      segments: const [
        MeetingSegment(
          speaker: Speaker.others,
          startMs: 0,
          endMs: 2000,
          text: 'quem fica com a proposta?',
        ),
      ],
    )..diarizeGate = gate;
    await pumpPanel(tester, channel: channel);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(EchoOverlayView)),
    );
    final viewModel = container.read(echoRecorderViewModelProvider.notifier);
    await viewModel.prepareForOpen();
    await viewModel.start();
    unawaited(viewModel.stopAndTranscribe());
    await tester.pump();
    await tester.pump();

    expect(container.read(echoRecorderViewModelProvider).isBusy, isTrue);
    expect(
      find.text('Separando as vozes — da primeira vez, demora mais'),
      findsOneWidget,
    );

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.textContaining('Separando as vozes'), findsNothing);
    expect(container.read(echoRecorderViewModelProvider).phase, EchoPhase.done);
  });

  /// O painel do Echo é o único que fica na frente de uma reunião em curso, e
  /// por isso é o único que não some quando a pessoa clica de volta nela.
  group('gravando, o painel não fecha sozinho', () {
    testWidgets('gravando, perder o foco não fecha', (tester) async {
      answerWindowManager();
      final closing = watchClosing();
      await pumpPanel(tester);

      // Quem relê as permissões antes de o painel aparecer é o `OverlayHost`,
      // não a própria tela — sem esta chamada o painel fica em "Antes de
      // gravar" e o Enter não tem o que fazer.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(EchoOverlayView)),
      );
      await container
          .read(echoRecorderViewModelProvider.notifier)
          .prepareForOpen();
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      // Sem isto o teste passaria por não ter saído do lugar.
      expect(
        container.read(echoRecorderViewModelProvider).isRecording,
        isTrue,
        reason: 'o Enter precisa ter começado a gravação',
      );

      // Começar a gravar fecha o painel de propósito — quem apertou o atalho
      // antes da reunião quer voltar para a reunião. O que se testa é o blur
      // *depois* disso, com a gravação correndo.
      closing.clear();

      await sendWindowEvent(tester, 'blur');
      await tester.pump(const Duration(milliseconds: 200));

      expect(closing, isEmpty);
    });

    testWidgets('parado, perder o foco fecha como antes', (tester) async {
      answerWindowManager();
      final closing = watchClosing();
      await pumpPanel(tester);

      await sendWindowEvent(tester, 'focus');
      closing.clear();

      await sendWindowEvent(tester, 'blur');
      await tester.pump(const Duration(milliseconds: 200));

      expect(closing, contains('beginHide'));
    });
  });

  /// Aonde o painel manda o Hub. O destino fica no disco, que é o que o Hub lê
  /// ao nascer.
  group('o caminho até o Hub', () {
    /// O painel fecha antes de pedir o destino, e fechar espera um quadro.
    Future<HubTarget?> requested(WidgetTester tester) async {
      await tester.pumpAndSettle();
      return HubDestination.take();
    }

    Future<ProviderContainer> ready(
      WidgetTester tester, {
      List<MeetingSegment> segments = const [],
      FakeEchoChannel? channel,
    }) async {
      answerWindowManager();
      watchClosing();
      await pumpPanel(
        tester,
        channel: channel ?? FakeEchoChannel(segments: segments),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(EchoOverlayView)),
      );
      await container
          .read(echoRecorderViewModelProvider.notifier)
          .prepareForOpen();
      await tester.pumpAndSettle();
      return container;
    }

    const speech = [
      MeetingSegment(
        speaker: Speaker.others,
        startMs: 0,
        endMs: 2000,
        text: 'quem fica com a proposta?',
      ),
    ];

    Future<int> record(WidgetTester tester, ProviderContainer container) async {
      final viewModel = container.read(echoRecorderViewModelProvider.notifier);
      await viewModel.start();
      await viewModel.stopAndTranscribe();
      await tester.pumpAndSettle();
      return container.read(echoRecorderViewModelProvider).lastMeeting!.id!;
    }

    testWidgets('"Abrir no Hub" pede a reunião que terminou', (tester) async {
      final container = await ready(tester, segments: speech);
      final id = await record(tester, container);
      expect(find.text('Ver reuniões'), findsNothing);

      await tester.tap(find.text('Abrir no Hub'));

      expect(await requested(tester), (
        moduleId: 'echo',
        tab: EchoTab.meetings,
        itemId: id,
      ));
    });

    testWidgets('o Enter faz o mesmo', (tester) async {
      final container = await ready(tester, segments: speech);
      final id = await record(tester, container);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      expect((await requested(tester))?.itemId, id);
    });

    testWidgets('parado, "Ver reuniões" para na lista', (tester) async {
      await ready(tester);
      final closing = watchClosing();

      await tester.tap(find.text('Ver reuniões'));

      expect(await requested(tester), (
        moduleId: 'echo',
        tab: EchoTab.meetings,
        itemId: null,
      ));
      expect(closing, contains('beginHide'));
    });

    testWidgets('gravando, "Ver reuniões" não para a gravação', (tester) async {
      final container = await ready(tester);
      await container.read(echoRecorderViewModelProvider.notifier).start();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ver reuniões'));

      expect((await requested(tester))?.tab, EchoTab.meetings);
      expect(container.read(echoRecorderViewModelProvider).isRecording, isTrue);
    });

    testWidgets('transcrevendo, "Ver reuniões" também está lá', (tester) async {
      answerWindowManager();
      watchClosing();
      final channel = FakeEchoChannel(segments: speech)
        ..diarizeGate = Completer<void>();
      await pumpPanel(tester, channel: channel);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(EchoOverlayView)),
      );
      final viewModel = container.read(echoRecorderViewModelProvider.notifier);
      await viewModel.prepareForOpen();
      await viewModel.start();
      final stopping = viewModel.stopAndTranscribe();
      // Sem `pumpAndSettle`: a animação da transcrição não para.
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        container.read(echoRecorderViewModelProvider).phase,
        EchoPhase.transcribing,
      );

      await tester.tap(find.text('Ver reuniões'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(await HubDestination.take(), (
        moduleId: 'echo',
        tab: EchoTab.meetings,
        itemId: null,
      ));

      channel.diarizeGate!.complete();
      await stopping;
      await tester.pumpAndSettle();
    });

    testWidgets('sem fala, "Abrir no Hub" pede a reunião do mesmo jeito', (
      tester,
    ) async {
      // Com som nas duas faixas, e nenhuma palavra: muda, seria uma falha.
      final channel = FakeEchoChannel()
        ..stopped = const RecordingFiles(
          micPath: '/tmp/mic.caf',
          systemPath: '/tmp/sistema.caf',
          durationMs: 90000,
          micPeak: 100,
          systemPeak: 100,
        );
      final container = await ready(tester, channel: channel);
      final id = await record(tester, container);

      await tester.tap(find.text('Abrir no Hub'));

      expect((await requested(tester))?.itemId, id);
    });

    testWidgets('⌘, pede os ajustes', (tester) async {
      await ready(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);

      expect((await requested(tester))?.tab, EchoTab.settings);
    });
  });
}
