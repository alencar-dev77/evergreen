import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:async';
import 'dart:io';

import '../core/storage/app_database.dart';
import '../core/system/module_settings_host.dart';
import '../core/system/notification_service.dart';
import '../core/system/uninstall_service.dart';
import '../core/system/update_notifier.dart';
import '../core/system/update_service.dart';
import '../core/storage/backup_service.dart';
import '../core/storage/safety_copy_index.dart';
import '../core/storage/disk_usage_service.dart';
import '../core/storage/export_service.dart';
import '../core/window/overlay_panel.dart';
import '../core/window/window_kind.dart';
import '../features/awake/data/awake_session_repository.dart';
import '../features/awake/data/awake_settings_repository.dart';
import '../features/awake/data/keyboard_lock_service.dart';
import '../features/awake/data/sleep_assertion_service.dart';
import '../features/echo/data/echo_audio_store.dart';
import '../features/echo/data/echo_channel.dart';
import '../features/echo/data/echo_player.dart';
import '../features/echo/data/echo_repository.dart';
import '../features/echo/data/echo_settings_repository.dart';
import '../core/local_model/apple_local_model.dart';
import '../core/local_model/lm_studio_http.dart';
import '../core/local_model/lm_studio_local_model.dart';
import '../core/local_model/local_model.dart';
import '../core/local_model/local_model_gate.dart';
import '../features/echo/data/echo_summary_runner.dart';
import '../features/focus/data/focus_run_repository.dart';
import '../features/focus/data/focus_session_repository.dart';
import '../features/focus/data/focus_settings_repository.dart';
import '../core/app_info.dart';
import '../core/diagnostics/log_store.dart';
import '../core/system/do_not_disturb_service.dart';
import '../core/system/previous_app_focus_channel.dart';
import '../features/home/data/diagnostics_service.dart';
import '../features/home/data/license_catalog.dart';
import '../features/home/data/app_settings_repository.dart';
import '../features/home/data/hub_intro_repository.dart';
import '../features/home/data/module_settings_repository.dart';
import '../features/home/data/onboarding_repository.dart';
import '../features/home/data/release_highlights_repository.dart';
import '../features/leaf/data/leaf_repository.dart';
import '../features/nest/data/nest_channel.dart';
import '../features/nest/data/nest_file_service.dart';
import '../features/nest/data/nest_settings_repository.dart';
import '../features/nest/data/nest_transfer_repository.dart';
import '../features/notch/data/notch_island_channel.dart';
import '../features/notch/data/notch_settings_repository.dart';
import '../features/pin/data/clipboard_repository.dart';
import '../features/pin/data/clipboard_watcher.dart';
import '../features/pin/data/pin_image_store.dart';
import '../features/pin/data/pin_settings_repository.dart';
import '../features/track/data/track_repository.dart';
import '../features/track/data/track_summarizer.dart';
import '../features/track/data/track_summary_cache.dart';
import '../features/track/data/track_week_notifier.dart';

/// Dependências resolvidas antes do `runApp` e injetadas via `overrides`.
///
/// Manter banco e preferências como providers sobrescritos evita `await` dentro
/// da árvore de widgets — a UI nunca precisa lidar com um estado "carregando
/// infraestrutura".
final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw StateError('appDatabaseProvider precisa de override no main'),
);

final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) =>
      throw StateError('sharedPreferencesProvider precisa de override no main'),
);

/// Qual janela este engine está desenhando.
///
/// Sobrescrito no `main` a partir do argumento que o engine recebeu. O padrão
/// é a janela 0 porque é ela quem hospeda os serviços de fundo — e porque um
/// teste, que não tem janela nenhuma, quer o comportamento de quem faz o
/// trabalho, não o de quem o delega.
final windowKindProvider = Provider<WindowKind>((ref) => WindowKind.overlay);

/// Os backups do banco, na subpasta `Backups` do próprio aplicativo.
///
/// Ali, e não em `~/Documents`: o backup automático precisa acontecer sozinho,
/// e escrever na pasta de Documentos faz o macOS pedir permissão numa hora que
/// ninguém escolheu — um pedido que, recusado, deixaria a proteção desligada
/// sem ninguém saber. A pasta do aplicativo não pede nada, e a tela de
/// preferências tem o botão que a abre no Finder.
final backupServiceProvider = Provider<BackupService>((ref) {
  final database = ref.watch(appDatabaseProvider);

  return BackupService(
    database: database.db,
    directory: Directory(p.join(database.directoryPath, 'Backups')),
  );
});

