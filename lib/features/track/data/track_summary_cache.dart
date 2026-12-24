import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'track_summarizer.dart';

/// Guarda o parágrafo que o modelo local escreveu sobre um dia.
///
/// **Não é uma tabela, e é de propósito.** O Track não escreve no banco: ele é
/// uma leitura sobre o que os outros módulos gravaram, e é essa fronteira que
/// faz cada módulo novo alimentá-lo de graça. O parágrafo não contraria isso
/// porque ele não é dado de ninguém — é derivado do que já está lá e se refaz
/// sozinho. Por isso mora no plist das preferências, com o resto do que é
/// barato de perder, e por isso não entra no backup.
///
/// O que ele evita é gastar o modelo de novo para reescrever a mesma frase: o
/// Hub fecha e abre dezenas de vezes por dia, e a região de leitura de ontem
/// sempre descreve o mesmo ontem — um dia que já passou não muda mais.
class TrackSummaryCache {
  TrackSummaryCache(this._prefs, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final SharedPreferences _prefs;
  final DateTime Function() _now;

  static const _key = 'track.summaries';

  /// Quantos dias ficam guardados.
  ///
  /// Duas semanas cobrem os dois recortes da tela ("Hoje" e "Semana") com folga
  /// para a semana anterior ainda estar quente. Sem teto, o plist acumularia um
  /// parágrafo por dia para sempre — e um dia de três meses atrás não tem nem
  /// como ser aberto, porque o histórico do Focus já zerou faz tempo.
  static const maxDays = 14;

  /// Por quanto tempo um parágrafo fica, contado de quando foi escrito. É o
  /// prazo que a `PRIVACY.md` promete; o [maxDays] é só o teto da contagem.
  static const keptFor = Duration(days: maxDays);

  static const _signatureField = 's';
  static const _textField = 't';
  static const _modelField = 'm';
  static const _writtenField = 'w';

  /// O parágrafo guardado para [date], se ele ainda descrever o dia.
  ///
  /// [signature] é a do dia agora (ver `TrackDay.signature`), com o modelo
  /// escolhido dentro: um resumo escrito antes da última sessão de foco fala de
  /// um dia que não é mais este, e um resumo que contradiz os números ao lado
  /// é pior que resumo nenhum. Trocar de modelo também refaz o parágrafo.
  TrackParagraph? read(DateTime date, String signature) {
    final entry = _all()[_dayKey(date)];
    if (entry is! Map) return null;
    if (entry[_signatureField] != signature) return null;
    if (_isExpired(_dayKey(date), entry)) return null;

    final text = entry[_textField];
    if (text is! String || text.trim().isEmpty) return null;

    final model = entry[_modelField];
    return TrackParagraph(text, model is String ? model : '');
  }

  Future<void> write(
    DateTime date,
    String signature,
    TrackParagraph paragraph,
  ) {
    final all = _all()
      ..[_dayKey(date)] = {
        _signatureField: signature,
        _textField: paragraph.text,
        _modelField: paragraph.model,
        _writtenField: _now().millisecondsSinceEpoch,
      };

    return _save(all);
  }

  /// Tira o parágrafo de um dia: ele mudou, ou o que o parágrafo resumia foi
  /// apagado.
  Future<void> remove(DateTime date) async {
    final all = _all();
    if (all.remove(_dayKey(date)) == null) return;

    await _save(all);
  }

  /// Tira todos: o histórico que eles resumiam foi apagado.
  Future<void> clear() => _prefs.remove(_key);

  /// Tira os que passaram do prazo, mesmo que ninguém abra o Track.
  ///
  /// Relê o disco antes: quem chama é a janela 0, e quem escreve é o Hub.
  Future<void> prune() async {
    await _prefs.reload();
    final all = _all();
    if (_trimmed(all).length == all.length) return;

    await _save(all);
  }

  /// Toda escrita passa por aqui, e nenhuma devolve ao disco o que venceu.
  Future<void> _save(Map<String, dynamic> all) {
    final kept = _trimmed(all);
    return kept.isEmpty
        ? _prefs.remove(_key)
        : _prefs.setString(_key, jsonEncode(kept));
  }

  /// Sem a data de escrita (gravado por uma versão anterior), vale o dia que
  /// ele descreve: nunca é depois do dia em que foi escrito.
  bool _isExpired(String dayKey, Object? entry) {
    final written = entry is Map ? entry[_writtenField] : null;
    final since = written is int
        ? DateTime.fromMillisecondsSinceEpoch(written)
        : DateTime.tryParse(dayKey);

    return since == null || _now().difference(since) >= keptFor;
  }

  Map<String, dynamic> _all() {
    final raw = _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return {};

    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : {};
    } on FormatException {
      // Plist mexido à mão ou escrito por uma versão que formatava diferente:
      // é cache, e cache que não se entende se joga fora em silêncio.
      return {};
    }
  }

  /// O que está no prazo, até os [maxDays] dias mais recentes. As chaves são
  /// `aaaa-mm-dd`, então a ordem alfabética é a cronológica.
  Map<String, dynamic> _trimmed(Map<String, dynamic> stored) {
    final all = {
      for (final entry in stored.entries)
        if (!_isExpired(entry.key, entry.value)) entry.key: entry.value,
    };
    if (all.length <= maxDays) return all;

    final keys = all.keys.toList()..sort();
    final excess = keys.take(all.length - maxDays);

    return {
      for (final entry in all.entries)
        if (!excess.contains(entry.key)) entry.key: entry.value,
    };
  }

  static String _dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
