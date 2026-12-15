import AppKit
import IOKit.ps
import SwiftUI
import UniformTypeIdentifiers

func tr(_ it: String, _ en: String) -> String {
  (Locale.preferredLanguages.first ?? "it").hasPrefix("it") ? it : en
}

enum Library {
  static let presets = ["motion", "classic", "rainbow", "minimal", "neon", "present"]
  static let key = "CursorTrail.presets"
  static func load() -> [String: Config] {
    guard let d = UserDefaults.standard.data(forKey: key) else { return [:] }
    return (try? JSONDecoder().decode([String: Config].self, from: d)) ?? [:]
  }
  static func save(_ values: [String: Config]) {
    if let d = try? JSONEncoder().encode(values) { UserDefaults.standard.set(d, forKey: key) }
  }
  static func title(_ id: String) -> String {
    switch id {
    case "motion": return "Motion Blur"
    case "classic": return "Windhawk Classic"
    case "rainbow": return tr("Arcobaleno", "Rainbow")
    case "minimal": return "Minimal"
    case "neon": return "Neon"
    case "present": return tr("Presentazione", "Presentation")
    case "off": return tr("Disattivato", "Disabled")
    case "custom": return tr("Personalizzato", "Custom")
    default: return id
    }
  }
  static func validated(_ data: Data) throws -> Config {
    let c = try JSONDecoder().decode(Config.self, from: data)
    guard data.count < 32768, (20...160).contains(c.exposure), (30...220).contains(c.blurLength),
      (10...150).contains(c.blurStrength), (2...512).contains(c.ghostCount),
      (20...5000).contains(c.lineLength), (20...5000).contains(c.lineDuration),
      (20...5000).contains(c.ghostDuration), (0...10000).contains(c.ghostTimeout),
      (0...10000).contains(c.lineTimeout), (0...200).contains(c.ghostSpacing),
      (0...100).contains(c.ghostBlend), (0...100).contains(c.lineBlend),
      (0.05...3).contains(c.rainbowSpeed), (0...3000).contains(c.minSpeed),
      (12...80).contains(c.clickRadius), (1...50).contains(c.haloOpacity),
      !c.lineColors.isEmpty, c.lineColors.count <= 64, c.ghostColors.count <= 64,
      [c.lineWidths, c.lineOpacities, c.ghostSizes, c.ghostOpacities].allSatisfy({
        $0.count < 512
          && $0.split(separator: ",").allSatisfy { v in
            guard let d = Double(v.trimmingCharacters(in: .whitespaces)) else { return false }
            return d.isFinite && abs(d) <= 512
          }
      })
    else { throw CocoaError(.fileReadCorruptFile) }
    return c
  }
}
extension Config {
  func applying(_ id: String, saved: [String: Config]) -> Config {
    var v = Config()
    switch id {
    case "motion":
      v.style = .motion
      v.minSpeed = 60
    case "classic":
      v.ghostSpacing = 7
      v.ghostDuration = 210
      v.ghostSizes = "1,0.85"
      v.ghostOpacities = "60,0"
    case "rainbow":
      v.rainbow = true
      v.ghostDuration = 330
      v.ghostSpacing = 0
    case "minimal":
      v.style = .line
      v.lineDuration = 145
      v.lineWidths = "2,0.5"
      v.lineColors = ["8E9BAE"]
      v.lineOpacities = "65,0"
    case "neon":
      v.style = .line
      v.lineWidths = "6,3,1"
      v.lineDuration = 380
      v.lineColors = ["60FFF8", "4D79FF", "BF5EFF"]
      v.lineOpacities = "98,75,0"
    case "present":
      v.style = .motion
      v.exposure = 46
      v.clicks = true
      v.dragHighlight = true
      v.halo = true
      v.clickRadius = 38
      v.leftColor = "FFBF36"
    default:
      guard let value = saved[id] else { return self }
      v = value
    }
    // Never let a shared preset change shortcuts, app rules or energy preferences.
    v.preset = id
    v.enabled = enabled
    v.rules = rules
    v.offsetX = offsetX
    v.offsetY = offsetY
    v.alwaysOnTop = alwaysOnTop
    v.hotkeyEnabled = hotkeyEnabled
    v.hotkeyKey = hotkeyKey
    v.hotkeyCmd = hotkeyCmd
    v.hotkeyOpt = hotkeyOpt
    v.hotkeyCtrl = hotkeyCtrl
    v.hotkeyShift = hotkeyShift
    v.hotkeyAnimate = hotkeyAnimate
    v.locate = locate
    v.skipFullscreen = skipFullscreen
    v.skipText = skipText
    v.skipHands = skipHands
    v.skipCrosshair = skipCrosshair
    v.hideMissing = hideMissing
    v.adaptive = adaptive
    v.batterySaver = batterySaver
    v.fps = fps
    if Library.presets.contains(id) && id != "present" {
      v.clicks = clicks
      v.doublePulse = doublePulse
      v.dragHighlight = dragHighlight
      v.clickRadius = clickRadius
      v.leftColor = leftColor
      v.rightColor = rightColor
      v.haloOpacity = haloOpacity
    }
    return v
  }
}