/// Os textos que saem do Evergreen, na subpasta `Exportações` do aplicativo.
///
/// Ao lado dos backups, e pela mesma razão: ali o macOS não pede permissão
/// nenhuma, e `~/Documents` pediria — no meio de um clique em "Exportar", o
/// que transformaria uma ação de um passo numa caixa de diálogo do sistema.
/// A pasta é funda, então quem escreve o arquivo o mostra no Finder.
final exportServiceProvider = Provider<ExportService>((ref) {
  final database = ref.watch(appDatabaseProvider);

  return LocalExportService(
    directory: Directory(p.join(database.directoryPath, 'Exportações')),
  );
});

/// O registro de erros, na subpasta `Diagnóstico` do aplicativo.
///
/// Ao lado dos backups e das exportações, pela mesma razão. Os dois engines
/// escrevem nele, e só a janela 0 roda a rotação — ver [LocalLogStore].
final logStoreProvider = Provider<LogStore>((ref) {
  final database = ref.watch(appDatabaseProvider);

  return LocalLogStore(
    directory: Directory(p.join(database.directoryPath, 'Diagnóstico')),
    rotates: ref.watch(windowKindProvider) == WindowKind.overlay,
  );
});

/// O que o "Copiar diagnóstico" junta, na tela do aplicativo.
/// As licenças do Evergreen e de tudo o que vai dentro dele — a tela
/// "Licenças", na região de leitura da tela do aplicativo.
final licenseCatalogProvider = Provider<LicenseCatalog>(
  (ref) => const FlutterLicenseCatalog(),
);

final diagnosticsServiceProvider = Provider<DiagnosticsService>(
  (ref) => LocalDiagnosticsService(
    log: ref.watch(logStoreProvider),
    disk: ref.watch(diskUsageServiceProvider),
    modules: () => ref.read(moduleSettingsRepositoryProvider).load(),
    accessibility: PreviousAppFocusChannel.hasAccessibilityPermission,
    echoCapabilities: () => ref.read(echoChannelProvider).capabilities(),
    localModel: () => ref.read(appSettingsRepositoryProvider).load().localModel,
  ),
);

/// O "Desinstalar" da tela do aplicativo e do menu da barra. Ver
/// [UninstallService] para o porquê da interface.
final uninstallServiceProvider = Provider<UninstallService>(
  (ref) => ChannelUninstallService(),
);

/// A atualização pelo Sparkle — a seção "Atualizações" da tela do aplicativo.
final updateServiceProvider = Provider<UpdateService>(
  (ref) => ChannelUpdateService(),
);

/// Quanto a pasta do aplicativo ocupa — o banco e as subpastas ao lado dele.
final diskUsageServiceProvider = Provider<DiskUsageService>(
  (ref) => LocalDiskUsageService(
    directory: Directory(ref.watch(appDatabaseProvider).directoryPath),
  ),
);

final appSettingsRepositoryProvider = Provider<AppSettingsRepository>(
  (ref) => AppSettingsRepository(ref.watch(sharedPreferencesProvider)),
);

/// Quem avisa a janela 0 de que as preferências de módulo mudaram.
///
/// Provider, e não uma chamada estática, para o teste de widget poder pôr uma
/// imitação em memória no lugar: no relógio falso do binding a resposta do
/// canal nunca chega, e a tela que grava um atalho ficaria esperando para
/// sempre. Ver [ModuleSettingsNotifier].
final moduleSettingsNotifierProvider = Provider<ModuleSettingsNotifier>(
  (ref) => const ChannelModuleSettingsNotifier(),
);

/// Quais módulos estão ligados e que tecla abre cada um.
///
/// Lido nos dois engines: o Hub escreve, a janela 0 aplica. Ver
/// `ModuleSettingsHost`.
final moduleSettingsRepositoryProvider = Provider<ModuleSettingsRepository>(
  (ref) => ModuleSettingsRepository(ref.watch(sharedPreferencesProvider)),
);

final hubIntroRepositoryProvider = Provider<HubIntroRepository>(
  (ref) => HubIntroRepository(ref.watch(sharedPreferencesProvider)),
);

final onboardingRepositoryProvider = Provider<OnboardingRepository>(
  (ref) => OnboardingRepository(ref.watch(sharedPreferencesProvider)),
);

final releaseHighlightsRepositoryProvider =
    Provider<ReleaseHighlightsRepository>(
      (ref) =>
          ReleaseHighlightsRepository(ref.watch(sharedPreferencesProvider)),
    );

