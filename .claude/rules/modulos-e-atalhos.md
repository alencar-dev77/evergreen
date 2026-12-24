---
paths:
  - "lib/core/system/*shortcut*"
  - "lib/core/system/module_settings_host.dart"
  - "lib/features/home/data/module_settings_repository.dart"
  - "lib/features/home/models/{evergreen_module,module_settings}.dart"
  - "lib/shared/feature_flags.dart"
  - "lib/app/evergreen_bootstrap.dart"
  - "lib/features/home/**/{hub_view,module_switch}.dart"
  - "lib/app/overlay_host.dart"
  - "lib/core/window/overlay_panel.dart"
---
# Módulos e atalhos

## Ligar e desligar

- As preferências moram no `ModuleSettingsRepository` (`module.<id>.enabled`,
  `shortcut.<slot>`), e **só o que difere do padrão é gravado**: módulo novo nasce
  ligado, e trocar a tecla de fábrica alcança quem nunca mexeu.
- A chave usa `EvergreenModule.id`, nunca o `name`, que é o nome de exibição.
- **Desligar faz quatro coisas juntas:** some do menu da barra, o atalho não é
  registrado, a tela fica apagada (`ModuleGate`) e o que rodava para.
- O que estava em curso é encerrado **guardando**: sessão do Focus vai para o
  histórico, reunião do Echo é transcrita. Nada é apagado.
- O módulo desligado continua na barra lateral, senão o interruptor sumiria junto.
- O atalho do Hub nunca é desregistrado: é a porta para religar o resto.
- **Preferência decidida no Hub e aplicada na janela 0 atravessa o
  `ModuleSettingsHost`**; escrever no disco não avisa ninguém. Quem chama é o
  `ModuleSettingsNotifier`, interface por provider. Vale para dado também: trocar a
  parede do Leaf pelo Hub chama `leafWallReplaced`.

## Atalho global

- **Uma fonte só: o `GlobalShortcutSlot`** (o padrão) com a preferência por cima.
- Quem valida é o `ShortcutRules`: duas modificadoras com `⌘` ou `⌃`, a lista do que
  o macOS toma, e conflito contra os sete slots, inclusive os de módulo desligado.
- Na tela do módulo a tecla aparece em **dois lugares**: a barra lateral e a seção
  "Atalho global". Fora dela, no menu da barra e em "Todos os atalhos num lugar".
- Gravar um atalho **suspende os atalhos do sistema** enquanto a tela escuta.

## Bandeira de build

- Mora em `lib/shared/feature_flags.dart` e é `const`: quem mexe é quem builda.
- **Desliga algo pronto, nunca esconde algo pela metade.** O código continua
  compilando, e o teste passa nos dois estados (`skip: !FeatureFlags.x`).
- Hoje: `intro` (`HubIntroViewModel.build`) e `onboarding`
  (`OnboardingViewModel.build`), as duas `true`. Cada uma decide num ponto só, e
  desligada não grava o "já vi".

## Módulo novo (o escopo está fechado; vale para ajuste estrutural)

1. Registrar em `EvergreenModule`, com `shortcutSlot` e `panel` se tiver painel.
2. Criar `lib/features/<modulo>/` e ligar a tela em `_settingsFor` (`hub_view.dart`).
3. Painel: um valor em `OverlayPanel`, o desenho em `OverlayHost`, o atalho no
   `EvergreenBootstrap`.
4. Dizer em `_startModule`/`_stopModule` o que para quando ele é desligado.
5. O interruptor e o item do menu vêm de graça; a seção de atalho é
   `GlobalShortcutSection(slot: ...)`, nunca escrita à mão.
