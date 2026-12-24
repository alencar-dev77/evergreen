import ApplicationServices
import Cocoa
import CoreGraphics
import CryptoKit
import FlutterMacOS
import ImageIO
import IOKit.pwr_mgt
import QuartzCore
import ServiceManagement
import UniformTypeIdentifiers
import UserNotifications
import desktop_multi_window
import window_manager

/// Janela 0 do Evergreen: hospeda os painéis flutuantes (Pin, Focus, Leaf,
/// Awake e Echo).
///
/// Nasce transparente e sem chrome porque tudo que ela mostra é o painel
/// flutuante desenhado pelo Flutter. Posição e visibilidade continuam vindo do
/// lado Dart, em `OverlayWindow`.
///
/// É um `NSPanel`, e não uma `NSWindow`, por causa de um único bit do
/// `styleMask`: `.nonactivatingPanel`, que só existe em painel. Sem ele, o
/// painel que recebe o teclado **desativa** o aplicativo que estava na frente —
/// e abrir o Focus no meio de uma sessão de 25 minutos fazia piscar justamente
/// o app em que a pessoa estava tentando focar.
///
/// O bit sozinho não basta: ele governa o que acontece quando alguém *clica* no
/// painel, e o `show()` do `window_manager` ativa o aplicativo por conta
/// própria. Por isso quem exibe a janela é o `OverlayWindowChannel`, não o
/// pacote. Os dois lados são necessários; um sem o outro não muda nada.
///
/// O `MainMenu.xib` continua com um elemento `<window>`: o documento está no
/// formato do Xcode 8 e o `ibtool` recusa `<panel>` nele ("Unknown element
/// name"). Não faz diferença — quem o nib instancia é o `customClass`, esta
/// classe, e o `styleMask` de painel é aplicado em `makeNonActivating`.
class MainFlutterWindow: NSPanel {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // A superfície do Flutter é opaca por padrão. Sem zerá-la, a janela pinta
    // um retângulo preto atrás do painel — a transparência da NSWindow sozinha
    // não basta.
    flutterViewController.backgroundColor = .clear

    // O mouse em cima do painel é visto mesmo com a janela fora de foco. O
    // padrão do Flutter só acompanha o mouse na key window — e a janela 0 é
    // um painel que não ativa o app, muitas vezes na tela sem ser key (a
    // pilha do Nest saindo do notch). Sem isto, o painel não acendia nada
    // debaixo do cursor e parecia não ter reconhecido que o mouse chegou
    // (#173).
    flutterViewController.mouseTrackingMode = .always

    Self.registerChannels(for: flutterViewController, isOverlay: true)

    // Cada janela criada pelo desktop_multi_window roda um engine próprio, que
    // nasce sem plugin nenhum. Sem este callback o Hub não teria acesso a
    // SharedPreferences, ao banco ou a qualquer canal nativo.
    FlutterMultiWindowPlugin.setOnWindowCreatedCallback { controller in
      Self.registerChannels(for: controller, isOverlay: false)
      Self.applyHubGeometry(to: controller.view.window)
    }

    super.awakeFromNib()

    // Depois do super: o carregamento do nib redefine o fundo da janela.
    self.isOpaque = false
    self.backgroundColor = .clear
    self.hasShadow = false

    Self.makeNonActivating(self)
    OverlayWindowChannel.adopt(self)
    // Registra a janela para receber arquivos e põe o delegate de arraste do
    // Nest na frente do delegate do `window_manager`. Ver `NestDrop`.
    NestChannel.adopt(self)
  }

  /// Deixa a janela ir para onde a pessoa arrastar — inclusive para cima.
  ///
  /// O padrão do AppKit é **prender** o quadro da janela dentro da área útil da
  /// tela, para que a barra de título de uma janela comum nunca vá parar
  /// debaixo da barra de menus, fora do alcance do mouse. Aqui isso não protege
  /// nada e cobrava caro: a janela 0 tem 920x800 e é **transparente**, com o
  /// painel desenhado no meio dela. Com o topo do quadro preso abaixo da barra
  /// de menus, o painel — que está a 400 px desse topo — nunca alcançava a
  /// metade de cima da tela: arrastá-lo para cima o fazia escorregar de volta
  /// para o meio, que foi exatamente o sintoma relatado no Nest.
  ///
  /// Não há barra de título para proteger, e quem move a janela é o
  /// `startDragging` do próprio painel: devolver o quadro como veio é o que faz
  /// o painel parar onde o mouse soltou.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }

  /// Faz da janela 0 um painel que não tira ninguém da frente.
  ///
  /// - `.nonactivatingPanel`: recebe teclado sem ativar o Evergreen.
  /// - `becomesKeyOnlyIfNeeded = false`: o painel precisa virar key assim que
  ///   aparece, senão a primeira tecla digitada (a busca do Pin, o Esc) se
  ///   perde — o padrão do `NSPanel` é o contrário, esperar um campo de texto
  ///   ser clicado.
  /// - `hidesOnDeactivate = false`: o padrão do painel é sumir quando o app sai
  ///   da frente, e aqui o app **está sempre** fora da frente. Quem esconde a
  ///   janela é o `OverlayWindow`, mais ninguém.
  /// - `level = .statusBar`: acima de app em tela cheia, que é o cenário de
  ///   quem está numa sessão de foco ou numa reunião com o Awake ligado.
  ///   `setAlwaysOnTop` do `window_manager` só alcança `.floating`, por isso o
  ///   nível saiu do lado Dart e passou a morar aqui.
  /// - `collectionBehavior`: aparecer em qualquer Space sem arrastar o Space
  ///   de volta junto.
  private static func makeNonActivating(_ panel: NSPanel) {
    panel.styleMask.insert(.nonactivatingPanel)
    panel.isFloatingPanel = true
    panel.becomesKeyOnlyIfNeeded = false
    panel.hidesOnDeactivate = false
    panel.level = .statusBar
    panel.collectionBehavior.insert([.canJoinAllSpaces, .fullScreenAuxiliary])
  }

  private static func registerChannels(
    for controller: FlutterViewController,
    isOverlay: Bool
  ) {
    RegisterGeneratedPlugins(registry: controller)
    LaunchAtLoginChannel.register(with: controller.engine.binaryMessenger)
    PreviousAppFocusChannel.register(with: controller.engine.binaryMessenger)
    HubWindowChannel.register(with: controller.engine.binaryMessenger, isOverlay: isOverlay)
    OverlayWindowChannel.register(with: controller.engine.binaryMessenger)
    PasteboardWatcherChannel.register(with: controller.engine.binaryMessenger)
    SleepAssertionChannel.register(with: controller.engine.binaryMessenger)
    EchoChannel.register(with: controller.engine.binaryMessenger)
    EchoPlayerChannel.register(with: controller.engine.binaryMessenger)
    // O `isOverlay` decide quem **recebe** os avisos de arraste: os dois
    // engines podem chamar o canal, mas quem guarda a prateleira é a janela 0.
    NestChannel.register(with: controller.engine.binaryMessenger, isOverlay: isOverlay)
    // Os dois engines falam com a ilha — o Hub liga e desliga os módulos nela,
    // a janela 0 manda o que está rodando —, mas só a janela 0 atende os
    // botões dela.
    NotchIslandChannel.register(with: controller.engine.binaryMessenger, isOverlay: isOverlay)
    // Quem liga é a janela 0, onde corre o cronômetro do Focus; o Hub também
    // precisa desligar, antes de desinstalar.
    DoNotDisturbChannel.register(with: controller.engine.binaryMessenger)
    // Quem chama é o Hub, onde mora a confirmação; o processo inteiro termina
    // dentro do método, então não importa de qual engine o pedido vem.
    UninstallChannel.register(with: controller.engine.binaryMessenger)
    // Os dois engines perguntam; o atualizador é um só, do processo — ver
    // `UpdaterChannel`.
    UpdaterChannel.register(with: controller.engine.binaryMessenger, isOverlay: isOverlay)
    // Só a janela 0: o centro de notificações tem um delegate por processo, e
    // quem atende o clique são os serviços que vivem nela.
    if isOverlay {
      NotificationChannel.register(with: controller.engine.binaryMessenger)
      // O bloqueio de teclado do Awake é do processo, e quem decide quando ele
      // acaba (o prazo, o painel, o menu) mora na janela 0.
      KeyboardLockChannel.register(with: controller.engine.binaryMessenger)
      // E é com ela que o atualizador nasce: a consulta agendada roda mesmo
      // que o Hub nunca seja aberto.
      UpdaterChannel.start()
    }
  }

  /// Dá ao Hub um tamanho de janela de preferências.
  ///
  /// O `desktop_multi_window` cria toda sub-janela com 800x600 fixos, sem
  /// tamanho mínimo e ancorada no canto — a `WindowConfiguration` do pacote só
  /// aceita `arguments` e `hiddenAtLaunch`, e o `WindowController` do Dart só
  /// expõe `show`/`hide`. Não há caminho em Flutter puro: `window_manager` age
  /// sobre a janela principal, que aqui é o overlay do Pin. Ver
  /// `docs/ideias/sugestoes-futuras-migracao-nativa.md`.
  ///
  /// Vale para qualquer sub-janela porque hoje só existe uma (o Hub). Quando
  /// aparecer uma segunda, a geometria precisará vir do lado Dart, por canal.
  private static func applyHubGeometry(to window: NSWindow?) {
    guard let window = window else { return }

    // **A janela do Hub não é redimensionável.** O conteúdo dela é uma grade de
    // duas colunas de cartões, e cada largura intermediária entre uma e duas
    // colunas é um arranjo que ninguém desenhou — a pessoa arrastava a borda e
    // encontrava a tela num estado que não foi decidido. Com a medida fixa, o
    // que se vê é sempre o que foi desenhado.
    //
    // Isto **não** impede a janela de crescer para a região de leitura: tirar
    // `.resizable` tira o arraste da borda e o botão de zoom, e não o
    // `setFrame` do lado nativo.
    window.styleMask.remove(.resizable)
    window.setContentSize(HubWindowChannel.contentSize)
    HubWindowChannel.adopt(window)
    WindowSelection.track(window)
  }

  /// O primeiro clique no painel já vale — inclusive o que começa a arrastar
  /// um arquivo para fora da pilha do Nest.
  ///
  /// Num painel que não é a key window, o AppKit usa o clique para torná-lo
  /// key e o **engole**, porque a view do Flutter não aceita o "primeiro
  /// mouse". A pilha que sai do notch nasce sem o teclado (de propósito: ela
  /// aparece no meio do arraste de quem está em outro app), e então o arraste
  /// para fora só funcionava no segundo clique (#173). Tornar a janela key
  /// antes de o evento seguir é o que faz o mesmo clique chegar ao Flutter.
  ///
  /// Com o mouse em cima, o painel já costuma estar selecionado
  /// (`OverlayWindowChannel.takeKeyboardOnHover`); isto é a rede para o
  /// clique que chega antes do aviso do mouse — um painel que nasce debaixo
  /// do cursor parado, por exemplo.
  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown {
      WindowSelection.select(self, activatingApp: false)
    }
    super.sendEvent(event)
  }

  /// Impede o flash da janela no lançamento: o overlay só aparece quando o
  /// usuário pede por ele.
  override public func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
    super.order(place, relativeTo: otherWin)
    hiddenWindowAtLaunch()
  }
}

