import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../models/leaf_note.dart';

/// Abre um cartão em branco na primeira vaga livre.
class LeafNewNoteIntent extends Intent {
  const LeafNewNoteIntent();
}

/// Enter: a ação principal da vaga selecionada — editar o que está lá ou
/// anotar onde não há nada.
class LeafActivateIntent extends Intent {
  const LeafActivateIntent();
}

/// Move a seleção pela grade.
class LeafMoveSelectionIntent extends Intent {
  const LeafMoveSelectionIntent({this.columns = 0, this.rows = 0});

  final int columns;
  final int rows;
}

/// Leva o cartão selecionado para a vaga vizinha (`⌘⌥` + seta) — o arrastar
/// da parede, pelo teclado.
class LeafMoveNoteIntent extends Intent {
  const LeafMoveNoteIntent({this.columns = 0, this.rows = 0});

  final int columns;
  final int rows;
}

/// Copia a anotação de uma vaga e fecha o painel.
class LeafCopySlotIntent extends Intent {
  const LeafCopySlotIntent(this.slot);

  final int slot;
}

/// Tira o cartão selecionado da parede.
class LeafDeleteIntent extends Intent {
  const LeafDeleteIntent();
}

/// Devolve à parede o último cartão apagado.
class LeafUndoDeleteIntent extends Intent {
  const LeafUndoDeleteIntent();
}

/// Fecha o painel. O que estava escrito fica guardado.
class LeafCloseIntent extends Intent {
  const LeafCloseIntent();
}

/// Enter dentro do campo: guarda a anotação e devolve o teclado à parede.
class LeafCommitEditIntent extends Intent {
  const LeafCommitEditIntent();
}

/// `⌥1`–`⌥9`: abre aquela vaga para escrever.
class LeafEditSlotIntent extends Intent {
  const LeafEditSlotIntent(this.slot);

  final int slot;
}

/// Esc dentro do campo: desfaz o que foi digitado.
class LeafCancelEditIntent extends Intent {
  const LeafCancelEditIntent();
}

/// `⌘L`: o cartão selecionado vira o seletor de lembrete.
class LeafRemindIntent extends Intent {
  const LeafRemindIntent();
}

/// `⌘B`: põe o cartão selecionado sob o vidro fosco, ou o tira.
class LeafToggleHiddenIntent extends Intent {
  const LeafToggleHiddenIntent();
}

/// Enter no seletor: marca o horário que o campo entendeu.
class LeafCommitReminderIntent extends Intent {
  const LeafCommitReminderIntent();
}

/// Esc no seletor: o cartão volta a ser cartão.
class LeafCancelReminderIntent extends Intent {
  const LeafCancelReminderIntent();
}

/// Abre as preferências (Hub) e fecha o painel.
class LeafOpenSettingsIntent extends Intent {
  const LeafOpenSettingsIntent();
}

/// Mapa de teclado do painel do Leaf.
///
/// São dois mapas, não um: enquanto um cartão está sendo escrito, o teclado
/// pertence ao texto. Setas, `⌘⌫` e os números voltam a ser caracteres, e
/// sobram as duas teclas que o campo precisa — Enter guarda, Esc desfaz. É a
/// mesma regra que o apelido do Pin já seguia.
///
/// O Enter é interceptado **aqui**, e não pelo `onSubmitted` do campo, e é isso
/// que abre espaço para o `⇧⏎`: o `Shortcuts` consome a tecla antes de ela
/// virar texto, mas só a combinação exata registrada — com o Shift junto, a
/// tecla não casa com nada neste mapa, desce até o campo e quebra a linha.
abstract final class LeafOverlayIntents {
  /// Teclas de `1` a `9`, na ordem das vagas.
  static const _numberKeys = <LogicalKeyboardKey>[
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];

