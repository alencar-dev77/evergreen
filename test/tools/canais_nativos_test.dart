// Dart e Swift combinam o canal nativo só por texto: renomear um lado compila,
// passa nos testes e falha calado no app. Aqui os dois são comparados.
//
// Os pares vêm da tabela do AGENTS.md, que por isso também é conferida.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'leitura.dart';

/// Quem chama é o pacote `launch_at_startup`, e não o nosso Dart.
const _doPacote = 'launch_at_startup';

typedef _Canal = ({String nome, String dart, String swift, String regra});

List<_Canal> _tabela() => [
  for (final m in RegExp(
    r'^\| `(\w+)` \| `([\w/]+\.dart)`[^|]*\| `(\w+\.swift)` \| ([\w-]+) \|$',
    multiLine: true,
  ).allMatches(File('AGENTS.md').readAsStringSync()))
    (
      nome: m[1]!,
      dart: 'lib/${m[2]}',
      swift: 'macos/Runner/${m[3]}',
      regra: m[4]!,
    ),
];

String _codigo(String caminho) =>
    semComentarios(File(caminho).readAsStringSync());

/// O trecho do Swift que é deste canal: do nome dele até o nome do próximo.
String _trechoSwift(_Canal canal) {
  final codigo = _codigo(canal.swift);
  final inicio = codigo.indexOf('channelName = "${canal.nome}"');
  if (inicio < 0) return '';
  final fim = codigo.indexOf('channelName = "', inicio + 15);
  return codigo.substring(inicio, fim < 0 ? null : fim);
}

/// As linhas de primeiro nível dos `switch` sobre o método. Um `switch` aninhado,
/// sobre os argumentos, tem recuo maior e fica de fora.
String _bracos(String codigo) {
  final blocos = RegExp(
    r'^( *)(?:.*)switch \(?call\.method\)? \{\n([\s\S]*?)\n\1\}',
    multiLine: true,
  );
  return [
    for (final bloco in blocos.allMatches(codigo))
      for (final linha in bloco[2]!.split('\n'))
        if (RegExp(r'^ *').stringMatch(linha)!.length <= bloco[1]!.length + 2)
          linha,
  ].join('\n');
}

Set<String> _swiftAtende(String codigo) => {
  ...grupos(r'case "(\w+)"', _bracos(codigo)),
  ...grupos(r'call\.method == "(\w+)"', codigo),
};

Set<String> _swiftManda(String codigo) =>
    grupos(r'invokeMethod\(\s*"(\w+)"', codigo);

Set<String> _dartAtende(String codigo) => {
  ...grupos(r"case '(\w+)'", _bracos(codigo)),
  ...grupos(r"^\s*'(\w+)' =>", _bracos(codigo)),
  ...grupos(r"call\.method [!=]= '(\w+)'", codigo),
};

/// `invokeMethod` e os atalhos de cada arquivo que terminam nele.
Set<String> _dartManda(String codigo) => grupos(
  r"(?:invoke\w*|_invoke|_ask|_call|_requestPermission)(?:<[^()]*>)?\(\s*'(\w+)'",
  codigo,
);

void main() {
  final tabela = _tabela();

  test('a tabela do AGENTS.md tem todos os canais, dos dois lados', () {
    final noSwift = {
      for (final arquivo in arquivos('macos/Runner', '.swift'))
        ...grupos(
          r'channelName = "(\w+)"',
          semComentarios(arquivo.readAsStringSync()),
        ),
    };
    final noDart = {
      for (final arquivo in arquivos('lib', '.dart'))
        ...grupos(
          r"(?:[^w]MethodChannel\(|_channelName =)\s*'(\w+)'",
          semComentarios(arquivo.readAsStringSync()),
        ),
    };
    final nomes = {for (final canal in tabela) canal.nome};

    expect(nomes, noSwift);
    expect(nomes.difference({_doPacote}), noDart);
    for (final canal in tabela) {
      expect(
        File('.claude/rules/${canal.regra}.md').existsSync(),
        isTrue,
        reason: 'regra de ${canal.nome}: ${canal.regra}',
      );
    }
  });

  for (final canal in tabela.where((canal) => canal.nome != _doPacote)) {
    test('${canal.nome}: Dart e Swift têm os mesmos métodos', () {
      final dart = _codigo(canal.dart);
      final swift = _trechoSwift(canal);

      expect(_dartManda(dart), isNotEmpty, reason: 'nada lido: ${canal.dart}');
      expect(_dartManda(dart), _swiftAtende(swift), reason: 'Dart → Swift');
      expect(_dartAtende(dart), _swiftManda(swift), reason: 'Swift → Dart');
    });
  }
}