/// Selecionar uma janela do Evergreen — um lugar só para quem seleciona.
///
/// - **O atalho** que abre um painel (`OverlayWindowChannel.show`) entrega o
///   teclado com [giveKeyboard].
/// - **O mouse em cima de um painel** (#173): o Dart pede pelo `MouseRegion`
///   da `EgOverlayShell` — só ele sabe onde o painel termina e começa o vazio
///   transparente da janela 0, e quais painéis não podem ser selecionados
///   assim —, e o canal chama [select] sem ativar o aplicativo.
/// - **O primeiro clique** num painel que não é key (`MainFlutterWindow.sendEvent`).
/// - **O mouse em cima do Hub**, pela área de rastreio de [track], que ativa o
///   aplicativo: o Hub é uma janela comum, e só vira a selecionada com o
///   Evergreen na frente. Não com um painel da janela 0 à vista: ativar o Hub
///   tiraria o foco do painel, que fecha ao perdê-lo.
///
/// Só a entrada do mouse conta, e nunca durante um arraste (a área de rastreio
/// não tem `.enabledDuringMouseDrag`).
enum WindowSelection {
  /// Torna [window] a selecionada, se ela está na tela e ainda não é — sem
  /// mexer no first responder, que pode ser o campo de texto em edição.
  /// Devolve se ela é a selecionada agora.
  @discardableResult
  static func select(_ window: NSWindow, activatingApp: Bool) -> Bool {
    guard window.isVisible, window.isOnActiveSpace, window.canBecomeKey else { return false }

    if activatingApp {
      guard !(NSApp.isActive && window.isKeyWindow) else { return true }
      NSApp.activate()
      window.makeKeyAndOrderFront(nil)
    } else if !window.isKeyWindow {
      window.makeKey()
    }
    return window.isKeyWindow
  }

  /// Torna [window] key com a view do Flutter como first responder.
  ///
  /// Ser key não basta: quem recebe a tecla é o first responder da janela, e
  /// ele não sobrevive garantidamente a um `orderOut` — que é como o painel se
  /// esconde, dezenas de vezes por dia. Com a janela key e o responder
  /// perdido, a tecla sobe a cadeia sem ninguém para tratá-la e o macOS
  /// responde com o bipe de "não posso": o painel fica na tela, visivelmente
  /// aberto, e mudo.
  ///
  /// Só quando já não é ela: `makeFirstResponder` desfaz a seleção de texto do
  /// campo que estiver em foco, e reexibir o painel não pode mexer no que a
  /// pessoa deixou escrito.
  static func giveKeyboard(to window: NSWindow) {
    select(window, activatingApp: false)

    if let view = window.contentViewController?.view, window.firstResponder !== view {
      window.makeFirstResponder(view)
    }
  }

  /// Seleciona [window] sempre que o mouse entra nela, ativando o aplicativo.
  static func track(_ window: NSWindow) {
    guard let view = window.contentView else { return }

    trackers.removeAll { $0.window == nil }
    let tracker = Tracker(window: window)
    trackers.append(tracker)

    view.addTrackingArea(NSTrackingArea(
      rect: .zero,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: tracker,
      userInfo: nil))
  }

  /// Retidos aqui: a área de rastreio não retém quem a escuta.
  private static var trackers: [Tracker] = []

  private final class Tracker: NSResponder {
    weak var window: NSWindow?

    init(window: NSWindow) {
      self.window = window
      super.init()
    }

    required init?(coder: NSCoder) { nil }

    override func mouseEntered(with event: NSEvent) {
      guard let window = window, !OverlayWindowChannel.isShowingPanel else { return }
      WindowSelection.select(window, activatingApp: true)
    }
  }
}

/// Exibe a janela 0 sem ativar o Evergreen.
///
/// Não tem equivalente em Flutter puro, e nem sequer é resolvido pelo
/// `styleMask` do painel: o `show()` do `window_manager` chama
/// `NSApp.activate(ignoringOtherApps: true)` de forma incondicional, e é essa
/// chamada — não o estilo da janela — que tira o app anterior da frente. Um
/// `NSPanel` não-ativante só decide o que acontece quando alguém clica no
/// painel; uma ativação pedida no braço acontece do mesmo jeito.
///
/// O que sobra aqui é o mínimo: pôr a janela na tela e entregar o teclado a
/// ela. É o que faz o painel se comportar como uma camada sobre o sistema, em
/// vez de um app que chega empurrando.
enum OverlayWindowChannel {
  private static let channelName = "overlay_window"

  /// Fraca por simetria com o `HubWindowChannel`: quem retém a janela 0 é o
  /// `NSApp`, e ela nunca é destruída — só escondida.
  private static weak var panel: NSPanel?

  /// Há um painel da janela 0 na tela — ver `WindowSelection`.
  static var isShowingPanel: Bool { panel?.isVisible ?? false }

  /// Guarda a janela 0. Chamada pelo `MainFlutterWindow`, que é ela mesma.
  ///
  /// Também é aqui que o realinhamento das modificadoras se pendura — ver
  /// [resyncModifiers]. Pela notificação, e não pelo `show` deste canal, porque
  /// o que importa é o painel *ganhar o teclado*, seja pelo atalho global ou
  /// por um clique nele. O delegate da janela é do `window_manager`, então a
  /// notificação é o caminho que não disputa com ele.
  static func adopt(_ window: NSPanel) {
    panel = window

    NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification,
      object: window,
      queue: .main
    ) { _ in resyncModifiers() }
  }

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)

    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "show":
        let arguments = call.arguments as? [String: Any]
        show(takeKeyboard: arguments?["keyboard"] as? Bool ?? true, result: result)

      case "positionAtNotch":
        result(positionAtNotch())

      case "takeKeyboardOnHover":
        result(takeKeyboardOnHover())

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Põe o painel na frente e entrega o teclado a ele, sem ativar o aplicativo.
  ///
  /// `orderFrontRegardless`, e não `orderFront`: com o Evergreen inativo — que
  /// aqui é o caso normal, e não a exceção — o `orderFront` fica na fila
  /// esperando uma ativação que não vem, e o atalho pareceria não fazer nada.
  ///
  /// `makeKey` sem `orderFront` junto: o `makeKeyAndOrderFront` reordena de
  /// novo, com a regra que acabamos de contornar.
  ///
  /// Sem [takeKeyboard], só põe na frente: é a pilha do Nest que sai do notch
  /// pelo mouse ou pelo arraste — nascer debaixo do cursor não pode roubar as
  /// teclas de quem está digitando em outro app. O mouse se **movendo** sobre
  /// ela, ou um clique, a seleciona — ver `WindowSelection`.
  private static func show(takeKeyboard: Bool, result: @escaping FlutterResult) {
    guard let panel = panel else {
      result(
        FlutterError(
          code: "no_overlay_window",
          message: "A janela do overlay ainda não existe.",
          details: nil))
      return
    }

    panel.setIsVisible(true)
    panel.orderFrontRegardless()

    guard takeKeyboard else {
      result(nil)
      return
    }

    DoNotDisturbChannel.panelOpened()
    WindowSelection.giveKeyboard(to: panel)

    result(nil)
  }

  /// O mouse chegou ao painel: a janela passa a ser a selecionada, sem
  /// clique (#173).
  ///
  /// Quem pede é o Dart, pelo `MouseRegion` do painel na `EgOverlayShell` — e
  /// não uma área de rastreio daqui, porque a janela 0 é bem maior que o
  /// painel, e o vazio transparente em volta dele não é o Evergreen: passar
  /// por ali não pode selecionar nada.
  ///
  /// Só seleciona a janela que está na tela e ainda não é key. Não a põe na
  /// frente (ela já está, no nível da barra de status) e não ativa o
  /// aplicativo: o painel continua não-ativante, e quem estava na frente
  /// continua na frente. O teclado, esse sim, passa para o painel — é o que
  /// "selecionado" quer dizer.
  ///
  /// Devolve se selecionou, para o Dart saber se o foco que vai chegar é dele.
  private static func takeKeyboardOnHover() -> Bool {
    guard let panel = panel else { return false }
    return WindowSelection.select(panel, activatingApp: false)
  }

  /// Põe a janela 0 com o topo encostado no topo da tela, centrada no
  /// recorte — o lugar de onde a prateleira sai quando o arquivo é levado até
  /// o notch.
  ///
  /// Do lado nativo, e não pelo `setPosition` do `window_manager`, porque a
  /// conta é toda em cima do recorte, e o recorte só existe aqui: levar a
  /// geometria até o Dart para ela voltar convertida de origem embaixo para
  /// origem em cima seria o caminho de um sinal trocado no monitor da direita.
  ///
  /// Devolve o tamanho do recorte, que o Dart usa para pôr o painel logo
  /// abaixo dele — ou `nil` quando não há recorte, e aí quem chamou cai no
  /// lugar de sempre.
  private static func positionAtNotch() -> [String: Double]? {
    guard let panel = panel, let notch = NotchGeometry.current() else { return nil }

    let screen = notch.screen.frame
    let size = panel.frame.size
    let x = min(max(notch.rect.midX - size.width / 2, screen.minX), screen.maxX - size.width)

    panel.setFrameOrigin(NSPoint(x: x, y: screen.maxY - size.height))

    return [
      "width": Double(notch.rect.width),
      "height": Double(notch.rect.height),
    ]
  }

  /// Código de tecla propositalmente fora do mapa do Flutter — ver
  /// [resyncModifiers].
  ///
  /// O evento sintético precisa de um `keyCode`, e ele não pode ser o de uma
  /// tecla de verdade: o engine olha se aquela tecla está no registro de
  /// pressionadas e, se estiver, emite um "soltou" por conta dela. Com `⌘` ou
  /// com uma letra que a pessoa esteja segurando, o realinhamento arrancaria a
  /// tecla da mão dela. Um código que não existe nunca está no registro, então
  /// a única coisa que o evento provoca é o acerto de contas.
  private static let resyncKeyCode: UInt16 = 0xFF

  /// Realinha o registro de modificadoras do Flutter com o teclado físico.
  ///
  /// Sem isto, `⌘2`, `⌥1`, `⌘P` e companhia falham calados no painel aberto
  /// pelo atalho global, e o macOS responde com o bipe de comando inexistente.
  ///
  /// O motivo: `SingleActivator` não olha as modificadoras do evento que
  /// chegou — ele compara com `HardwareKeyboard.logicalKeysPressed`, o estado
  /// que o Flutter foi acumulando tecla a tecla. E a janela 0 só presencia as
  /// modificadoras que sobem e descem **enquanto ela é a key window**. O
  /// `⌘⇧C` acontece antes disso: o Carbon come o atalho com outro app na
  /// frente, e o painel nasce depois, com as teclas já afundadas e sem
  /// registro nenhum delas. O `⌘` do `⌘2` seguinte é, para o Flutter, um `2`
  /// sozinho — e nenhum atalho casa. O Esc continua funcionando porque ele é o
  /// único que não exige modificadora alguma, e foi esse contraste que
  /// entregou o diagnóstico.
  ///
  /// Até a v0.4 isso não acontecia: o `show()` do `window_manager` chamava
  /// `NSApp.activate(ignoringOtherApps: true)`, e ativar o aplicativo é o que
  /// faz o AppKit entregar o ciclo inteiro das teclas a ele. O painel
  /// não-ativante trouxe de volta o app que não pisca — e junto o teclado que
  /// a janela 0 só enxerga pela metade.
  ///
  /// A correção é um `flagsChanged` sintético com o estado real das
  /// modificadoras. Ele atravessa `FlutterViewController.flagsChanged:` e cai
  /// no `synchronizeModifiers` do engine, que é a rotina que o próprio Flutter
  /// usa para reconciliar esse registro (ela roda em todo evento de mouse, e é
  /// por isso que clicar no painel também conserta). Consertar do lado Dart não
  /// é possível: `HardwareKeyboard.syncKeyboardState` só *acrescenta* teclas, e
  /// `clearState` é de teste e leva os handlers do teclado junto.
  private static func resyncModifiers() {
    guard let panel = panel else { return }

    guard
      let event = NSEvent.keyEvent(
        with: .flagsChanged,
        location: .zero,
        modifierFlags: currentModifierFlags(),
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: panel.windowNumber,
        context: nil,
        characters: "",
        charactersIgnoringModifiers: "",
        isARepeat: false,
        keyCode: resyncKeyCode)
    else { return }

    // Postado, e não entregue no braço: aqui ainda estamos dentro da virada de
    // key status, e o primeiro respondedor pode não ser o do Flutter ainda.
    NSApp.postEvent(event, atStart: false)
  }

  /// O que está pressionado agora, de verdade.
  ///
  /// As duas fontes somadas porque contam metades diferentes da mesma história:
  /// `NSEvent.modifierFlags` traz os bits genéricos (⌘, ⇧, ⌥) e o
  /// `CGEventSource` traz os de esquerda e direita — que são justamente os que
  /// o engine compara para decidir *qual* tecla sintetizar.
  private static func currentModifierFlags() -> NSEvent.ModifierFlags {
    let sided = CGEventSource.flagsState(.combinedSessionState).rawValue

    return NSEvent.ModifierFlags(
      rawValue: NSEvent.modifierFlags.rawValue | UInt(sided))
  }
}

