---
paths:
  - "lib/features/pin/**"
  - "test/features/pin/**"
  - "macos/Runner/MainFlutterWindow.swift"
---
# Pin

Imagens e prints: [pin-imagens.md](../../docs/arquitetura/pin-imagens.md).

## Captura

- **Nativa, e o evento é o `changeCount`, não o conteúdo** (`PasteboardWatcherChannel`,
  a cada 200 ms): o macOS não notifica, e comparar conteúdo perdia a cópia repetida.
  Duas cópias dentro de 200 ms viram uma; não há API que resolva.
- O Swift guarda o canal de **quem chamou `start`**, sempre a janela 0.
- Quando o Pin escreve texto, o `acknowledge` confere o conteúdo antes de engolir o
  evento: outro app pode ter copiado no meio. O `writeImage` marca sozinho.

## Imagem

- **É arquivo em `Pin/Imagens`, não linha no banco.** O nome vem do hash; a linha
  guarda o JSON na coluna `image`, e `content` vira `imagem:<hash>.<ext>`, que faz a
  repetida subir. Por isso a busca lê `searchableContent`.
- Fora do backup. **Arquivo que nenhuma linha quer é lixo** (`PinImageJanitor`),
  salvo o citado por uma cópia "antes de restaurar".
- **Texto ganha de imagem** na mesma cópia (`PinImageCapture`). Colar devolve a
  imagem, nunca o caminho.
- "Guardar prints" vem desligado, porque pede acesso à Mesa. O `ScreenshotWatcher`
  só entrega arquivo com `kMDItemIsScreenCapture` e tamanho parado; o Pin guarda a
  própria cópia.

## Texto sigiloso (#221)

- **O marcado com `org.nspasteboard.ConcealedType` nunca chega ao banco**, só à
  memória da janela 0, com `id` negativo. Por isso não fixa nem recebe apelido.
- Coberto por máscara de tamanho fixo, com um olho (`⌘B`). Busca e leitor de tela não
  leem o coberto; à mostra é `Text`, nunca `SelectableText`, que copiaria sem a marca.
- Copiar devolve o texto marcado (`writeSensitive`). Se ele já estava no banco, a
  linha não fixada sai. "Apagar histórico" alcança essa memória (`pinHistoryCleared`).

## Busca (`PinSearch`)

- Casar e pontuar são a mesma conta, e ela é do domínio, nunca do widget.
- **Os fixados nunca são reordenados pela busca**: `⌥2` aponta sempre para o mesmo.
- **Subsequência só no apelido e na linha exibida**; no conteúdo inteiro, só o
  casamento literal.

## Tipos e gerador

- O tipo é decidido na captura e gravado. **Mexeu no `ClipboardItemClassifier`, suba o
  `version`**: é o que faz `reclassifyOutdated` refazer o histórico. Imagens são puladas.
- **O Pin só escreve num lugar: o gerador de CPF e CNPJ**, uma linha no topo do filtro
  do documento, com `⌘G`. As pílulas dos dois estão sempre na fila, e clicar copia em
  vez de abrir.
- `selectedIndex == -1` é também o gerador; cabeçalho de grupo usa `_noIndex = -2`.
- O módulo 11 mora só em `TaxId`: os documentos diferem apenas nos pesos (`weightAt`).