extension Store {
  func remember(_ value: Config, suggestion: String) {
    let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
    input.stringValue = suggestion
    let alert = NSAlert()
    alert.messageText = tr("Salva preset", "Save preset")
    alert.accessoryView = input
    alert.addButton(withTitle: tr("Salva", "Save"))
    alert.addButton(withTitle: tr("Annulla", "Cancel"))
    alert.window.initialFirstResponder = input
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let name = String(input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50))
    guard !name.isEmpty, !Library.presets.contains(name), !["off", "custom"].contains(name),
      saved[name] == nil
    else {
      alert.messageText = tr("Scegli un nome nuovo.", "Choose a different name.")
      alert.accessoryView = nil
      alert.runModal()
      return
    }
    var preset = value
    preset.rules = [:]
    preset.preset = name
    saved[name] = preset
    c = c.applying(name, saved: saved)
  }
  func exportPreset() {
    let p = NSSavePanel()
    p.allowedContentTypes = [.json]
    p.nameFieldStringValue = "CursorTrail.json"
    guard p.runModal() == .OK, let url = p.url else { return }
    do {
      var safe = Config().applying("export", saved: ["export": c])
      safe.preset = "custom"
      let data = try JSONEncoder().encode(safe)
      _ = try Library.validated(data)
      try data.write(to: url, options: .atomic)
    } catch { NSAlert(error: error).runModal() }
  }
  func importPreset() {
    let p = NSOpenPanel()
    p.allowedContentTypes = [.json]
    guard p.runModal() == .OK, let url = p.url else { return }
    do {
      let f = try FileHandle(forReadingFrom: url)
      defer { try? f.close() }
      let data = try f.read(upToCount: 32769) ?? Data()
      guard data.count < 32768 else { throw CocoaError(.fileReadTooLarge) }
      remember(
        try Library.validated(data), suggestion: url.deletingPathExtension().lastPathComponent)
    } catch { NSAlert(error: error).runModal() }
  }
}

enum CursorFilter {
  static let text = [NSCursor.iBeam, .iBeamCursorForVerticalLayout]
  static let hands = [NSCursor.openHand, .closedHand, .pointingHand]
  static func blocks(_ cursor: NSCursor, _ data: Data, _ c: Config) -> Bool {
    let tests =
      (c.skipText ? text : []) + (c.skipHands ? hands : [])
      + (c.skipCrosshair ? [NSCursor.crosshair] : [])
    return tests.contains {
      $0 === cursor || ($0.image.size == cursor.image.size && $0.image.tiffRepresentation == data)
    }
  }
  static func transparent(_ cursor: NSCursor) -> Bool {
    guard let image = CursorArt(cursor).bitmap(), let data = image.ctx.data else { return false }
    for i in 0..<(image.w * image.h) where data.load(fromByteOffset: i * 4 + 3, as: UInt8.self) > 0
    { return false }
    return true
  }
}

