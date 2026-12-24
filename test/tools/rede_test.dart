// A PRIVACY.md diz tudo o que sai do Evergreen. Uma conexão nova reprova aqui:
// antes de acrescentá-la à lista, ela entra na política.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'leitura.dart';

const _dart =
    r'\b(HttpClient|HttpServer|\w*Socket|NetworkImage|InternetAddress|'
    r'Image\.network|FadeInImage\.\w+Network)\b|'
    r'package:(http|dio|web_socket_channel)/|https?://\w';

const _swift =
    r'\b(URLSession|URLRequest|NWConnection|NWListener|WKWebView|'
    r'CFSocket\w*|CFStream\w*)\b|https?://\w|'
    r'^import (Network|WebKit|Sparkle|FluidAudio)\b|\bAssetInventory\b';

Set<String> _comRede(Iterable<File> lista, String padrao) => {
  for (final arquivo in lista)
    if (RegExp(
      padrao,
      multiLine: true,
    ).hasMatch(semComentarios(arquivo.readAsStringSync())))
      arquivo.path,
};

/// O que, em [caminho], casou com [padrao].
Set<String> _usos(String caminho, String padrao) =>
    grupos('($padrao)', semComentarios(File(caminho).readAsStringSync()));

void main() {
  test('no Dart, só o LM Studio, e só nesta máquina', () {
    expect(_comRede(arquivos('lib', '.dart'), _dart), {
      'lib/core/local_model/lm_studio_http.dart',
    });
    const lmStudio = 'lib/core/local_model/lm_studio_http.dart';
    expect(_usos(lmStudio, _dart), {'HttpClient'});
    expect(
      grupos(
        r"'([\w-]+(?:\.[\w-]+)+)'",
        semComentarios(
          File(lmStudio).readAsStringSync(),
        ).replaceAll(RegExp(r'^import .*', multiLine: true), ''),
      ),
      {'127.0.0.1'},
    );
  });

  test('no Swift, só as vozes do Echo, o modelo de fala e o Sparkle', () {
    expect(_comRede(arquivos('macos/Runner', '.swift'), _swift), {
      'macos/Runner/EchoChannel.swift',
      'macos/Runner/UpdaterChannel.swift',
    });
    // Quem baixa são o FluidAudio, o macOS e o Sparkle, nunca um pedido nosso.
    expect(_usos('macos/Runner/EchoChannel.swift', _swift), {
      'import FluidAudio',
      'AssetInventory',
    });
    expect(_usos('macos/Runner/UpdaterChannel.swift', _swift), {
      'import Sparkle',
    });
  });

  test('no Info.plist, só o endereço das atualizações', () {
    final plist = File('macos/Runner/Info.plist').readAsStringSync().replaceAll(
      RegExp('<!(DOCTYPE[^>]*|--[\\s\\S]*?--)>'),
      '',
    );
    expect(grupos(r'(https?://[^<\s]+)', plist), {
      'https://github.com/alencar-dev77/evergreen/'
          'releases/latest/download/appcast.xml',
    });
  });
}
