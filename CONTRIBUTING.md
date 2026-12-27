# Contribuindo

Issues com bug, dúvida ou ideia são muito bem-vindas. A interface, a documentação
e as PRs são em português do Brasil.

**Falha de segurança não vai em issue pública:** veja a [SECURITY.md](SECURITY.md).

## O que entra

O Evergreen tem **escopo fechado**: são os sete módulos que já existem, o Hub e o
menu da barra. Entra correção e ajuste do que existe; módulo novo, não. Na dúvida,
abra uma issue antes de escrever o código.

## Relatar um bug

Abra uma [issue](https://github.com/alencar-dev77/evergreen/issues/new/choose) com
os passos para reproduzir e o texto do **Copiar diagnóstico** (Configurações →
Aplicativo → Diagnóstico). Ele não leva nada do que você guardou no app.

## Mandar código

1. Faça um fork e crie a sua branch a partir da `validation`.
2. Prepare a máquina: macOS 14 ou superior num Mac com Apple Silicon, Xcode e o
   Flutter na versão do [ci.yml](.github/workflows/ci.yml).
   `flutter run -d macos` abre o app.
3. Leia o [AGENTS.md](AGENTS.md) e, pela tabela dele, a regra da área em que vai
   mexer, em [.claude/rules/](.claude/rules/). O porquê longo de cada recurso está
   em [docs/](docs/README.md).
4. Rode `./scripts/verificar` antes de abrir a PR (com `--nativo`, se mudou Swift).
   A suíte só roda no CI na promoção para a `main`: até lá, é a sua máquina que
   segura a barra.
5. Abra a PR para a **`validation`**. PR de fork para a `main` é fechada sozinha.

O **título da PR** vira a linha do [CHANGELOG.md](CHANGELOG.md): uma frase para quem
usa o app, dizendo o que mudou, sem prefixo de commit nem nome de arquivo. A label
de versão (`bump:patch`, `bump:minor` ou `bump:major`) quem põe é o mantenedor.

Mudança que guarda dado novo, pede permissão ou abre conexão começa pela
[PRIVACY.md](PRIVACY.md), na mesma PR.

## Licença

Ao contribuir, você concorda em licenciar a sua contribuição sob a mesma
[GPL-3.0](LICENSE) do projeto.
