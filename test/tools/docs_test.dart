// Documento que muda de lugar deixa link quebrado, e ninguém percebe.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'leitura.dart';

void main() {
  test('nenhum link interno quebrado nos .md', () {
    final quebrados = <String>[];
    for (final caminho in doGit(['*.md'])) {
      final texto = File(
        caminho,
      ).readAsStringSync().replaceAll(RegExp(r'```[\s\S]*?```|`[^`\n]*`'), '');
      for (final alvo in grupos(r'\]\(<?([^)>\s]+)>?\)', texto)) {
        if (alvo.startsWith('#') || alvo.contains(RegExp(r'^\w+:'))) continue;
        final destino = p.normalize(
          p.join(p.dirname(caminho), Uri.decodeFull(alvo.split('#').first)),
        );
        if (FileSystemEntity.typeSync(destino) ==
            FileSystemEntityType.notFound) {
          quebrados.add('$caminho → $alvo');
        }
      }
    }
    expect(quebrados, isEmpty);
  });

  test('todo documento citado no código e nos scripts existe', () {
    final perdidos = <String>[
      for (final caminho in doGit([
        'lib',
        'macos/Runner',
        'scripts',
        'test',
        'pubspec.yaml',
        '.github',
      ]))
        if (RegExp(r'\.(dart|swift|md|ya?ml)$|^scripts/').hasMatch(caminho))
          for (final alvo in grupos(
            r'((?:docs|\.claude/rules)/[\w/-]+\.md)',
            File(caminho).readAsStringSync(),
          ))
            if (!File(alvo).existsSync()) '$caminho → $alvo',
    ];
    expect(perdidos, isEmpty);
  });

  test('toda pasta de docs/ está no índice, e nada fica solto', () {
    final indice = File('docs/README.md').readAsStringSync();
    for (final caminho in doGit(['docs'])) {
      if (caminho == 'docs/README.md') continue;
      final partes = p.split(caminho);
      expect(partes.length, greaterThan(2), reason: 'solto em docs/: $caminho');
      expect(indice, contains('](${partes[1]}/)'), reason: caminho);
    }
  });
}