  static final browsing = <ShortcutActivator, Intent>{
    const SingleActivator(LogicalKeyboardKey.enter): const LeafActivateIntent(),
    const SingleActivator(LogicalKeyboardKey.numpadEnter):
        const LeafActivateIntent(),
    const SingleActivator(LogicalKeyboardKey.escape): const LeafCloseIntent(),
    const SingleActivator(LogicalKeyboardKey.arrowLeft):
        const LeafMoveSelectionIntent(columns: -1),
    const SingleActivator(LogicalKeyboardKey.arrowRight):
        const LeafMoveSelectionIntent(columns: 1),
    const SingleActivator(LogicalKeyboardKey.arrowUp):
        const LeafMoveSelectionIntent(rows: -1),
    const SingleActivator(LogicalKeyboardKey.arrowDown):
        const LeafMoveSelectionIntent(rows: 1),
    // `⌘⌥` + seta carrega o cartão junto com a seleção: o arrastar e soltar
    // da parede, para quem não tira a mão do teclado.
    const SingleActivator(LogicalKeyboardKey.arrowLeft, meta: true, alt: true):
        const LeafMoveNoteIntent(columns: -1),
    const SingleActivator(LogicalKeyboardKey.arrowRight, meta: true, alt: true):
        const LeafMoveNoteIntent(columns: 1),
    const SingleActivator(LogicalKeyboardKey.arrowUp, meta: true, alt: true):
        const LeafMoveNoteIntent(rows: -1),
    const SingleActivator(LogicalKeyboardKey.arrowDown, meta: true, alt: true):
        const LeafMoveNoteIntent(rows: 1),
    // `⌘+` em qualquer teclado: o sinal de mais mora no `=` do ANSI e tem tecla
    // própria no numérico, e quem aperta `⌘⇧=` está apertando `⌘+`.
    const SingleActivator(LogicalKeyboardKey.equal, meta: true):
        const LeafNewNoteIntent(),
    const SingleActivator(LogicalKeyboardKey.equal, meta: true, shift: true):
        const LeafNewNoteIntent(),
    const SingleActivator(LogicalKeyboardKey.add, meta: true):
        const LeafNewNoteIntent(),
    const SingleActivator(LogicalKeyboardKey.numpadAdd, meta: true):
        const LeafNewNoteIntent(),
    const SingleActivator(LogicalKeyboardKey.backspace, meta: true):
        const LeafDeleteIntent(),
    // `⌘Z` é o desfazer do macOS, e aqui ele só existe fora do campo: com um
    // cartão em edição o desfazer pertence ao texto que está sendo digitado, e
    // o `editing` abaixo não o registra de propósito.
    const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
        const LeafUndoDeleteIntent(),
    const SingleActivator(LogicalKeyboardKey.comma, meta: true):
        const LeafOpenSettingsIntent(),
    // `L` de lembrete. Com `⌘`, como as outras ações sobre o cartão (`⌘⌫`,
    // `⌘Z`): as teclas soltas da parede são os números, e só eles.
    const SingleActivator(LogicalKeyboardKey.keyL, meta: true):
        const LeafRemindIntent(),
    // `B` de borrar. Não `⌘H`, que no macOS esconde o aplicativo inteiro.
    const SingleActivator(LogicalKeyboardKey.keyB, meta: true):
        const LeafToggleHiddenIntent(),
    // **Sem modificadora**: a parede não tem campo de texto enquanto ninguém
    // está escrevendo, então o número está livre — e copiar é o que se vem
    // fazer aqui. Enquanto um cartão é escrito, este mapa inteiro sai de cena
    // (ver [editing]) e o número volta a ser caractere.
    for (var i = 0; i < LeafNote.maxNotes; i++)
      SingleActivator(_numberKeys[i]): LeafCopySlotIntent(i + 1),
    // `⌥` no mesmo número abre o cartão para escrever: a segunda coisa que se
    // faz com uma vaga, na mesma tecla da primeira.
    for (var i = 0; i < LeafNote.maxNotes; i++)
      SingleActivator(_numberKeys[i], alt: true): LeafEditSlotIntent(i + 1),
  };

