import ApplicationServices
import Cocoa
import FlutterMacOS

/// O Não Perturbe do Focus, ligado pela Central de Controle.
///
/// O macOS não tem API pública para ligar um Foco, e o serviço que os liga
/// recusa quem não tem um entitlement da Apple. O que sobra sem pedir nada além
/// da Acessibilidade é o que a pessoa faria com o mouse: abrir a Central de
/// Controle, abrir os Focos e acionar o Não Perturbe. Ela aparece por um
/// instante na tela, e não há como evitar isso — os controles só existem
/// enquanto ela está aberta.
///
/// Os controles são achados pelo **identificador**, que não muda com o idioma.
/// Não são API, e o macOS 27 já os mudou uma vez: o ícone da Central de Controle
/// passou para o `MenuBarAgent`, e a linha do Não Perturbe perdeu o dela — ali
/// só resta o nome, conferido contra as traduções do próprio sistema
/// ([doNotDisturbNames]). Uma versão que os mude de novo faz [turnOn] responder
/// `unavailable:<passo>`: o Focus segue sem silenciar, o painel avisa e o
/// registro diz onde parou.
///
/// **Só desfaz o que fez.** A marca de que foi o Evergreen que ligou mora no
/// `UserDefaults`, e não na memória: ela precisa sobreviver a uma queda, e quem
/// desliga pode ser o outro engine (o Hub, ao desinstalar). Sem ela, [turnOff]
/// não encosta em nada.
///
/// Fora da fila principal: cada pergunta à Central de Controle é uma conversa
/// entre processos, e a espera por ela congelaria os dois engines. A fila é uma
/// só, para ligar e desligar nunca disputarem a mesma janela.
enum DoNotDisturbChannel {
  private static let channelName = "do_not_disturb"
  private static let ownedKey = "focus.do_not_disturb_owned"
  private static let queue = DispatchQueue(
    label: "com.alencardev.evergreen.do-not-disturb", qos: .userInitiated)

  /// Quem mostra o ícone da Central de Controle: o primeiro, desde o macOS 27.
  private static let menuBarHosts = ["com.apple.MenuBarAgent", controlCenter]
  private static let controlCenter = "com.apple.controlcenter"

  private static let controlCenterItem = "com.apple.menuextra.controlcenter"
  /// Com sufixo no macOS 27 (`-compact-2`), conforme o tamanho do controle.
  private static let focusModulePrefix = "controlcenter-focus-modes"
  private static let doNotDisturbMode = "focus-mode-activity-com.apple.donotdisturb.mode.default"

