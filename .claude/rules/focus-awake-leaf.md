---
paths:
  - "lib/features/{focus,awake,leaf}/**"
  - "test/features/{focus,awake,leaf}/**"
  - "lib/core/system/do_not_disturb_service.dart"
  - "macos/Runner/{DoNotDisturb,KeyboardLock}Channel.swift"
  - "macos/Runner/MainFlutterWindow.swift"
---
# Focus, Awake e Leaf

## Focus

- **O Não Perturbe é ligado pela Central de Controle, via Acessibilidade**: não há
  API. O app só desliga o que ele mesmo ligou.

## Awake: a trava

- `IOPMAssertionCreateWithName` em dois modos: `PreventUserIdleDisplaySleep` (tela) e
  `PreventUserIdleSystemSleep` (só o sistema). O `wakelock_plus` não dava escolha.
- **Uma assertion por processo**: trocar de modo registra a nova antes de soltar a
  antiga. Aparece como `Evergreen: Awake` no `pmset -g assertions`.
- O modo é preferência do Hub. A trava morre com o processo, mesmo em "Sempre".
- Grava uma linha por trava **solta**, para o Track. A que está de pé não tem duração.

## Awake: bloqueio de teclado

- `CGEventTap`, só na janela 0. **Não lê o que foi digitado** e não grava nada.
- Pede a Acessibilidade e não funciona com a entrada segura ligada: nos dois casos o
  painel diz por quê.
- **A saída nunca depende do teclado**: o prazo (1, 5, 10 min, ou "Sempre", só no
  Hub), o "Desbloquear", o clique fora e o menu da barra.
- **O bloqueio é o painel**: fechá-lo, trocar de painel ou desligar o módulo devolvem
  o teclado.
- **O tap roda em thread própria, e nela não entra AppKit**: `NSEvent(cgEvent:)` do
  Caps Lock aborta o processo. O subtipo da tecla de sistema é lido na principal.

## Leaf

- Esvaziar o campo apaga a anotação, e sair dele confirma sozinho; por isso a parede
  guarda o último cartão arrancado até o painel fechar, para o `⌘Z`.
- Trocar a parede pelo Hub chama `leafWallReplaced`: os lembretes só existem na
  janela 0.
