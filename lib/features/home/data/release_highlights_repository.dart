import 'package:shared_preferences/shared_preferences.dart';

import '../models/release_highlight.dart';

/// Guarda quais destaques das novidades já foram vistos.
///
/// Estado interno, como o `HubIntroRepository`, e por isso fora do
/// `AppSettings`.
class ReleaseHighlightsRepository {
  ReleaseHighlightsRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _seenKey = 'app.seen_highlights';

  /// Se alguma versão com novidades já rodou aqui.
  bool get hasRecord => _prefs.containsKey(_seenKey);

  List<ReleaseHighlight> unseen(List<ReleaseHighlight> highlights) {
    final seen = _prefs.getStringList(_seenKey) ?? const [];
    return [
      for (final highlight in highlights)
        if (!seen.contains(highlight.id)) highlight,
    ];
  }

  Future<void> markSeen(List<ReleaseHighlight> highlights) =>
      _prefs.setStringList(_seenKey, [for (final item in highlights) item.id]);
}
