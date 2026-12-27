# Scripts

Os comandos de instalar, versionar e publicar o Evergreen. Rode da raiz do
projeto (`./scripts/<nome>`); de qualquer outro lugar também funciona, porque
cada script começa entrando na raiz.

| Script | Para quê | Quando |
|---|---|---|
| [`verificar`](verificar) | Conferir scripts, analyze e testes | Antes de toda PR |
| [`run_build_copy`](run_build_copy) | Instalar na sua máquina | Sempre que quiser testar de verdade |
| [`release`](release) | Gerar o `.dmg` para outra pessoa e publicar | A cada versão, da `main` |
| [`bump_version`](bump_version) | Subir a versão e escrever o changelog | Quase nunca à mão — o Actions faz |
| [`documentos`](documentos) | Gerar os PDFs da licença e da política de privacidade | O `release` chama sozinho |
| [`downloads`](downloads) | Ver quantas vezes cada versão foi baixada | Quando quiser saber |
| [`seguranca/segredos`](seguranca/segredos) | Procurar credencial no histórico | Antes de promover para a `main` |
| [`seguranca/dependencias`](seguranca/dependencias) | Conferir os pacotes contra falhas conhecidas | Antes de promover para a `main` |

O cabeçalho de cada script tem o porquê de cada passo. Aqui fica o como.

---

## `verificar` — antes da PR

```bash
./scripts/verificar            # scripts, analyze e testes
./scripts/verificar --nativo   # também compila o app para macOS
```

Roda tudo mesmo se um passo falhar e termina com o resumo. O `--nativo` vale
quando mudou Swift, `Info.plist` ou pacote. Ele compila em debug: o
`Release.entitlements` só se confere com o `run_build_copy`.

---

## `run_build_copy` — instalar na sua máquina

```bash
./scripts/run_build_copy
```

Encerra o Evergreen que estiver rodando, builda em release, assina, troca a
cópia de `/Applications` pela nova e abre.

A assinatura é o que importa: com um certificado estável, o macOS guarda as
permissões (Acessibilidade, Microfone) contra a identidade do app, e elas
sobrevivem às builds. Ele reusa o certificado com que a cópia instalada foi
assinada, para essa escolha não andar sozinha.

```bash
EVERGREEN_SIGN_IDENTITY=<hash> ./scripts/run_build_copy   # força um certificado
EVERGREEN_RESET_TCC=1   ./scripts/run_build_copy          # zera a Gravação de Tela
EVERGREEN_RESET_TCC=all ./scripts/run_build_copy          # zera também Microfone e Acessibilidade
```

Os hashes aparecem em `security find-identity -v -p codesigning`. Se o build ou
a assinatura falharem, a cópia instalada fica onde estava.

---

## `release` — o instalador `.dmg`

```bash
./scripts/release                  # tudo: build, assina, notariza, publica
./scripts/release --sem-publicar   # para no .dmg notarizado, sem GitHub Release
./scripts/release --sem-notarizar  # só assina e monta — para conferir a janela
```

Gera `build/release/Evergreen-<versão>.dmg`, assinado com o Developer ID e
notarizado pela Apple — o arquivo que abre sem aviso no Mac de outra pessoa —
e o sobe no GitHub Release da tag `v<semver>+<build>`. As notas do release são
o que o [CHANGELOG.md](../CHANGELOG.md) acumulou desde a publicação anterior, e
os PDFs do `documentos` vão anexados — junto com uma cópia `Evergreen.dmg`, de
nome fixo, que é o que o link de download de fora usa
(`releases/latest/download/Evergreen.dmg`), e com o `appcast.xml`, que é onde o
Evergreen instalado descobre que há versão nova (Sparkle). O appcast é assinado
com a chave das atualizações, que mora no chaveiro de quem publica (conta
`evergreen`): sem ela o script para antes da notarização. Como criar, guardar e
restaurar a chave: [atualizacao-sparkle.md](../docs/runbooks/atualizacao-sparkle.md).

