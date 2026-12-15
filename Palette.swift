import AppKit
import SwiftUI

extension App {
  @objc func showPalette() {
    guard let button = statusItem.button else { return }
    if NSApp.currentEvent?.type == .rightMouseUp
      || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    {
      popover.close()
      classic.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
      return
    }
    if popover.isShown {
      popover.close()
      return
    }
    popover.show(button)
  }
}

// SwiftUI changes the content height when switching styles. Keep the top edge
// fixed in screen coordinates, including displays to the left of the main one.
final class FloatingWindow: NSPanel {
  override var canBecomeKey: Bool { true }
}
final class TrailPanel {
  private let panel = FloatingWindow(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  private var monitors: [Any] = []
  private var usable = NSRect.zero
  private var anchor = NSRect.zero
  private var generation = 0
  var isShown: Bool { panel.isVisible }
  init() {
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.level = .popUpMenu
    panel.hasShadow = true
    panel.collectionBehavior = [.transient, .fullScreenAuxiliary, .moveToActiveSpace]
  }
  static func placement(_ a: NSRect, visible: NSRect, height: CGFloat) -> NSRect {
    let area = visible.insetBy(dx: 8, dy: 8)
    let top = floor(min(area.maxY, max(area.minY + 1, a.minY - 7)))
    let w = min(354, area.width)
    let h = min(ceil(height), top - area.minY)
    let x = floor(max(area.minX, min(a.midX - w / 2, area.maxX - w)))
    return NSRect(x: x, y: top - h, width: w, height: h)
  }
  private func resize(_ height: CGFloat) {
    let frame = Self.placement(anchor, visible: usable, height: height)
    if panel.frame != frame { panel.setFrame(frame, display: true) }
  }
  func show(_ button: NSStatusBarButton) {
    guard let host = button.window, let primary = host.screen ?? NSScreen.main else { return }
    let pt = NSEvent.mouseLocation
    let clicked = NSApp.currentEvent?.type == .leftMouseUp
    let screen =
      clicked ? NSScreen.screens.first(where: { $0.frame.contains(pt) }) ?? primary : primary
    usable = screen.visibleFrame
    let rect = host.convertToScreen(button.convert(button.bounds, to: nil))
    let x = clicked && !rect.insetBy(dx: -2, dy: -2).contains(pt) ? pt.x : rect.midX
    let barHeight = max(NSStatusBar.system.thickness, button.bounds.height)
    anchor = NSRect(x: x, y: screen.frame.maxY - barHeight, width: 0, height: barHeight)
    generation += 1
    let token = generation
    resize(500)
    let content = ScrollView(.vertical) {
      Palette().fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { [weak self] h in
          DispatchQueue.main.async {
            guard let self, self.generation == token, h > 0 else { return }
            self.resize(h)
          }
        }
    }
    .scrollBounceBehavior(.basedOnSize)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    .clipShape(RoundedRectangle(cornerRadius: 18))
    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.secondary.opacity(0.22)))
    let v = NSHostingView(rootView: content)
    v.sizingOptions = []
    v.frame = NSRect(origin: .zero, size: panel.frame.size)
    panel.contentView = v
    panel.makeKeyAndOrderFront(nil)
    let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    if let m = NSEvent.addGlobalMonitorForEvents(
      matching: clicks, handler: { [weak self] _ in self?.close() })
    {
      monitors.append(m)
    }
    if let m = NSEvent.addLocalMonitorForEvents(
      matching: clicks.union(.keyDown),
      handler: { [weak self, weak button] e in
        guard let self else { return e }
        if e.type == .keyDown {
          if self.panel.isKeyWindow && e.keyCode == 53 {
            self.close()
            return nil
          }
        } else if e.window !== self.panel && e.window !== button?.window
          && e.window?.level != .popUpMenu
        {
          self.close()
        }
        return e
      })
    {
      monitors.append(m)
    }
  }
  func close() {
    generation += 1
    monitors.forEach { NSEvent.removeMonitor($0) }
    monitors.removeAll()
    panel.orderOut(nil)
    panel.contentView = nil
  }
}