/// Põe a janela do Hub na tela onde o usuário está.
///
/// `NSWindow.center()` — o que estava aqui antes — centraliza na tela em que a
/// janela *já* está, e uma sub-janela do `desktop_multi_window` nasce na origem
/// do sistema de coordenadas. Com dois monitores, isso significava o Hub abrir
/// no monitor de cima enquanto a pessoa trabalhava no de baixo: como o
/// `window_show` do pacote chama `NSApp.activate(ignoringOtherApps: true)`, o
/// foco do teclado ia para uma janela fora do campo de visão e o aplicativo
/// parecia travado.
///
/// A regra é a mesma que o painel flutuante já segue (`OverlayWindow`): quem
/// manda é a tela onde está o cursor. Só reposiciona quando a janela está
/// escondida — arrastar o Hub para um monitor e vê-lo pular de volta no próximo
/// atalho seria pior que o problema original.
///
/// Não tem equivalente em Flutter puro: `window_manager` age sobre a janela
/// principal (o overlay), e o `WindowController` do pacote só expõe
/// `show`/`hide`.
enum HubWindowChannel {
  private static let channelName = "hub_window"

  /// Fraca de propósito: quem retém a janela é o `desktop_multi_window`, e o
  /// Hub é destruído ao ser fechado.
  private static weak var window: NSWindow?

  /// O canal do engine do Hub — é a ele, e não à janela 0, que se avisa que o
  /// aplicativo saiu da frente. Trocado a cada Hub que nasce.
  private static var hubChannel: FlutterMethodChannel?

  static func register(with messenger: FlutterBinaryMessenger, isOverlay: Bool) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    if !isOverlay { hubChannel = channel }

    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "moveToActiveDisplay":
        moveToActiveDisplay()
        result(nil)

      case "setDetailWidth":
        let width = (call.arguments as? [String: Any])?["width"] as? Double ?? 0
        setDetailWidth(CGFloat(width))
        result(nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Margem para o macOS terminar uma troca de foco antes de ela contar como
  /// saída — a mesma do `EgOverlayShell`, e pelo mesmo motivo.
  private static let leaveGracePeriod: TimeInterval = 0.15

  /// Avisa o Hub quando o Evergreen sai da frente (#194).
  ///
  /// Daqui, e não do `AppLifecycleState` do Flutter: o engine do Hub só sabe
  /// que o aplicativo está ativo se vir a ativação acontecer, e um Hub que
  /// nasce com o Evergreen já na frente — a primeira abertura, ou logo depois
  /// do botão vermelho — se acharia inativo e nunca notaria a saída.
  ///
  /// O aviso é só isso, um aviso: quem decide se a janela sai é o Dart, que
  /// sabe o que está aberto nela. O que se resolve aqui é o que só o AppKit
  /// vê: janela fora da tela e seletor de pasta aberto, que é do próprio Hub.
  ///
  /// `static let` para registrar uma vez só, por mais Hubs que nasçam.
  private static let leaveObserver: NSObjectProtocol =
    NotificationCenter.default.addObserver(
      forName: NSApplication.didResignActiveNotification,
      object: nil,
      queue: .main
    ) { _ in
      DispatchQueue.main.asyncAfter(deadline: .now() + leaveGracePeriod) {
        guard !NSApp.isActive, NSApp.modalWindow == nil, window?.isVisible == true
        else { return }

        hubChannel?.invokeMethod("onAppLeft", arguments: nil)
      }
    }

  /// O `⌘Q` com o Hub selecionado: pede a ele que se esconda (#196).
  ///
  /// Só com o Hub selecionado. A tecla chega aqui também com um painel da
  /// janela 0 na mão, e ali ela não faz nada: quem fecha um painel é o Esc.
  ///
  /// Quem esconde é o Dart, que larga o foco antes — é o que guarda o campo em
  /// edição.
  static func requestClose() {
    guard window?.isKeyWindow == true else { return }

    hubChannel?.invokeMethod("onCloseRequested", arguments: nil)
  }

  /// Quanto a janela já cresceu para caber a região de leitura.
  ///
  /// Guardado aqui, e não deduzido da largura atual, porque a pessoa pode
  /// redimensionar a janela enquanto a região está aberta — o que precisa
  /// voltar ao fechar é exatamente o que foi somado ao abrir, não uma largura
  /// que o Dart imagina que a janela tem.
  private static var detailWidth: CGFloat = 0

  /// O tamanho da janela, que é fixo.
  ///
  /// Calibrado para a grade de duas colunas caber sem aperto: 232 de barra
  /// lateral mais duas colunas de cartão com o respiro entre elas.
  static let contentSize = NSSize(width: 980, height: 680)

  /// Largura da janela sem a região aberta. Com a janela fixa, é a própria
  /// largura — o nome de "mínima" ficou do tempo em que ela era arrastável.
  static let baseMinWidth: CGFloat = contentSize.width

  /// O que a abertura da região ficou devendo à janela: quanto ela não
  /// conseguiu crescer (a tela era mais estreita que a soma) e quanto precisou
  /// andar de lado para não vazar da borda.
  ///
  /// Pago de volta no fechamento. Sem isso, abrir e fechar a região deixava a
  /// janela um pouco mais estreita e um pouco mais para o lado a cada volta —
  /// era daí que vinha o "expande centralizado, mas não volta centralizado":
  /// o desenho antigo devolvia a largura pelo mesmo delta que somou, mas nunca
  /// desfazia o passo lateral que deu para caber na tela.
  private static var widthDebt: CGFloat = 0
  private static var originDebt: CGFloat = 0

  /// Para onde a janela está indo, enquanto a animação corre.
  ///
  /// `window.frame` durante uma animação devolve o quadro **do meio do
  /// caminho**. Quem abre uma reunião e aperta `esc` antes dos 220ms terminarem
  /// faria a conta de fechar em cima de uma largura que não é nem a de antes
  /// nem a de depois — e a janela terminaria num tamanho que ninguém pediu.
  /// `nil` fora da animação, quando quem manda é o quadro real (a pessoa pode
  /// ter redimensionado a janela na mão).
  private static var animatedFrame: NSRect?

  /// Abre ou fecha a região dedicada, alargando a própria janela.
  ///
  /// A alternativa seria a região dividir a largura que já existe — foi o
  /// primeiro desenho, e ficou apertada: uma transcrição espremida em 350px ao
  /// lado de uma lista é pior que não ter região nenhuma. Aqui o conteúdo que
  /// já estava na tela não encolhe; o espaço novo vem da janela.
  ///
  /// Animado porque o contrário se lê como "a janela piscou": um salto de 480px
  /// sem transição não parece a mesma janela do quadro anterior.
  ///
  /// A janela cresce **em torno do próprio centro**, metade para cada lado, e
  /// volta pelo mesmo caminho. O primeiro desenho crescia só para a direita e
  /// devolvia a largura sem desfazer o passo lateral que deu para caber na
  /// tela: a janela saía do meio ao abrir a reunião e voltava torta ao fechar,
  /// como se tivesse sido arrastada sozinha. Quem abre o Hub o vê centralizado;
  /// abrir e fechar uma reunião não é motivo para ele deixar de estar.
  private static func setDetailWidth(_ width: CGFloat) {
    guard let window = window else { return }

    let delta = width - detailWidth
    if abs(delta) < 1 { return }

    // Fechar é o momento de acertar as contas: a janela volta ao tamanho e ao
    // lugar de antes, não a um lugar parecido.
    let isClosing = width <= 0
    detailWidth = width

    let screen = window.screen ?? activeScreen()
    let visible = screen.visibleFrame
    var frame = animatedFrame ?? window.frame

    // Com a região aberta, a janela não pode ser arrastada para uma largura em
    // que ela não caiba: abaixo disso é a área de conteúdo que se espreme, e
    // linha de configuração espremida estoura o layout. Limitado à tela porque
    // um mínimo maior que o monitor deixaria a janela pendurada para fora dele.
    window.minSize.width = min(
      width > 0 ? baseMinWidth + width : baseMinWidth,
      visible.width)

    // O centro de agora é o centro depois: é ele que a janela preserva ao
    // crescer e ao voltar. Lido do quadro atual, e não guardado da abertura,
    // para que arrastar a janela com a região aberta continue valendo.
    let center = frame.midX

    var targetWidth = frame.width + delta
    if isClosing {
      targetWidth += widthDebt
      widthDebt = 0
    }

    // Nunca mais larga que a área útil: num monitor estreito, crescer 480px
    // jogaria metade da janela para fora da tela.
    frame.size.width = min(targetWidth, visible.width)
    frame.size.width = max(frame.width, window.minSize.width)
    if !isClosing { widthDebt += targetWidth - frame.width }

    var targetX = center - frame.width / 2
    if isClosing {
      targetX -= originDebt
      originDebt = 0
    }

    // Encostando numa borda, é a janela que anda para dentro da tela — a região
    // não encolhe por isso. O mínimo vem por último porque, numa tela mais
    // estreita que a janela, é a borda esquerda que precisa ganhar.
    frame.origin.x = min(targetX, visible.maxX - frame.width)
    frame.origin.x = max(frame.origin.x, visible.minX)
    if !isClosing { originDebt += frame.origin.x - targetX }

    // "Reduzir movimento" do macOS: a janela vai direto ao tamanho final. É a
    // mesma pergunta que o Dart faz pelo `AppDurations.movement` — aqui ela é
    // feita do lado nativo porque quem anima é o AppKit.
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      animatedFrame = nil
      window.setFrame(frame, display: true)
      return
    }

    animatedFrame = frame

    NSAnimationContext.runAnimationGroup({ context in
      context.duration = 0.22
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      window.animator().setFrame(frame, display: true)
    }, completionHandler: {
      // A partir daqui quem manda é o quadro real: a pessoa pode redimensionar
      // ou arrastar a janela, e a próxima conta precisa partir de onde ela
      // está de verdade.
      if animatedFrame == frame { animatedFrame = nil }
    })
  }

