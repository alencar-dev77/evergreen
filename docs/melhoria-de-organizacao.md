# Melhoria de organização

> **Status: proposta**, de 23/12/2026 ([#224](https://github.com/alencar-dev77/evergreen/issues/224)).
> Nada daqui vale antes do OK de quem mantém. Cada etapa vira uma issue e uma PR
> próprias, e este arquivo é apagado quando a última entrar.

O código do Evergreen está organizado e bem testado. O que ficou para trás é o
que está em volta dele: as regras num arquivo só, a pasta `docs/` sem índice, o
lado nativo sem teste e os arquivos que um projeto aberto costuma ter.

## Resumo das etapas

| # | Etapa | O que resolve | Tamanho | Depende de |
|---|---|---|---|---|
| 0 | [Corrigir a ação perdida no leitor de tela](#etapa-0--ação-perdida-no-leitor-de-tela) | Defeito achado ao testar este plano | Pequena | nada |
| 1 | [Regras por área](#etapa-1--regras-por-área) | `AGENTS.md` de 1.016 linhas lido inteiro em toda tarefa | Média | nada |
| 2 | [Pasta `docs/`](#etapa-2--pasta-docs) | Decisão, passo a passo, ideia e histórico misturados | Média | 1 |
| 3 | [Arquivos de projeto aberto](#etapa-3--arquivos-de-projeto-aberto) | Quem chega de fora não acha como contribuir | Pequena | nada |
| 4 | [CI e segurança](#etapa-4--ci-e-segurança) | A suíte só roda na promoção; nada varre dependência nem segredo | Média | nada |
| 5 | [Robô que percorre o app](#etapa-5--robô-que-percorre-o-app) | Nenhum teste clica em tudo para ver se algo quebra | Média | 0 |
| 6 | [Testes de contrato](#etapa-6--testes-de-contrato) | Dart e Swift podem divergir sem nenhum teste falhar | Pequena | nada |
| 7 | [Testes do Swift](#etapa-7--testes-do-swift) | Cerca de 400 KB de Swift e nenhum teste nativo | Média | nada |
| 8 | [Integração no Mac de verdade](#etapa-8--integração-no-mac-de-verdade) | Ninguém confere que o app inteiro sobe | Grande | 5 e 6 |

Ordem sugerida: a da tabela. As etapas 0, 3 e 4 são as de melhor retorno pelo
esforço.

## Como está hoje

Medido na `validation`, versão 1.9.0+12.

| Assunto | Situação |
|---|---|
| Regras | `AGENTS.md` com 1.016 linhas e 75 KB. Mexer no Leaf carrega também o Echo, o Nest e o Sparkle |
| Docs | 14 arquivos em `docs/Ideis projeto/` (nome com erro e espaço), quase todos sobre coisas já prontas |
| Testes Dart | 109 arquivos, cerca de 1.250 testes. Boa cobertura de regra e de tela isolada |
| Testes Swift | `RunnerTests.swift` ainda é o modelo vazio do Xcode |
| Integração | Não existe `integration_test/` |
| CI | `flutter analyze` e `flutter test` só na PR para a `main`, de 8 a 13 minutos |
| Perfil no GitHub | 42% dos arquivos recomendados: há README e licença; faltam os demais |

Varredura de segurança feita para este plano:

| Ferramenta | Resultado |
|---|---|
| `gitleaks`, todo o histórico (372 commits) | 3 avisos, os 3 em nomes de modelo de exemplo nos testes do LM Studio. Nenhum segredo |
| `osv-scanner`, 99 pacotes Dart e 3 Swift | Nenhuma falha conhecida |
| `semgrep`, workflows | 6 actions presas a uma tag, que o autor pode mover, em vez de a um commit |
| `semgrep`, Swift | Nada, mas só 2 regras gratuitas se aplicam: não serve de garantia |

## Etapa 0 · Ação perdida no leitor de tela

O protótipo do robô (etapa 5) navega pela árvore de acessibilidade, a mesma que o
VoiceOver usa, e não conseguiu sair da tela do Pin. Achou três problemas:

1. **Controle com `semanticLabel` perde a ação de toque.** Em
   `lib/shared/widgets/eg_hoverable.dart`, o `_announced` usa `excludeSemantics`,
   que descarta também o toque do `GestureDetector` de dentro. O item é anunciado
   como botão, sem ação. Atinge a barra lateral e as abas do Hub, e o mesmo
   caminho é usado pelas linhas do Pin e pelos cartões do Nest e do Leaf.
2. **As opções de um seletor viram um item só.** O `MergeSemantics` do
   `EgSettingsRow` junta "30 min, 1 h, 2 h, Sempre" numa parada única, sem como
   escolher uma delas.
3. **O interruptor do cabeçalho de cada módulo não tem rótulo.**

**Correção do primeiro:** passar `onTap` ao `Semantics` do `_announced`. Testado e
desfeito: com essa linha, o robô foi de 53 para 225 ações, sem nenhuma exceção.
Os outros dois pedem decisão de texto e de agrupamento.

**Validação:** casos novos em `test/shared/semantics_test.dart` (controle com rótulo
próprio tem ação de toque; cada opção do seletor é alcançável) e uma passada com o
VoiceOver ligado, que **ainda não foi feita**.

## Etapa 1 · Regras por área

O `AGENTS.md` fica com o que vale em toda tarefa. O resto vai para
`.claude/rules/<área>.md`, com um cabeçalho `paths` que faz o Claude Code carregar
a regra só quando abre um arquivo daquela área:

```markdown
---
paths:
  - "lib/features/pin/**"
  - "test/features/pin/**"
---
# Pin: captura, busca e imagens
```

São arquivos Markdown comuns. Outras ferramentas e pessoas chegam a eles pela
tabela do `AGENTS.md`, que diz qual ler conforme o que se mexe.

### O que fica no `AGENTS.md`

Meta: até 200 linhas.

- O que é o projeto, o escopo fechado, a licença e o que não entra num repositório público.
- A `PRIVACY.md` muda antes do código.
- Stack em uma linha por item, com os pisos de versão.
- MVVM, estrutura por feature, repositório na frente do dado, interface na frente do disco.
- Janela 0 e Hub em engines separados, em poucas linhas.
- As obrigações de qualquer módulo, uma linha cada: destaque nas novidades na mesma
  PR, canal novo que falha vai para o `AppLog`, trabalho demorado mora na janela 0,
  leitura longa abre na região do Hub, quem grava para o Track limpa no mesmo prazo.
- Interface em português, e Flutter puro antes de código nativo.
- Comandos, branches, título da PR e como uma decisão é tomada.
- A tabela "Mexeu em… → leia…" e a tabela de canais nativos (etapa 6).

### Para onde vai o resto

| Regra | Assuntos | `paths` principais |
|---|---|---|
| `janelas-e-paineis.md` | Janela 0, Hub como janela, foco, teclado, casca dos painéis | `lib/core/window/**`, `lib/app/**`, `lib/shared/widgets/eg_overlay_shell.dart`, `macos/Runner/MainFlutterWindow.swift` |
| `modulos-e-atalhos.md` | Ligar e desligar módulo, atalho global, módulo novo, bandeiras | `lib/core/system/*shortcut*`, `lib/core/system/module_settings_host.dart`, `lib/features/home/models/evergreen_module.dart`, `lib/shared/feature_flags.dart` |
| `design-e-componentes.md` | Tokens, estados, movimento, botões, marca, leitor de tela | `lib/core/design/**`, `lib/shared/widgets/**`, `lib/features/*/presentation/{views,widgets}/**` |
| `hub-e-preferencias.md` | Ordem das telas, região de leitura, novidades, apresentação, nome de quem usa | `lib/features/home/**` |
| `pin.md` | Captura, busca, imagens, gerador, classificador | `lib/features/pin/**` |
| `echo.md` | Captura, vozes, eco, áudio guardado, busca, resumo na janela 0 | `lib/features/echo/**`, `macos/Runner/Echo*.swift` |
| `nest-e-notch.md` | Arraste, chacoalhar, pilha, ilha | `lib/features/{nest,notch}/**`, `macos/Runner/{Nest,Notch}*.swift` |
| `focus-awake-leaf.md` | Não Perturbe, trava, bloqueio de teclado, desfazer do Leaf | `lib/features/{focus,awake,leaf}/**`, `lib/core/system/do_not_disturb_service.dart`, `macos/Runner/{DoNotDisturb,KeyboardLock}Channel.swift` |
| `track-e-modelo-local.md` | Módulo que só lê, cache do parágrafo, LM Studio | `lib/features/track/**`, `lib/core/local_model/**` |
| `dados-e-diagnostico.md` | Migrações, backup, exportação, registro de erros, desinstalar | `lib/core/storage/**`, `lib/core/diagnostics/**`, `lib/core/system/uninstall_service.dart` |
| `nativo-e-build.md` | SPM, sem CocoaPods, piso do macOS, arquivo Swift novo, `tray_manager`, iniciar com o macOS | `macos/**`, `packages/**`, `pubspec.yaml`, `lib/core/system/{menu_bar,startup}_service.dart` |
| `distribuicao.md` | `.dmg`, notarização, Sparkle, versão, changelog, workflows | `scripts/**`, `.github/workflows/**`, `lib/core/system/update_*.dart`, `macos/Runner/UpdaterChannel.swift` |
| `testes.md` | O que rodar, fakes, relógio falso, goldens, robô | `test/**`, `integration_test/**`, `macos/RunnerTests/**` |

### Cuidados

- **Só mover, sem reescrever.** Uma regra que muda de texto no meio da mudança de
  lugar não é revisada por ninguém. Encurtar vem depois, em outra PR.
- **Uma regra mora num lugar só.** O outro lado aponta para ela.
- `MainFlutterWindow.swift` reúne janela, área de transferência, trava e
  desinstalação. Quem o abre carrega `janelas-e-paineis.md` e `nativo-e-build.md`;
  as demais ele acha pela tabela. Dividir o arquivo ajudaria, mas é outra tarefa.
- A regra por `paths` não carrega quando a tarefa não abre arquivo da área
  (planejar, revisar). Por isso a tabela é obrigatória.
- Nenhum teste percebe um `paths` que esqueceu um arquivo. Na PR, conferir cada
  arquivo citado no texto da regra contra os `paths` dela.
- As issues #218 e #219 mexem nos mesmos textos: resolva-as antes ou logo depois,
  nunca em paralelo.

**Validação:** um teste novo, `test/tools/rules_test.dart`, reprova quando um
`paths` não casa com arquivo nenhum, quando uma regra está fora da tabela (ou o
contrário), quando um link interno quebra e quando o `AGENTS.md` passa do teto.
Na PR, conferir item a item que cada bullet antigo está em exatamente um lugar.

## Etapa 2 · Pasta `docs/`

Cada pasta tem uma natureza, e é ela que diz onde entra um documento novo.

| Pasta | Natureza | O que recebe |
|---|---|---|
| `docs/README.md` | Índice | A tabela de pastas e a regra de onde pôr cada coisa |
| `docs/arquitetura/` | O porquê longo de um recurso pronto | `echo-*` (3), `nest-prateleira-de-arquivos`, `notch`, `pin-imagens`, `track-diario-do-dia`, `modelo-local-escolhivel`, `backup-do-banco`, `focus-janela-compartilhada` |
| `docs/runbooks/` | Passo a passo | `instalador-dmg`, `atualizacao-sparkle` |
| `docs/design/` | Referência viva do visual | `redesign-estufa` e o `THEMING.md` da raiz |
| `docs/testes/` | Guia de uso | O robô e o roteiro manual (etapas 5 e 8) |
| `docs/seguranca/` | Guia de uso | O que rodar, quando, e as exceções aceitas |
| `docs/ideias/` | Ainda sem código | `sugestoes-futuras-migracao-nativa` |
| `docs/historico/` | Não descreve o app de hoje | `ideia`, `brief-redesign-visual-v2`, `redesign-estufa-progresso`, `design_handoff_pin/` |

- Use `git mv`, para o histórico de cada arquivo continuar.
- `docs/Ideis projeto/` é citado em 12 arquivos, entre eles `AGENTS.md`,
  `README.md`, três scripts, o `.gitignore` e comentários em Dart e Swift. Todos
  mudam na mesma PR.
- **Continua sem pasta de ADR**, como o `AGENTS.md` já decidiu: a decisão mora na
  regra da área, com uma linha do porquê.
- `deconst.py`, na raiz, é um script de uso único que nada referencia: sai.

**Validação:** `grep -rn "Ideis"` só com este arquivo, `rules_test.dart` conferindo
também os links de `docs/`, `bash -n` nos scripts tocados e build do nativo,
porque comentários em Swift mudam.

## Etapa 3 · Arquivos de projeto aberto

| Arquivo | Conteúdo |
|---|---|
| `CONTRIBUTING.md` | Sai da seção "Contribuindo" do README: fork, branch a partir da `validation`, o que rodar, título da PR, escopo fechado. O README fica com o link |
| `SECURITY.md` | Como avisar de uma falha sem abrir issue pública. O relato privado do GitHub já está ligado e citado na `PRIVACY.md`; este arquivo é onde o GitHub e quem chega procuram |
| `.github/ISSUE_TEMPLATE/bug.yml` | Versão, macOS, passos e o texto do "Copiar diagnóstico" |
| `.github/ISSUE_TEMPLATE/ideia.yml` | Avisa que módulo novo não entra |
| `.github/ISSUE_TEMPLATE/config.yml` | Falha de segurança vai para o relato privado; dúvida, para as Discussions |
| `.github/pull_request_template.md` | Issue, o que muda, privacidade, testes. É o formato que as PRs já seguem |
| `CODE_OF_CONDUCT.md` | Opcional: ver [Decisões](#decisões-para-quem-mantém) |

**Validação:** abrir uma issue e uma PR de teste pela página do GitHub.

## Etapa 4 · CI e segurança

### Rodar a suíte em toda PR

O `ci.yml` roda só na promoção porque um runner de macOS custa dez vezes um de
Linux. Isso vale para repositório privado. **Em repositório público, os runners
padrão do GitHub, macOS incluído, são
[gratuitos](https://docs.github.com/en/billing/concepts/product-billing/github-actions).**
Uma PR de fora hoje entra na `validation` sem que o CI a tenha testado.

- `ci.yml` passa a rodar em PR para a `validation` e para a `main`, sempre com
  `pull_request`, nunca `pull_request_target`.
- `concurrency` por PR, com `cancel-in-progress`, para um push novo parar o anterior.
- A regra da `main` passa a exigir o CI verde. Hoje ela exige PR, mas não check.
- Na `validation`, não exigir check sem antes liberar o robô do bump, que faz push
  direto nela.
- **Armadilha:** push feito pelo Actions não dispara workflow. Se o "Preparar
  release" ou um bump entrar com a promoção já aberta, o check exigido fica
  pendente. Abrir a promoção só depois dele; se acontecer, fechar e reabrir a PR.
- **Muda uma regra em vigor:** com o OK, atualizar na mesma PR a seção Branches do
  `AGENTS.md`, o README e o comentário do `ci.yml`.

### O que ligar no GitHub

- Secret scanning e push protection.
- Alertas do Dependabot e `.github/dependabot.yml` para `github-actions` e `pub`,
  mensal, agrupado e com `target-branch: validation`. **Atenção:** o título da PR
  vira linha do changelog e a label `bump:` é obrigatória, então quem mantém
  ajusta os dois antes do merge. O arquivo só vale depois de chegar à `main`.
- As 6 actions presas ao SHA do commit, com a versão em comentário.
- `permissions: contents: read` explícito nos workflows que não o declaram.

### O que rodar na máquina

| Ferramenta | Script | Quando |
|---|---|---|
| `gitleaks` | `scripts/seguranca/segredos` | Antes da promoção |
| `osv-scanner` | `scripts/seguranca/dependencias` | Antes da promoção. Cobre o `Package.resolved` do Xcode, que o Dependabot pode não ler |
| `semgrep` | Junto dos dois | Quando um workflow mudar |

Os relatórios vão para `build/`, fora do git. Exceção aceita fica num arquivo de
configuração, com o motivo; a primeira são os 3 falsos positivos do `gitleaks`.

### O que não se aplica

- **Teste de carga e scanner de site (k6, ZAP, nuclei):** o Evergreen não tem
  servidor nem página para atacar.
- **CodeQL:** lê Swift, não Dart, e precisa compilar o app no runner. Fica como
  experimento, depois do resto.

O que mais protege quem usa um app local são o arquivo que entra e o dado que sai:
as issues #210, #221, #222 e #223 já cobrem parte disso e valem mais do que
qualquer scanner novo.

**Validação:** uma PR de teste para a `validation` mostrando o CI rodar, e uma
promoção com o check exigido.

## Etapa 5 · Robô que percorre o app

**É possível, e foi testado.** Um protótipo descartável montou o Hub com os fakes
que os testes já usam, tocou em tudo o que encontrou nas oito telas e procurou
exceções. Com a correção da etapa 0: 225 ações em cerca de 3 segundos, fora a
compilação, sem aparelho, sem permissão do macOS e sem tocar em dado real.

Por rodar dentro do `flutter test`, ele entra na suíte normal e no CI.

### O que ele acha e o que não acha

| Acha | Não acha |
|---|---|
| Exceção ao tocar, inclusive conteúdo que estoura a tela | Valor errado: ele não sabe qual é o certo |
| Tela sem saída ou sem nenhum controle | Canal nativo, janela, permissão, som |
| Controle sem rótulo ou sem ação para o leitor de tela | Aparência |
| Tela que ninguém alcança mais | O que está na lista do que não tocar |

### Como fica

```text
test/robo/
  robo_test.dart        as passadas: Hub, cada painel, Hub com tudo desligado
  explorador.dart       olha a tela, escolhe o que não tocou, toca, olha de novo
  politica.dart         o que não tocar, limite de ações e de tempo
  inventario.dart       toda tela e todo painel; tela nova fora daqui reprova
  ambiente.dart         o app com fakes e banco em memória, já com dados
```

- **Ele toca o que está na árvore de acessibilidade.** Nó fundido no pai não conta.
- **Reprova** em exceção e em tela do inventário não visitada. Controle sem rótulo
  começa como aviso com teto, e o teto só desce.
- **Repetível:** ordem fixa, e a lista de ações sai no erro.
- **Não usa `pumpAndSettle`:** o equalizador do Echo e o cronômetro nunca param.
- **Não toca** no que apaga, restaura, desinstala ou encerra. Barra-se o botão que
  executa, nunca o que abre a tela.
- **Nada sai do teste.** O `ambiente.dart` precisa de fake para tudo o que age fora
  do app: o `open` do Finder (o fixture de backup atual usa o serviço real) e o LM
  Studio, cujo "Ligar" inicia o servidor de verdade e cujo HTTP pode carregar um
  modelo.

O banco em memória nasce com dados: um item de cada tipo no Pin, uma reunião
resumida e uma sem resumo, uma sessão do Focus, anotações no Leaf. Tela vazia
esconde quase todos os botões.

**Validação:** pôr uma exceção de propósito num botão e ver o robô reprovar
dizendo qual foi. Tempo total abaixo de um minuto.

## Etapa 6 · Testes de contrato

Testes que só leem arquivo, no padrão dos que já existem em `test/tools/`.

| Teste | Reprova quando |
|---|---|
| `canais_nativos_test.dart` | Um canal ou método chamado no Dart não existe no Swift, ou o contrário. São 15 canais registrados no Swift |
| `rede_test.dart` | Aparece um endereço ou cliente de rede fora da lista que a `PRIVACY.md` declara. No Dart, só o `lm_studio_http.dart`. No Swift, a rede passa por bibliotecas: Sparkle, FluidAudio e `AssetInventory`; o teste vigia onde elas são chamadas e o `SUFeedURL` |
| `entitlements_test.dart` | O `Release.entitlements` ganha ou perde uma exceção, ou o `Info.plist` pede uma permissão nova |

Os dois últimos transformam a promessa de privacidade em algo que falha sozinho.
Eles não enxergam o que um pacote faz por dentro: isso continua sendo revisão.

A lista de canais do primeiro vira a tabela do `AGENTS.md`: canal, arquivo Dart,
arquivo Swift e a regra da área.

**Validação:** renomear um método de um lado só e ver o teste falhar.

## Etapa 7 · Testes do Swift

Começar pela lógica que não precisa de janela nem de permissão:

- `NotchGeometry`: medidas do recorte.
- `EchoMicGain` e `EchoSpectrum`: escolha de cápsula, ganho e bandas.
- `EchoSTFT` e `EchoCanceller`: eco conhecido em áudio gerado no próprio teste.
- A detecção do chacoalhar, em `NestDragMonitor`, separada da leitura do mouse.

**Antes de testar, separar.** `EchoMicGain` e `EchoSpectrum` moram no
`EchoChannel.swift`, e `NotchGeometry` no `NotchIsland.swift`, junto de código que
importa o Flutter; o recorte ainda é lido direto da tela (`NSScreen`). Cada tipo
vai para um arquivo próprio, com as quatro entradas no `project.pbxproj`, e a conta
do recorte passa a receber as medidas. O `EchoCanceller.swift` já é um arquivo à
parte, e é por ele que vale começar.

**Armadilha:** o alvo `RunnerTests` usa o próprio app como hospedeiro
(`TEST_HOST`), e com o identificador de verdade. Rodá-lo assim abriria o Evergreen
com o banco e as preferências de quem está testando. O alvo precisa ficar **sem
hospedeiro**, compilando só os arquivos de lógica. O caminho atual também aponta
para `evergreen.app`, e o produto se chama `Evergreen.app`.

**Validação:** `xcodebuild test` passa com o Evergreen instalado aberto e sem mudar
nada na pasta dele.

## Etapa 8 · Integração no Mac de verdade

O `integration_test` do Flutter
[roda no macOS](https://docs.flutter.dev/testing/integration-tests) e pega o que o
robô não pega: o app subir de verdade, com janela e canais nativos.

**Condição para começar: isolamento provado.** O app de teste precisa de outro
identificador, para ter outra pasta, outras preferências e outras permissões. Sem
isso, o teste abre o banco de verdade e registra o que a pessoa copiar. A pasta sai
de um ponto só (`AppDatabase.open`), o que ajuda. Dois lugares não seguem o
identificador: a pasta do Echo em Caches, com o nome fixo em `EchoChannel.swift`, e
a do modelo de vozes, em `Application Support/FluidAudio/`. Se não der para isolar,
a etapa para aqui.

Um arquivo só, curto:

1. O app sobe, o banco migra e a janela 0 existe.
2. Cada canal responde: nenhum `MissingPluginException`.
3. Cada painel abre e fecha.
4. Copiar um texto faz o item aparecer no Pin.

- O Hub roda em outro engine, que o teste não alcança. Quem o cobre é o robô.
- Os atalhos globais ficam desligados, para não disputar com o app instalado.
- O item 4 usa a área de transferência de verdade: apaga o que estava copiado, e um
  Evergreen aberto também guardaria o texto. Rodar com o app instalado encerrado.
- Roda à mão e na promoção, não em toda PR.

O que nenhum teste alcança vai para `docs/testes/roteiro-manual.md`, uma lista
curta para antes de publicar: pedidos de permissão, gravar uma reunião, arrastar
do Finder, notch, bloqueio de teclado, atualização pelo Sparkle.

**Validação:** com o Evergreen instalado encerrado, conferir que a pasta e as
preferências dele não mudaram depois do teste.

## Decisões para quem mantém

| # | Pergunta | Sugestão |
|---|---|---|
| 1 | Dividir o `AGENTS.md` em `.claude/rules/`? Hoje ele diz que as decisões moram nele | Sim. A frase passa a ser "neste arquivo ou na regra da área" |
| 2 | Rodar o CI também na PR para a `validation`? | Sim: o motivo de não rodar era o custo, que não existe em repositório público |
| 3 | Exigir o CI verde para entrar na `main`? | Sim |
| 4 | Guardar ou apagar os documentos históricos? | Guardar em `docs/historico/`. Apagar também serve: o git lembra |
| 5 | Ter `CODE_OF_CONDUCT.md`? | Só se houver quem o faça valer |
| 6 | Dependabot abrindo PR ou só avisando? | PR para actions e pacotes, uma vez por mês |

## O que não muda

- O app e a [PRIVACY.md](../PRIVACY.md): nenhuma etapa guarda dado novo nem abre
  conexão nova.
- A organização de `lib/` e de `test/`, que já é por módulo.
- O caminho feature → `validation` → `main` e a regra da versão.
- O escopo fechado nos sete módulos.