/// Assinatura da build instalada, lida uma vez por engine.
///
/// É um provider, e não uma chamada direta a [AppInfo.readBuildStamp], para o
/// teste poder dizer qual build ele está simulando — a data do executável real,
/// dentro do `flutter_tester`, é a do próprio `flutter_tester`.
final buildStampProvider = Provider<String>((ref) => AppInfo.readBuildStamp());

final clipboardRepositoryProvider = Provider<ClipboardRepository>(
  (ref) => SqliteClipboardRepository(ref.watch(appDatabaseProvider).db),
);

final pinSettingsRepositoryProvider = Provider<PinSettingsRepository>(
  (ref) => PinSettingsRepository(ref.watch(sharedPreferencesProvider)),
);

/// As imagens copiadas no Pin, na pasta `Pin/Imagens` do aplicativo.
final pinImageStoreProvider = Provider<PinImageStore>((ref) {
  final database = ref.watch(appDatabaseProvider);

  return LocalPinImageStore(
    Directory(p.join(database.directoryPath, 'Pin', 'Imagens')),
  );
});

final pinImageJanitorProvider = Provider<PinImageJanitor>(
  (ref) => PinImageJanitor(
    repository: ref.watch(clipboardRepositoryProvider),
    store: ref.watch(pinImageStoreProvider),
    safetyCopies: SafetyCopyIndex(
      () => ref.read(backupServiceProvider),
      (copy) => SqliteClipboardRepository(copy).imageFiles(),
    ).load,
  ),
);

final clipboardWatcherProvider = Provider<ClipboardWatcher>((ref) {
  final watcher = ClipboardWatcher();
  ref.onDispose(watcher.dispose);
  return watcher;
});

/// Relógio da aplicação.
///
/// É uma dependência como outra qualquer: o cronômetro do Focus mede tempo
/// real, e sem esta costura não daria para verificar uma sessão de 25 minutos
/// sem esperar 25 minutos.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final focusSessionRepositoryProvider = Provider<FocusSessionRepository>(
  (ref) => SqliteFocusSessionRepository(ref.watch(appDatabaseProvider).db),
);

final focusSettingsRepositoryProvider = Provider<FocusSettingsRepository>(
  (ref) => FocusSettingsRepository(ref.watch(sharedPreferencesProvider)),
);

final focusRunRepositoryProvider = Provider<FocusRunRepository>(
  (ref) => FocusRunRepository(ref.watch(sharedPreferencesProvider)),
);

final awakeSettingsRepositoryProvider = Provider<AwakeSettingsRepository>(
  (ref) => AwakeSettingsRepository(ref.watch(sharedPreferencesProvider)),
);

final leafRepositoryProvider = Provider<LeafRepository>(
  (ref) => SqliteLeafRepository(ref.watch(appDatabaseProvider).db),
);

/// A conversa com o destino de arraste, o QuickLook e o seletor de pasta.
///
/// Provider (e não instância global) porque é o que o teste substitui para
/// verificar o painel do Nest sem Finder e sem miniatura.
final nestChannelProvider = Provider<NestChannel>((ref) {
  final channel = NestChannel();
  ref.onDispose(channel.dispose);
  return channel;
});

final nestSettingsRepositoryProvider = Provider<NestSettingsRepository>(
  (ref) => NestSettingsRepository(ref.watch(sharedPreferencesProvider)),
);

/// A conversa com a ilha do notch. Provider pelo motivo de sempre: o teste
/// troca por uma imitação, sem janela nativa.
final notchIslandChannelProvider = Provider<NotchIslandChannel>((ref) {
  final channel = NotchIslandChannel();
  ref.onDispose(channel.dispose);
  return channel;
});

final notchSettingsRepositoryProvider = Provider<NotchSettingsRepository>(
  (ref) => NotchSettingsRepository(ref.watch(sharedPreferencesProvider)),
);

final nestTransferRepositoryProvider = Provider<NestTransferRepository>(
  (ref) => SqliteNestTransferRepository(ref.watch(appDatabaseProvider).db),
);

/// Quem copia e move arquivo pelo Nest.
///
/// Provider (e não uma instância solta) porque o serviço carrega o relógio da
/// aplicação: a hora de uma transferência é o que a agrupa no dia do Track, e
/// verificar isso sem esperar a meia-noite chegar exige poder trocá-lo.
final nestFileServiceProvider = Provider<NestFileService>(
  (ref) => LocalNestFileService(clock: ref.watch(clockProvider)),
);

final echoRepositoryProvider = Provider<EchoRepository>(
  (ref) => SqliteEchoRepository(ref.watch(appDatabaseProvider).db),
);