struct LivePreview: NSViewRepresentable {
  var config: Config
  func makeNSView(context: Context) -> DemoView {
    DemoView(frame: NSRect(x: 0, y: 0, width: 320, height: 100))
  }
  func updateNSView(_ v: DemoView, context: Context) { v.update(config) }
  static func dismantleNSView(_ v: DemoView, coordinator: ()) { v.timer?.invalidate() }
}

final class DemoView: NSView {
  let trail = TrailView(frame: .zero)
  var timer: Timer?
  var engine = TrailEngine(Config(), mouse: .zero)
  let pointer = CALayer()
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    addSubview(trail)
    let art = CursorArt.arrow
    pointer.contents = art.original
    pointer.bounds = CGRect(origin: .zero, size: art.size)
    pointer.anchorPoint = CGPoint(
      x: art.hotSpot.x / art.size.width, y: 1 - art.hotSpot.y / art.size.height)
    layer?.addSublayer(pointer)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    trail.frame = bounds
    trail.screenFrame = bounds
  }
  override func viewDidMoveToWindow() {
    timer?.invalidate()
    timer = nil
    guard window != nil else { return }
    let t = Timer(timeInterval: 1 / 40, repeats: true) { [weak self] _ in self?.animate() }
    timer = t
    RunLoop.main.add(t, forMode: .common)
  }
  func update(_ value: Config) {
    var c = value
    c.enabled = true
    c.followCursor = false
    c.skipHands = false
    c.skipText = false
    c.skipCrosshair = false
    c.offsetX = 0
    c.offsetY = 0
    if c != engine.cfg { engine.cfg = c }
  }
  func animate() {
    guard window?.isVisible == true, bounds.width > 0 else { return }
    let now = CACurrentMediaTime()
    let u = now * 2.65
    let p = CGPoint(
      x: bounds.width * (0.5 + 0.41 * sin(u)), y: bounds.height * (0.52 + 0.26 * sin(2 * u)))
    let f = engine.step(raw: p, now: now)
    trail.render(f, engine.cfg, engine.derived)
    trail.highlight(p, drag: false, c: engine.cfg)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    pointer.position = p
    CATransaction.commit()
  }
}

