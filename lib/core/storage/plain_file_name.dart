import 'package:path/path.dart' as p;

/// O nome de um arquivo de uma pasta do aplicativo, e nada além disso.
///
/// O áudio do Echo e a imagem do Pin moram no disco, e o banco guarda só o nome
/// deles. O banco pode ter vindo de um backup de fora: um `../../x` ali faria a
/// leitura e a limpeza saírem da pasta (#222).
abstract final class PlainFileName {
  static bool isValid(String name) =>
      name.isNotEmpty &&
      name != '.' &&
      name != '..' &&
      !name.contains('/') &&
      !name.contains(r'\') &&
      !name.contains('\x00');

  /// O caminho de [name] dentro de [directory]. O nome recusado não vai na
  /// mensagem: ela pode chegar ao registro de erros.
  static String join(String directory, String name) {
    if (!isValid(name)) throw ArgumentError('Nome de arquivo inválido');
    return p.join(directory, name);
  }
}