final echoSettingsRepositoryProvider = Provider<EchoSettingsRepository>(
  (ref) => EchoSettingsRepository(ref.watch(sharedPreferencesProvider)),
);

/// A pasta `Reuniões` do aplicativo, onde mora o áudio das reuniões.
///
/// Ao lado de `Backups` e `Exportações`, e fora do banco: o backup copia o
/// banco, e o áudio fica de fora dele.
final echoAudioStoreProvider = Provider<EchoAudioStore>((ref) {
  final database = ref.watch(appDatabaseProvider);

  return LocalEchoAudioStore(
    Directory(p.join(database.directoryPath, 'Reuniões')),
  );
});

final echoAudioJanitorProvider = Provider<EchoAudioJanitor>(
  (ref) => EchoAudioJanitor(
    repository: ref.watch(echoRepositoryProvider),
    store: ref.watch(echoAudioStoreProvider),
    safetyCopies: SafetyCopyIndex(
      () => ref.read(backupServiceProvider),
      (copy) => SqliteEchoRepository(copy).audioRefs(),
    ).load,
  ),
);

/// O player da reunião. Provider porque o teste troca pelo de mentira.
final echoPlayerProvider = Provider<EchoPlayer>((ref) {
  final player = ChannelEchoPlayer();
  ref.onDispose(() => unawaited(player.unload()));
  return player;
});

/// A conversa com o gravador, o transcritor e o modelo de resumo.
///
/// Provider (e não instância global) porque é o que o teste substitui para
/// verificar o painel do Echo sem microfone, sem reunião e sem modelo.
final echoChannelProvider = Provider<EchoChannel>((ref) {
  final channel = EchoChannel();
  ref.onDispose(channel.dispose);
  return channel;
});

/// Quem resume uma reunião — e, dependendo da janela, quem manda resumir.
///
/// No engine da janela 0 é o [LocalEchoSummaryRunner], que faz o trabalho e
/// atende o canal. No Hub é o [WindowEchoSummaryRunner], que pede à janela 0 e
/// depois pergunta como vai. A troca acontece aqui, e não no chamador, porque
/// **onde o resumo roda é uma decisão de infraestrutura**: quem aperta
/// "Resumir" não tem nada com isso.
///
/// A razão de existir dessa divisão: o Hub é uma sub-janela, e fechá-la destrói
/// o engine dela junto com todo trabalho pendente. Um resumo pedido e deixado
/// correndo enquanto se fecha a janela simplesmente sumia.
final echoSummaryRunnerProvider = Provider<EchoSummaryRunner>((ref) {
  if (ref.watch(windowKindProvider) == WindowKind.hub) {
    return const WindowEchoSummaryRunner();
  }

  return LocalEchoSummaryRunner(
    repository: ref.watch(echoRepositoryProvider),
    settings: ref.watch(echoSettingsRepositoryProvider),
    appSettings: ref.watch(appSettingsRepositoryProvider),
    gate: ref.watch(localModelGateProvider),
  );
});

/// A conversa HTTP com o servidor do LM Studio, presa a `127.0.0.1:1234`.
///
/// Provider porque o teste troca pela imitação — no relógio falso do teste de
/// widget a resposta de um socket nunca chega.
final lmStudioHttpProvider = Provider<LmStudioHttp>((ref) {
  final http = DartLmStudioHttp();
  ref.onDispose(http.close);
  return http;
});

/// Os modelos do LM Studio: carregar, escrever, descarregar.
final lmStudioLocalModelProvider = Provider<LmStudioLocalModel>(
  (ref) => LmStudioLocalModel(
    api: LmStudioApi(ref.watch(lmStudioHttpProvider)),
    ledger: PrefsLmStudioLedger(ref.watch(sharedPreferencesProvider)),
  ),
);

/// A única porta para o modelo local — ver [LocalModelGate].
///
/// Só a janela 0 deve ler este provider: o portão é um por aplicativo, e um
/// segundo no Hub descarregaria o modelo de baixo do primeiro. O Hub fala com
/// ele pelo [localModelClientProvider].
final localModelGateProvider = Provider<LocalModelGate>((ref) {
  final appSettings = ref.watch(appSettingsRepositoryProvider);
  final apple = AppleLocalModel(ref.watch(echoChannelProvider));
  final lmStudio = ref.watch(lmStudioLocalModelProvider);

  final gate = LocalModelGate(
    idleGrace: ref.watch(localModelIdleGraceProvider),
    choice: () async {
      await appSettings.reload();
      return appSettings.load().localModel;
    },
    backendFor: (source) => switch (source) {
      LocalModelSource.apple => apple,
      LocalModelSource.lmStudio => lmStudio,
    },
  );
  ref.onDispose(gate.dispose);
  return gate;
});