  /// Guarda a janela recém-criada e já a posiciona — na criação ela ainda está
  /// escondida, então este é o momento certo.
  static func adopt(_ window: NSWindow) {
    self.window = window
    // Janela nova nasce sem região de leitura aberta: o Hub é recriado a cada
    // abertura, e um resto de estado aqui somaria a largura duas vezes.
    detailWidth = 0
    widthDebt = 0
    originDebt = 0
    animatedFrame = nil
    _ = leaveObserver
    moveToActiveDisplay()
  }

  private static func moveToActiveDisplay() {
    guard let window = window, !window.isVisible else { return }

    let screen = activeScreen()
    let visible = screen.visibleFrame
    let size = window.frame.size

    // Um pouco acima do centro vertical, como o painel flutuante e como o
    // próprio `center()` do AppKit: uma janela exatamente no meio parece baixa.
    let origin = NSPoint(
      x: visible.midX - size.width / 2,
      y: visible.midY - size.height / 2 + visible.height * 0.08)

    window.setFrameOrigin(origin)
  }

  /// A tela que contém o cursor, com a principal como reserva.
  private static func activeScreen() -> NSScreen {
    let cursor = NSEvent.mouseLocation

    return NSScreen.screens.first { NSMouseInRect(cursor, $0.frame, false) }
      ?? NSScreen.main ?? NSScreen.screens[0]
  }
}

/// Implementação nativa do canal `launch_at_startup`.
///
/// O pacote Dart `launch_at_startup` não embarca código macOS — ele espera que
/// o app forneça o canal. Usamos `SMAppService` (macOS 13+) em vez do pacote
/// LaunchAtLogin sugerido no README dele: é API do próprio sistema, não exige
/// dependência externa nem target auxiliar no Xcode.
enum LaunchAtLoginChannel {
  private static let channelName = "launch_at_startup"

  /// Caminho do bundle a partir do qual registramos o item de início.
  ///
  /// O `SMAppService` diz se o item está ligado, mas não para onde ele aponta —
  /// e é isso que precisamos saber para descobrir que ele ficou para trás.
  private static let registeredPathKey = "evergreen.launchAtLogin.bundlePath"

  /// Só a cópia instalada manda no item de início.
  ///
  /// `SMAppService.mainApp` registra o bundle de quem chamou. Sem esta regra,
  /// abrir uma build de trabalho com o item ligado fazia o macOS passar a subir
  /// aquela build no login — e ela envelhece no lugar onde foi compilada,
  /// enquanto as correções seguem para `/Applications`. O sintoma é o pior de
  /// todos, porque não parece um bug: o app abre, funciona, e as correções
  /// simplesmente não estão nele.
  private static let installPrefix = "/Applications/"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)

    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "launchAtStartupIsEnabled":
        result(isEnabled())

      case "launchAtStartupSetEnabled":
        let arguments = call.arguments as? [String: Any]
        let enabled = arguments?["setEnabledValue"] as? Bool ?? false
        setEnabled(enabled, result: result)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func isEnabled() -> Bool {
    return SMAppService.mainApp.status == .enabled
  }

  /// Reaponta o item de início para esta cópia, quando ela é a instalada.
  ///
  /// Chamada a cada abertura, mas só faz alguma coisa quando o caminho mudou —
  /// tipicamente uma vez, na primeira vez que o app é aberto de
  /// `/Applications` depois de o item ter sido ligado a partir de outro lugar.
  /// Ver [installPrefix] para o porquê da regra.
  static func adoptInstalledBundle() {
    let path = Bundle.main.bundleURL.path
    guard path.hasPrefix(installPrefix) else { return }
    guard SMAppService.mainApp.status == .enabled else { return }

    let defaults = UserDefaults.standard
    guard defaults.string(forKey: registeredPathKey) != path else { return }

    do {
      try SMAppService.mainApp.register()
    } catch {
      // O sistema recusa registrar o que já está registrado, e é justamente
      // esse o caso aqui: o item existe, apontando para o lugar errado. Só
      // desfazendo o registro antigo o novo caminho entra no lugar.
      try? SMAppService.mainApp.unregister()

      guard (try? SMAppService.mainApp.register()) != nil else { return }
    }

    defaults.set(path, forKey: registeredPathKey)
  }

  /// Guarda de onde o item de início foi ligado — ver [adoptInstalledBundle].
  private static func rememberRegistration(enabled: Bool) {
    let defaults = UserDefaults.standard

    if enabled {
      defaults.set(Bundle.main.bundleURL.path, forKey: registeredPathKey)
    } else {
      defaults.removeObject(forKey: registeredPathKey)
    }
  }

  private static func setEnabled(_ enabled: Bool, result: @escaping FlutterResult) {
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      rememberRegistration(enabled: enabled)
      result(nil)
    } catch {
      // Builds de desenvolvimento (fora de /Applications, sem assinatura
      // estável) costumam ser recusadas pelo sistema. O Dart trata isso como
      // "não foi possível ativar" em vez de quebrar.
      result(
        FlutterError(
          code: "login_item_failed",
          message: error.localizedDescription,
          details: nil))
    }
  }
}

/// Observa a área de transferência e avisa o Dart a cada cópia nova.
///
/// O macOS não notifica mudança de pasteboard — nem em Swift. O que muda aqui é
/// **o que** se observa: `NSPasteboard.general.changeCount` é um inteiro que o
/// sistema incrementa a cada escrita, então a mudança *dele* é o evento. O lado
/// Dart comparava o conteúdo lido, e conteúdo não é evento:
///
/// - **recopiar a mesma coisa era invisível.** A string era igual à anterior,
///   o polling desistia e o item não subia para o topo da lista;
/// - **a leitura era cara.** Trazer a string inteira do pasteboard para o Dart
///   a cada 600ms atravessa o canal de plataforma; ler um inteiro não sai
///   daqui, e por isso pode ser feito com muito mais frequência.
///
/// A janela em que duas cópias muito rápidas viram uma só encolhe de 600ms para
/// [pollInterval] — mas não fecha: quando o `changeCount` pula mais de um entre
/// dois ciclos, o conteúdo intermediário já foi substituído no pasteboard e não
/// há de onde recuperá-lo. Não existe API de notificação que resolva isso; o que
/// existe é diminuir o intervalo, e a leitura barata é o que permite diminuir.
enum PasteboardWatcherChannel {
  private static let channelName = "pasteboard_watcher"

  /// Um ciclo é uma leitura de inteiro — três vezes mais frequente que o
  /// polling antigo e ainda assim mais barato que ele, que trazia a string
  /// inteira pelo canal de plataforma a cada volta.
  private static let pollInterval: TimeInterval = 0.2

