import 'package:evergreen/features/track/data/track_summarizer.dart';
import 'package:evergreen/features/track/data/track_summary_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// O parágrafo que o modelo já escreveu, guardado no plist.
///
/// Não é uma tabela de propósito: o Track não escreve no banco, e este texto é
/// derivado do que os outros módulos gravaram — se sumir, refaz-se.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TrackSummaryCache cache;
  late DateTime now;

  final terca = DateTime(2026, 8, 18);

  TrackParagraph p(String text) => TrackParagraph(text, 'Apple Intelligence');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 8, 19, 9);
    cache = TrackSummaryCache(
      await SharedPreferences.getInstance(),
      clock: () => now,
    );
  });

  test(
    'devolve o que guardou, para a mesma assinatura, com o modelo',
    () async {
      await cache.write(
        terca,
        '2/50',
        const TrackParagraph('Foi um dia de duas sessões.', 'Qwen3.5 4B'),
      );

      final read = cache.read(terca, '2/50');
      expect(read?.text, 'Foi um dia de duas sessões.');
      expect(read?.model, 'Qwen3.5 4B');
    },
  );

  test(
    'parágrafo guardado antes do modelo existir volta sem assinatura',
    () async {
      SharedPreferences.setMockInitialValues({
        'flutter.track.summaries':
            '{"2026-08-18": {"s": "2/50", "t": "Um dia antigo."}}',
      });
      final old = TrackSummaryCache(
        await SharedPreferences.getInstance(),
        clock: () => now,
      );

      expect(old.read(terca, '2/50')?.model, '');
    },
  );

  test('assinatura diferente é dia diferente, e o texto não serve', () async {
    await cache.write(terca, '2/50', p('Foi um dia de duas sessões.'));

    // Uma sessão a mais entrou depois que o parágrafo foi escrito: ele passaria
    // a contradizer os números ao lado dele na tela.
    expect(cache.read(terca, '3/75'), isNull);
  });

  test('dia sem parágrafo guardado responde nada', () {
    expect(cache.read(terca, '2/50'), isNull);
  });

  test('guarda os últimos dias e esquece os mais antigos', () async {
    for (var day = 1; day <= TrackSummaryCache.maxDays + 3; day++) {
      await cache.write(DateTime(2026, 8, day), 'sig', p('dia $day'));
    }

    // O plist não pode virar um depósito de parágrafos de meses atrás — e um
    // dia daquela distância nem chega a ser aberto, porque o histórico do Focus
    // zera toda segunda.
    expect(cache.read(DateTime(2026, 8, 1), 'sig'), isNull);
    expect(cache.read(DateTime(2026, 8, 3), 'sig'), isNull);
    expect(cache.read(DateTime(2026, 8, 4), 'sig')?.text, 'dia 4');
    expect(
      cache.read(DateTime(2026, 8, TrackSummaryCache.maxDays + 3), 'sig')?.text,
      'dia ${TrackSummaryCache.maxDays + 3}',
    );
  });

  test('parágrafo vencido some do disco, mesmo sem ninguém ler', () async {
    final prefs = await SharedPreferences.getInstance();
    await cache.write(terca, 'sig', p('vence'));

    now = now.add(const Duration(days: 13));
    await cache.prune();
    expect(cache.read(terca, 'sig')?.text, 'vence');

    now = now.add(const Duration(days: 1));
    expect(cache.read(terca, 'sig'), isNull);
    await cache.prune();
    expect(prefs.getString('track.summaries'), isNull);
  });

  test('parágrafo sem data de escrita vence pelo dia que descreve', () async {
    SharedPreferences.setMockInitialValues({
      'flutter.track.summaries':
          '{"2026-08-01": {"s": "a", "t": "velho"},'
          '"2026-08-18": {"s": "a", "t": "novo"}}',
    });
    final prefs = await SharedPreferences.getInstance();
    await TrackSummaryCache(prefs, clock: () => now).prune();

    final stored = prefs.getString('track.summaries')!;
    expect(stored, isNot(contains('velho')));
    expect(stored, contains('novo'));
  });

  test('tirar um dia deixa os outros, e limpar tira todos', () async {
    final prefs = await SharedPreferences.getInstance();
    final segunda = DateTime(2026, 8, 17);
    await cache.write(terca, 'a', p('terça'));
    await cache.write(segunda, 'b', p('segunda'));

    await cache.remove(DateTime(2026, 8, 18, 14, 30));
    expect(prefs.getString('track.summaries'), isNot(contains('terça')));
    expect(cache.read(segunda, 'b')?.text, 'segunda');

    await cache.clear();
    expect(prefs.getString('track.summaries'), isNull);
  });

  test('plist ilegível é cache vazio, não uma exceção', () async {
    SharedPreferences.setMockInitialValues({
      'flutter.track.summaries': 'isto não é json',
    });
    final broken = TrackSummaryCache(await SharedPreferences.getInstance());

    expect(broken.read(terca, '2/50'), isNull);
    // E continua servindo para escrever por cima.
    await broken.write(terca, '2/50', p('agora sim'));
    expect(broken.read(terca, '2/50')?.text, 'agora sim');
  });
}
