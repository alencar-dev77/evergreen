import 'dart:io';

import 'package:evergreen/app/providers.dart';
import 'package:evergreen/core/design/app_theme.dart';
import 'package:evergreen/features/home/models/release_highlight.dart';
import 'package:evergreen/features/home/presentation/viewmodels/hub_intro_view_model.dart';
import 'package:evergreen/features/home/presentation/viewmodels/release_highlights_view_model.dart';
import 'package:evergreen/features/home/presentation/widgets/hub_highlights.dart';
import 'package:evergreen/features/home/presentation/widgets/panel_shot_stage.dart';
import 'package:evergreen/shared/feature_flags.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _old = ReleaseHighlight(id: 'antigo', title: 'Antigo', line: 'Já visto.');
const _new = ReleaseHighlight(id: 'novo', title: 'Novo', line: 'Por ver.');

/// As novidades contam, uma vez, o que mudou a quem **atualizou** — nunca a
/// quem acabou de instalar, para quem nada mudou.
void main() {
  late SharedPreferences preferences;

  Future<void> givenPreferences(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    preferences = await SharedPreferences.getInstance();
  }

  ProviderContainer container(
    List<ReleaseHighlight> highlights, {
    bool introSeen = true,
  }) {
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        // Sem carimbo, a abertura animada não roda.
        buildStampProvider.overrideWithValue(introSeen ? '' : 'build-nova'),
        releaseHighlightsProvider.overrideWithValue(highlights),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  List<String> shown(ProviderContainer c) => [
    for (final item in c.read(releaseHighlightsViewModelProvider)) item.id,
  ];

  test('quem atualizou vê só o que ainda não viu, uma vez', () async {
    await givenPreferences({
      'app.onboarding_seen_build': 'build-1',
      'app.seen_highlights': ['antigo'],
    });
    final c = container([_new, _old]);

    expect(shown(c), ['novo']);

    await c.read(releaseHighlightsViewModelProvider.notifier).close();
    expect(shown(c), isEmpty);
    expect(shown(container([_new, _old])), isEmpty);
  });

  test('quem vem de uma versão sem novidades vê as de agora', () async {
    await givenPreferences({'app.onboarding_seen_build': 'build-1'});

    expect(shown(container([_new, _old])), ['novo', 'antigo']);
  });

  test('versão sem destaque não mostra nada', () async {
    await givenPreferences({
      'app.onboarding_seen_build': 'build-1',
      'app.seen_highlights': ['antigo'],
    });

    expect(shown(container([_old])), isEmpty);
    expect(shown(container([])), isEmpty);
  });

  test('instalação nova não vê as de hoje, mas vê as próximas', () async {
    await givenPreferences({});

    expect(shown(container([_old])), isEmpty);
    // A apresentação terminou, e a versão seguinte trouxe outra.
    await preferences.setString('app.onboarding_seen_build', 'build-1');
    expect(shown(container([_new, _old])), ['novo']);
  });

  test(
    'com a abertura por cima, fechar não dispensa',
    skip: !FeatureFlags.intro,
    () async {
      await givenPreferences({'app.onboarding_seen_build': 'build-1'});
      final c = container([_new], introSeen: false);

      await c.read(releaseHighlightsViewModelProvider.notifier).close();
      expect(shown(c), ['novo']);

      await c.read(hubIntroViewModelProvider.notifier).complete();
      await c.read(releaseHighlightsViewModelProvider.notifier).close();
      expect(shown(c), isEmpty);
    },
  );

  group('os destaques escritos', () {
    test('têm id próprio', () {
      final ids = [for (final item in ReleaseHighlight.all) item.id];
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('têm a imagem no disco', () {
      for (final item in ReleaseHighlight.all) {
        final image = item.image;
        if (image == null) continue;
        expect(File(image.asset).existsSync(), isTrue, reason: image.asset);
      }
    });
  });

  testWidgets('a imagem só aparece em quem a tem', (tester) async {
    // A área útil da janela do Hub, que é fixa.
    tester.view.physicalSize = const Size(980, 680);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const image = HighlightImage(
      asset: 'assets/highlights/focus-nao-perturbe.png',
      width: 378,
      height: 224,
    );
    var closed = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: HubHighlights(
          highlights: const [
            ReleaseHighlight(
              id: 'a',
              title: 'Com imagem',
              line: 'Um.',
              image: image,
            ),
            _new,
          ],
          version: 'v1.9.0',
          onClose: () async => closed++,
        ),
      ),
    );

    expect(find.byType(PanelShotStage), findsOneWidget);
    expect(find.text('Com imagem'), findsOneWidget);
    expect(find.text('Novo'), findsOneWidget);
    expect(find.text('v1.9.0'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(closed, 1);
  });
}