  /// Deixa o sistema agrupar este timer com outros e acordar o processador
  /// menos vezes — o ciclo não tem hora certa, só um teto.
  private static let pollTolerance: TimeInterval = 0.05

  private static var timer: Timer?

  /// O canal do engine que pediu a captura.
  ///
  /// Cada engine registra o seu (a janela 0 e o Hub), mas só um chama `start` —
  /// o da janela 0, onde a captura vive. Guardar o canal de quem pediu é o que
  /// impede o aviso de sair pelo engine errado, onde ninguém escuta.
  private static weak var activeChannel: FlutterMethodChannel?

  private static var lastChangeCount = NSPasteboard.general.changeCount

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)

    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "start":
        start(pushingTo: channel)
        result(nil)

      case "stop":
        stop()
        result(nil)

      case "acknowledge":
        acknowledge(call.arguments as? String)
        result(nil)

      case "watchScreenshots":
        ScreenshotWatcher.setEnabled(call.arguments as? Bool ?? false) { payload in
          channel.invokeMethod("onCopyImage", arguments: payload)
        }
        result(nil)

      case "writeSensitive":
        if writeSensitive(call.arguments as? String) {
          result(nil)
        } else {
          result(FlutterError(
            code: "write_failed",
            message: "A área de transferência recusou o texto.",
            details: nil))
        }

      case "writeImage":
        if writeImage(atPath: call.arguments as? String) {
          result(nil)
        } else {
          result(FlutterError(
            code: "image_unavailable",
            message: "A imagem não está mais no disco.",
            details: nil))
        }

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Começa a observar, avisando o que já está na área de transferência.
  ///
  /// O aviso inicial mantém o comportamento que o Dart tinha: o que estava
  /// copiado quando o Evergreen subiu entra no histórico. Sem ele, a primeira
  /// coisa do dia só seria registrada se a pessoa copiasse de novo.
  private static func start(pushingTo channel: FlutterMethodChannel) {
    activeChannel = channel

    guard timer == nil else { return }

    lastChangeCount = NSPasteboard.general.changeCount
    emitCurrentContent()

    let timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { _ in
      poll()
    }
    timer.tolerance = pollTolerance
    self.timer = timer
  }

  private static func stop() {
    timer?.invalidate()
    timer = nil
  }

  /// Marca a escrita que o próprio Pin acabou de fazer como já conhecida.
  ///
  /// Só quando o pasteboard de fato contém [content]: se outro aplicativo
  /// copiou alguma coisa entre a nossa escrita e esta chamada, engolir o
  /// `changeCount` dele apagaria uma cópia de verdade do usuário.
  private static func acknowledge(_ content: String?) {
    let pasteboard = NSPasteboard.general

    guard content == nil || pasteboard.string(forType: .string) == content else { return }

    lastChangeCount = pasteboard.changeCount
    // Uma imagem ainda em processamento já foi substituída por esta escrita:
    // ela não pode chegar depois e subir para o topo como a cópia da vez.
    generation += 1
  }

  private static func poll() {
    let changeCount = NSPasteboard.general.changeCount
    guard changeCount != lastChangeCount else { return }

    lastChangeCount = changeCount
    emitCurrentContent()
  }

  /// Avisa o Dart do que está na área de transferência agora.
  ///
  /// Texto sai na hora. Imagem é trabalho de verdade — ler o arquivo do
  /// Finder (que pode estar no iCloud, ainda por baixar), converter, tirar o
  /// hash — e por isso vai para uma fila de fundo: na thread principal, uma
  /// captura 5K travava o painel, os atalhos globais e o resto do AppKit por
  /// meio segundo. O que se lê do pasteboard é lido aqui, na principal; só o
  /// processamento sai dela.
  private static func emitCurrentContent() {
    generation += 1
    let current = generation

    switch PinImageCapture.snapshot(of: NSPasteboard.general) {
    case .nothing:
      return

    case .text(let content):
      activeChannel?.invokeMethod("onCopy", arguments: content)

    case .sensitive(let content):
      activeChannel?.invokeMethod("onCopySensitive", arguments: content)

    case .image(let snapshot):
      imageQueue.async {
        let payload = PinImageCapture.process(snapshot)
        DispatchQueue.main.async {
          // Uma cópia mais nova chegou enquanto esta era processada: ela é
          // a que vale, e esta já foi substituída no pasteboard.
          guard current == generation, let payload = payload else { return }
          activeChannel?.invokeMethod("onCopyImage", arguments: payload)
        }
      }
    }
  }

  /// A fila do trabalho pesado da imagem — uma só, em série, para duas
  /// cópias seguidas não disputarem o disco.
  private static let imageQueue = DispatchQueue(label: "evergreen.pin.image", qos: .utility)

  /// Qual cópia é a de agora — ver [emitCurrentContent].
  private static var generation = 0

  /// Põe de volta um texto sigiloso, **marcado como sigiloso**: sem a marca,
  /// copiar pelo Pin entregaria a senha a outro aplicativo de histórico, e o
  /// gerenciador de senhas tinha pedido para ninguém a guardar.
  ///
  /// Marca a própria escrita como conhecida, como o [writeImage].
  private static func writeSensitive(_ content: String?) -> Bool {
    guard let content = content else { return false }

    let item = NSPasteboardItem()
    item.setString(content, forType: .string)
    item.setString("", forType: PinImageCapture.concealed)

    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    guard pasteboard.writeObjects([item]) else { return false }

    lastChangeCount = pasteboard.changeCount
    generation += 1
    return true
  }

  /// Põe a imagem do arquivo na área de transferência — a imagem em si, e não
  /// o caminho: colar num e-mail traria o arquivo como anexo, e numa conversa,
  /// o texto do caminho.
  ///
  /// Os bytes originais vão no tipo deles (a foto continua JPEG, o GIF
  /// continua animado), e PNG e TIFF vão junto para quem só sabe ler esses —
  /// mas **sob demanda**: convertidos só se o aplicativo de destino pedir.
  /// Escrever os três de saída custava, numa foto de 12 MP, 70 MB codificados
  /// na thread principal antes de o ⌘V acontecer.
  ///
  /// Marca a escrita como conhecida antes de voltar, pelo mesmo motivo do
  /// [acknowledge]: sem isso a captura leria a própria escrita como uma cópia
  /// nova. Aqui não há o que conferir — ninguém escreveu entre as duas linhas.
  private static func writeImage(atPath path: String?) -> Bool {
    guard let path = path,
          let data = FileManager.default.contents(atPath: path),
          let type = UTType(filenameExtension: (path as NSString).pathExtension),
          NSImage(data: data) != nil
    else { return false }

    let original = NSPasteboard.PasteboardType(type.identifier)
    let provider = PinImageProvider(data: data)
    let item = NSPasteboardItem()
    item.setData(data, forType: original)
    item.setDataProvider(
      provider,
      forTypes: [.png, .tiff].filter { $0 != original })

    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    guard pasteboard.writeObjects([item]) else { return false }

    lastChangeCount = pasteboard.changeCount
    generation += 1
    return true
  }
}

/// Leva cada print salvo em arquivo para o Pin.
///
/// O `⌘⇧3` e o `⌘⇧4` não passam pela área de transferência: o macOS grava um
/// arquivo (na Mesa, ou onde o app Captura de Tela mandar) e o Pin nunca o
/// veria. O `⌃` junto, que manda o print para a área de transferência, já é
/// capturado pelo `PasteboardWatcherChannel` — e esse não grava arquivo, então
/// os dois caminhos nunca contam o mesmo print duas vezes.
///
/// A regra é a mesma do `changeCount`: *perguntar, não esperar aviso*. A cada
/// segundo uma leitura barata — a data de modificação da pasta —, e a pasta só
/// é listada quando ela mudou. Quem diz que um arquivo é print é o próprio
/// macOS, no atributo `kMDItemIsScreenCapture` que o `screencapture` grava
/// nele; o nome do arquivo muda com o idioma e não serve de prova.
///
/// **Um arquivo novo não é entregue na primeira volta em que aparece.** Ele
/// vira candidato e é conferido a cada volta, mesmo sem a pasta mudar — o
/// atributo e os últimos bytes podem chegar depois do nome, e a pasta não muda
/// de data por isso. Só sai quando tem o atributo e o tamanho ficou igual de
/// uma volta para a outra; sem atributo em [candidateLifetime], não é print.
///
/// Todo o trabalho com o disco roda numa fila de fundo, e o estado dela só é
/// tocado ali: a primeira listagem da Mesa é a que faz o macOS pedir a
/// permissão da pasta, e a chamada espera a resposta da pessoa — na thread
/// principal, a janela 0 inteira congelaria com o alerta na tela.
///
/// Os bytes são copiados para a pasta de imagens do Pin na hora (o mesmo
/// `PinImageCapture.process` da cópia no Finder), e por isso **apagar o print
/// depois não tira nada do Pin**: o item é dono da própria cópia, e o caminho
/// que ele guarda é só de onde ela veio.
///
/// Só entra o que nasceu depois de ligar — ligar não varre a Mesa inteira
/// para dentro do histórico.
enum ScreenshotWatcher {
  private static let pollInterval: TimeInterval = 1

  /// Quanto um arquivo novo sem o atributo de print continua sendo conferido.
  private static let candidateLifetime: TimeInterval = 15

  private static let screenCaptureAttribute = "com.apple.metadata:kMDItemIsScreenCapture"

  private static let queue = DispatchQueue(label: "evergreen.pin.screenshot", qos: .utility)

  // Na thread principal.
  private static var timer: Timer?
  private static var emit: (([String: Any]) -> Void)?

  /// Qual vez que se ligou é a de agora: o que uma vez anterior ainda tinha a
  /// caminho na fila não é entregue.
  private static var generation = 0

  // Só na [queue].
  private static var folder: URL?
  private static var folderStamp: Date?
  private static var since = Date()
  /// Os arquivos já resolvidos — entregues, ou que não são print.
  private static var seen = Set<String>()
  /// Os arquivos novos ainda por resolver: o tamanho na última volta e desde
  /// quando estão sendo conferidos.
  private static var candidates: [String: (size: Int, firstSeen: Date)] = [:]

