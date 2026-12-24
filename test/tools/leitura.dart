// O que os testes de `test/tools/` usam para ler o projeto como texto.
import 'dart:io';

/// Os arquivos de [pasta] com a extensão [ext]. Falha se não achar nenhum: rodado
/// da pasta errada, um teste que só procura problema passaria calado.
List<File> arquivos(String pasta, String ext) {
  final achados = [
    for (final item in Directory(pasta).listSync(recursive: true))
      if (item is File && item.path.endsWith(ext)) item,
  ]..sort((a, b) => a.path.compareTo(b.path));
  if (achados.isEmpty) throw StateError('nada em $pasta: rode da raiz');
  return achados;
}

/// Tudo o que o git versiona ou versionaria: fora ficam build e rascunhos.
List<String> doGit([List<String> filtro = const []]) {
  final saida = Process.runSync('git', [
    'ls-files',
    '--cached',
    '--others',
    '--exclude-standard',
    '-z',
    ...filtro,
  ]);
  final achados = [
    for (final caminho in (saida.stdout as String).split('\x00'))
      if (caminho.isNotEmpty && File(caminho).existsSync()) caminho,
  ];
  if (achados.isEmpty) throw StateError('o git não listou nada: $filtro');
  return achados;
}

/// O código sem comentário de linha. O `//` de um endereço (`https://`) fica.
String semComentarios(String codigo) =>
    codigo.replaceAll(RegExp(r'(?<!:)//.*'), '');

/// O primeiro grupo de cada casamento de [padrao].
Set<String> grupos(String padrao, String texto) => {
  for (final m in RegExp(padrao, multiLine: true).allMatches(texto)) m[1]!,
};
