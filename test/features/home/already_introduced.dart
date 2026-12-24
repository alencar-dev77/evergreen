import 'package:evergreen/features/home/models/release_highlight.dart';

/// As preferências de quem já passou pela apresentação e pelas novidades: o
/// Hub abre direto no conteúdo, sem camada por cima.
Map<String, Object> alreadyIntroduced() => {
  'app.onboarding_seen_build': 'build-antiga',
  'app.seen_highlights': [
    for (final highlight in ReleaseHighlight.all) highlight.id,
  ],
};