  static func setEnabled(_ enabled: Bool, emit: @escaping ([String: Any]) -> Void) {
    self.emit = emit

    guard enabled else {
      timer?.invalidate()
      timer = nil
      generation += 1
      return
    }
    guard timer == nil else { return }

    generation += 1
    let current = generation
    queue.async {
      since = Date()
      seen.removeAll()
      candidates.removeAll()
      folder = nil
      folderStamp = nil
    }

    let timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { _ in
      tick(current)
    }
    timer.tolerance = 0.3
    self.timer = timer
    tick(current)
  }

  private static func tick(_ current: Int) {
    let location = screenshotFolder()
    queue.async { scan(location, generation: current) }
  }

  private static func scan(_ location: URL, generation current: Int) {
    let stamp = try? location.resourceValues(forKeys: [.contentModificationDateKey])
      .contentModificationDate

    // A pasta trocada no app Captura de Tela conta como mudança: esta volta
    // lista a nova, e os candidatos da antiga saem.
    if location != folder {
      candidates.removeAll()
    }

    if location != folder || stamp != folderStamp {
      folder = location
      folderStamp = stamp
      discover(in: location)
    }

    check(generation: current)
  }

  /// Lista a pasta e põe os arquivos novos de imagem entre os candidatos.
  private static func discover(in location: URL) {
    // Negada a permissão, a listagem falha e nada acontece — o print continua
    // podendo entrar pelo `⌃`, pela área de transferência.
    guard let urls = try? FileManager.default.contentsOfDirectory(
      at: location,
      includingPropertiesForKeys: [.creationDateKey, .isRegularFileKey],
      options: [.skipsHiddenFiles])
    else { return }

    for url in urls where !seen.contains(url.path) && candidates[url.path] == nil {
      guard let values = try? url.resourceValues(forKeys: [.creationDateKey, .isRegularFileKey]),
            values.isRegularFile == true,
            let created = values.creationDate, created >= since,
            let type = UTType(filenameExtension: url.pathExtension),
            type.conforms(to: .image)
      else { continue }

      candidates[url.path] = (size: -1, firstSeen: Date())
    }
  }

  /// Confere cada candidato: o que é print e parou de crescer é entregue.
  private static func check(generation current: Int) {
    let now = Date()

    for (path, candidate) in candidates {
      let url = URL(fileURLWithPath: path)
      guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
        // Saiu da pasta antes de ficar pronto.
        candidates[path] = nil
        continue
      }

      guard isScreenCapture(url) else {
        if now.timeIntervalSince(candidate.firstSeen) > candidateLifetime {
          candidates[path] = nil
          seen.insert(path)
        }
        continue
      }

      guard size > 0, size == candidate.size else {
        candidates[path] = (size: size, firstSeen: candidate.firstSeen)
        continue
      }

      // Resolvido, entre ou não: um arquivo que não decodifica, ou maior que o
      // teto do Pin, não é relido a cada volta.
      candidates[path] = nil
      seen.insert(path)

      let pending = PinImageCapture.Pending(
        fileURL: url, data: nil, ext: url.pathExtension.lowercased(), source: nil)
      guard let payload = PinImageCapture.process(pending) else { continue }

      DispatchQueue.main.async {
        guard current == generation, timer != nil else { return }
        emit?(payload)
      }
    }
  }

  private static func isScreenCapture(_ url: URL) -> Bool {
    url.withUnsafeFileSystemRepresentation { path in
      guard let path = path else { return false }
      return getxattr(path, screenCaptureAttribute, nil, 0, 0, 0) >= 0
    }
  }

  /// Onde o app Captura de Tela grava — a Mesa, se ninguém escolheu outra.
  ///
  /// Só preferência, sem tocar no disco: roda na thread principal.
  private static func screenshotFolder() -> URL {
    let domain = "com.apple.screencapture" as CFString
    CFPreferencesAppSynchronize(domain)

    if let location = CFPreferencesCopyAppValue("location" as CFString, domain) as? String,
       !location.isEmpty {
      return URL(fileURLWithPath: (location as NSString).expandingTildeInPath, isDirectory: true)
    }

    return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop")
  }
}

/// Converte a imagem para o tipo que o aplicativo de destino pedir, na hora
/// em que ele pedir — ver `PasteboardWatcherChannel.writeImage`.
final class PinImageProvider: NSObject, NSPasteboardItemDataProvider {
  init(data: Data) {
    self.data = data
  }

  private let data: Data

  func pasteboard(
    _ pasteboard: NSPasteboard?,
    item: NSPasteboardItem,
    provideDataForType type: NSPasteboard.PasteboardType
  ) {
    guard let image = NSImage(data: data), let tiff = image.tiffRepresentation else { return }

    if type == .tiff {
      item.setData(tiff, forType: .tiff)
    } else if type == .png,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
      item.setData(png, forType: .png)
    }
  }
}

/// Reconhece uma imagem na área de transferência, e diz de onde ela veio.
///
/// A ordem é a decisão:
///
/// 1. **O que se pediu para não guardar não é guardado.** Gerenciador de
///    senha e app que copia algo de passagem marcam a cópia
///    (`org.nspasteboard.ConcealedType` e as irmãs); uma imagem assim — o QR
///    de uma chave, uma captura sigilosa — não vira arquivo em disco. O texto
///    com a marca de sigilo segue por um caminho à parte
///    ([Snapshot.sensitive]): o Dart o mantém só na memória. Só essa marca: as
///    outras duas são de texto de passagem, como o de um expansor, que não é
///    segredo e continua entrando.
/// 2. **Um arquivo de imagem copiado no Finder.** O Finder põe a URL do
///    arquivo, não a imagem — os bytes são lidos do disco, no formato em que
///    estão. Vem com o nome e o caminho.
/// 3. **Texto ganha de imagem.** Copiar um trecho do Pages, do Notas ou do
///    Word põe o texto **e** uma imagem dele; quem copiou um parágrafo quer o
///    parágrafo. A exceção é o texto que é só o endereço da própria imagem, e
///    só quando o navegador diz que é — o mesmo endereço em `public.url`, a
///    origem do Chrome, uma `<img>` no HTML. Sem esse sinal, um link copiado
///    de um app que põe um ícone junto continua sendo link. O Finder também
///    põe o ícone de qualquer arquivo como imagem, e é esta regra que faz um
///    PDF copiado continuar entrando pelo nome.
/// 4. **Só imagem**: a captura de tela direto para a área de transferência.
enum PinImageCapture {
  /// O teto de uma imagem. Acima disso ela não entra: atravessar o canal com
  /// uma foto RAW de 80 MB a cada cópia seria travar a captura inteira por
  /// uma imagem que ninguém cola de um gerenciador de área de transferência.
  static let maxBytes = 25 * 1024 * 1024

  /// Formatos que a tela do Flutter desenha. O resto (HEIC, TIFF, PSD, RAW)
  /// é convertido na captura: guardado como veio, a linha e o preview ficariam
  /// sem imagem — e colar continuaria funcionando, o que é pior, porque a
  /// pessoa não teria como saber o que está colando.
  private static let drawable: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "bmp"]

  private static let chromiumSource = NSPasteboard.PasteboardType("org.chromium.source-url")

  static let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")

  private static let doNotKeep: Set<String> = [
    concealed.rawValue,
    "org.nspasteboard.TransientType",
    "org.nspasteboard.AutoGeneratedType",
  ]

  /// O que dá para tirar do pasteboard sem custo — na thread principal.
  enum Snapshot {
    case nothing
    case text(String)
    /// Texto que o aplicativo de origem marcou como sigiloso.
    case sensitive(String)
    case image(Pending)
  }

  /// A imagem ainda por processar: o arquivo a ler, ou os bytes já lidos.
  struct Pending {
    let fileURL: URL?
    let data: Data?
    let ext: String
    let source: String?
  }

  static func snapshot(of pasteboard: NSPasteboard) -> Snapshot {
    let types = Set((pasteboard.types ?? []).map(\.rawValue))
    let text = cleaned(pasteboard.string(forType: .string))
    let isConcealed = types.contains(concealed.rawValue)

    if let file = imageFile(in: pasteboard) {
      guard types.isDisjoint(with: doNotKeep) else { return .nothing }
      return .image(Pending(fileURL: file, data: nil, ext: file.pathExtension.lowercased(), source: nil))
    }

    let source = sourceURL(in: pasteboard, text: text)
    let bare = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if !bare.isEmpty && bare != source { return isConcealed ? .sensitive(text) : .text(text) }

    if let (data, ext) = rawImage(in: pasteboard) {
      guard types.isDisjoint(with: doNotKeep) else { return .nothing }
      return .image(Pending(fileURL: nil, data: data, ext: ext, source: source))
    }

    if text.isEmpty { return .nothing }
    return isConcealed ? .sensitive(text) : .text(text)
  }

  /// Ler, normalizar, medir e tirar o hash — fora da thread principal.
  static func process(_ pending: Pending) -> [String: Any]? {
    let data: Data
    if let url = pending.fileURL {
      guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size <= maxBytes,
            let read = try? Data(contentsOf: url)
      else { return nil }
      data = read
    } else if let raw = pending.data {
      data = raw
    } else {
      return nil
    }

    guard let (bytes, ext) = drawableData(data, ext: pending.ext),
          bytes.count <= maxBytes,
          let (width, height) = dimensions(of: bytes)
    else { return nil }

    let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()

    var payload: [String: Any] = [
      "bytes": FlutterStandardTypedData(bytes: bytes),
      "hash": hash,
      "extension": ext,
      "width": width,
      "height": height,
    ]
    if let url = pending.fileURL {
      payload["name"] = url.lastPathComponent
      payload["path"] = url.path
    }
    if let source = pending.source { payload["source"] = source }

    return payload
  }

  /// O texto como o Pin o guarda — e o vazio quando não há texto de
  /// verdade: uma seleção só de objetos no Pages ou no TextEdit vem como o
  /// caractere de anexo (`U+FFFC`), que não é nada que alguém queira colar.
  private static func cleaned(_ text: String?) -> String {
    guard let text = text else { return "" }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.replacingOccurrences(of: "\u{FFFC}", with: "")
      .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : text
  }

  private static func imageFile(in pasteboard: NSPasteboard) -> URL? {
    guard let urls = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]) as? [URL],
          urls.count == 1,
          let url = urls.first,
          let type = UTType(filenameExtension: url.pathExtension),
          type.conforms(to: .image)
    else { return nil }

    return url
  }

  /// Os bytes da imagem, no melhor formato que vier — **TIFF por último**.
  ///
  /// O Fotos e alguns navegadores põem o JPEG original e um TIFF ao lado. O
  /// TIFF primeiro, convertido a PNG, transformava os 3 MB da foto em 30 — e
  /// o teto a deixava de fora, com o JPEG ali do lado. O GIF antes de tudo
  /// que não é PNG: é o único jeito de ele continuar animado.
  private static func rawImage(in pasteboard: NSPasteboard) -> (Data, String)? {
    let ordered: [(String, String)] = [
      ("public.png", "png"),
      ("com.compuserve.gif", "gif"),
      ("public.jpeg", "jpg"),
      ("public.heic", "heic"),
      ("public.tiff", "tiff"),
    ]

    for (type, ext) in ordered {
      if let data = pasteboard.data(forType: NSPasteboard.PasteboardType(type)) {
        return (data, ext)
      }
    }

    return nil
  }

  /// O endereço da página, só quando o navegador diz que a imagem veio dela.
  private static func sourceURL(in pasteboard: NSPasteboard, text: String) -> String? {
    if let chromium = webAddress(pasteboard.string(forType: chromiumSource)) {
      return chromium
    }

    let declared = webAddress(pasteboard.string(forType: .URL))
    let typed = webAddress(text)
    let html = pasteboard.string(forType: .html) ?? ""

    if let typed = typed, typed == declared || html.contains("<img") {
      return typed
    }
    return declared
  }

  private static func webAddress(_ candidate: String?) -> String? {
    guard let candidate = candidate else { return nil }
    let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
    let lower = trimmed.lowercased()
    guard lower.hasPrefix("http://") || lower.hasPrefix("https://"),
          !trimmed.contains(where: \.isWhitespace)
    else { return nil }
    return trimmed
  }

  /// Os bytes num formato que a tela desenha, e a extensão deles.
  ///
  /// O que já é desenhável fica como veio — converter a foto do Finder
  /// mudaria o que foi copiado. O resto vira PNG quando tem transparência e
  /// JPEG quando não tem: um HEIC de 12 MP em PNG passaria do teto.
  private static func drawableData(_ data: Data, ext: String) -> (Data, String)? {
    if drawable.contains(ext) { return (data, ext == "jpeg" ? "jpg" : ext) }

    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }

    let hasAlpha: Bool
    switch image.alphaInfo {
    case .none, .noneSkipFirst, .noneSkipLast: hasAlpha = false
    default: hasAlpha = true
    }

    let (type, newExt) = hasAlpha
      ? (UTType.png.identifier, "png")
      : (UTType.jpeg.identifier, "jpg")

    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(output, type as CFString, 1, nil)
    else { return nil }

    let options: [CFString: Any] = hasAlpha ? [:] : [kCGImageDestinationLossyCompressionQuality: 0.9]
    CGImageDestinationAddImage(destination, image, options as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { return nil }

    return (output as Data, newExt)
  }

  /// Sem dimensão não é imagem que dê para mostrar nem colar.
  private static func dimensions(of data: Data) -> (Int, Int)? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? Int,
          let height = properties[kCGImagePropertyPixelHeight] as? Int,
          width > 0, height > 0
    else { return nil }

    return (width, height)
  }
}

