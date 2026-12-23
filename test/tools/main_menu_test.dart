import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// O `⌘Q` esconde as preferências, e nunca encerra o Evergreen (#196).
///
/// O modelo do Flutter liga o item ao `terminate:`, e o AppKit o atende em
/// qualquer janela do processo: a gravação do Echo e a trava do Awake cairiam
/// sem aviso. Nada em Dart vê essa tecla chegar, então quem pega um
/// `MainMenu.xib` regenerado é este teste.
void main() {
  final menu = File('macos/Runner/Base.lproj/MainMenu.xib').readAsStringSync();

  test('nenhum item do menu principal encerra o aplicativo', () {
    expect(menu, isNot(contains('selector="terminate:"')));
  });

  test('o ⌘Q chama o closePreferences do AppDelegate', () {
    final item = RegExp(
      r'<menuItem [^>]*keyEquivalent="q"[^>]*>.*?</menuItem>',
      dotAll: true,
    ).allMatches(menu).single.group(0)!;
    final delegate = RegExp(
      r'<customObject id="([^"]+)"[^>]*customClass="AppDelegate"',
    ).firstMatch(menu)!.group(1);

    expect(item, contains('selector="closePreferences:" target="$delegate"'));
    expect(
      File('macos/Runner/AppDelegate.swift').readAsStringSync(),
      contains('@IBAction func closePreferences('),
    );
  });
}
