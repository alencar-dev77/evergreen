import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'backup_service.dart';

/// O que as cópias "antes de restaurar" ainda citam fora do banco (#207).
///
/// As imagens do Pin e os áudios do Echo não moram no banco, e a limpeza deles
/// apaga o arquivo que nenhuma linha quer. Depois de restaurar um backup, as
/// linhas de agora ficam só na cópia de segurança: sem perguntar a ela, voltar
/// atrás traria os itens sem os arquivos.
///
/// Uma cópia não muda depois de escrita, e a limpeza do Pin roda a cada item
/// copiado. Por isso a leitura é guardada por arquivo.
class SafetyCopyIndex<T> {
  SafetyCopyIndex(this._backups, this._read);

  /// Pedido só na leitura: a limpeza sem arquivo órfão não precisa da pasta.
  final BackupService Function() _backups;
  final T Function(Database copy) _read;

  final _known = <String, (DateTime, T?)>{};

  /// O que cada cópia respondeu, ou `null` se alguma não pôde ser lida agora:
  /// sem saber o que ela cita, quem limpa não apaga nada.
  List<T>? load() {
    try {
      final paths = {
        for (final backup in _backups().list())
          if (backup.isSafetyCopy) backup.path,
      };
      _known.removeWhere((path, _) => !paths.contains(path));

      final answers = <T>[];
      for (final path in paths) {
        final modified = File(path).lastModifiedSync();
        final known = _known[path];
        final answer = known != null && known.$1 == modified
            ? known.$2
            : _readCopy(path);
        _known[path] = (modified, answer);
        if (answer != null) answers.add(answer);
      }
      return answers;
    } on SqliteException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  /// `null` para um arquivo que não é um banco do Evergreen: dele não há o que
  /// restaurar, e ele não pode segurar a limpeza para sempre.
  T? _readCopy(String path) {
    final copy = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      return _read(copy);
    } on SqliteException catch (error) {
      if (_unusable.contains(error.resultCode)) return null;
      rethrow;
    } finally {
      copy.close();
    }
  }

  /// Sem a tabela ou a coluna (`SQLITE_ERROR`), corrompido (`SQLITE_CORRUPT`) e
  /// outro tipo de arquivo (`SQLITE_NOTADB`).
  static const _unusable = {1, 11, 26};
}
