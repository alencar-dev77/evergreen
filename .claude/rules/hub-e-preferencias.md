---
paths:
  - "lib/features/home/**"
  - "lib/features/*/presentation/views/*_settings_view.dart"
  - "lib/shared/widgets/{eg_settings,eg_screen_header}*"
---
# Hub e preferências

**O painel opera; o Hub configura e lê.** O que existe num não se repete no outro.

## Tela de preferência

- Ordem fixa: o que aconteceu → o que ele faz (interruptores, seletores, campos de
  texto) → limites e ações destrutivas → atalho global → permissões.
- **`EgSettingsPage`, uma coluna, sempre**, com o `banner` acima. O cartão é o
  `EgSettingsCard`, que desenha os divisores. Campo de texto é `EgSettingsRow.field`.
- O interruptor mestre fica no `EgScreenHeader`, e é a única coisa à direita do
  título. Abas só em módulo com mais de um assunto (Pin, Focus, Echo, Nest).
- Preferência que não é de módulo vai para `AppSettings` e `app_settings_view.dart`.

## Leitura longa

- **Abre na região do Hub, nunca em janela nova nem em modal.** Modal é só para
  pergunta de sim ou não (`EgConfirmDialog`).
- O módulo chama `hubDetailProvider.open`, guarda qual item está aberto, desenha um
  `HubDetailRegion` e o liga em `_region` (`hub_view.dart`); a linha fica
  selecionada. Hoje: `EchoReader`, `FocusReader`, e `LicensesReader` pelo
  `appDetailProvider`, porque a tela do aplicativo não é módulo.

## Novidades e apresentação

- **Mudança que quem usa vê ganha destaque em `ReleaseHighlight.all`, na mesma PR**,
  do mais novo para o mais antigo. Correção e ajuste interno, não.
- O `id` é fixo e nunca reaproveitado: é ele, e não a versão, que diz quem já viu.
- Imagem (`assets/highlights/`, no dobro do tamanho, com dado de exemplo) só para
  recurso novo ou mudança grande.
- Instalação nova não vê as de hoje, e novidade nunca abre o Hub sozinha.
- Boas-vindas: uma vez por instalação. Abertura animada: uma vez por build.

## Nome de quem usa

- Vazio é o normal. Como ele vai ao modelo: [track-e-modelo-local](track-e-modelo-local.md).
- A pergunta aparece uma vez por instalação, no fim da abertura animada; quem pediu
  um módulo ao abrir o Hub fica nele.
