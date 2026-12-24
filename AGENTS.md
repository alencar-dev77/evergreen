# Evergreen

Suíte pessoal de produtividade para macOS, como agente de barra de menus
(`LSUIElement`): sem janela ao iniciar, sem ícone no Dock. Tudo roda local.

| Módulo | O que faz | Atalho |
|---|---|---|
| Pin | Gerenciador de área de transferência | `⌘⇧C` |
| Focus | Cronômetro de foco com registro de atividade | `⌘⇧F` |
| Leaf | Parede de até nove anotações curtas | `⌘⇧D` |
| Awake | Mantém a tela acesa por um prazo; bloqueia o teclado | `⌘⇧X` |
| Echo | Grava, transcreve e resume reuniões | `⌘⇧E` |
| Nest | Prateleira que junta arquivos e manda todos para uma pasta | `⌘⇧R`, chacoalhar o arquivo, ou levá-lo ao notch |
| Track | Reconstrói o dia a partir do que os outros gravaram | só no Hub, sem painel |

**Escopo fechado na V1.** Entra correção, ajuste do que existe e o que o sistema
exigir; módulo novo, não. Descartados: captura de tela, edição de imagem,
esconder ícones da barra, e o que o README chama de limites.

## Regras por área

Este arquivo tem o que vale sempre. **Antes de planejar, editar ou revisar, leia
a regra da área:** ela carrega sozinha ao abrir um arquivo dela, mas não quando
só se planeja.

| Mexeu em | Leia |
|---|---|
| Painel flutuante, janela 0, Hub como janela, foco, teclado | [janelas-e-paineis](.claude/rules/janelas-e-paineis.md) |
| Ligar e desligar módulo, atalho global, bandeira, módulo novo | [modulos-e-atalhos](.claude/rules/modulos-e-atalhos.md) |
| Tela, componente, token, movimento, leitor de tela, marca | [design-e-componentes](.claude/rules/design-e-componentes.md) |
| Telas do Hub, preferências, leitura longa, novidades | [hub-e-preferencias](.claude/rules/hub-e-preferencias.md) |
| Pin | [pin](.claude/rules/pin.md) |
| Echo | [echo](.claude/rules/echo.md) |
| Nest, ilha do notch | [nest-e-notch](.claude/rules/nest-e-notch.md) |
| Focus, Awake, Leaf | [focus-awake-leaf](.claude/rules/focus-awake-leaf.md) |
| Track, Apple Intelligence, LM Studio | [track-e-modelo-local](.claude/rules/track-e-modelo-local.md) |
| Banco, migração, backup, exportação, registro de erros, desinstalar | [dados-e-diagnostico](.claude/rules/dados-e-diagnostico.md) |
| Swift, pacote, dependência, Xcode, menu da barra | [nativo-e-build](.claude/rules/nativo-e-build.md) |
| `.dmg`, Sparkle, versão, workflows, scripts | [distribuicao](.claude/rules/distribuicao.md) |
| Testes | [testes](.claude/rules/testes.md) |

## O que nunca se quebra

- **Repositório público, GPL-3.0.** Nada que seja de uma pessoa entra nele, nem em
  comentário: caminho de máquina, e-mail, credencial, nome de outro projeto.
- **A [PRIVACY.md](PRIVACY.md) é uma promessa e muda antes do código.** Dado novo
  guardado, prazo, permissão ou conexão nova entra nela na mesma PR, com a data de
  "Última atualização". **Nunca em silêncio:** diga na conversa e na PR o que foi
  acrescentado ou alterado, e por quê. Quem mantém decide.
- **Nada do conteúdo de quem usa vai para o registro de erros**, e o Track nunca lê
  o conteúdo de um item do Pin.
- **Nenhum workflow usa `pull_request_target`.** Contribuição de fora chega por
  fork e PR para a `validation`.
- **Licença:** pacote Swift novo traz a dele para `assets/licenses/`; a de pacote
  Dart entra sozinha. Não há termos de uso: a GPL já é o acordo.

## Stack

- **Flutter 3.50 / Dart 3.14** (linguagem `^3.11.5`), o mesmo na máquina e no CI.
- **Piso: macOS 14, só Apple Silicon.** O Echo exige o macOS 26; o resto do app não.
- **`material_ui`**: importe `package:material_ui/material_ui.dart`, nunca
  `package:flutter/material.dart`.
- **Riverpod**, em MVVM. **SQLite direto** (`sqlite3`), sem Isar.
- **Build só com Swift Package Manager.** Plugin que só traga `.podspec` não entra.
- **`desktop_multi_window`, `window_manager`, `tray_manager`, `hotkey_manager`,
  `screen_retriever`**: janelas, barra de menus e atalhos.
- **FluidAudio** (vozes do Echo) e **Sparkle** (atualização), direto no Xcode.
- **Flutter puro antes de Swift.** Quando o nativo vencer, ou uma alternativa for
  descartada, o porquê vai numa linha na regra da área.

## Arquitetura

- **Nenhuma lógica de negócio em widget**: ela fica no ViewModel (`Notifier`).
- `lib/features/<modulo>/{data,models,presentation}`, e `presentation` em
  `viewmodels/`, `views/`, `widgets/`.
- Dado sempre atrás de repositório; disco atrás de interface, para o teste de tela
  não travar.
