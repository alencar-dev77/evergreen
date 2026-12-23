import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../data/release_highlights_repository.dart';
import '../../models/release_highlight.dart';
import 'hub_intro_view_model.dart';
import 'onboarding_view_model.dart';

/// Os destaques que existem nesta versão. Provider para o teste escrever os
/// dele.
final releaseHighlightsProvider = Provider<List<ReleaseHighlight>>(
  (ref) => ReleaseHighlight.all,
);

final releaseHighlightsViewModelProvider =
    NotifierProvider<ReleaseHighlightsViewModel, List<ReleaseHighlight>>(
      ReleaseHighlightsViewModel.new,
    );

/// Os destaques a mostrar agora; vazio, a tela de novidades não existe.
///
/// Lido uma vez, quando o Hub monta, como a abertura e a apresentação.
class ReleaseHighlightsViewModel extends Notifier<List<ReleaseHighlight>> {
  late final ReleaseHighlightsRepository _repository;
  late final List<ReleaseHighlight> _all;

  @override
  List<ReleaseHighlight> build() {
    _repository = ref.read(releaseHighlightsRepositoryProvider);
    _all = ref.read(releaseHighlightsProvider);

    if (_isNewInstall) {
      unawaited(_repository.markSeen(_all));
      return const [];
    }
    return _repository.unseen(_all);
  }

  /// Para quem acabou de instalar nada mudou: os destaques de hoje já nascem
  /// vistos, e os próximos aparecem.
  ///
  /// A segunda metade é a da bandeira `onboarding` desligada, em que a
  /// apresentação nunca está na tela nem se marca como vista.
  bool get _isNewInstall =>
      ref.read(onboardingViewModelProvider).visible ||
      (!_repository.hasRecord &&
          ref.read(onboardingRepositoryProvider).shouldShow);

  /// Fechar é ter visto.
  ///
  /// Menos com a abertura animada ainda por cima: um Enter apertado ali
  /// dispensaria uma tela que ninguém viu.
  Future<void> close() async {
    if (state.isEmpty || ref.read(hubIntroViewModelProvider)) return;
    state = const [];
    await _repository.markSeen(_all);
  }
}
