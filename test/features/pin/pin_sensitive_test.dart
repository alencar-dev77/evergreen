import 'package:evergreen/app/providers.dart';
import 'package:evergreen/core/design/app_theme.dart';
import 'package:evergreen/core/storage/app_database.dart';
import 'package:evergreen/core/window/overlay_window.dart';
import 'package:evergreen/features/pin/data/clipboard_repository.dart';
import 'package:evergreen/features/pin/models/clipboard_item.dart';
import 'package:evergreen/features/pin/models/pin_search.dart';
import 'package:evergreen/features/pin/presentation/viewmodels/pin_overlay_state.dart';
import 'package:evergreen/features/pin/presentation/viewmodels/pin_overlay_view_model.dart';
import 'package:evergreen/features/pin/presentation/views/pin_overlay_view.dart';
import 'package:evergreen/features/pin/presentation/widgets/pin_list_item.dart';
import 'package:evergreen/features/pin/presentation/widgets/pin_preview_pane.dart';
import 'package:evergreen/shared/widgets/eg_text_field.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import 'fake_pin_image_store.dart';

/// O texto que o gerenciador de senhas marca como sigiloso: visível e copiável
/// no painel, e nunca no banco.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const secret = 'xK9#mPz2-correto';
  const channel = MethodChannel('pasteboard_watcher');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Database db;
  late ProviderContainer container;
  late List<MethodCall> nativeCalls;

  PinOverlayViewModel viewModel() =>
      container.read(pinOverlayViewModelProvider.notifier);
  PinOverlayState state() => container.read(pinOverlayViewModelProvider);
  List<Object?> stored() => db
      .select('SELECT content FROM clipboard_items ORDER BY id;')
      .map((row) => row['content'])
      .toList();

  /// Com um respiro entre as cópias: a lista ordena pela hora, e o banco a
  /// guarda em milissegundos.
  Future<void> pause() => Future<void>.delayed(const Duration(milliseconds: 2));

  Future<void> emit(String method, String content) =>
      messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method, content)),
        (_) {},
      );
  Future<void> copyMarked(String content) => emit('onCopySensitive', content);
  Future<void> copyPlain(String content) => emit('onCopy', content);

  Future<void> start({Map<String, Object> preferences = const {}}) async {
    SharedPreferences.setMockInitialValues(preferences);
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        clipboardRepositoryProvider.overrideWithValue(
          SqliteClipboardRepository(db),
        ),
        pinImageStoreProvider.overrideWithValue(FakePinImageStore()),
      ],
    );
    addTearDown(container.dispose);
    viewModel().startWatching();
    await pumpEventQueue();
  }

  setUp(() {
    OverlayWindow.instance.resetForTest();
    db = sqlite3.openInMemory();
    AppDatabase.migrate(db);
    nativeCalls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      nativeCalls.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    db.close();
  });

  group('na captura', () {
    test('aparece na lista e não chega ao banco', () async {
      await start();
      await copyPlain('antes');
      await pause();
      await copyMarked(secret);
      await pause();
      await copyPlain('depois');
      await pumpEventQueue();

      expect(state().results.map((item) => item.content), [
        'depois',
        secret,
        'antes',
      ]);
      expect(stored(), ['antes', 'depois']);
    });

    test('copiado de novo sem a marca, continua fora do banco', () async {
      await start();
      await copyMarked(secret);
      await copyPlain('$secret\n');
      await pumpEventQueue();

      expect(state().results, hasLength(1));
      expect(stored(), isEmpty);
    });

    test('apaga a linha antiga do mesmo texto, menos a fixada', () async {
      await start();
      await copyPlain('$secret\n');
      await copyPlain('fixada');
      await copyPlain('outra coisa');
      await pumpEventQueue();
      viewModel().togglePin(
        state().results.firstWhere((item) => item.content == 'fixada'),
      );

      await copyMarked(secret);
      await copyMarked('fixada');
      await pumpEventQueue();

      expect(stored(), ['fixada', 'outra coisa']);
      expect(state().pinned.single.content, 'fixada');
    });

    test('não volta depois de encerrar e abrir de novo', () async {
      await start();
      await copyMarked(secret);
      await copyPlain('comum');
      await pumpEventQueue();
      expect(state().results, hasLength(2));

      container.dispose();
      await start();

      expect(state().results.single.content, 'comum');
    });

    test('respeita o tipo desligado e o teto do histórico', () async {
      await start(
        preferences: {
          'pin.ignored_types': ['link'],
          'pin.history_limit': 50,
        },
      );
      await copyMarked('https://exemplo.com/?token=1');
      for (var i = 0; i < 60; i++) {
        await copyMarked('segredo-$i');
      }
      await pumpEventQueue();

      expect(state().results, hasLength(50));
      expect(state().results.first.content, 'segredo-59');
    });
  });

  group('no item', () {
    test('copiar devolve o texto com a marca, sem gravar', () async {
      await start();
      await copyMarked(secret);
      await pumpEventQueue();

      expect(await viewModel().copySelected(), isTrue);
      expect(nativeCalls.last.method, 'writeSensitive');
      expect(nativeCalls.last.arguments, secret);
      expect(stored(), isEmpty);
    });

    test('não fixa nem recebe apelido', () async {
      await start();
      await copyMarked(secret);
      await pumpEventQueue();

      viewModel().togglePinSelected();
      viewModel().setAlias(state().selectedItem!, 'banco');

      expect(state().pinned, isEmpty);
      expect(state().selectedItem!.hasAlias, isFalse);
      expect(stored(), isEmpty);
    });

    test('some ao excluir e ao apagar o histórico', () async {
      await start();
      await copyMarked(secret);
      await copyMarked('outro');
      await pumpEventQueue();

      // A seleção continuou no primeiro que entrou.
      viewModel().deleteSelected();
      expect(state().results.single.content, 'outro');

      viewModel().forgetSensitive();
      expect(state().results, isEmpty);
    });

    test('a busca não acha pela senha, só pela palavra', () {
      final item = ClipboardItem.capture(secret, id: -1, isSensitive: true);

      expect(PinSearch.match(item, 'xK9'), isNull);
      expect(PinSearch.match(item, 'sigiloso'), isNotNull);
      expect(item.title, ClipboardItem.mask);
      expect(item.copyWith(copiedAt: DateTime(2026)).isSensitive, isTrue);
    });

    test('o olho fecha ao trocar de item e ao abrir o painel', () async {
      await start();
      await copyMarked(secret);
      await copyMarked('outro');
      await pumpEventQueue();

      viewModel().toggleRevealSelected();
      expect(state().revealedId, isNotNull);
      viewModel().moveSelection(-1);
      expect(state().revealedId, isNull);

      viewModel().toggleRevealSelected();
      final opening = viewModel().prepareForOpen();
      // Já escondido antes de a leitura das preferências terminar.
      expect(state().revealedId, isNull);
      await opening;
    });
  });

  group('no painel', () {
    Future<void> pumpPanel(WidgetTester tester) async {
      // Fora do relógio falso do binding, onde a espera pela fila não anda.
      await tester.runAsync(() async {
        await start();
        await copyMarked(secret);
        await pumpEventQueue();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.build(),
            home: const PinOverlayView(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('o olho mostra e esconde, sem abrir o preview', (tester) async {
      await pumpPanel(tester);
      expect(find.text(secret), findsNothing);
      expect(find.text(ClipboardItem.mask), findsOneWidget);

      await tester.tap(find.byType(PinRevealButton));
      await tester.pumpAndSettle();
      expect(find.text(secret), findsOneWidget);
      expect(find.byType(PinPreviewPane), findsNothing);

      await tester.tap(find.byType(PinRevealButton));
      await tester.pumpAndSettle();
      expect(find.text(secret), findsNothing);
    });

    testWidgets('⌘B mostra; o preview não tem apelido nem seleção de texto', (
      tester,
    ) async {
      await pumpPanel(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      final preview = find.byType(PinPreviewPane);
      expect(preview, findsOneWidget);
      expect(find.text(secret), findsNothing);
      expect(
        find.descendant(of: preview, matching: find.byType(EgTextField)),
        findsNothing,
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: preview, matching: find.text(secret)),
        findsOneWidget,
      );
      // Um pedaço selecionado daqui sairia sem a marca, e seria gravado.
      expect(
        find.descendant(of: preview, matching: find.byType(SelectableText)),
        findsNothing,
      );
    });

    testWidgets('o leitor de tela não lê o texto escondido', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPanel(tester);

      expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(secret))),
        findsNothing,
      );
      expect(
        find.bySemanticsLabel(RegExp('Texto sigiloso, escondido')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('Mostrar texto')), findsOneWidget);
      semantics.dispose();
    });
  });
}