struct Palette: View {
  @ObservedObject var s = Store.shared
  var accent: Color { Color(red: 0.49, green: 0.39, blue: 0.98) }
  var body: some View {
    VStack(spacing: 13) {
      HStack {
        Image(systemName: "cursorarrow.motionlines").font(.system(size: 18, weight: .medium))
        Text("CursorTrail").font(.system(size: 17, weight: .semibold))
        Spacer()
        if !s.status.isEmpty {
          Text(s.status).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        Toggle("", isOn: $s.c.enabled).labelsHidden().toggleStyle(.switch)
      }
      LivePreview(config: s.c).frame(height: 100)
        .background(
          LinearGradient(
            colors: [
              Color(red: 0.18, green: 0.21, blue: 0.36), Color(red: 0.48, green: 0.56, blue: 0.73),
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .topLeading) {
          Text(tr("ANTEPRIMA", "PREVIEW")).tracking(1).font(.system(size: 9, weight: .bold))
            .foregroundStyle(.white.opacity(0.75)).padding(10)
        }
      HStack {
        Menu {
          ForEach(Library.presets + s.saved.keys.sorted(), id: \.self) { id in
            Button(Library.title(id)) { s.c = s.c.applying(id, saved: s.saved) }
          }
        } label: {
          Label(Library.title(s.c.preset), systemImage: "square.stack")
        }
        .menuStyle(.borderlessButton).tint(.primary).fontWeight(.semibold)
        Button {
          appDelegate.popover.close()
          NSApp.activate()
          s.remember(s.c, suggestion: tr("Il mio preset", "My preset"))
        } label: {
          Image(systemName: "plus.circle")
        }.help(tr("Salva preset", "Save preset"))
      }.buttonStyle(.plain)
      Picker(
        "",
        selection: Binding(
          get: { s.c.style },
          set: {
            s.c.style = $0
            s.c.preset = "custom"
          })
      ) {
        Text("Motion Blur").tag(Style.motion)
        Text(tr("Fantasmi", "Ghosts")).tag(Style.ghost)
        Text(tr("Linea", "Line")).tag(Style.line)
      }.labelsHidden().pickerStyle(.segmented)
      if s.c.style == .motion {
        adjust(tr("Esposizione", "Exposure"), $s.c.exposure, 20...160, "ms")
        adjust(tr("Intensità", "Strength"), $s.c.blurStrength, 10...150, "%")
      } else if s.c.style == .ghost {
        adjust(tr("Durata", "Duration"), $s.c.ghostDuration, 20...5000, "ms")
        adjust(tr("Distanza", "Spacing"), $s.c.ghostSpacing, 0...200, "pt")
        list(tr("Dimensione", "Size"), $s.c.ghostSizes)
        list(tr("Opacità", "Opacity"), $s.c.ghostOpacities)
      } else {
        adjust(tr("Durata", "Duration"), $s.c.lineDuration, 20...5000, "ms")
        list(tr("Spessore", "Width"), $s.c.lineWidths)
        list(tr("Opacità", "Opacity"), $s.c.lineOpacities)
      }
      Divider()
      if s.c.style != .line {
        option("cursorarrow", tr("Segui il cursore", "Follow cursor"), $s.c.followCursor)
      }
      option("rainbow", tr("Arcobaleno", "Rainbow"), $s.c.rainbow)
      option("cursorarrow.click.2", tr("Mostra i clic", "Show clicks"), $s.c.clicks)
      option("circle.dotted", tr("Alone", "Halo"), $s.c.halo)
      Divider()
      HStack {
        Button {
          appDelegate.popover.close()
          appDelegate.openSettings()
        } label: {
          Label(tr("Impostazioni…", "Settings…"), systemImage: "gearshape")
        }
        Spacer()
        Button {
          NSApp.terminate(nil)
        } label: {
          Image(systemName: "power")
        }.help(tr("Esci", "Quit"))
      }.buttonStyle(.plain).foregroundStyle(.secondary)
    }.padding(17).frame(width: 354).tint(accent)
  }
  func option(_ icon: String, _ title: String, _ value: Binding<Bool>) -> some View {
    HStack {
      Image(systemName: icon).frame(width: 18).foregroundStyle(.secondary)
      Text(title)
      Spacer()
      Toggle("", isOn: value).labelsHidden().controlSize(.small).toggleStyle(.switch)
    }
  }
  func adjust(_ title: String, _ b: Binding<Double>, _ range: ClosedRange<Double>, _ unit: String)
    -> some View
  {
    HStack {
      Text(title).frame(width: 85, alignment: .leading)
      Slider(value: b, in: range, step: 1).controlSize(.small)
      Text("\(Int(b.wrappedValue)) \(unit)").font(.caption.monospacedDigit()).foregroundStyle(
        .secondary
      ).frame(width: 60, alignment: .trailing)
    }
  }
  func list(_ title: String, _ b: Binding<String>) -> some View {
    HStack {
      Text(title)
      Spacer()
      TextField("", text: b).multilineTextAlignment(.trailing).frame(width: 128)
    }
  }
}

struct InteractionSettings: View {
  @ObservedObject var s = Store.shared
  var body: some View {
    Form {
      Section(tr("Clic", "Clicks")) {
        Toggle(tr("Mostra un anello al clic", "Show a ring on click"), isOn: $s.c.clicks)
        Toggle(
          tr("Secondo anello al doppio clic", "Second ring on double-click"), isOn: $s.c.doublePulse
        )
        ColorPicker(
          tr("Sinistro e alone", "Left click and halo"), selection: hexColor($s.c.leftColor),
          supportsOpacity: false)
        ColorPicker(
          tr("Destro", "Right click"), selection: hexColor($s.c.rightColor), supportsOpacity: false)
        LabeledContent(tr("Raggio", "Radius")) {
          Slider(value: $s.c.clickRadius, in: 12...80, step: 1)
          Text("\(Int(s.c.clickRadius)) pt").monospacedDigit()
        }
      }
      Section(tr("Visibilità", "Visibility")) {
        Toggle(tr("Evidenzia il trascinamento", "Highlight drags"), isOn: $s.c.dragHighlight)
        Toggle(tr("Alone permanente", "Persistent halo"), isOn: $s.c.halo)
        LabeledContent(tr("Opacità alone", "Halo opacity")) {
          Slider(value: $s.c.haloOpacity, in: 1...50, step: 1)
          Text("\(Int(s.c.haloOpacity))%")
        }
        Toggle(
          tr(
            "Trova il puntatore premendo due volte Control",
            "Press Control twice to find the pointer"), isOn: $s.c.locate)
      }
      Section(tr("Preset personali", "Saved presets")) {
        HStack {
          Button(tr("Salva come…", "Save as…")) {
            s.remember(s.c, suggestion: tr("Il mio preset", "My preset"))
          }
          Button(tr("Importa…", "Import…")) { s.importPreset() }
          Button(tr("Esporta…", "Export…")) { s.exportPreset() }
        }
        ForEach(s.saved.keys.sorted(), id: \.self) { key in
          HStack {
            Text(key)
            Spacer()
            Button(tr("Applica", "Apply")) { s.c = s.c.applying(key, saved: s.saved) }
            Button(role: .destructive) {
              s.c.rules = s.c.rules.filter { $0.value != key }
              if s.c.preset == key { s.c.preset = "custom" }
              s.saved[key] = nil
            } label: {
              Image(systemName: "trash")
            }.disabled(key == "Prima di Motion")
          }
        }
      }
    }.formStyle(.grouped)
  }
}

struct RulesSettings: View {
  @ObservedObject var s = Store.shared
  var body: some View {
    Form {
      Section {
        Toggle(tr("Pausa a schermo intero", "Pause in full screen"), isOn: $s.c.skipFullscreen)
        Toggle(
          tr("Nascondi se il cursore non è disponibile", "Hide when cursor is unavailable"),
          isOn: $s.c.hideMissing)
        Toggle(tr("Escludi cursori di testo", "Exclude text cursors"), isOn: $s.c.skipText)
        Toggle(tr("Escludi cursori a mano", "Exclude hand cursors"), isOn: $s.c.skipHands)
        Toggle(tr("Escludi il mirino", "Exclude crosshairs"), isOn: $s.c.skipCrosshair)
      } header: {
        Text(tr("Rilevamento", "Detection"))
      } footer: {
        Text(
          tr(
            "Il rilevamento dipende da macOS e dall’app. Per i giochi puoi impostare una regola dedicata.",
            "Detection depends on macOS and the app. You can set individual rules for games."))
      }
      Section(tr("Profili per app", "App profiles")) {
        Button(tr("Scegli applicazione…", "Choose application…")) {
          let p = NSOpenPanel()
          p.allowedContentTypes = [.applicationBundle]
          p.directoryURL = URL(fileURLWithPath: "/Applications")
          if p.runModal() == .OK, let url = p.url, let id = Bundle(url: url)?.bundleIdentifier {
            s.c.rules[id] = "off"
          }
        }
        ForEach(s.c.rules.keys.sorted(), id: \.self) { id in
          HStack {
            Text(id).lineLimit(1).truncationMode(.middle).help(id)
            Spacer()
            Picker(
              "", selection: Binding(get: { s.c.rules[id] ?? "off" }, set: { s.c.rules[id] = $0 })
            ) {
              ForEach(["off"] + Library.presets + s.saved.keys.sorted(), id: \.self) { key in
                Text(Library.title(key)).tag(key)
              }
            }.labelsHidden().frame(width: 180)
            Button {
              s.c.rules[id] = nil
            } label: {
              Image(systemName: "minus.circle")
            }.buttonStyle(.plain)
          }
        }
      }
    }.formStyle(.grouped)
  }
}