/// Segura o Mac acordado enquanto a trava do Awake estiver ligada.
///
/// Duas travas diferentes, e é essa escolha que não existe em Flutter puro: o
/// `wakelock_plus` sempre registra a de tela. Manter o **sistema** acordado com
/// a tela apagada — o build da madrugada, o download grande — é outro tipo de
/// assertion do IOKit, e o pacote não expõe qual usar.
///
/// Uma assertion por processo: ligar num modo com o outro valendo troca a que
/// existe, em vez de empilhar duas. O `IOPMAssertionRelease` da anterior vem
/// **depois** de a nova estar registrada, para não abrir uma janela em que o
/// Mac pode suspender no meio da troca.
///
/// Estático de propósito, como os outros canais daqui: a trava é do processo, e
/// os dois engines (a janela 0 e o Hub) registram o mesmo canal.
enum SleepAssertionChannel {
  private static let channelName = "sleep_assertion"

  /// A assertion viva, ou `kIOPMNullAssertionID` quando não há nenhuma.
  private static var assertion: IOPMAssertionID = IOPMAssertionID(kIOPMNullAssertionID)

  /// Aparece no `pmset -g assertions`, que é onde se investiga "por que este
  /// Mac não dorme" — o nome precisa dizer quem foi.
  private static let reason = "Evergreen: Awake" as CFString

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)

    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "enable":
        let keepsScreenOn = (call.arguments as? String) != "system"
        if enable(keepingScreenOn: keepsScreenOn) {
          result(nil)
        } else {
          result(
            FlutterError(
              code: "assertion_failed",
              message: "O sistema recusou a trava de energia.",
              details: nil
            )
          )
        }

      case "disable":
        disable()
        result(nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func enable(keepingScreenOn: Bool) -> Bool {
    let type =
      keepingScreenOn
      ? kIOPMAssertionTypePreventUserIdleDisplaySleep
      : kIOPMAssertionTypePreventUserIdleSystemSleep

    var created: IOPMAssertionID = IOPMAssertionID(kIOPMNullAssertionID)
    let status = IOPMAssertionCreateWithName(
      type as CFString,
      IOPMAssertionLevel(kIOPMAssertionLevelOn),
      reason,
      &created
    )
    guard status == kIOReturnSuccess else { return false }

    // Só agora: entre a criação da nova e a liberação da antiga o Mac está
    // coberto pelas duas, que é o lado certo de errar.
    disable()
    assertion = created

    return true
  }

  private static func disable() {
    guard assertion != IOPMAssertionID(kIOPMNullAssertionID) else { return }

    IOPMAssertionRelease(assertion)
    assertion = IOPMAssertionID(kIOPMNullAssertionID)
  }
}

/// Devolve o foco ao app anterior quando o overlay do Pin fecha.
///
/// Não existe equivalente em Flutter puro: `window_manager.show()` dispara
/// `NSApp.activate(ignoringOtherApps: true)`, que rouba o foco de quem quer
/// que estivesse digitando. Sem devolver esse foco explicitamente, o macOS não
/// garante que o app de origem (nem o cursor/seleção de texto que estava lá)
/// volte a ficar ativo — o usuário precisa clicar de novo no campo.
enum PreviousAppFocusChannel {
  private static let channelName = "previous_app_focus"
  private static var capturedApp: NSRunningApplication?

