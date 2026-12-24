---
paths:
  - "lib/features/track/**"
  - "lib/core/local_model/**"
  - "test/features/track/**"
  - "test/core/local_model/**"
  - "lib/features/echo/data/echo_summary_runner.dart"
---
# Track e modelo local

Porquês: [track](../../docs/arquitetura/track-diario-do-dia.md),
[modelo local](../../docs/arquitetura/modelo-local-escolhivel.md).

## Track

- **Só lê o que os outros gravaram**: sem tabela, sem escrita, sem migração.
- **Nunca lê o conteúdo do Pin**: a consulta pede `copied_at` e `type`. Ao modelo vai
  só o agregado.
- Mede tempo registrado: foco **mais** reunião.
- Módulo que quer aparecer aqui grava alguma coisa, e limpa na própria escrita, no
  prazo do Focus (`FocusSessionRepository.keptWeeks`), que a PRIVACY.md promete.
- **O parágrafo do dia é cache, não dado**: vive no plist (`TrackSummaryCache`), com
  assinatura do dia, fora do backup. Vence em 14 dias, e apagar uma sessão ou reunião
  tira o do dia dela.

## Modelo local

- **A resposta é enfeite.** Sem Apple Intelligence, abaixo do macOS 26 ou com o LM
  Studio desligado, a tela fica inteira sem o texto, sem aviso nem espaço reservado.
- **Sem volta silenciosa para o Apple Intelligence**: quem escolheu o LM Studio espera
  o LM Studio. LM Studio antigo ou com token aparece como recusa.
- O padrão é o Apple Intelligence (`AppleLocalModel`); a alternativa é o LM Studio, com
  contexto de 32k, e com ele o "Resumir" do Echo não depende do Apple Intelligence.
- **Uma porta só: o `LocalModelGate`, na janela 0.** O Track pede do Hub pelo
  `LocalModelHost`. Quem chama não sabe qual modelo responde; o tamanho do bloco vem
  de `contextTokens`.
- Um pedido por vez, e descarrega 20 s depois de a fila esvaziar (`idleGrace`), nunca
  entre blocos.
- **Só descarrega o que ele carregou.** O anotado em `app.local_model_loaded_instance`
  é descarregado na abertura seguinte (`sweep`), para o caso de queda.
- LM Studio: HTTP preso a `127.0.0.1:1234`, **sem campo de endereço**, pela API nativa
  (`/api/v1`). O servidor só é ligado pelo "Ligar" da tela do aplicativo.
- O Hub pergunta de cinco em cinco segundos quem está na memória, e acende a bolinha
  do rodapé.
- **Todo texto de modelo diz quem o escreveu**: o Echo grava o nome de exibição
  (`summary_model`, nunca o id), e a leitura e a exportação mostram "Resumido por …";
  o cache do Track guarda o modelo, e a escolha entra na assinatura do dia.

## O nome de quem usa, no texto do modelo

- **Vazio é o normal**: nada depende dele.
- Quem o usa põe o nome **no texto** (`Speaker.labelFor`) **e na instrução**, que o
  cerca: só vale para as falas marcadas com ele, e não é citado se a pessoa não falou
  (`LocalEchoSummaryRunner.rulesFor`). O resto é escrito sobre o assunto, não sobre
  quem disse.
- Na janela 0, releia antes (`AppSettingsRepository.reload`): ele é escrito no Hub.
