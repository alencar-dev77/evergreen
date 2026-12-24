---
paths:
  - "test/**"
  - "macos/RunnerTests/**"
---
# Testes

- `./scripts/verificar` roda tudo.
- `test/` espelha `lib/`. `test/tools/`, fora o `brand_assets_test.dart`, só lê
  arquivos do projeto e trava o que a organização promete: imports, CocoaPods, links, regras, canais, rede e permissões.
- **Exceção nova numa dessas listas é decisão, não conserto**: rede ou permissão nova
  passa antes pela PRIVACY.md.
- **No relógio falso do teste de widget, resposta de disco ou de canal nunca chega**, e
  o teste trava sem erro. A tela usa a imitação em memória da interface; a
  implementação é testada fora do binding. Em golden, `tester.runAsync`.
- Goldens ficam fora da suíte, porque dependem das fontes do sistema:
  `flutter test --run-skipped -t preview --update-goldens`.
- `flutter test --run-skipped -t assets test/tools/brand_assets_test.dart` **escreve**
  no repositório: só ao mudar a marca.