  /// Mapa enquanto um cartão está sendo escrito.
  static const editing = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.enter): LeafCommitEditIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): LeafCommitEditIntent(),
    SingleActivator(LogicalKeyboardKey.escape): LeafCancelEditIntent(),
  };

  /// Mapa enquanto um cartão é o seletor de lembrete — como o da edição, só
  /// Enter e Esc: o resto do teclado é do campo.
  static const reminding = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.enter): LeafCommitReminderIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): LeafCommitReminderIntent(),
    SingleActivator(LogicalKeyboardKey.escape): LeafCancelReminderIntent(),
  };

  static Map<Type, Action<Intent>> actions({
    required VoidCallback onNewNote,
    required VoidCallback onActivate,
    required void Function({int columns, int rows}) onMoveSelection,
    required void Function({int columns, int rows}) onMoveNote,
    required Future<void> Function(int slot) onCopySlot,
    required ValueChanged<int> onEditSlot,
    required VoidCallback onDelete,
    required VoidCallback onUndoDelete,
    required Future<void> Function() onClose,
    required VoidCallback onCommitEdit,
    required VoidCallback onCancelEdit,
    required Future<void> Function() onOpenSettings,
    required VoidCallback onRemind,
    required VoidCallback onCommitReminder,
    required VoidCallback onCancelReminder,
    required VoidCallback onToggleHidden,
  }) {
    return <Type, Action<Intent>>{
      LeafNewNoteIntent: CallbackAction<LeafNewNoteIntent>(
        onInvoke: (_) => onNewNote(),
      ),
      LeafActivateIntent: CallbackAction<LeafActivateIntent>(
        onInvoke: (_) => onActivate(),
      ),
      LeafMoveSelectionIntent: CallbackAction<LeafMoveSelectionIntent>(
        onInvoke: (intent) =>
            onMoveSelection(columns: intent.columns, rows: intent.rows),
      ),
      LeafMoveNoteIntent: CallbackAction<LeafMoveNoteIntent>(
        onInvoke: (intent) =>
            onMoveNote(columns: intent.columns, rows: intent.rows),
      ),
      LeafCopySlotIntent: CallbackAction<LeafCopySlotIntent>(
        onInvoke: (intent) => onCopySlot(intent.slot),
      ),
      LeafEditSlotIntent: CallbackAction<LeafEditSlotIntent>(
        onInvoke: (intent) {
          onEditSlot(intent.slot);
          return null;
        },
      ),
      LeafDeleteIntent: CallbackAction<LeafDeleteIntent>(
        onInvoke: (_) => onDelete(),
      ),
      LeafUndoDeleteIntent: CallbackAction<LeafUndoDeleteIntent>(
        onInvoke: (_) => onUndoDelete(),
      ),
      LeafCloseIntent: CallbackAction<LeafCloseIntent>(
        onInvoke: (_) => onClose(),
      ),
      LeafCommitEditIntent: CallbackAction<LeafCommitEditIntent>(
        onInvoke: (_) => onCommitEdit(),
      ),
      LeafCancelEditIntent: CallbackAction<LeafCancelEditIntent>(
        onInvoke: (_) => onCancelEdit(),
      ),
      LeafOpenSettingsIntent: CallbackAction<LeafOpenSettingsIntent>(
        onInvoke: (_) => onOpenSettings(),
      ),
      LeafRemindIntent: CallbackAction<LeafRemindIntent>(
        onInvoke: (_) => onRemind(),
      ),
      LeafCommitReminderIntent: CallbackAction<LeafCommitReminderIntent>(
        onInvoke: (_) => onCommitReminder(),
      ),
      LeafCancelReminderIntent: CallbackAction<LeafCancelReminderIntent>(
        onInvoke: (_) => onCancelReminder(),
      ),
      LeafToggleHiddenIntent: CallbackAction<LeafToggleHiddenIntent>(
        onInvoke: (_) => onToggleHidden(),
      ),
    };
  }
}
