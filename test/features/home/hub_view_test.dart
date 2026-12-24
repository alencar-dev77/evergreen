import 'package:evergreen/app/providers.dart';
import 'package:evergreen/core/storage/app_database.dart';
import 'package:evergreen/features/echo/data/echo_repository.dart';
import 'package:evergreen/features/echo/models/meeting.dart';
import 'package:evergreen/features/echo/models/transcription_language.dart';
import 'package:evergreen/features/echo/presentation/viewmodels/echo_library_view_model.dart';
import 'package:evergreen/features/echo/presentation/viewmodels/echo_playback_view_model.dart';
import 'package:evergreen/features/leaf/data/leaf_repository.dart';
import 'package:evergreen/features/track/data/track_repository.dart';
import 'package:evergreen/core/design/app_theme.dart';
import 'package:evergreen/features/home/models/evergreen_module.dart';
import 'package:evergreen/features/home/presentation/viewmodels/app_screen_request.dart';
import 'package:evergreen/features/home/presentation/viewmodels/hub_detail_view_model.dart';
import 'package:evergreen/features/home/presentation/viewmodels/hub_presence_view_model.dart';
import 'package:evergreen/features/home/presentation/viewmodels/updates_view_model.dart';
import 'package:evergreen/shared/widgets/eg_shortcut_recorder.dart';
import 'package:evergreen/features/home/presentation/widgets/local_model_section.dart';
import 'package:evergreen/features/home/presentation/views/hub_view.dart';
import 'package:evergreen/features/home/presentation/widgets/hub_highlights.dart';
import 'package:evergreen/features/home/presentation/widgets/licenses_reader.dart';
import 'package:evergreen/features/home/presentation/widgets/module_switch.dart';
import 'package:evergreen/shared/feature_flags.dart';
import 'package:evergreen/shared/widgets/eg_screen_header.dart';
import 'package:evergreen/shared/widgets/eg_toggle.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import 'already_introduced.dart';
import '../focus/fake_focus_session_repository.dart';
import '../echo/fake_echo_channel.dart';
import '../pin/fake_clipboard_repository.dart';
import 'backup_fixture.dart';
import 'fake_diagnostics_service.dart';
import 'fake_license_catalog.dart';
import 'fake_disk_usage_service.dart';
import 'fake_module_settings_notifier.dart';
import '../echo/fake_export_service.dart';
import '../echo/fake_echo_audio.dart';
import '../pin/fake_pin_image_store.dart';

