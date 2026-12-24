import 'dart:io';

import 'package:evergreen/core/storage/app_database.dart';
import 'package:evergreen/core/storage/backup_service.dart';
import 'package:evergreen/core/storage/safety_copy_index.dart';
import 'package:evergreen/features/echo/data/echo_audio_store.dart';
import 'package:evergreen/features/echo/data/echo_repository.dart';
import 'package:evergreen/features/echo/models/meeting.dart';
import 'package:evergreen/features/echo/models/transcription_language.dart';
import 'package:evergreen/features/pin/data/clipboard_repository.dart';
import 'package:evergreen/features/pin/data/pin_image_store.dart';
import 'package:evergreen/features/pin/models/clipboard_item.dart';
import 'package:evergreen/features/pin/models/pin_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Restaurar um backup e voltar atrás, com as limpezas no meio.
///
/// No disco de verdade, com o banco em WAL como o do aplicativo: o que se
/// prende aqui é o arquivo continuar lá.
void main() {
  final now = DateTime(2026, 8, 19, 10);

  late Directory root;
  late Database db;
  late BackupService backups;
  late LocalPinImageStore images;
  late LocalEchoAudioStore audio;
  late SqliteClipboardRepository pin;
  late SqliteEchoRepository echo;
  late PinImageJanitor pinJanitor;
  late EchoAudioJanitor echoJanitor;

  setUp(() {
    root = Directory.systemTemp.createTempSync('evergreen-safety-test');
    db = sqlite3.open(p.join(root.path, 'evergreen.db'))
      ..execute('PRAGMA journal_mode = WAL;');
    AppDatabase.migrate(db);
    backups = BackupService(
      database: db,
      directory: Directory(p.join(root.path, 'Backups')),
    );
    images = LocalPinImageStore(Directory(p.join(root.path, 'Imagens')));
    audio = LocalEchoAudioStore(
      Directory(p.join(root.path, 'Reuniões'))..createSync(),
    );
    pin = SqliteClipboardRepository(db);
    echo = SqliteEchoRepository(db);
    pinJanitor = PinImageJanitor(
      repository: pin,
      store: images,
      safetyCopies: SafetyCopyIndex(
        () => backups,
        (copy) => SqliteClipboardRepository(copy).imageFiles(),
      ).load,
    );
    echoJanitor = EchoAudioJanitor(
      repository: echo,
      store: audio,
      safetyCopies: SafetyCopyIndex(
        () => backups,
        (copy) => SqliteEchoRepository(copy).audioRefs(),
      ).load,
    );
  });

  tearDown(() {
    db.close();
    root.deleteSync(recursive: true);
  });

  void addMeeting(String file, DateTime startedAt, {bool kept = false}) {
    File(audio.pathOf(file)).writeAsStringSync('som');
    echo.insert(
      Meeting(
        title: 'R',
        startedAt: startedAt,
        durationMs: 60000,
        language: TranscriptionLanguage.ptBR,
        segments: const [],
        isKept: kept,
        audioFile: file,
      ),
    );
  }

  void addImage(String file) {
    images.directory.createSync(recursive: true);
    File(images.pathOf(file)).writeAsStringSync('imagem');
    pin.upsert(
      ClipboardItem.fromImage(
        PinImage(fileName: file, width: 1, height: 1, byteSize: 6),
      ),
    );
  }

  test('restaurar, limpar e voltar à cópia: os arquivos ainda existem', () {
    final old = backups.create();
    addImage('nova.png');
    addMeeting('nova.m4a', DateTime(2026, 8, 18));

    final safety = backups.restore(old);
    expect(pin.imageFiles(), isEmpty);
    pinJanitor.sweep();
    echoJanitor.sweep(now);

    backups.restore(safety);
    pinJanitor.sweep();
    echoJanitor.sweep(now);

    expect(images.list(), ['nova.png']);
    expect(pin.imageFiles(), {'nova.png'});
    expect(audio.list(), ['nova.m4a']);
    expect(echo.audioRefs().single.fileName, 'nova.m4a');
  });

  test('o áudio citado pela cópia vence em 14 dias, salvo estrela', () {
    final old = backups.create();
    addMeeting('comum.m4a', DateTime(2026, 8, 18));
    addMeeting('estrela.m4a', DateTime(2026, 8, 18), kept: true);
    backups.restore(old);

    echoJanitor.sweep(DateTime(2026, 9, 1));

    expect(audio.list(), ['estrela.m4a']);
  });

  test('sem conseguir ler as cópias, só o áudio vencido sai', () {
    addMeeting('vencida.m4a', DateTime(2026, 8, 1));
    File(audio.pathOf('orfa.m4a')).writeAsStringSync('som');

    EchoAudioJanitor(
      repository: echo,
      store: audio,
      safetyCopies: () => null,
    ).sweep(now);

    expect(audio.list(), ['orfa.m4a']);
  });

  test('sem a cópia, os arquivos saem', () {
    final old = backups.create();
    addImage('nova.png');
    addMeeting('nova.m4a', DateTime(2026, 8, 18));
    final safety = backups.restore(old);
    pinJanitor.sweep();

    File(safety.path).deleteSync();
    pinJanitor.sweep();
    echoJanitor.sweep(now);

    expect(images.list(), isEmpty);
    expect(audio.list(), isEmpty);
  });

  test('um backup comum não segura nada', () {
    addImage('apagada.png');
    backups.create();
    pin.delete(pin.loadAll().single.id!);

    pinJanitor.sweep();

    expect(images.list(), isEmpty);
  });

  test('uma cópia ilegível não segura a limpeza', () {
    images.directory.createSync(recursive: true);
    File(images.pathOf('orfa.png')).writeAsStringSync('imagem');
    backups.directory.createSync();
    for (final (minute, content) in [
      ('00', 'isto não é banco' * 100),
      ('01', ''),
    ]) {
      File(
        p.join(
          backups.directory.path,
          'evergreen-antes-de-restaurar-2026-08-18-10$minute.db',
        ),
      ).writeAsStringSync(content);
    }

    pinJanitor.sweep();

    expect(images.list(), isEmpty);
  });
}
