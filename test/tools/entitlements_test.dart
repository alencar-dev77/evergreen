// O que o app pede ao macOS. Permissão a mais é promessa nova na PRIVACY.md;
// a menos, o runtime endurecido nega sem dar erro.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'leitura.dart';

/// Cada chave com o tipo do valor: `true` e `false` são o próprio valor.
Map<String, String> _chaves(String arquivo) => {
  for (final m in RegExp(r'<key>([^<]+)</key>\s*<(\w+)').allMatches(
    File(
      'macos/Runner/$arquivo',
    ).readAsStringSync().replaceAll(RegExp(r'<!--[\s\S]*?-->'), ''),
  ))
    m[1]!: m[2]!,
};

void main() {
  test('Release.entitlements', () {
    expect(_chaves('Release.entitlements'), {
      'com.apple.security.app-sandbox': 'false',
      'com.apple.security.device.audio-input': 'true',
    });
  });

  test('DebugProfile.entitlements', () {
    expect(_chaves('DebugProfile.entitlements'), {
      'com.apple.security.app-sandbox': 'false',
      'com.apple.security.cs.allow-jit': 'true',
      'com.apple.security.network.server': 'true',
    });
  });

  test('Info.plist: permissões pedidas e o que o Sparkle pode fazer', () {
    final plist = File('macos/Runner/Info.plist').readAsStringSync();
    expect(grupos(r'<key>(NS\w+UsageDescription)</key>', plist), {
      'NSDesktopFolderUsageDescription',
      'NSDocumentsFolderUsageDescription',
      'NSDownloadsFolderUsageDescription',
      'NSMicrophoneUsageDescription',
    });
    final ligaDesliga = _chaves('Info.plist')
      ..removeWhere((_, valor) => valor != 'true' && valor != 'false');
    expect(ligaDesliga, {
      'LSUIElement': 'true',
      'SUAutomaticallyUpdate': 'false',
      'SUEnableAutomaticChecks': 'true',
      'SUEnableSystemProfiling': 'false',
      'SUVerifyUpdateBeforeExtraction': 'true',
    });
  });
}
