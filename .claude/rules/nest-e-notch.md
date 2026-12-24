---
paths:
  - "lib/features/{nest,notch}/**"
  - "test/features/{nest,notch}/**"
  - "macos/Runner/{Nest,Notch}*.swift"
---
# Nest e notch

Porquês: [nest](../../docs/arquitetura/nest-prateleira-de-arquivos.md),
[notch](../../docs/arquitetura/notch.md).

## Receber arquivo

- **Quem recebe o arraste é o delegate da janela**, nunca a janela nem uma view
  invisível: as duas falham em silêncio.
- O `NestDrop` recusa o arraste que saiu da própria prateleira.
- **Chacoalhar** (`NestDragMonitor`): *perguntar, nunca escutar*. Durante um arraste o
  AppKit não entrega movimento, então se lê `NSEvent.mouseLocation` e
  `pressedMouseButtons`, sem permissão. Só dispara com arquivo na mão (tipo **e**
  `changeCount`), e é a única porta em que o painel vai até o cursor.
- **Levar ao notch:** o mesmo relógio pergunta pelo cursor. Na barra, até 60 pt de
  cada lado, dispara na hora (salvo monitor encostado acima); até 120 pt de cada lado
  e 96 pt abaixo, com 150 ms parado. Quem recebe continua sendo a janela 0
  (`positionAtNotch`); uma janela própria já foi tentada e nunca recebeu nada.

## Mandar arquivo

- Pastas favoritas (`⌘1..⌘9`), com desfazer; ou arrastar para fora, sem desfazer.
- Mover por arraste é uma promessa de arquivo que nós cumprimos: um `.move` declarado
  nascia proibido.
- Conversa com o disco só pelo `NestFileService`, que é interface.

## Pilha e ilha

- **Com notch, a pilha mora nele** (`NestNotchPile`), e fechar o Nest com arquivos
  nunca a some. `⌘⇧R` com arquivos mostra a pilha; vazio, a prateleira.
- **A ilha (`NotchIsland.swift`) é a única exceção à janela 0**, por não ter Flutter
  dentro. Não é precedente para painel nenhum.
- O Dart manda a `NotchActivity` pronta, com as cores dos tokens; o Swift só desenha,
  com medidas próprias (a única exceção à regra dos literais).
- A ilha devolve os botões e o `onShown`, que tira o relógio do módulo da barra de
  menus (`MenuBarContent.inNotch`), só com uma tela.
- **Sem recorte, nada disto existe**: nem ilha, nem porta, nem preferência.
