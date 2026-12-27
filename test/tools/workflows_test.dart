// O autor de uma action pode mover a tag dela para outro código, e o workflow
// roda com o token do repositório (#243).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final workflows = [
    for (final file in Directory(
      '.github/workflows',
    ).listSync().whereType<File>())
      if (file.path.endsWith('.yml')) (file.path, file.readAsStringSync()),
  ];

  test('toda action está presa ao SHA, com a versão ao lado', () {
    final pinned = RegExp(r'^[\w./-]+@[0-9a-f]{40} # v\d+\.\d+\.\d+$');
    final uses = RegExp(r'^\s*(?:- )?uses:\s*(.+?)\s*$', multiLine: true);

    expect(workflows, isNotEmpty);
    for (final (path, text) in workflows) {
      for (final match in uses.allMatches(text)) {
        expect(match[1], matches(pinned), reason: path);
      }
    }
  });

  test('todo workflow diz as permissões que usa', () {
    for (final (path, text) in workflows) {
      expect(
        text,
        matches(RegExp(r'^\s*permissions:', multiLine: true)),
        reason: path,
      );
    }
  });
}
