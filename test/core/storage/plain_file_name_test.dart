import 'dart:convert';
import 'dart:io';

import 'package:evergreen/core/storage/app_database.dart';
import 'package:evergreen/core/storage/backup_service.dart';
import 'package:evergreen/core/storage/plain_file_name.dart';
import 'package:evergreen/features/echo/data/echo_audio_store.dart';
import 'package:evergreen/features/echo/data/echo_repository.dart';
import 'package:evergreen/features/pin/data/clipboard_repository.dart';
import 'package:evergreen/features/pin/data/pin_image_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// O nome que veio de um backup de fora não tira o app da pasta dele (#222).
void main() {
  late Directory root;
  late Directory folder;
  late File outside;

  setUp(() {
    root = Directory.systemTemp.createTempSync('evergreen-nome-');
    folder = Directory(p.join(root.path, 'pasta'))..createSync();
    outside = File(p.join(root.path, 'fora.txt'))..writeAsStringSync('fica');
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('só um nome simples vale', () {
    for (final name in ['reuniao-1.m4a', 'abc.png', '..foto.png', 'a b.heic']) {
      expect(PlainFileName.isValid(name), isTrue, reason: name);
    }
    for (final name in [
      '',
      '.',
      '..',
      '../fora.txt',
      '/etc/hosts',
      'sub/a.png',
      r'..\a.png',
      'a\x00.png',
    ]) {
      expect(PlainFileName.isValid(name), isFalse, reason: name);
    }
  });

  test('as duas pastas ignoram o nome que aponta para fora', () {
    final echo = LocalEchoAudioStore(folder);
    final pin = LocalPinImageStore(folder);

    for (final name in ['../fora.txt', outside.path]) {
      expect(echo.exists(name), isFalse);
      expect(pin.exists(name), isFalse);
      expect(() => echo.pathOf(name), throwsArgumentError);
      expect(() => pin.pathOf(name), throwsArgumentError);
      echo.delete(name);
      pin.delete(name);
    }

    expect(outside.existsSync(), isTrue);
  });

  test('as duas pastas seguem achando e apagando o nome simples', () {
    final echo = LocalEchoAudioStore(folder);
    final pin = LocalPinImageStore(folder);

    for (final (exists, delete) in [
      (echo.exists, echo.delete),
      (pin.exists, pin.delete),
    ]) {
      final inside = File(p.join(folder.path, 'a.bin'))..writeAsStringSync('x');
      expect(exists('a.bin'), isTrue);
      delete('a.bin');
      expect(inside.existsSync(), isFalse);
    }
  });

  test('restaurado o backup, a limpeza não toca em nada fora da pasta', () {
    final backups = Directory(p.join(root.path, 'Backups'))..createSync();
    final crafted = sqlite3.open(p.join(backups.path, 'de-fora.db'));
    AppDatabase.migrate(crafted);
    for (final startedAt in [
      // Uma vencida, que a limpeza apagaria, e uma no prazo.
      DateTime(2020),
      DateTime.now(),
    ]) {
      crafted.execute(
        'INSERT INTO echo_meetings '
        '(title, started_at, duration_ms, language, transcript, audio_file) '
        "VALUES ('R', ?, 1000, 'pt-BR', '[]', '../fora.txt');",
        [startedAt.millisecondsSinceEpoch],
      );
    }
    crafted
      ..execute(
        'INSERT INTO clipboard_items (content, type, copied_at, image) '
        "VALUES ('imagem', 'image', 1, ?);",
        [
          jsonEncode({'file': '../fora.txt', 'width': 1, 'height': 1}),
        ],
      )
      ..close();

    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    AppDatabase.migrate(db);
    final service = BackupService(database: db, directory: backups);
    service.restore(service.list().single);

    final meetings = SqliteEchoRepository(db);
    expect(meetings.audioRefs(), hasLength(2));
    EchoAudioJanitor(
      repository: meetings,
      store: LocalEchoAudioStore(folder),
    ).sweep(DateTime.now());
    expect(meetings.audioRefs(), isEmpty);

    final items = SqliteClipboardRepository(db);
    expect(items.imageFiles(), isEmpty);
    PinImageJanitor(
      repository: items,
      store: LocalPinImageStore(folder),
    ).sweep();

    expect(outside.readAsStringSync(), 'fica');
  });
}