/// A folga do portão antes de descarregar — ver [LocalModelGate.idleGrace].
/// Provider para o teste pôr zero e ver a descarga na hora.
final localModelIdleGraceProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 20),
);

/// Pedir um texto ao modelo escolhido — o portão na janela 0, o canal até ele
/// no Hub. Quem pede não sabe a diferença.
final localModelClientProvider = Provider<LocalModelClient>((ref) {
  if (ref.watch(windowKindProvider) == WindowKind.hub) {
    return const WindowLocalModelClient();
  }

  return ref.watch(localModelGateProvider);
});

/// A leitura agregada que o Track faz das tabelas dos outros módulos.
///
/// Só leitura: o Track não tem tabela própria nem migração — ele é a consulta
/// que junta foco, reuniões, cópias e anotações por dia.
final trackRepositoryProvider = Provider<TrackRepository>(
  (ref) => SqliteTrackRepository(ref.watch(appDatabaseProvider).db),
);

/// Quem escreve o parágrafo do dia, no mesmo modelo local que resume as
/// reuniões do Echo — e com a mesma degradação silenciosa quando ele não está
/// disponível.
final trackSummarizerProvider = Provider<TrackSummarizer>(
  (ref) => TrackSummarizer(
    ref.watch(localModelClientProvider),
    ref.watch(appSettingsRepositoryProvider).load().userName,
  ),
);

/// O parágrafo já escrito de cada dia, no plist — ver [TrackSummaryCache].
final trackSummaryCacheProvider = Provider<TrackSummaryCache>(
  (ref) => TrackSummaryCache(
    ref.watch(sharedPreferencesProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// As notificações locais — ver `NotificationChannel.swift`.
///
/// Provider para o teste poder trocar o canal por uma imitação. Só a janela 0
/// tem o lado nativo; no Hub cada `post` responde `false`.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  final service = ChannelNotificationService();
  ref.onDispose(service.dispose);
  return service;
});

/// O aviso de versão nova, uma vez por versão — ver [UpdateNotifier].
final updateNotifierProvider = Provider<UpdateNotifier>(
  (ref) => UpdateNotifier(
    preferences: ref.watch(sharedPreferencesProvider),
    notifications: ref.watch(notificationServiceProvider),
  ),
);

/// O resumo da semana passada, avisado na primeira verificação da segunda.
final trackWeekNotifierProvider = Provider<TrackWeekNotifier>(
  (ref) => TrackWeekNotifier(
    repository: ref.watch(trackRepositoryProvider),
    preferences: ref.watch(sharedPreferencesProvider),
    appSettings: ref.watch(appSettingsRepositoryProvider),
    notifications: ref.watch(notificationServiceProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// A trava que impede o display de dormir.
///
/// Provider (e não uma instância global) porque é o que o teste substitui para
/// verificar o cronômetro do Awake sem tocar no IOKit.
final sleepAssertionServiceProvider = Provider<SleepAssertionService>(
  (ref) => NativeSleepAssertionService(),
);

/// O bloqueio de teclado do Awake.
///
/// Provider pelo mesmo motivo da trava: o teste o troca para verificar o prazo
/// do bloqueio sem engolir o teclado de quem roda a suíte.
final keyboardLockServiceProvider = Provider<KeyboardLockService>(
  (ref) => NativeKeyboardLockService(),
);

/// O Não Perturbe do macOS, que o Focus liga durante o foco.
final doNotDisturbServiceProvider = Provider<DoNotDisturbService>(
  (ref) => NativeDoNotDisturbService(),
);

final awakeSessionRepositoryProvider = Provider<AwakeSessionRepository>(
  (ref) => SqliteAwakeSessionRepository(ref.watch(appDatabaseProvider).db),
);

/// Painel que a janela flutuante está mostrando.
///
/// Só faz sentido no engine da janela 0, o único que desenha o overlay: o
/// atalho global de cada módulo escreve aqui antes de mandar a janela aparecer.
final overlayPanelProvider =
    NotifierProvider<OverlayPanelController, OverlayPanel>(
      OverlayPanelController.new,
    );

class OverlayPanelController extends Notifier<OverlayPanel> {
  @override
  OverlayPanel build() => OverlayPanel.pin;

  void show(OverlayPanel panel) => state = panel;
}
