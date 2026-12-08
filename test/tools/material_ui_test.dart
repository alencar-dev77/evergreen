// Material pelo `material_ui` desde o Flutter 3.50.
//
// O import antigo compila e só gera `deprecated_member_use`, e misturar os dois
// faz `ThemeData`/`ColorScheme` de um lado não entrarem no outro. Este teste é a
// única coisa que pega o import do SDK voltando num arquivo novo.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _pastas = ['lib', 'test'];

final _importDoSdk = RegExp(
  r'''^\s*(import|export)\s+['"]package:flutter/'''
  r'''((material|cupertino)\.dart|src/(material|cupertino)/)''',
  multiLine: true,
);

void main() {
  test('nenhum arquivo importa o Material ou o Cupertino do SDK', () {
    var lidos = 0;
    final achados = <String>[];
    for (final pasta in _pastas) {
      final dir = Directory(pasta);
      if (!dir.existsSync()) continue;
      for (final arquivo in dir.listSync(recursive: true).whereType<File>()) {
        if (!arquivo.path.endsWith('.dart')) continue;
        lidos++;
        if (_importDoSdk.hasMatch(arquivo.readAsStringSync())) {
          achados.add(arquivo.path);
        }
      }
    }
    // Rodado da pasta errada, a varredura leria zero arquivos e passaria calada.
    expect(lidos, greaterThan(0), reason: 'rode da raiz do projeto');
    expect(
      achados,
      isEmpty,
      reason:
          'use package:material_ui/material_ui.dart '
          '(ou cupertino_ui), não o import do SDK',
    );
  });
}
