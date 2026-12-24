# Melhoria de organização: o que falta

O plano veio da [#224](https://github.com/alencar-dev77/evergreen/issues/224). A pasta
`docs/`, as regras por área, o `scripts/verificar` e os testes de contrato saíram na
[#240](https://github.com/alencar-dev77/evergreen/issues/240). O detalhe do resto está
em cada issue; este arquivo é apagado quando a última fechar.

| Ordem | O que falta | Depende de |
|---|---|---|
| 1 | [#241](https://github.com/alencar-dev77/evergreen/issues/241): ação de toque no leitor de tela | nada |
| 2 | [#242](https://github.com/alencar-dev77/evergreen/issues/242): arquivos de projeto aberto | nada |
| 3 | [#243](https://github.com/alencar-dev77/evergreen/issues/243): dependências, segredos e workflows | nada |
| 4 | [#244](https://github.com/alencar-dev77/evergreen/issues/244): robô que percorre o app | #241 |
| 5 | [#245](https://github.com/alencar-dev77/evergreen/issues/245): testes do Swift | nada |
| 6 | [#246](https://github.com/alencar-dev77/evergreen/issues/246): integração no Mac de verdade | #244 |

**Decidido:** o CI continua fora das PRs para a `validation`; os documentos
históricos foram apagados, porque o git lembra.

**Não se aplica:** teste de carga e scanner de site (não há servidor); CodeQL (não lê
Dart).