Precisa de duas coisas no chaveiro, uma vez por máquina: o certificado
"Developer ID Application" e a credencial do `notarytool`. Enquanto elas não
existem (ver #127), só o `--sem-notarizar` roda — e o `.dmg` que sai dele o
macOS de outra pessoa bloqueia; dá para abrir em Ajustes do Sistema →
Privacidade e Segurança → "Abrir Mesmo Assim".

Para publicar, o script exige estar na **`main`**, igual à do GitHub, com a
árvore limpa e o código igual ao da tag da versão: o que vai para quem baixa só
sai da `main`. Um release criado à mão pela página do GitHub com uma tag que não
é da `main` volta a rascunho sozinho (`release-so-da-main.yml`). O caminho de uma
versão nova:

1. **Preparar release** — o botão na aba Actions (ou
   `./scripts/bump_version --build --push` na `validation`) soma +1 no build e
   cria a tag.
2. **Promover** — a PR `validation` → `main`. Ela exige o build novo.
3. **Publicar** — na `main`:
   ```bash
   git checkout main && git pull && git fetch --tags
   ./scripts/release
   ```

Na primeira vez, o macOS pergunta se o terminal pode controlar o Finder: é o
Finder quem arruma a janela do `.dmg`. Detalhes em
[docs/runbooks/instalador-dmg.md](../docs/runbooks/instalador-dmg.md).

---

## `bump_version` — a versão

São dois números, e cada um sobe por um motivo:

- **Semver (`0.33.0`)** — sobe a cada PR mergeada na `validation`, pela label
  `bump:patch|minor|major`. Quem faz é o `version-bump.yml`, no push que o
  merge faz na `validation`, chamando o `bump_version` sem argumento.
- **Build (`+2`)** — sobe uma vez por publicação, no "Preparar release". Quem
  faz é o `preparar-release.yml`.

Os dois workflows chamam este script. À mão, ele é a rede para quando o Actions
está fora do ar — sempre na `validation`, depois do merge:

```bash
./scripts/bump_version                # nível descoberto pelas PRs sem bump
./scripts/bump_version patch          # nível explícito (patch|minor|major)
./scripts/bump_version --pr 128       # nível da label daquela PR
./scripts/bump_version patch --nota "Texto (#12)"   # a linha do changelog
./scripts/bump_version --build        # +1 no build (preparar release)
./scripts/bump_version --dry-run      # só mostra o que faria
./scripts/bump_version --push         # commita, tagueia e envia
```

Sem `--push`, ele deixa o commit e a tag prontos e mostra os dois `git push`
para você conferir antes.

O bump de semver também escreve o [CHANGELOG.md](../CHANGELOG.md), no mesmo
commit: uma seção com a versão nova e uma linha por PR, que é o título dela (o
`--pr` e o modo sem argumento o buscam sozinhos, e o `--nota` o dá à mão). O
`--build` não escreve nada.

---

## `documentos` — os PDFs

```bash
./scripts/documentos                  # em build/documentos
```

Exporta a [LICENSE](../LICENSE) e o [PRIVACY.md](../PRIVACY.md) para PDF pelo
LibreOffice (`brew install --cask libreoffice`), que lê Markdown direto. O texto
no repositório é a fonte, e o PDF não é commitado: mexeu num documento, o PDF
do próximo release já sai com a mudança.

---

## `downloads` — quantos baixaram

```bash
./scripts/downloads
```

Lê, pela API do GitHub, quantas vezes cada arquivo de cada release foi baixado
— o Evergreen não conta nada sozinho. Separa o que cada arquivo quer dizer:

- **link direto** (`Evergreen.dmg`): quem instalou do zero pelo site ou pelo
  README;
- **página/update** (`Evergreen-<versão>.dmg`): quem baixou pela página do
  release, mais as atualizações automáticas, que baixam esse arquivo;
- **procuras** (`appcast.xml`): cada Evergreen instalado, com a procura ligada,
  pergunta uma vez por dia. Dividido pelos dias desde a publicação, dá uma
  ideia de quantos estão em uso.

---

## `seguranca/` — segredos e dependências

```bash
./scripts/seguranca/segredos       # brew install gitleaks
./scripts/seguranca/dependencias   # brew install osv-scanner
```

O `segredos` lê o histórico inteiro e o que ainda não foi commitado. O
`dependencias` confere o `pubspec.lock` e o `Package.resolved` no osv.dev. Os dois
saem com erro se acharem algo.

O que foi conferido e aceito mora ao lado deles, com o porquê:
[`gitleaksignore`](seguranca/gitleaksignore) e
[`osv-scanner.toml`](seguranca/osv-scanner.toml).
