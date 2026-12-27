import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/storage/plain_file_name.dart';
import '../models/echo_audio_retention.dart';
import 'echo_repository.dart';

/// A pasta onde mora o áudio das reuniões.
///
/// Interface pelo motivo do `NestFileService`: teste de widget roda no relógio
/// falso do binding, e nele uma conversa assíncrona com o disco nunca termina.
/// A implementação de verdade é síncrona de propósito — são poucos arquivos,
/// e uma varredura que nunca devolve seria pior que uma que leva um
/// milissegundo.
abstract interface class EchoAudioStore {
  /// O caminho absoluto de um arquivo da pasta — é o que vai ao nativo, que
  /// escreve e toca.
  String pathOf(String fileName);

  bool exists(String fileName);

  void delete(String fileName);

  /// Os nomes que estão na pasta agora.
  List<String> list();
}

/// A pasta `Reuniões`, ao lado de `Backups` e `Exportações`.
///
/// Dentro da pasta do aplicativo pelo mesmo motivo das outras duas: ali o
/// macOS não pede permissão. E **fora do banco**, de propósito — o backup é
/// uma cópia do banco, e o áudio não entra nele.
class LocalEchoAudioStore implements EchoAudioStore {
  LocalEchoAudioStore(this.directory);

  final Directory directory;

  @override
  String pathOf(String fileName) =>
      PlainFileName.join(directory.path, fileName);

  @override
  bool exists(String fileName) =>
      PlainFileName.isValid(fileName) && File(pathOf(fileName)).existsSync();

  @override
  void delete(String fileName) {
    if (!PlainFileName.isValid(fileName)) return;

    final file = File(pathOf(fileName));
    if (file.existsSync()) file.deleteSync();
  }

  @override
  List<String> list() {
    if (!directory.existsSync()) return const [];

    return [
      for (final entity in directory.listSync())
        if (entity is File) p.basename(entity.path),
    ];
  }
}

/// Quem apaga o áudio que venceu, e o que ficou sem dono.
///
/// Uma regra só, que cobre todos os jeitos de uma reunião perder o áudio:
/// **arquivo que nenhuma linha quer é lixo**. Apagar a reunião, a limpeza do
/// teto de reuniões e o "Limpar histórico" só apagam a linha — o arquivo dela
/// vira órfão e sai na varredura. Ela roda na janela 0: na abertura, de hora em
/// hora, no fim de cada gravação e quando o Hub avisa que apagou reuniões.
///
/// O caminho inverso também é tratado: uma linha que aponta para um arquivo
/// que não existe (restauração de backup, que traz o banco e não o áudio) é
/// solta, para a tela não oferecer um player que não tem o que tocar.
class EchoAudioJanitor {
  const EchoAudioJanitor({
    required EchoRepository repository,
    required EchoAudioStore store,
    Iterable<List<EchoAudioRef>>? Function()? safetyCopies,
  }) : _repository = repository,
       _store = store,
       _safetyCopies = safetyCopies;

  final EchoRepository _repository;
  final EchoAudioStore _store;

  /// Os áudios que cada cópia "antes de restaurar" cita: ficam enquanto a
  /// cópia existir, e o prazo vale para eles também. Ver `SafetyCopyIndex`.
  final Iterable<List<EchoAudioRef>>? Function()? _safetyCopies;

  void sweep(DateTime now) {
    final wanted = <String>{};
    final expired = <String>{};

    for (final ref in _repository.audioRefs()) {
      if (EchoAudioRetention.isExpired(ref, now)) {
        // O arquivo sai logo abaixo.
        expired.add(ref.fileName);
        _repository.setAudioFile(ref.meetingId, null);
      } else if (!_store.exists(ref.fileName)) {
        _repository.setAudioFile(ref.meetingId, null);
      } else {
        wanted.add(ref.fileName);
      }
    }

    final orphans = [
      for (final name in _store.list())
        if (!wanted.contains(name)) name,
    ];
    if (orphans.isEmpty) return;

    final copies = _safetyCopies == null
        ? const <List<EchoAudioRef>>[]
        : _safetyCopies();
    if (copies == null) {
      // Sem saber o que a cópia cita, só sai o que venceu: o prazo é promessa.
      orphans.where(expired.contains).forEach(_store.delete);
      return;
    }

    final kept = {
      for (final refs in copies)
        for (final ref in refs)
          if (!EchoAudioRetention.isExpired(ref, now)) ref.fileName,
    };
    for (final name in orphans) {
      if (!kept.contains(name)) _store.delete(name);
    }
  }
}
