// As regras por área só servem se forem achadas: pelo `paths`, que as carrega
// ao abrir um arquivo, ou pela tabela do AGENTS.md, para quem só planeja.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'leitura.dart';

const _teto = 250;

/// `**`, `*` e `{a,b}`, que é o que os `paths` usam.
RegExp _glob(String padrao) => RegExp(
  '^${padrao.replaceAllMapped(RegExp(r'\*\*|\*|\{|\}|,|[.+()\[\]^$|?\\]'), (m) => switch (m[0]) {
    '**' => '.*',
    '*' => '[^/]*',
    '{' => '(?:',
    '}' => ')',
    ',' => '|',
    final outro => '\\$outro',
  })}\$',
);

void main() {
  final regras = arquivos('.claude/rules', '.md');

  test('todo `paths` casa com algum arquivo', () {
    final projeto = doGit();
    final vazios = <String>[];
    for (final regra in regras) {
      final cabecalho = regra.readAsStringSync().split('---')[1];
      final padroes = grupos(r'^  - "(.+)"$', cabecalho);
      expect(padroes, isNotEmpty, reason: '${regra.path} sem paths');
      for (final padrao in padroes) {
        if (!projeto.any(_glob(padrao).hasMatch)) {
          vazios.add('${regra.path}: $padrao');
        }
      }
    }
    expect(vazios, isEmpty);
  });

  test('a tabela do AGENTS.md tem todas as regras', () {
    expect(
      grupos(
        r'\]\(\.claude/rules/([\w-]+)\.md\) \|$',
        File('AGENTS.md').readAsStringSync(),
      ),
      {for (final regra in regras) p.basenameWithoutExtension(regra.path)},
    );
  });

  test('o AGENTS.md continua curto', () {
    expect(
      File('AGENTS.md').readAsLinesSync().length,
      lessThanOrEqualTo(_teto),
      reason: 'o que é de uma área vai para .claude/rules/',
    );
  });
}