  /// Quanto se espera cada passo da Central de Controle.
  private static let stepTimeout: TimeInterval = 2

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)

    channel.setMethodCallHandler { call, result in
      let work: () -> String
      switch call.method {
      case "turnOn": work = turnOn
      case "turnOff": work = turnOff
      case "clickedAway":
        result(clickedAway)
        return
      default:
        result(FlutterMethodNotImplemented)
        return
      }

      watchLeaving()
      queue.async {
        let answer = work()
        DispatchQueue.main.async {
          stopWatchingLeaving()
          result(answer)
        }
      }
    }
  }

  /// A pessoa foi para outro app durante a última operação, com um clique ou pelo
  /// teclado (`⌘Tab`). Só na principal.
  ///
  /// É o que separa os dois jeitos de o painel perder o teclado: a Central de
  /// Controle o tomou, e ele volta; ou a pessoa foi trabalhar, e devolvê-lo ao
  /// painel a interromperia no meio da digitação.
  private static var clickedAway = false
  private static var clickMonitor: Any?
  private static var activationObserver: NSObjectProtocol?
  private static var operations = 0

  private static func watchLeaving() {
    operations += 1
    guard operations == 1 else { return }
    clickedAway = false
    // O monitor global só vê cliques em **outros** apps, não pede permissão, e
    // acionar um controle pela Acessibilidade não é um clique.
    clickMonitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    ) { _ in clickedAway = true }

    // Trocar de app pelo teclado não é clique. O app que estava na frente
    // voltando, quando a Central de Controle fecha, não conta. Com ela ou o Hub
    // na frente no começo, ele ainda não é conhecido: é o primeiro a voltar.
    var front = NSWorkspace.shared.frontmostApplication.flatMap {
      isOurDoing($0) ? nil : $0.processIdentifier
    }
    activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { notification in
      guard
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
          as? NSRunningApplication,
        !isOurDoing(app)
      else { return }

      if front == nil { front = app.processIdentifier }
      if app.processIdentifier != front { clickedAway = true }
    }
  }

  /// A Central de Controle, que nós abrimos, ou o próprio Evergreen.
  private static func isOurDoing(_ app: NSRunningApplication) -> Bool {
    app == NSRunningApplication.current || menuBarHosts.contains(app.bundleIdentifier ?? "")
  }

  /// Um painel foi aberto com o teclado: quem tinha saído voltou.
  static func panelOpened() {
    clickedAway = false
  }

  private static func stopWatchingLeaving() {
    operations -= 1
    guard operations == 0 else { return }
    if let monitor = clickMonitor { NSEvent.removeMonitor(monitor) }
    if let observer = activationObserver {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
    }
    clickMonitor = nil
    activationObserver = nil
  }

  private static var isOwned: Bool {
    get { UserDefaults.standard.bool(forKey: ownedKey) }
    set {
      if newValue {
        UserDefaults.standard.set(true, forKey: ownedKey)
      } else {
        UserDefaults.standard.removeObject(forKey: ownedKey)
      }
    }
  }

  /// `on` (foi o Evergreen que ligou), `already` (havia um Foco ligado, e nada
  /// mudou), ou por que não deu: `accessibility`, `locked`, `unavailable:<passo>`.
  private static func turnOn() -> String {
    if let refusal = refusal() { return refusal }

    return withControlCenter { center, module in
      if isActive(module) {
        // Com a marca de pé, é o nosso, de uma vez em que o desligar falhou.
        return isOwned ? "on" : "already"
      }

      guard openDetails(of: module) else { return "unavailable:details" }
      guard let mode = waitFor({ doNotDisturbRow(in: center) }) else {
        return "unavailable:mode"
      }

      // A marca antes do gesto: uma queda entre os dois deixaria o Mac em
      // silêncio sem ninguém para desligar.
      isOwned = true
      press(mode)
      _ = waitFor { isSilenced(in: center) == true ? true : nil }

      // Só o estado lido desmente. Sem conseguir ler, a marca fica: o [turnOff]
      // confere antes de mexer, e um silêncio sem dono não teria quem o tirasse.
      if isSilenced(in: center) == false {
        isOwned = false
        return "unavailable:confirm"
      }
      return "on"
    }
  }

  /// `off` quando não sobrou nada nosso ligado, ou por que não deu — e aí a
  /// marca fica, para a próxima tentativa.
  private static func turnOff() -> String {
    guard isOwned else { return "off" }
    if let refusal = refusal() { return refusal }

    return withControlCenter { center, module in
      // Desligado à mão no meio do foco: não há o que desfazer.
      if isActive(module) {
        guard openDetails(of: module) else { return "unavailable:details" }
        guard let mode = waitFor({ doNotDisturbRow(in: center) }) else {
          return "unavailable:mode"
        }
        // Inativo aqui é outro Foco no lugar do nosso, e esse é da pessoa.
        if isActive(mode) {
          press(mode)
          guard waitFor({ isSilenced(in: center) == false ? true : nil }) != nil else {
            return "unavailable:confirm"
          }
        }
      }
      isOwned = false
      return "off"
    }
  }

  /// O que impede de tentar, sem abrir nada na tela.
  private static func refusal() -> String? {
    guard AXIsProcessTrusted() else { return "accessibility" }

    // Com a tela bloqueada a Central de Controle não abre.
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    if session?["CGSSessionScreenIsLocked"] as? Bool == true { return "locked" }

    return nil
  }

  /// Abre a Central de Controle, entrega-a a [body] com o módulo de Foco e a
  /// fecha.
  private static func withControlCenter(
    _ body: (_ center: AXUIElement, _ module: AXUIElement) -> String
  ) -> String {
    guard let center = application(controlCenter) else { return "unavailable:process" }
    guard
      let item = menuBarHosts.lazy.compactMap({ application($0) }).compactMap({
        findMenuBarItem(in: $0)
      }).first
    else { return "unavailable:icon" }

    // O clique no ícone abre **ou** fecha: já aberta, é preciso fechar antes.
    // Reconhecida pelo conteúdo, e não por haver janela: o painel de Wi-Fi ou de
    // Som é do mesmo processo, e nesse caso um clique só já a põe no lugar dele.
    if focusModule(in: center) != nil || doNotDisturbRow(in: center) != nil {
      press(item)
      _ = waitFor { windows(of: center).isEmpty ? true : nil }
    }

    press(item)
    defer { if !windows(of: center).isEmpty { press(item) } }

    guard let module = waitFor({ focusModule(in: center) }) else {
      // Aberta e sem o módulo: quem a edita pode ter tirado o Foco dela.
      return windows(of: center).isEmpty ? "unavailable:open" : "unavailable:module"
    }

    return body(center, module)
  }

  private static func application(_ bundleIdentifier: String) -> AXUIElement? {
    guard
      let process = NSRunningApplication.runningApplications(
        withBundleIdentifier: bundleIdentifier
      ).first
    else { return nil }

    let app = AXUIElementCreateApplication(process.processIdentifier)
    // O padrão do sistema são seis segundos por pergunta.
    AXUIElementSetMessagingTimeout(app, 1)
    return app
  }

  private static func findMenuBarItem(in app: AXUIElement) -> AXUIElement? {
    let isItem = { (element: AXUIElement) in identifier(of: element) == controlCenterItem }
    if let bar = value(of: app, "AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID(),
      let item = find(in: bar as! AXUIElement, where: isItem)
    {
      return item
    }
    return find(in: app, where: isItem)
  }

  private static func focusModule(in center: AXUIElement) -> AXUIElement? {
    findInWindows(of: center) {
      isCheckBox($0) && identifier(of: $0)?.hasPrefix(focusModulePrefix) == true
    }
  }

  private static func doNotDisturbRow(in center: AXUIElement) -> AXUIElement? {
    if let row = findInWindows(of: center, where: { identifier(of: $0) == doNotDisturbMode }) {
      return row
    }

    // Só com a lista de Focos aberta, e só entre os interruptores dela.
    guard focusModule(in: center) == nil else { return nil }
    return findInWindows(of: center) {
      guard isCheckBox($0),
        let name = value(of: $0, kAXDescriptionAttribute) as? String
      else { return false }
      return doNotDisturbNames.contains(name)
    }
  }

  /// Se o Não Perturbe está ligado, com o que estiver na tela: depois do clique
  /// a lista pode continuar aberta ou dar lugar aos controles de novo.
  private static func isSilenced(in center: AXUIElement) -> Bool? {
    (doNotDisturbRow(in: center) ?? focusModule(in: center)).map(isActive)
  }

  /// "Não Perturbe" em todos os idiomas do macOS, da tradução dele.
  ///
  /// Em todos, e não só no do Mac: a Central de Controle pode estar noutro
  /// idioma que o do Evergreen. Vazio se o arquivo mudar de lugar — e aí a linha
  /// não é achada, em vez de se acionar um Foco que não é o certo.
  private static let doNotDisturbNames: Set<String> = {
    let path =
      "/System/Library/PrivateFrameworks/DoNotDisturb.framework"
      + "/Versions/A/Resources/Localizable.loctable"
    guard let languages = NSDictionary(contentsOfFile: path) as? [String: Any] else { return [] }
    return Set(
      languages.values.compactMap { ($0 as? [String: Any])?["MODE_NAME_DEFAULT"] as? String })
  }()

  /// Abre a lista dentro do módulo de Foco.
  ///
  /// É uma ação própria do módulo, e não o clique — o clique liga o último Foco
  /// usado. O nome dela vem com o texto no idioma do Mac, então ela é
  /// reconhecida por ser a que não é do sistema: as do sistema começam com `AX`.
  private static func openDetails(of module: AXUIElement) -> Bool {
    var names: CFArray?
    guard AXUIElementCopyActionNames(module, &names) == .success,
      let action = (names as? [String])?.first(where: { !$0.hasPrefix("AX") })
    else { return false }

    return AXUIElementPerformAction(module, action as CFString) == .success
  }

  /// Sem devolver a resposta: ela pode ser um erro de demora com o clique já
  /// feito. Quem diz se ele valeu é o que aparece na tela depois.
  private static func press(_ element: AXUIElement) {
    AXUIElementPerformAction(element, kAXPressAction as CFString)
  }

  private static func isActive(_ element: AXUIElement) -> Bool {
    (value(of: element, kAXValueAttribute) as? NSNumber)?.boolValue ?? false
  }

  private static func isCheckBox(_ element: AXUIElement) -> Bool {
    value(of: element, kAXRoleAttribute) as? String == kAXCheckBoxRole
  }

  private static func identifier(of element: AXUIElement) -> String? {
    value(of: element, kAXIdentifierAttribute) as? String
  }

  private static func windows(of app: AXUIElement) -> [AXUIElement] {
    value(of: app, kAXWindowsAttribute) as? [AXUIElement] ?? []
  }

  private static func findInWindows(
    of app: AXUIElement, where matches: (AXUIElement) -> Bool
  ) -> AXUIElement? {
    for window in windows(of: app) {
      if let found = find(in: window, where: matches) { return found }
    }
    return nil
  }

  private static func find(
    in root: AXUIElement, where matches: (AXUIElement) -> Bool
  ) -> AXUIElement? {
    var level = [root]
    // O teto é uma rede: a árvore da Central de Controle tem poucos níveis.
    for _ in 0..<12 where !level.isEmpty {
      if let found = level.first(where: matches) { return found }
      level = level.flatMap {
        value(of: $0, kAXChildrenAttribute) as? [AXUIElement] ?? []
      }
    }
    return nil
  }

  private static func value(of element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    return status == .success ? value : nil
  }

  private static func waitFor<Value>(_ read: () -> Value?) -> Value? {
    let deadline = Date().addingTimeInterval(stepTimeout)
    repeat {
      if let value = read() { return value }
      Thread.sleep(forTimeInterval: 0.05)
    } while Date() < deadline
    return nil
  }
}