extension App {
  func refresh(force: Bool = false) {
    let old = cfg
    let rule = store.c.rules[appID] ?? ""
    let next = store.c.applying(rule, saved: store.saved)
    let paused = rule == "off" || (next.skipFullscreen && fullscreen)
    guard force || paused != blocked || next != cfg else { return }
    blocked = paused
    effective = next
    dragging = false
    for view in views {
      view.highlight(nil, drag: false, c: next)
      view.layer?.sublayers?.filter { $0.name == "pulse" }.forEach { $0.removeFromSuperlayer() }
    }
    store.status = paused ? tr("In pausa", "Paused") : (rule.isEmpty ? "" : Library.title(rule))
    configChanged(from: old)
    if paused || !next.enabled {
      link?.isPaused = true
    } else if next.halo {
      views.forEach { $0.highlight(NSEvent.mouseLocation, drag: false, c: next) }
    }
  }
  func checkContext() {
    let front = NSWorkspace.shared.frontmostApplication
    let id = front?.bundleIdentifier ?? ""
    if id != appID {
      appID = id
      store.currentApp = id
      refresh()
    }
    let now = CACurrentMediaTime()
    if now - lastPower > 15 {
      lastPower = now
      let blob = IOPSCopyPowerSourcesInfo().takeRetainedValue()
      let battery =
        IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() as String? == "Battery Power"
      if battery != onBattery {
        onBattery = battery
        applyFps()
      }
    }
    if store.c.skipFullscreen {
      let opts = NSApp.currentSystemPresentationOptions
      let full =
        opts.contains(.fullScreen) || opts.contains(.hideMenuBar) && opts.contains(.hideDock)
      if full != fullscreen {
        fullscreen = full
        refresh()
      }
    } else {
      fullscreen = false
    }
  }
  func adjustRate(_ p: CGPoint, _ now: Double) {
    guard now - lastRate > 0.2 else { return }
    lastRate = now
    let speed =
      hypot(p.x - engine.lastMouse.x, p.y - engine.lastMouse.y)
      / max(1.0 / 240, now - engine.lastFrameAt)
    let next = slow ? speed < 310 : speed < 140
    if slow != next {
      slow = next
      applyFps()
    }
  }
  func installEffects() {
    let clicks: NSEvent.EventTypeMask = [
      .leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp, .leftMouseDragged,
      .rightMouseDragged,
    ]
    if let m = NSEvent.addGlobalMonitorForEvents(
      matching: clicks, handler: { [weak self] in self?.mouse($0) })
    {
      monitors.append(m)
    }
    if let m = NSEvent.addLocalMonitorForEvents(
      matching: clicks,
      handler: { [weak self] e in
        self?.mouse(e)
        return e
      })
    {
      monitors.append(m)
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(frontChanged), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
    checkContext()
  }
  @objc func frontChanged() { checkContext() }
  func mouse(_ e: NSEvent) {
    guard cfg.enabled && !blocked else { return }
    let down = e.type == .leftMouseDown || e.type == .rightMouseDown
    let drag = e.type == .leftMouseDragged || e.type == .rightMouseDragged
    if drag != dragging {
      dragging = drag
      views.forEach { $0.highlight(NSEvent.mouseLocation, drag: drag, c: cfg) }
    }
    guard down && cfg.clicks && !engine.sampler.suppressed else { return }
    let p = NSEvent.mouseLocation
    let color = RGB(hex: e.type == .rightMouseDown ? cfg.rightColor : cfg.leftColor).cg(1)
    for v in views where v.screenFrame.insetBy(dx: -90, dy: -90).contains(p) {
      v.pulse(p, color: color, radius: cfg.clickRadius)
      if cfg.doublePulse && e.clickCount == 2 {
        v.pulse(p, color: color, radius: cfg.clickRadius * 0.78, delay: 0.09)
      }
    }
  }
  // Inspect the modifier bit only. No keystroke tracking or permission prompt.
  func pollControl() {
    guard cfg.locate && cfg.enabled && !blocked else { return }
    let ctrl = NSEvent.modifierFlags.contains(.control)
    if ctrl && !controlDown {
      let t = CACurrentMediaTime()
      if t - lastControl < 0.5 {
        let p = NSEvent.mouseLocation
        for v in views where v.screenFrame.contains(p) {
          v.pulse(p, color: RGB(hex: cfg.leftColor).cg(1), radius: 95)
          v.pulse(p, color: RGB(hex: cfg.leftColor).cg(1), radius: 70, delay: 0.1)
        }
        lastControl = -10
      } else {
        lastControl = t
      }
    }
    controlDown = ctrl
  }
  func monitorControl() {
    controlTimer?.invalidate()
    controlTimer = nil
    if cfg.locate && cfg.enabled && !blocked {
      controlTimer = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { [weak self] _ in
        self?.pollControl()
      }
    }
  }
}
