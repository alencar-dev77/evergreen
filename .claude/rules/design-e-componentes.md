---
paths:
  - "lib/core/design/**"
  - "lib/shared/widgets/**"
  - "lib/features/*/presentation/{views,widgets}/**"
---
# Design e componentes

A skill `evergreen-design` é a fonte de verdade do visual; leia-a antes de montar
tela. Também: [temas](../../docs/design/THEMING.md) e
[especificação da Estufa](../../docs/design/redesign-estufa.md).

## Tokens

- **Dark-only, uma pele só, a "Estufa".** Literal visual existe só em
  `lib/core/design/themes/evergreen_tokens.dart`; todo campo é `required`. Um
  segundo tema voltaria como `EgPalette` completo, nunca como `if`.
- Espaçamento, tamanho de ícone e duração são estáticos em `app_metrics.dart`: o
  ritmo é do produto. Do movimento, só a curva é do tema.
- `copyWith` em estilo de texto vale só para cor. Degrau que falta entra na
  `EgTypeScale`, com nome.
- **Canto contínuo acima de 14** (`EgSquircle.shape`). Superfície interativa usa
  `ShapeDecoration`, nunca `BoxDecoration`.

## Estados

- Hover, pressed, foco, selecionado e desabilitado vêm da `EgSurfaceStyle`, por
  `EgInteractiveSurface` ou `EgSurface`, nunca de `if` no widget. Combinação própria
  compõe uma `EgSurfaceStyle` dos tokens.
- **Selecionado é elevação, peso e um véu de accent, nesta ordem**:
  `innerHairline`, `bodyStrong` e o verde a 16%, nunca chapado.
  Só a elevação sumia no vidro com uma janela clara atrás. Fora isso, verde quer
  dizer ligado ou ação primária, e só.
- Folha visual: `test/goldens/design_state_matrix.png`.

## Movimento

- **"Reduzir movimento" se decide em `AppDurations.movement`** (e `reduced`, para
  pular uma cena). Widget nenhum lê `MediaQuery.disableAnimationsOf`.
- Só deslocamento vira instantâneo; cor e opacidade seguem. O equalizador do Echo
  também: é medida.
- `ScrollController.animateTo` com `Duration.zero` dispara asserção: use `jumpTo`. A
  espera do `OverlayWindow.hide` não é animação e nunca encurta.
- No AppKit, quem responde é `accessibilityDisplayShouldReduceMotion`.

## Botões

- `EgButton` e `EgIconButton` passam pela `EgPressGuard`: seguram até o `Future`
  terminar, mostram spinner depois de 150 ms e nunca soltam antes de 300 ms.
- **O `onPressed` devolve o `Future`**, sem `unawaited`. Exceções: com diálogo do app
  por cima não há spinner, e o pedido de permissão do sistema é descartado de
  propósito (`EchoPermissionRow`).
- Botão de cliques seguidos passa `repeatable: true`.
- Trabalhando, ele continua focável e com o rótulo lido pelo leitor de tela.

## Leitor de tela

- **Quem anuncia é o `EgHoverable`**: papel, estado e uma etiqueta só.
  `semanticLabel` substitui o que os filhos diriam, e o toque é devolvido ao nó.
- A `EgSettingsRow` funde rótulo e controle, menos com `EgSegmentedControl`: cada
  opção é uma parada.
- `selected` é `true` ou nada, nunca `false`. `mergeDescendants: false` quando há
  outro clicável dentro.
- `EgIcon` é decorativo; quem nomeia é o pai. Teste: `semantics_test.dart`.

## Painel (`EgOverlayShell`)

- Todo painel a usa: ela anima a entrada, trata blur e clique-fora, e **garante o
  teclado**. O módulo só diz o que "fechar" significa.
- Sem nó focado, cada tecla vira o bipe do macOS. A casca devolve o foco, sempre
  depois das microtarefas do quadro, para não atropelar o `autofocus` do módulo.
- Todo painel se arrasta pelo fundo (`draggable`), menos a pilha do Nest no notch.
- `dismissOnBlur: false` é opt-in; no Echo, só gravando ou transcrevendo.

## Teclado e campos

- **Tela com atalho precisa de um `FocusScope` logo abaixo do `Shortcuts`.** No macOS
  o `TextField` larga o foco a cada clique fora, e sem esse chão a tela emudece; o
  sintoma é o Esc que não fecha. Já está na `EgOverlayShell` e no `hub_view.dart`.
- **Campo de texto guarda ao perder o foco**, por qualquer caminho. O Esc é a única
  saída que descarta, e desfaz antes de o campo sair da árvore.
- Ação destrutiva sem pergunta precisa de desfazer (o `⌘Z` do Leaf), não de diálogo.

## Marca e ícones

- Ícone é path próprio (`EgIcon`), não Material Icons.
- **A marca é um desenho só**, `eg_brand_mark.dart`. Os `.png` são gerados dele por
  `flutter test --run-skipped -t assets test/tools/brand_assets_test.dart`, que
  escreve no repositório. Não há `.svg` ao lado.