  /// Se o Evergreen ainda era o app da frente quando o fechamento começou.
  ///
  /// Tirado no início do `hide`, e não dentro do `restore`: esconder a janela
  /// já entrega a frente para outro app, então perguntar depois responde sobre
  /// o mundo *pós*-fechamento e o `restore` desistia achando que o usuário
  /// tinha trocado de app sozinho — era daí que vinha o "copiei e o foco não
  /// voltou".
  private static var wasFrontmostAtHide = false

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)

    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "capture":
        capture()
        result(nil)

      case "beginHide":
        noteFrontmost()
        result(nil)

      case "restore":
        restore()
        result(nil)

      case "restoreAndPaste":
        restoreAndPaste(result: result)

      case "hasAccessibilityPermission":
        result(AXIsProcessTrusted())

      case "requestAccessibilityPermission":
        // `true` no prompt abre o diálogo do sistema (e leva aos Ajustes) na
        // primeira vez que a permissão ainda não foi concedida.
        let options =
          [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
          as CFDictionary
        result(AXIsProcessTrustedWithOptions(options))

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Prazo máximo para o app anterior voltar a ser o frontmost.
  ///
  /// Generoso de propósito: um app pesado (Chrome, Xcode) pode demorar mais que
  /// os 120ms que este canal esperava antes — e um ⌘V disparado cedo demais vai
  /// para quem estiver na frente, que é justamente o bug de "às vezes não cola".
  private static let activationTimeout: TimeInterval = 0.8

  /// Prazo máximo esperando as modificadoras físicas serem soltas.
  private static let modifiersTimeout: TimeInterval = 0.6

  /// Intervalo entre duas verificações de estado.
  private static let pollInterval: TimeInterval = 0.02

  private static func capture() {
    let frontmost = NSWorkspace.shared.frontmostApplication

    // O próprio Evergreen não conta: com o Hub em foco, guardar a nós mesmos
    // faria o auto-colar digitar dentro das preferências.
    guard frontmost?.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else {
      capturedApp = nil
      return
    }

    capturedApp = frontmost
  }

  /// Registra quem está na frente agora — ver [wasFrontmostAtHide].
  private static func noteFrontmost() {
    wasFrontmostAtHide =
      NSWorkspace.shared.frontmostApplication?.processIdentifier
      == ProcessInfo.processInfo.processIdentifier
  }

  /// Devolve o foco ao app anterior e cola nele (⌘V sintético).
  ///
  /// Diferente do `restore`, aqui reativamos o app capturado sem exigir que o
  /// Evergreen ainda seja o frontmost: este caminho só é chamado quando o
  /// usuário selecionou um item de propósito, então trazer o app de volta e
  /// colar é exatamente o que ele pediu.
  ///
  /// A colagem é confirmada em três passos, e não disparada num prazo fixo —
  /// era o prazo fixo que fazia o auto-colar funcionar "quase sempre":
  ///
  /// 1. pedimos a ativação (cedendo o turno explicitamente no macOS 14+, onde
  ///    ativar outro app "por fora" é ignorado em silêncio);
  /// 2. esperamos o app **realmente** virar o frontmost, verificando, em vez de
  ///    torcer para que 120ms bastem;
  /// 3. esperamos as modificadoras físicas serem soltas — o evento sintético é
  ///    postado no HID tap, onde ele se soma ao que estiver pressionado de
  ///    verdade: com o ⌥ do `⌥1` ainda no dedo, o app recebia ⌘⌥V e não colava
  ///    nada.
  ///
  /// Sem permissão de Acessibilidade não há como sintetizar a tecla, e sem
  /// conseguir devolver o foco não se cola às cegas — nos dois casos devolvemos
  /// erro, e o Dart cai no restore comum (o item já está na área de
  /// transferência de qualquer forma).
  private static func restoreAndPaste(result: @escaping FlutterResult) {
    // Em nenhum caminho de erro o app capturado é descartado: quem trata o erro
    // do outro lado é o `restore` comum, e sem o app guardado ele não teria a
    // quem devolver o foco. Era esse descarte que transformava "não consegui
    // colar" em "e ainda perdi o foco" — o caso mais comum de todos, já que a
    // permissão de Acessibilidade cai sozinha a cada build nova em
    // desenvolvimento.
    guard AXIsProcessTrusted() else {
      result(
        FlutterError(
          code: "accessibility_denied",
          message: "Permissão de Acessibilidade necessária para colar automaticamente.",
          details: nil))
      return
    }

    guard let app = capturedApp, !app.isTerminated else {
      result(
        FlutterError(
          code: "no_previous_app",
          message: "Nenhum aplicativo anterior para colar.",
          details: nil))
      return
    }

    activate(app)

    waitUntil(isFrontmost(app), timeout: activationTimeout) { activated in
      guard activated else {
        result(
          FlutterError(
            code: "activation_failed",
            message: "O aplicativo anterior não voltou ao foco a tempo.",
            details: nil))
        return
      }

      waitUntil(noModifiersPressed(), timeout: modifiersTimeout) { _ in
        // Mesmo com as modificadoras soltas, um respiro: o app acabou de ganhar
        // o foco e precisa ter o campo de texto pronto para receber a tecla.
        DispatchQueue.main.asyncAfter(deadline: .now() + pollInterval) {
          sendPasteKeystroke()
          capturedApp = nil
          result(nil)
        }
      }
    }
  }

  /// Traz um app para a frente.
  ///
  /// No macOS 14+ a ativação virou cooperativa: um app não tira o outro da
  /// frente sozinho. `yieldActivation` é o lado certo dessa conversa — somos
  /// nós que estamos entregando o turno, e é isso que o sistema espera ouvir.
  private static func activate(_ app: NSRunningApplication) {
    NSApp.yieldActivation(to: app)

    app.activate(options: [])
  }

  private static func isFrontmost(_ app: NSRunningApplication) -> () -> Bool {
    return {
      NSWorkspace.shared.frontmostApplication?.processIdentifier
        == app.processIdentifier
    }
  }

  /// Nenhuma modificadora pressionada no teclado físico.
  ///
  /// `combinedSessionState` é o estado real do hardware — é o mesmo que o
  /// sistema vai somar ao evento sintético.
  private static func noModifiersPressed() -> () -> Bool {
    return {
      let flags = CGEventSource.flagsState(.combinedSessionState)
      let modifiers: CGEventFlags = [
        .maskCommand, .maskShift, .maskAlternate, .maskControl,
      ]

      return flags.intersection(modifiers).isEmpty
    }
  }

  /// Verifica [condition] a cada [pollInterval] até ela valer ou o prazo
  /// vencer, e então chama [completion] dizendo qual dos dois aconteceu.
  ///
  /// Tudo na main queue: são leituras de estado do AppKit/CoreGraphics, e o
  /// custo de uma verificação a cada 20ms por meio segundo é irrelevante perto
  /// de colar no aplicativo errado.
  private static func waitUntil(
    _ condition: @escaping () -> Bool,
    timeout: TimeInterval,
    completion: @escaping (Bool) -> Void
  ) {
    let deadline = Date().addingTimeInterval(timeout)

    func check() {
      if condition() {
        completion(true)
        return
      }

      guard Date() < deadline else {
        completion(false)
        return
      }

      DispatchQueue.main.asyncAfter(deadline: .now() + pollInterval, execute: check)
    }

    check()
  }

  /// Sintetiza um ⌘V no app em foco via CoreGraphics.
  ///
  /// A fonte é `privateState`, e não `combinedSessionState`: a segunda herda o
  /// estado do teclado físico, e é dela que vinham as modificadoras extras
  /// grudadas no ⌘V.
  private static func sendPasteKeystroke() {
    let source = CGEventSource(stateID: .privateState)
    let vKeyCode: CGKeyCode = 0x09  // ANSI "v"

    guard
      let keyDown = CGEvent(
        keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true),
      let keyUp = CGEvent(
        keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
    else { return }

    keyDown.flags = .maskCommand
    keyUp.flags = .maskCommand
    keyDown.post(tap: .cghidEventTap)
    keyUp.post(tap: .cghidEventTap)
  }

  /// Só reativa o app capturado se o Evergreen ainda era o frontmost quando o
  /// fechamento começou.
  ///
  /// Se o usuário clicou em outro app enquanto o overlay estava aberto (o que
  /// fecha o overlay por perda de foco), esse outro app já era o frontmost lá
  /// — reativar o app capturado nesse caso roubaria o foco de volta contra a
  /// vontade do usuário.
  ///
  /// Quem responde é o instantâneo de [wasFrontmostAtHide], não o estado de
  /// agora: neste ponto a janela já saiu da tela e a frente já mudou de dono.
  private static func restore() {
    defer {
      capturedApp = nil
      wasFrontmostAtHide = false
    }

    guard wasFrontmostAtHide else { return }
    guard let app = capturedApp, !app.isTerminated else { return }

    activate(app)
  }
}

/// Desinstala o Evergreen: tira dos Ajustes do Sistema, apaga tudo o que ele
/// guardou, manda o aplicativo para o Lixo e encerra.
///
/// Nativo porque três das peças não existem em Dart: o item de início
/// (`SMAppService`), as permissões (`tccutil`) e o Lixo (`trashItem`). E é um
/// método só, sem volta ao Dart no meio: o processo termina dentro dele, então
/// nenhum serviço da janela 0 tem a vez de escrever de novo numa pasta que
/// acabou de ser apagada.
///
/// **A ordem importa.** O `tccutil` acha o aplicativo pelo identificador no
/// LaunchServices, e com o bundle já no Lixo ele responde "identificador
/// desconhecido" — então as permissões saem antes de o aplicativo sair do
/// lugar. Cada passo é tentativa: um que falhe não impede os outros, porque
/// uma desinstalação pela metade é pior que uma com uma sobra.
///
/// O que fica de fora, por não ter API: a linha do Evergreen em Ajustes →
/// Notificações (o macOS a guarda sozinho, e o app não tem como apagá-la) e os
/// modelos de voz do `Speech`, que são do sistema e servem a outros apps.
enum UninstallChannel {
  private static let channelName = "uninstall"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)

    channel.setMethodCallHandler { call, result in
      guard call.method == "uninstall" else {
        result(FlutterMethodNotImplemented)
        return
      }
      uninstall()
    }
  }

  private static func uninstall() {
    let fileManager = FileManager.default
    let bundle = Bundle.main.bundleURL
    let identifier = Bundle.main.bundleIdentifier ?? "com.alencardev.evergreen"

    // Ajustes → Geral → Itens de início.
    try? SMAppService.mainApp.unregister()

    // Ajustes → Privacidade e Segurança: Acessibilidade, Microfone, Gravação
    // de Tela e o resto, de uma vez.
    run("/usr/bin/tccutil", ["reset", "All", identifier])

    // Assíncronas do lado do sistema: cedo, para terem tempo de sair antes do
    // `exit`.
    UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    UNUserNotificationCenter.current().removeAllPendingNotificationRequests()

    // Esquecido pelo LaunchServices antes de ir para o Lixo, para não sobrar
    // em "Abrir com".
    run(
      "/System/Library/Frameworks/CoreServices.framework/Frameworks/"
        + "LaunchServices.framework/Support/lsregister",
      ["-u", bundle.path])

    let trashed = (try? fileManager.trashItem(at: bundle, resultingItemURL: nil)) != nil

    // **As pastas por último**, logo antes do `exit`: o Dart está parado
    // enquanto este método roda, mas as tarefas do Swift não — o Echo
    // exportando o áudio de uma reunião recriaria a pasta dele. Quanto menor o
    // intervalo entre apagar e sair, menor a chance.
    //
    // O banco, os backups, as reuniões, as imagens do Pin, o registro, o
    // áudio em gravação e o que o sistema guarda em nome do app.
    let library = fileManager.urls(for: .libraryDirectory, in: .userDomainMask)[0]
    let leftovers = [
      "Application Support/\(identifier)",
      "Caches/\(identifier)",
      "HTTPStorages/\(identifier)",
      "HTTPStorages/\(identifier).binarycookies",
      "WebKit/\(identifier)",
      "Saved Application State/\(identifier).savedState",
      // Os modelos que separam as vozes do Echo. O FluidAudio os guarda numa
      // pasta dele, sem o nosso identificador — e outro app que use o pacote
      // dividiria a mesma, por isso só o modelo que o Echo baixa sai.
      "Application Support/FluidAudio/Models/speaker-diarization",
    ]
    for path in leftovers {
      try? fileManager.removeItem(at: library.appendingPathComponent(path))
    }
    removeIfEmpty(library.appendingPathComponent("Application Support/FluidAudio/Models"))
    removeIfEmpty(library.appendingPathComponent("Application Support/FluidAudio"))

    // As preferências — as do Dart (`shared_preferences`) moram no mesmo
    // domínio. Pelo `UserDefaults` primeiro, que é quem avisa o `cfprefsd`;
    // apagar só o arquivo deixaria a cópia dele em memória escrever de volta.
    UserDefaults.standard.removePersistentDomain(forName: identifier)
    UserDefaults.standard.synchronize()
    try? fileManager.removeItem(
      at: library.appendingPathComponent("Preferences/\(identifier).plist"))

    if !trashed {
      // Sem permissão para mover (uma pasta de outro usuário, um volume só de
      // leitura): o Finder mostra o aplicativo, e arrastar para o Lixo é com
      // quem pediu.
      NSWorkspace.shared.activateFileViewerSelecting([bundle])
    }

    exit(0)
  }

  private static func removeIfEmpty(_ url: URL) {
    guard let contents = try? FileManager.default.contentsOfDirectory(atPath: url.path),
          contents.filter({ $0 != ".DS_Store" }).isEmpty
    else { return }
    try? FileManager.default.removeItem(at: url)
  }

  private static func run(_ executable: String, _ arguments: [String]) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return }
    process.waitUntilExit()
  }
}