- **Dois engines Flutter.** A janela 0 (painel flutuante) vive sempre e hospeda
  atalhos, captura, cronômetro e o ícone da barra. O Hub é outro engine e morre ao
  fechar. Um não vê a memória do outro: o que atravessa passa por canal.
- **Trabalho demorado mora na janela 0**, mesmo quando pedido no Hub.
- **Nenhum valor visual em widget**: tudo vem do tema (`context.eg.*`).
- Componente compartilhado leva o prefixo `Eg`, em `lib/shared/widgets/`.

### Todo módulo

- Liga e desliga, e desligar para o que rodava, guardando. Atalho regravável.
- Mudança que quem usa vê ganha destaque em `ReleaseHighlight.all`, na mesma PR.
- Leitura longa abre na região do Hub, nunca em janela nova nem diálogo.
- Quem grava só para o Track limpa no mesmo prazo do Focus.
- Lugar novo no disco entra na desinstalação e na PRIVACY.md.

### Canais nativos

Mudou um lado, mude o outro na mesma PR (`canais_nativos_test.dart` confere).
Falha de canal vai para `AppLog.channelError`.

| Canal | Dart (`lib/`) | Swift (`macos/Runner/`) | Regra |
|---|---|---|---|
| `overlay_window` | `core/window/overlay_window_channel.dart` | `MainFlutterWindow.swift` | janelas-e-paineis |
| `hub_window` | `core/window/hub_window_channel.dart` | `MainFlutterWindow.swift` | janelas-e-paineis |
| `previous_app_focus` | `core/system/previous_app_focus_channel.dart` | `MainFlutterWindow.swift` | janelas-e-paineis |
| `launch_at_startup` | `core/system/startup_service.dart` (pelo pacote) | `MainFlutterWindow.swift` | nativo-e-build |
| `uninstall` | `core/system/uninstall_service.dart` | `MainFlutterWindow.swift` | dados-e-diagnostico |
| `updater` | `core/system/update_service.dart` | `UpdaterChannel.swift` | distribuicao |
| `notifications` | `core/system/notification_service.dart` | `NotificationChannel.swift` | nativo-e-build |
| `do_not_disturb` | `core/system/do_not_disturb_service.dart` | `DoNotDisturbChannel.swift` | focus-awake-leaf |
| `sleep_assertion` | `features/awake/data/sleep_assertion_service.dart` | `MainFlutterWindow.swift` | focus-awake-leaf |
| `keyboard_lock` | `features/awake/data/keyboard_lock_service.dart` | `KeyboardLockChannel.swift` | focus-awake-leaf |
| `pasteboard_watcher` | `features/pin/data/clipboard_watcher.dart` | `MainFlutterWindow.swift` | pin |
| `echo` | `features/echo/data/echo_channel.dart` | `EchoChannel.swift` | echo |
| `echo_player` | `features/echo/data/echo_player.dart` | `EchoPlayerChannel.swift` | echo |
| `nest` | `features/nest/data/nest_channel.dart` | `NestChannel.swift` | nest-e-notch |
| `notch_island` | `features/notch/data/notch_island_channel.dart` | `NotchIsland.swift` | nest-e-notch |

## Idioma

Interface, microcópia, documentação e PR em português (pt-BR).

## Comandos

- `flutter run -d macos`: rodar em desenvolvimento.
- `./scripts/verificar`: scripts, `flutter analyze` e `flutter test`. **Rode antes
  de abrir a PR**; com `--nativo`, também compila o app.
- `./scripts/run_build_copy`: build de release instalado em `/Applications`.
- `./scripts/release`: o `.dmg` publicado, só da `main`.
- Os outros, em [scripts/README.md](scripts/README.md).

## Branches

**Feature → `validation` → `main`.** A `validation` é a branch padrão.

- **Feature → `validation`:** a PR leva `Closes #<n>` e a label
  `bump:patch|minor|major`; no merge, o semver sobe sozinho. **A suíte não roda no
  CI aqui**: quem segura é o `./scripts/verificar` na sua máquina.
- **Preparar release:** antes de promover, o botão no Actions soma +1 no build, uma vez por publicação.
- **`validation` → `main`:** a promoção (`gh pr create --base main`), sem label. É
  onde o CI roda `analyze` e `test` sobre o conjunto.

**O título da PR é a linha do [CHANGELOG.md](CHANGELOG.md), e quem lê é quem usa o
app:** em português, uma linha, o que mudou e não como, sem prefixo de commit nem
nome de classe, arquivo ou branch. "Exportar a reunião em PDF", não "feat(echo):
ExportService ganha PdfWriter". O que quem usa não vê também ganha uma linha, que
diz isso: "Ajustes internos no instalador".

## Decisões

- Moram **neste arquivo ou na regra da área**: a regra que vale hoje e uma linha do
  porquê. O porquê longo vai para [docs/](docs/README.md). Não há pasta de ADR.
- **Quem decide é quem mantém.** Dependência, privacidade, canal nativo, fronteira
  de dados ou estrutura que o resto copia entra como proposta no plano e na PR, e só
  chega aqui com o OK explícito: agente e skill sugerem, não escrevem sozinhos.
- Plano implementado é apagado, com o essencial trazido para cá.
