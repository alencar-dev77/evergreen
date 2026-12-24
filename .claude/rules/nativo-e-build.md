---
paths:
  - "macos/**"
  - "packages/**"
  - "pubspec.yaml"
  - "pubspec.lock"
  - "lib/core/system/{menu_bar,startup,notification}_service.dart"
---
# Nativo e build

## Pisos

- **macOS 14, por causa do FluidAudio**: o Xcode não linka pacote com piso maior que o
  do alvo. Troca-se no `project.pbxproj`, nas três configurações; abaixo de 12 o
  Flutter reescreve.
- **Só `arm64`**, em dois lugares: `enable-macos-arm64-only` no `pubspec.yaml` e
  `EXCLUDED_ARCHS` no `Release.xcconfig`. Confira com `lipo -archs`.
- **Flutter 3.50**, por causa do `tray_manager` 0.9. O do `ci.yml` acompanha o da
  máquina, senão a promoção falha no `pub get`.

## Pacotes

- **Só Swift Package Manager.** Plugin que só traga `.podspec` é vendorizado, como o
  [hotkey_manager_macos](../../packages/hotkey_manager_macos/README.md); a cópia sai
  quando o pub.dev publicar um com `Package.swift`.
- O SPM é ligado no `pubspec.yaml` (`flutter: config:`), não no `flutter config` da
  máquina. Um `Package.swift` nosso não pode ter piso maior que o do alvo.
- **O CocoaPods volta sozinho** se um `pub get` rodar sem achar o Xcode. Quem pega é o
  `no_cocoapods_test.dart`; apague `Podfile`, `Podfile.lock` e `Pods/` e restaure os
  arquivos do Xcode pelo git.
- Pacote Swift direto (FluidAudio, Sparkle): versão exata, em seis lugares do
  `project.pbxproj` (`XCRemoteSwiftPackageReference`,
  `XCSwiftPackageProductDependency`, `PBXBuildFile`, fase `Frameworks`,
  `packageProductDependencies`, `packageReferences`) e no `Package.resolved` do
  `Runner.xcworkspace`. A licença vai para `assets/licenses/`.
- Dependência que use `ThemeData`/`ColorScheme` do SDK não entra sem versão migrada
  para o `material_ui`.
- **Atrás de propósito:** `screen_retriever` 0.2 (preso pelo `window_manager`) e
  `package_info_plus` 9 (preso pelo `launch_at_startup`).

## Swift

- **Arquivo novo em `macos/Runner/` precisa de quatro entradas no `project.pbxproj`**:
  `PBXBuildFile`, `PBXFileReference`, o grupo `Runner` e a fase `Sources`.
- Plugin nativo novo pode precisar entrar no callback de sub-janela do
  `MainFlutterWindow.swift`.
- O runtime endurecido **nega sem erro** o que não está no `Release.entitlements`.
- Iniciar com o macOS é `SMAppService`, por canal próprio.
- Notificação é nativa e local (`NotificationChannel`), só na janela 0; um pacote seria
  mais um plugin para acompanhar.

## Barra de menus (`tray_manager`)

- **Pela API nativa, nunca pelo `legacy.dart`.**
- **O `Menu` é um objeto só, entregue uma vez.** Trocá-lo com o menu aberto prende o
  ícone a um menu morto: rótulo novo renomeia o item, lista nova repovoa o mesmo menu.
- O `TrayIcon` fica num campo, senão o coletor de lixo tira o ícone da barra.
- O clique esquerdo abre o menu porque o ícone tem um listener. Ele abre no soltar do
  botão, e um clique logo depois de fechar pode virar duplo: é do pacote.
- O conteúdo mora em `MenuBarContent`, puro e testado.