void main() {
  late SharedPreferences preferences;

  /// Um banco de verdade, em memória: o Echo lê as reuniões dele e o Track lê
  /// as quatro tabelas que os módulos escrevem.
  late Database db;

  setUp(() async {
    // Duas chaves, dois caminhos de primeira vez que este teste não quer: a
    // apresentação de boas-vindas (que espera seis cliques em "Próximo") e a
    // pergunta do nome (que leva o Hub para a tela do aplicativo). Aqui o app
    // já foi apresentado e já sabe com quem fala.
    SharedPreferences.setMockInitialValues({
      ...alreadyIntroduced(),
      'app.user_name': 'Lucas',
    });
    preferences = await SharedPreferences.getInstance();

    db = sqlite3.openInMemory();
    AppDatabase.migrate(db);
  });

  tearDown(() => db.close());

  Future<void> pumpHub(
    WidgetTester tester, {
    FakeEchoPlayer? player,
    List<String> audioFiles = const [],
  }) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pinImageStoreProvider.overrideWithValue(FakePinImageStore()),
          clipboardRepositoryProvider.overrideWithValue(
            FakeClipboardRepository([]),
          ),
          focusSessionRepositoryProvider.overrideWithValue(
            FakeFocusSessionRepository(),
          ),
          sharedPreferencesProvider.overrideWithValue(preferences),
          // A janela 0, que é quem aplica o interruptor de módulo, não existe
          // dentro de um teste — e a resposta do canal dela nunca chegaria no
          // relógio falso do binding.
          moduleSettingsNotifierProvider.overrideWithValue(
            FakeModuleSettingsNotifier(),
          ),
          // O Echo lê as reuniões do banco e pergunta ao sistema o que a
          // máquina permite — nem um nem outro existem dentro de um teste.
          echoAudioStoreProvider.overrideWithValue(
            FakeEchoAudioStore(audioFiles),
          ),
          echoPlayerProvider.overrideWithValue(player ?? FakeEchoPlayer()),
          echoRepositoryProvider.overrideWithValue(SqliteEchoRepository(db)),
          echoChannelProvider.overrideWithValue(FakeEchoChannel()),
          exportServiceProvider.overrideWithValue(FakeExportService()),
          // O Track lê o mesmo banco — ele não tem tabela própria.
          trackRepositoryProvider.overrideWithValue(SqliteTrackRepository(db)),
          // A tela do Leaf lê a parede para dizer quantas vagas estão em uso.
          leafRepositoryProvider.overrideWithValue(SqliteLeafRepository(db)),
          // A tela do aplicativo lê a pasta de backups ao
          // montar.
          backupServiceProvider.overrideWithValue(
            temporaryBackupService(database: db),
          ),
          diskUsageServiceProvider.overrideWithValue(FakeDiskUsageService()),
          diagnosticsServiceProvider.overrideWithValue(
            FakeDiagnosticsService(),
          ),
          licenseCatalogProvider.overrideWithValue(const FakeLicenseCatalog()),
        ],
        child: MaterialApp(theme: AppTheme.build(), home: const HubView()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Registra o que o Hub pede à janela dele.
  ///
  /// `WindowController.hide` fala pelo canal do `desktop_multi_window`, que num
  /// teste não tem lado nativo — o mock é o que deixa a intenção de esconder
  /// observável.
  /// Registra quando o Hub vai atrás da própria janela para escondê-la.
  ///
  /// O `hide` em si não acontece em teste — ele passa pelo despachante de
  /// canais do `desktop_multi_window`, que registra um handler real e, com ele,
  /// engole qualquer mock. O que dá para observar, e é o que importa aqui, é o
  /// passo anterior: perguntar ao engine qual é a janela dele. Ninguém mais no
  /// Hub faz essa pergunta, então ela só aparece quando o Esc decidiu sair.
  List<String> watchWindowLookups() {
    final lookups = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('mixin.one/desktop_multi_window');

    messenger.setMockMethodCallHandler(channel, (call) async {
      lookups.add(call.method);
      return call.method == 'getWindowDefinition'
          ? {'windowId': '1', 'windowArgument': 'hub'}
          : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    return lookups;
  }

  group('esc', () {
    testWidgets('sem nada aberto, esconde a janela do Hub', (tester) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(lookups, contains('getWindowDefinition'));
    });

    /// Depois de sair de um campo de texto, o Esc seguinte ainda esconde.
    ///
    /// Só no macOS, que é onde o `TextField` larga o foco a cada clique fora
    /// dele — e o foco largado ia parar no escopo da rota, acima do
    /// `CallbackShortcuts` do Hub. Dali nenhuma tecla voltava a descer: um
    /// clique num campo de preferência deixava a janela sem Esc até ser
    /// reaberta. Nas outras plataformas o campo não larga nada, e o teste
    /// passaria sem testar.
    testWidgets('depois de sair de um campo, o Esc ainda esconde a janela', (
      tester,
    ) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      // O Echo é a única tela do Hub com campo de texto — e ele mora na aba
      // de ajustes, que não é a que abre: quem abre o Echo vem ver as
      // reuniões.
      await tester.tap(find.text('Echo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField).first;
      await tester.dragUntilVisible(
        field,
        find.byType(SingleChildScrollView).first,
        const Offset(0, -80),
      );
      await tester.tap(field);
      await tester.pumpAndSettle();

      // Um clique em qualquer outro lugar da janela tira o cursor do campo.
      await tester.tap(find.text('Evergreen').first);
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(lookups, contains('getWindowDefinition'));
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('com a região aberta, fecha a região e a janela fica', (
      tester,
    ) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HubView)),
      );
      container.read(hubDetailProvider.notifier).open(EvergreenModule.echo);
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      // Um Esc desfaz uma coisa só, e a de dentro vem primeiro.
      expect(container.read(hubDetailProvider), isNull);
      expect(lookups, isEmpty);
    });
  });

  /// O lado nativo falando com o Hub pelo canal da janela dele.
  Future<void> tell(WidgetTester tester, String method) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'hub_window',
      const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(HubView)));

  /// O Evergreen saiu da frente (#194): o Hub se esconde, a não ser que ainda
  /// esteja servindo para alguma coisa.
  group('sair do Evergreen', () {
    testWidgets('esconde a janela', (tester) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      await tell(tester, 'onAppLeft');

      expect(lookups, contains('getWindowDefinition'));
    });

    testWidgets('com uma leitura aberta, a janela fica', (tester) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);
      final container = containerOf(tester);

      container.read(hubDetailProvider.notifier).open(EvergreenModule.echo);
      await tester.pumpAndSettle();
      await tell(tester, 'onAppLeft');
      expect(lookups, isEmpty);
      expect(container.read(hubDetailProvider), EvergreenModule.echo);

      container.read(hubDetailProvider.notifier).close();
      container.read(appDetailProvider.notifier).open(AppDetail.licenses);
      await tester.pumpAndSettle();
      await tell(tester, 'onAppLeft');
      expect(lookups, isEmpty);
    });

    testWidgets('com um diálogo por cima, a janela fica', (tester) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      showDialog<void>(
        context: tester.element(find.byType(HubView)),
        builder: (_) => const SizedBox(),
      );
      await tester.pumpAndSettle();
      await tell(tester, 'onAppLeft');

      expect(lookups, isEmpty);
    });

    testWidgets('com o cartão da versão nova, a janela fica', (tester) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      containerOf(tester).read(updatePresentationProvider.notifier).open();
      await tell(tester, 'onAppLeft');

      expect(lookups, isEmpty);
    });

    testWidgets('na apresentação de boas-vindas, a janela fica', (
      tester,
    ) async {
      await preferences.remove('app.onboarding_seen_build');
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      await tell(tester, 'onAppLeft');

      expect(lookups, isEmpty);
    }, skip: !FeatureFlags.onboarding);

    testWidgets('nas novidades, a janela fica', (tester) async {
      await preferences.remove('app.seen_highlights');
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      expect(find.byType(HubHighlights), findsOneWidget);
      await tell(tester, 'onAppLeft');

      expect(lookups, isEmpty);
    });

    /// O caminho dos Ajustes do macOS: a janela espera, por quantas idas e
    /// vindas forem, até a pessoa clicar nela — o mouse passando por cima já
    /// ativa o app, e não é uma volta.
    testWidgets('com uma permissão pedida, espera até um clique', (
      tester,
    ) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      containerOf(tester).read(hubPresenceProvider.notifier).waitForSystem();
      await tell(tester, 'onAppLeft');
      await tell(tester, 'onAppLeft');
      expect(lookups, isEmpty);

      await tester.tap(find.text('Echo').first);
      await tester.pumpAndSettle();
      await tell(tester, 'onAppLeft');
      expect(lookups, contains('getWindowDefinition'));
    });

    testWidgets('a espera com prazo acaba sozinha', (tester) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      containerOf(tester)
          .read(hubPresenceProvider.notifier)
          .waitForSystem(atMost: const Duration(seconds: 5));
      await tell(tester, 'onAppLeft');
      expect(lookups, isEmpty);

      await tester.pump(const Duration(seconds: 6));
      await tell(tester, 'onAppLeft');
      expect(lookups, contains('getWindowDefinition'));
    });

    testWidgets('sair várias vezes não tira o Esc da janela', (tester) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      await tell(tester, 'onAppLeft');
      await tell(tester, 'onAppLeft');
      await tell(tester, 'onAppLeft');
      lookups.clear();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(lookups, contains('getWindowDefinition'));
    });

    testWidgets('guarda o campo que estava em edição', (tester) async {
      watchWindowLookups();
      await pumpHub(tester);
      await tester.tap(find.text('Echo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField).first;
      await tester.dragUntilVisible(
        field,
        find.byType(SingleChildScrollView).first,
        const Offset(0, -80),
      );
      await tester.enterText(field, 'Zanzibar');
      await tester.pumpAndSettle();
      bool isSaved() => preferences.getKeys().any(
        (key) => '${preferences.get(key)}'.contains('Zanzibar'),
      );
      expect(isSaved(), isFalse);

      await tell(tester, 'onAppLeft');

      expect(isSaved(), isTrue);
    });

    /// Esquecida numa janela escondida, a gravação deixaria todos os atalhos
    /// globais suspensos.
    testWidgets('cancela a gravação de um atalho', (tester) async {
      watchWindowLookups();
      await pumpHub(tester);
      final recorder = find.byType(EgShortcutRecorder).first;
      await tester.scrollUntilVisible(
        recorder,
        80,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(recorder);
      await tester.pumpAndSettle();
      bool isRecording() =>
          tester.widget<EgShortcutRecorder>(recorder).isRecording;
      expect(isRecording(), isTrue);

      await tell(tester, 'onAppLeft');

      expect(isRecording(), isFalse);
    });
  });

  /// O `⌘Q` com o Hub na frente (#196): esconde a janela, e é tudo.
  group('⌘Q', () {
    testWidgets('esconde a janela', (tester) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);

      await tell(tester, 'onCloseRequested');

      expect(lookups, contains('getWindowDefinition'));
    });

    testWidgets('com uma leitura aberta, esconde e a leitura fica', (
      tester,
    ) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);
      final container = containerOf(tester);
      container.read(hubDetailProvider.notifier).open(EvergreenModule.echo);
      await tester.pumpAndSettle();

      await tell(tester, 'onCloseRequested');

      expect(lookups, contains('getWindowDefinition'));
      expect(container.read(hubDetailProvider), EvergreenModule.echo);
    });

    /// Com a leitura aberta e a janela escondida, não há onde pausar.
    testWidgets('o áudio da reunião para', (tester) async {
      final meeting = SqliteEchoRepository(db).insert(
        Meeting(
          title: 'Planejamento',
          startedAt: DateTime.now(),
          durationMs: 60000,
          language: TranscriptionLanguage.ptBR,
          segments: const [],
          audioFile: 'com-audio.m4a',
        ),
      );
      final player = FakeEchoPlayer();
      watchWindowLookups();
      await pumpHub(tester, player: player, audioFiles: ['com-audio.m4a']);
      await tester.tap(find.text('Echo').first);
      await tester.pumpAndSettle();
      final container = containerOf(tester);
      container.read(echoLibraryViewModelProvider.notifier).select(meeting.id!);
      container.read(hubDetailProvider.notifier).open(EvergreenModule.echo);
      await tester.pumpAndSettle();
      await container.read(echoPlaybackViewModelProvider.notifier).play();
      await tester.pump();
      expect(player.isPlaying, isTrue);

      await tell(tester, 'onCloseRequested');

      expect(player.isPlaying, isFalse);
      expect(container.read(hubDetailProvider), EvergreenModule.echo);
    });

    testWidgets('com um diálogo por cima, esconde e o diálogo fica', (
      tester,
    ) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);
      showDialog<void>(
        context: tester.element(find.byType(HubView)),
        builder: (_) => const Text('Pergunta'),
      );
      await tester.pumpAndSettle();

      await tell(tester, 'onCloseRequested');

      expect(lookups, contains('getWindowDefinition'));
      expect(find.text('Pergunta'), findsOneWidget);
    });

    testWidgets('encerra a espera por uma permissão', (tester) async {
      watchWindowLookups();
      await pumpHub(tester);
      final container = containerOf(tester);
      container.read(hubPresenceProvider.notifier).waitForSystem();

      await tell(tester, 'onCloseRequested');

      expect(container.read(hubPresenceProvider), isFalse);
    });

    testWidgets('guarda o campo em edição, e a janela volta com Esc', (
      tester,
    ) async {
      final lookups = watchWindowLookups();
      await pumpHub(tester);
      await tester.tap(find.text('Echo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField).first;
      await tester.dragUntilVisible(
        field,
        find.byType(SingleChildScrollView).first,
        const Offset(0, -80),
      );
      await tester.enterText(field, 'Zanzibar');
      await tester.pumpAndSettle();

      await tell(tester, 'onCloseRequested');

      expect(
        preferences.getKeys().any(
          (key) => '${preferences.get(key)}'.contains('Zanzibar'),
        ),
        isTrue,
      );

      lookups.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(lookups, contains('getWindowDefinition'));
    });
  });

  /// Nenhuma tela do Hub pode estourar na largura mínima da janela (720px, em
  /// `MainFlutterWindow.swift`). É a largura em que a pessoa pode deixar a
  /// janela, e uma linha de configuração que não cabe vira uma faixa listrada
  /// atravessando a tela.
  ///
  /// Não há `expect`: um `RenderFlex overflowed` já reprova o teste sozinho.
  testWidgets('nenhuma tela estoura na largura mínima da janela', (
    tester,
  ) async {
    await pumpHub(tester);

    tester.view.physicalSize = const Size(720, 900);
    await tester.pumpAndSettle();

    for (final module in EvergreenModule.values) {
      // `.first` é o item da barra lateral: o módulo aberto tem o mesmo nome no
      // cabeçalho da tela, e a barra vem antes na árvore.
      await tester.tap(find.text(module.name).first);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Aplicativo'));
    await tester.pumpAndSettle();
  });

  testWidgets('o pedido de outra tela leva ao Modelo local do aplicativo', (
    tester,
  ) async {
    await pumpHub(tester);
    await tester.tap(find.text(EvergreenModule.echo.name).first);
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HubView)),
    );
    container
        .read(appScreenRequestProvider.notifier)
        .show(AppScreenTarget.localModel);
    await tester.pumpAndSettle();

    final card = find.byType(LocalModelSection);
    expect(card, findsOneWidget);
    // Rolado até ele: na janela baixa, o cartão nasce abaixo da dobra.
    final top = tester.getTopLeft(card).dy;
    expect(top, lessThan(600));
    expect(top, greaterThanOrEqualTo(0));
    // Atendido: voltar à tela do aplicativo depois não rola sozinho.
    expect(container.read(appScreenRequestProvider), isNull);
  });

  group('licenças', () {
    Future<void> openLicenses(WidgetTester tester) async {
      await pumpHub(tester);
      // A janela já crescida para caber a região: no app quem a cresce é o
      // lado nativo, que num teste não existe.
      tester.view.physicalSize = const Size(1460, 680);
      await tester.tap(find.text('Aplicativo'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Ver'));
      await tester.tap(find.text('Ver'));
      await tester.pumpAndSettle();
    }

    testWidgets('abrem na região de leitura da tela do aplicativo', (
      tester,
    ) async {
      await openLicenses(tester);

      expect(find.byType(LicensesReader), findsOneWidget);
      expect(
        find.textContaining('usa 2 componentes de outras pessoas'),
        findsOneWidget,
      );

      // Um componente por vez: abrir o segundo fecha o primeiro.
      await tester.tap(find.text('flutter_riverpod'));
      await tester.pumpAndSettle();
      expect(find.text('MIT License'), findsOneWidget);

      await tester.tap(find.text('FluidAudio'));
      await tester.pumpAndSettle();
      expect(find.text('MIT License'), findsNothing);
      expect(find.text('Apache License'), findsOneWidget);
    });

    testWidgets('o Esc fecha a região, e trocar de tela também', (
      tester,
    ) async {
      await openLicenses(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(LicensesReader), findsNothing);

      await tester.tap(find.text('Ver'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pin').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicativo'));
      await tester.pumpAndSettle();
      expect(find.byType(LicensesReader), findsNothing);
    });
  });

  /// A tela de um módulo curto (o Awake) tem menos conteúdo que a janela, e a
  /// área de detalhe rola: sem esticar a linha do Hub, ela encolhia até a altura
  /// do conteúdo e o `Row` a centralizava verticalmente — o módulo abria com o
  /// texto no meio da tela enquanto Pin e Focus abriam no topo.
  testWidgets('toda tela do Hub começa no topo, cheia ou vazia', (
    tester,
  ) async {
    await pumpHub(tester);

    double topOf(EvergreenModule module) {
      // `.last` porque o nome do módulo aparece duas vezes: na barra lateral e
      // no cabeçalho da tela.
      return tester.getTopLeft(find.text(module.name).last).dy;
    }

    final expected = topOf(EvergreenModule.pin);

    for (final module in EvergreenModule.values) {
      await tester.tap(find.text(module.name).first);
      await tester.pumpAndSettle();

      expect(
        topOf(module),
        expected,
        reason: 'o cabeçalho de ${module.name} não começa na mesma altura',
      );
    }
  });

  group('ligar e desligar um módulo', () {
    /// Abre a tela de um módulo pela barra lateral.
    Future<void> open(WidgetTester tester, EvergreenModule module) async {
      await tester.tap(find.text(module.name).first);
      await tester.pumpAndSettle();
    }

    /// A tranca que o [ModuleGate] fecha por cima da tela do módulo.
    Finder closedGate() => find.descendant(
      of: find.byType(ModuleGate),
      matching: find.byType(ExcludeFocus),
    );

    /// Vira o interruptor mestre da tela aberta — o do topo, não os do módulo.
    Future<void> flip(WidgetTester tester) async {
      await tester.tap(
        find.descendant(
          of: find.byType(EgMasterSwitch),
          matching: find.byType(EgToggle),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('todo módulo disponível abre com o interruptor no topo', (
      tester,
    ) async {
      await pumpHub(tester);

      for (final module in EvergreenModule.values.where((m) => m.isAvailable)) {
        await open(tester, module);

        // O Track é o único sem interruptor: ele não liga nem desliga, se
        // apaga quando os módulos que o alimentam se apagam. No lugar da
        // chave, ele diz o que é.
        if (module == EvergreenModule.track) {
          expect(find.byType(EgMasterSwitch), findsNothing);
          expect(find.text('nada é gravado aqui'), findsOneWidget);
          continue;
        }

        expect(
          find.byType(EgMasterSwitch),
          findsOneWidget,
          reason: 'o ${module.name} abriu sem interruptor',
        );
      }
    });

    testWidgets('desligado, o módulo continua na lista e some do resto', (
      tester,
    ) async {
      await pumpHub(tester);
      await open(tester, EvergreenModule.leaf);

      await flip(tester);

      // Continua na barra lateral — é por ela que se religa. Some da lista é o
      // beco sem saída que este arranjo existe para evitar.
      expect(find.text('Leaf'), findsWidgets);
      expect(find.text('Desligado'), findsOneWidget);

      // E o corpo da tela fica apagado e fora de alcance: o `ExcludeFocus` é o
      // que o `ModuleGate` põe por fora de tudo, e nada mais no app usa um.
      expect(closedGate(), findsOneWidget);
    });

    testWidgets('religar devolve a tela inteira', (tester) async {
      await pumpHub(tester);
      await open(tester, EvergreenModule.leaf);

      await flip(tester);
      expect(find.text('Desligado'), findsOneWidget);

      await flip(tester);
      expect(find.text('Desligado'), findsNothing);
      expect(closedGate(), findsNothing);
    });
  });
}
