---
paths:
  - "lib/core/window/**"
  - "lib/app/**"
  - "lib/core/system/{keyboard_state_guard,previous_app_focus_channel}.dart"
  - "lib/shared/widgets/eg_overlay_shell.dart"
  - "macos/Runner/{MainFlutterWindow,AppDelegate}.swift"
  - "lib/main.dart"
  - "lib/features/home/**/hub_presence*"
  - "macos/Runner/Base.lproj/MainMenu.xib"
---
# Janelas e painéis

A casca do painel (`EgOverlayShell`), o `FocusScope` e os campos de texto estão em
[design-e-componentes](design-e-componentes.md).

## Janela 0 (o painel flutuante)

- **Compartilhada por todos os módulos com painel, e nunca se cria outra.** Só ela
  pode ser borderless e sempre no topo. Exceção única: a ilha do notch, que não tem
  engine. [Porquê](../../docs/arquitetura/focus-janela-compartilhada.md),
  [alternativa nativa](../../docs/ideias/sugestoes-futuras-migracao-nativa.md).
- **Nunca é destruída, só escondida.** O que precisa viver com tudo fechado (captura
  do Pin, cronômetro, trava do Awake) mora no engine dela, ligado no
  `EvergreenBootstrap`.
- **É um `NSPanel` não-ativante.** Quem a exibe é o `OverlayWindowChannel`, nunca
  `windowManager.show()`, que ativa o app e faz o anterior piscar.
- Nível e `collectionBehavior` moram no `MainFlutterWindow`: `setAlwaysOnTop` os
  rebaixaria para baixo de um app em tela cheia.
- **Modificadoras:** a janela não vê o `⌘` do atalho global que a abriu, e todo
  atalho com `⌘` ou `⌥` falharia calado. O `resyncModifiers` posta um `flagsChanged`
  a cada `didBecomeKey`. Não dá para fazer do lado Dart.
- **`OverlayWindow.hide` apaga o painel e espera um quadro** antes de esconder; sem
  isso, o próximo a abrir mostra o anterior por um quadro.
- `setMovable(true)` existe só para o `startDragging`. A área transparente é a
  barreira do clique-fora e nunca arrasta.
- **A posição arrastada vale até fechar.** Painel já na tela não é recentralizado por
  quem o traz de volta (#66): o `_showOverlay` só devolve o teclado.

## Hub

- **Fixo em 980×680**, sem redimensionar; só cresce para a região de leitura, pelo
  `HubWindowChannel.setDetailWidth`. Cresce em torno do próprio centro e volta pelo
  mesmo caminho, acertando o que a tela não deixou.
- **Nasce escondido e se exibe sozinho** depois do primeiro quadro (`main.dart`):
  exibi-lo de fora mostra uma janela em branco com o teclado.
- Abre na tela do cursor, por conta nativa: `NSWindow.center()` erra com dois
  monitores.
- **Some quando o Evergreen sai da frente** (#194), como no Esc. Quem decide é o
  `HubPresenceViewModel`: fica com leitura aberta, diálogo, abertura, apresentação,
  novidades, cartão de versão nova ou permissão em andamento. Tela que **peça uma
  permissão** chama `waitForSystem` antes. O aviso é nativo: o `AppLifecycleState`
  do Hub não é confiável.
- **`⌘Q` esconde o Hub, nunca encerra o Evergreen** (#196): a troca é no
  `MainMenu.xib`, e não um veto em `applicationShouldTerminate`, que seguraria o
  desligar do Mac e o Sparkle. Quem encerra é o menu da barra, que antes espera a
  reunião do Echo ser guardada (`finishBeforeQuit`, #206).

## Entre os dois engines

- **Fechar o Hub destrói o engine dele e tudo o que estava pendente**, sem erro.
  Trabalho demorado roda na janela 0; o Hub pede e pergunta o andamento. Modelo:
  `EchoSummaryRunner`, escolhido pelo `windowKindProvider`.
- Canal entre janelas é **unidirecional e registrado uma vez**, na janela 0: um Hub
  reaberto rápido encontraria o registro do engine morto.
- Plugin nativo novo pode precisar entrar no callback de sub-janela do
  `MainFlutterWindow.swift`: sub-janela nasce sem plugins.

## Mouse e foco

- **O mouse em cima de uma janela do Evergreen a seleciona** (#173). No Dart, o
  `MouseRegion` da `EgOverlayShell`; no Swift, o `WindowSelection`, por onde passam
  atalho, mouse e primeiro clique. Nunca um `makeKey` solto.
- Só o painel seleciona, não o vazio transparente. Foco que chega assim não é abertura,
  e não chama o `onShow`.
- Painel em que uma tecla comum faz algo sem volta desliga o `selectOnHover` (o Echo
  gravando). Cercas em [notch.md](../../docs/arquitetura/notch.md).
