---
paths:
  - "scripts/**"
  - ".github/workflows/**"
  - ".github/dependabot.yml"
  - "lib/core/system/update_*.dart"
  - "macos/Runner/{UpdaterChannel,AppLocationGuard}.swift"
  - "macos/Runner/*.entitlements"
  - "lib/**/hub_update*.dart"
---
# Distribuição

Passo a passo: [instalador](../../docs/runbooks/instalador-dmg.md),
[Sparkle](../../docs/runbooks/atualizacao-sparkle.md),
[scripts](../../scripts/README.md).

## Instalador

- `.dmg` assinado com Developer ID e notarizado. Certificado e credencial moram no
  chaveiro de quem publica.
- **O `./scripts/release` publica só da `main`**, igual à do GitHub, limpa e na tag. O
  `release-so-da-main.yml` confere de novo e devolve a rascunho o que não for.
- O que depender de exceção do runtime (JIT, biblioteca de outro time, Apple Events)
  entra no `Release.entitlements`. Quem pega a falta é o `run_build_copy`, que assina
  com o mesmo runtime e com identidade estável, para as permissões sobreviverem.
- Aberto fora de Aplicativos, o `AppLocationGuard` oferece mover; e a apresentação
  pendente abre o Hub mesmo com "Abrir minimizado".
- Os PDFs da licença e da política saem do `./scripts/documentos` e não são commitados.

## Sparkle

- **Ele compara o build, não o semver**: o build só cresce, uma vez por publicação
  (`require-build-bump.yml`).
- O feed é o `appcast.xml` do release, assinado com a chave EdDSA de quem publica; a
  pública está no `Info.plist`. **Perder a privada é não atualizar mais ninguém.**
- A preferência é a do Sparkle (`automaticallyChecksForUpdates`), sem cópia nossa.
- Um atualizador por processo, na janela 0, fora do build de desenvolvimento.
- **A interface é nossa** (`UpdateDriver`): item no menu, bolinha em "Aplicativo", o
  cartão `HubUpdate` (fecha ao clicar fora) e uma notificação por versão
  (`UpdateNotifier`). Nunca a janela do Sparkle, que tira o foco de quem trabalha.
- Os executáveis de dentro do `Sparkle.framework` são assinados um a um.

## Versão e workflows

- **Semver** sobe no merge na `validation`, pela label (`version-bump.yml`, no `push`).
  **Build** sobe no "Preparar release". Os dois chamam o `bump_version`, que à mão é
  só a rede, na `validation`, depois do merge.
- **Nunca `pull_request_target`**: o GitHub o bloqueia em repositório público, e o
  workflow morre sem job. O `push` serve igual para PR de fork.
- O arquivo que vale é o da `validation`, inclusive no `schedule`.
- PR de fork que mire a `main` é fechada com aviso
  (`fechar-pr-de-fora-na-main.yml`), porque o GitHub não deixa travar a base.
- A PR de promoção não pede label: o número já foi decidido.
- **A `main` exige o `analyze-and-test` verde.** Push do Actions não dispara workflow:
  abra a promoção depois do "Preparar release", senão o check fica no commit de antes.
- **Action presa ao SHA**, com a versão em comentário, e `permissions` em todo
  workflow (`workflows_test.dart`). Quem propõe a troca é o Dependabot, uma vez por
  mês; título e label da PR dele se ajustam à mão.

## Scripts

- Rodam no **bash 3.2** do macOS: sem `mapfile` nem `declare -A`, e variável colada em
  caractere não ASCII vai entre chaves (`${TAG}…`).
- Script novo entra no [scripts/README.md](../../scripts/README.md).
