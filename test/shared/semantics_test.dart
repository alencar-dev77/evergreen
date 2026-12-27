import 'dart:ui' show Tristate;

import 'package:evergreen/core/design/app_theme.dart';
import 'package:evergreen/features/echo/models/meeting.dart';
import 'package:evergreen/features/echo/models/meeting_search.dart';
import 'package:evergreen/features/echo/models/meeting_segment.dart';
import 'package:evergreen/features/echo/models/transcription_language.dart';
import 'package:evergreen/features/echo/presentation/widgets/echo_search_results.dart';
import 'package:evergreen/features/leaf/models/leaf_note.dart';
import 'package:evergreen/features/leaf/presentation/widgets/leaf_note_card.dart';
import 'package:evergreen/features/pin/models/clipboard_item.dart';
import 'package:evergreen/features/pin/models/pin_quick_shortcut.dart';
import 'package:evergreen/features/nest/models/nest_item.dart';
import 'package:evergreen/features/nest/presentation/widgets/nest_item_card.dart';
import 'package:evergreen/features/pin/presentation/widgets/pin_list_item.dart';
import 'package:evergreen/shared/widgets/eg_button.dart';
import 'package:evergreen/shared/widgets/eg_icon.dart';
import 'package:evergreen/shared/widgets/eg_key_cap.dart';
import 'package:evergreen/shared/widgets/eg_nav_tile.dart';
import 'package:evergreen/shared/widgets/eg_pill.dart';
import 'package:evergreen/shared/widgets/eg_screen_header.dart';
import 'package:evergreen/shared/widgets/eg_segmented_control.dart';
import 'package:evergreen/shared/widgets/eg_settings_row.dart';
import 'package:evergreen/shared/widgets/eg_toggle.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// O que o VoiceOver encontra na interface do Evergreen.
///
/// Existe porque nada disto aparece na tela: um rótulo semântico que some não
/// quebra nenhum pixel e não falha nenhum outro teste — ele simplesmente deixa
/// de existir, em silêncio. É o mesmo motivo pelo qual a matriz de estados
/// visuais tem um golden.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  group('elemento interativo', () {
    testWidgets('botão se anuncia como botão, com o rótulo visível', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, EgButton(label: 'Copiar', onPressed: () {}));

      expect(
        tester.getSemantics(find.byType(EgButton)),
        isSemantics(
          label: 'Copiar',
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
        ),
      );

      handle.dispose();
    });

    testWidgets('botão sem ação se anuncia desabilitado', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const EgButton(label: 'Restaurar'));

      expect(
        tester.getSemantics(find.byType(EgButton)),
        isSemantics(hasEnabledState: true, isEnabled: false),
      );

      handle.dispose();
    });

    testWidgets('botão só de ícone toma o nome do tooltip', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        EgIconButton(
          icon: EgIconData.star,
          tooltip: 'Fixar (⌘P)',
          onPressed: () {},
        ),
      );

      // Sem isto ele é, para quem não vê a tela, um botão sem nome nenhum.
      expect(find.bySemanticsLabel('Fixar (⌘P)'), findsOneWidget);

      handle.dispose();
    });
  });

  // Rótulo próprio cala os filhos, e com eles o toque do `GestureDetector`: o
  // leitor anunciava um botão que não conseguia acionar (#241).
  group('rótulo próprio continua acionável', () {
    Future<void> expectTap(
      WidgetTester tester,
      Finder finder,
      int Function() taps,
    ) async {
      final node = tester.getSemantics(finder);
      expect(node, isSemantics(isButton: true, hasTapAction: true));
      tester.semantics.tap(find.semantics.byLabel(node.label));
      await tester.pump();
      expect(taps(), 1);
    }

    testWidgets('item da barra lateral', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(
        tester,
        SizedBox(
          width: 240,
          child: EgNavTile(
            icon: EgIconData.star,
            title: 'Pin',
            isSelected: false,
            onTap: () => taps++,
          ),
        ),
      );
      await expectTap(tester, find.byType(EgNavTile), () => taps);
      handle.dispose();
    });

    testWidgets('aba do Hub', (tester) async {
      final handle = tester.ensureSemantics();
      String? chosen;
      await pump(
        tester,
        EgFilterPills<String>(
          values: const ['Ajustes', 'Reuniões'],
          selected: 'Ajustes',
          labelOf: (tab) => tab,
          onSelected: (tab) => chosen = tab,
        ),
      );
      tester.semantics.tap(find.semantics.byLabel('Reuniões'));
      expect(chosen, 'Reuniões');
      handle.dispose();
    });

    testWidgets('linha do Pin', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(
        tester,
        SizedBox(
          width: 400,
          child: PinListItem(
            item: ClipboardItem.capture('um texto'),
            isSelected: false,
            onTap: () => taps++,
          ),
        ),
      );
      await expectTap(tester, find.byType(PinListItem), () => taps);
      handle.dispose();
    });

    testWidgets('cartão do Nest', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(
        tester,
        SizedBox(
          width: 400,
          child: NestItemCard(
            position: 1,
            item: NestItem(
              path: '/a/contrato.pdf',
              isDirectory: false,
              sizeInBytes: 2048,
              modifiedAt: DateTime(2026, 8, 28),
            ),
            isSelected: false,
            onTap: () => taps++,
          ),
        ),
      );
      await expectTap(tester, find.byType(NestItemCard), () => taps);
      handle.dispose();
    });

    testWidgets('cartão do Leaf', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(
        tester,
        LeafNoteCard(
          note: LeafNote(
            id: 1,
            slot: 3,
            content: 'ligar para o banco',
            createdAt: DateTime(2026, 12, 24, 9),
          ),
          isSelected: false,
          isCopied: false,
          onTap: () => taps++,
          onDelete: () {},
          onRemind: () {},
          onToggleHidden: () {},
          now: DateTime(2026, 12, 24, 10),
        ),
      );
      await expectTap(tester, find.byType(LeafNoteCard), () => taps);
      handle.dispose();
    });

    testWidgets('sem ação, não promete toque', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        const EgIconButton(icon: EgIconData.star, tooltip: 'Fixar'),
      );
      expect(
        tester.getSemantics(find.byType(EgIconButton)),
        isSemantics(isEnabled: false, hasTapAction: false),
      );
      handle.dispose();
    });
  });

  testWidgets('cada opção do seletor é uma parada, e dá para escolhê-la', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    String? chosen;
    await pump(
      tester,
      SizedBox(
        width: 600,
        child: EgSettingsRow(
          label: 'Duração padrão',
          description: 'Quanto a trava dura.',
          trailing: EgSegmentedControl<String>(
            value: '1 h',
            options: const ['30 min', '1 h', '2 h', 'Sempre'],
            labelOf: (option) => option,
            onChanged: (option) => chosen = option,
          ),
        ),
      ),
    );

    for (final option in ['30 min', '1 h', '2 h', 'Sempre']) {
      expect(
        tester.getSemantics(find.text(option)),
        isSemantics(
          label: option,
          isButton: true,
          hasTapAction: true,
          isSelected: option == '1 h',
        ),
      );
    }
    expect(
      tester.getSemantics(find.text('Duração padrão')),
      isSemantics(label: 'Duração padrão\nQuanto a trava dura.'),
    );

    // O Tab para no seletor inteiro, e o nó que recebe o foco diz qual é.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      find.semantics.byPredicate(
        (node) => node.flagsCollection.isFocused == Tristate.isTrue,
      ),
      isSemantics(label: 'Duração padrão', value: '1 h', isFocused: true),
    );

    tester.semantics.tap(find.semantics.byLabel('2 h'));
    expect(chosen, '2 h');
    handle.dispose();
  });

  testWidgets('o interruptor do cabeçalho tem nome, estado e toque', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    bool? changed;
    await pump(
      tester,
      EgMasterSwitch(value: true, onChanged: (value) => changed = value),
    );

    expect(
      tester.getSemantics(find.byType(EgToggle)),
      isSemantics(
        label: 'Usar este módulo',
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
      ),
    );
    tester.semantics.tap(find.semantics.byLabel('Usar este módulo'));
    expect(changed, isFalse);
    handle.dispose();
  });

  group('estado que só a cor mostraria', () {
    testWidgets('a linha escolhida se anuncia escolhida', (tester) async {
      final handle = tester.ensureSemantics();
      final item = ClipboardItem.capture('12345678900');

      await pump(
        tester,
        SizedBox(
          width: 400,
          child: PinListItem(item: item, isSelected: true, onTap: () {}),
        ),
      );

      expect(
        tester.getSemantics(find.byType(PinListItem)),
        isSemantics(isSelected: true, hasSelectedState: true),
      );

      handle.dispose();
    });

    testWidgets('a linha não escolhida fica calada sobre isso', (tester) async {
      final handle = tester.ensureSemantics();
      final item = ClipboardItem.capture('12345678900');

      await pump(
        tester,
        SizedBox(
          width: 400,
          child: PinListItem(item: item, isSelected: false, onTap: () {}),
        ),
      );

      // "Não selecionado" em toda linha é ruído: o padrão do macOS é anunciar
      // só o item escolhido.
      expect(
        tester.getSemantics(find.byType(PinListItem)),
        isSemantics(hasSelectedState: false),
      );

      handle.dispose();
    });

    testWidgets('a linha da prateleira diz o nome e o que o arquivo é', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      await pump(
        tester,
        SizedBox(
          width: 400,
          child: NestItemCard(
            position: 1,
            item: NestItem(
              path: '/Users/eu/Documentos/contrato.pdf',
              isDirectory: false,
              sizeInBytes: 2048,
              modifiedAt: DateTime(2026, 8, 28),
            ),
            isSelected: false,
            onTap: () {},
          ),
        ),
      );

      // A miniatura é uma imagem sem texto: sem esta frase a lista sai como uma
      // sequência de nomes de arquivo sem nada que os distinga.
      expect(
        tester.getSemantics(find.byType(NestItemCard)),
        isSemantics(label: 'contrato.pdf, 2 KB'),
      );

      handle.dispose();
    });

    testWidgets('o arquivo que sumiu diz isso, e não só fica apagado', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      await pump(
        tester,
        SizedBox(
          width: 400,
          child: NestItemCard(
            position: 1,
            item: NestItem(
              path: '/Users/eu/Documentos/contrato.pdf',
              isDirectory: false,
              sizeInBytes: 2048,
              modifiedAt: DateTime(2026, 8, 28),
              isMissing: true,
            ),
            isSelected: false,
            onTap: () {},
          ),
        ),
      );

      expect(
        tester.getSemantics(find.byType(NestItemCard)),
        isSemantics(label: 'contrato.pdf, não está mais no lugar'),
      );

      handle.dispose();
    });

    testWidgets('o interruptor é interruptor, não botão', (tester) async {
      final handle = tester.ensureSemantics();

      await pump(
        tester,
        SizedBox(
          width: 600,
          child: EgSettingsRow.toggle(
            label: 'Iniciar com o macOS',
            value: true,
            onChanged: (_) {},
          ),
        ),
      );

      // O rótulo está na linha e o estado no controle: só juntos eles dizem
      // alguma coisa, e por isso a linha inteira é um item só.
      expect(
        tester.getSemantics(find.byType(EgToggle)),
        isSemantics(
          label: 'Iniciar com o macOS',
          hasToggledState: true,
          isToggled: true,
          isButton: false,
        ),
      );

      handle.dispose();
    });
  });

  group('o que o desenho não fala', () {
    testWidgets('a linha do Pin diz o que é, o tipo e o atalho', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final item = ClipboardItem.capture(
        'um texto qualquer',
      ).copyWith(alias: 'anotação', isPinned: true);

      await pump(
        tester,
        SizedBox(
          width: 400,
          child: PinListItem(
            item: item,
            isSelected: false,
            shortcut: const PinQuickShortcut(
              group: PinShortcutGroup.pinned,
              number: 2,
            ),
            onTap: () {},
          ),
        ),
      );

      expect(
        tester.getSemantics(find.byType(PinListItem)),
        isSemantics(
          label: 'anotação: um texto qualquer, Texto, fixado, atalho Option 2',
        ),
      );

      handle.dispose();
    });

    group('o cartão do Leaf', () {
      final now = DateTime(2026, 12, 24, 10);

      Future<void> pumpCard(
        WidgetTester tester, {
        DateTime? remindAt,
        bool isHidden = false,
      }) => pump(
        tester,
        LeafNoteCard(
          note: LeafNote(
            id: 1,
            slot: 3,
            content: 'ligar para o banco',
            createdAt: DateTime(2026, 12, 24, 9),
            remindAt: remindAt,
            isHidden: isHidden,
          ),
          isSelected: false,
          isCopied: false,
          onTap: () {},
          onDelete: () {},
          onRemind: () {},
          onToggleHidden: () {},
          now: now,
        ),
      );

      testWidgets('diz o lembrete e o horário', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpCard(tester, remindAt: DateTime(2026, 12, 25, 9));

        expect(
          tester.getSemantics(find.byType(LeafNoteCard)),
          isSemantics(
            label: 'Vaga 3, ligar para o banco, lembrete amanhã 09:00',
          ),
        );

        handle.dispose();
      });

      testWidgets('oculto, diz o lembrete e não o texto', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpCard(
          tester,
          remindAt: DateTime(2026, 12, 24, 15, 30),
          isHidden: true,
        );

        expect(
          tester.getSemantics(find.byType(LeafNoteCard)),
          isSemantics(label: 'Vaga 3, oculta, lembrete 15:30'),
        );

        handle.dispose();
      });

      testWidgets('sem lembrete, ou com um que já tocou, não fala dele', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();

        for (final remindAt in [null, DateTime(2026, 12, 24, 9, 30)]) {
          await pumpCard(tester, remindAt: remindAt);
          expect(
            tester.getSemantics(find.byType(LeafNoteCard)),
            isSemantics(label: 'Vaga 3, ligar para o banco'),
          );
        }

        handle.dispose();
      });
    });

    testWidgets('o atalho é falado por extenso, não pelos símbolos', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const EgShortcutDisplay(keys: ['⌘', '⇧', 'C']));

      // `⌘⇧C` lido caractere a caractere não ensina o atalho a ninguém.
      expect(
        tester.getSemantics(find.byType(EgShortcutDisplay)),
        isSemantics(label: 'Atalho Command Shift C'),
      );

      handle.dispose();
    });

    testWidgets('ícone é decorativo enquanto ninguém o nomeia', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const EgIcon(EgIconData.star));

      // O pai é quem nomeia: nomear os dois faria o leitor dizer duas vezes.
      expect(
        find.descendant(
          of: find.byType(EgIcon),
          matching: find.byType(Semantics),
        ),
        findsNothing,
      );

      handle.dispose();
    });

    testWidgets('ícone nomeado vira imagem com legenda', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        const EgIcon(EgIconData.star, semanticLabel: 'Guardada'),
      );

      expect(
        tester.getSemantics(find.byType(EgIcon)),
        isSemantics(label: 'Guardada', isImage: true),
      );

      handle.dispose();
    });
  });

  group('busca do Echo', () {
    testWidgets('cada trecho se lê numa frase: quem, quando e o quê', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final results = MeetingSearch.index([
        Meeting(
          id: 1,
          title: 'Planejamento',
          startedAt: DateTime(2026, 10, 1, 10),
          durationMs: 60000,
          language: TranscriptionLanguage.ptBR,
          segments: const [
            MeetingSegment(
              speaker: Speaker.others,
              startMs: 62000,
              endMs: 66000,
              text: 'O orçamento ainda está aberto.',
              voice: 2,
            ),
            MeetingSegment(
              speaker: Speaker.others,
              startMs: 0,
              endMs: 1000,
              text: 'Começamos.',
              voice: 1,
            ),
          ],
        ),
      ]).search('orçamento');

      await pump(
        tester,
        SizedBox(
          width: 600,
          child: EchoSearchResults(
            query: 'orçamento',
            results: results,
            activeEntry: 0,
            onOpen: (_) {},
            now: DateTime(2026, 10, 1, 12),
          ),
        ),
      );

      // Os pedaços grifados não podem virar palavras soltas para o leitor —
      // a linha é uma coisa só, e clicável.
      expect(
        find.bySemanticsLabel(
          'Pessoa 2, 01:02, O orçamento ainda está aberto.',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Reunião Planejamento, Hoje às 10:00, 1 trecho'),
        findsOneWidget,
      );

      handle.dispose();
    });
  });
}
