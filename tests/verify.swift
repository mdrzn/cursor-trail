app.setActivationPolicy(.prohibited)
let shapes: [NSCursor] = [.arrow, .iBeam, .pointingHand, .openHand, .crosshair]
let screen = NSRect(x: 0, y: 0, width: 820, height: 300)
for mode in [TrailMode.size, .time] {
  for rainbow in [false, true] {
    var c = Config()
    c.ghostDuration = 1600
    c.ghostMode = mode
    c.ghostCount = 25
    c.rainbow = rainbow
    let engine = TrailEngine(c, mouse: .zero)
    var index = 0
    engine.sampler.read = { shapes[index] }
    let view = TrailView(frame: screen)
    view.screenFrame = screen
    var frame = FrameData()
    for i in 0..<20 {
      index = i / 4
      frame = engine.step(raw: CGPoint(x: 100 + i * 28, y: 140), now: 1 + Double(i) * 0.05)
      view.render(frame, c, engine.derived)
    }
    precondition(frame.ghosts.count == 20)
    for i in 0..<20 {
      let item = frame.ghosts[i].2
      precondition(item.art.cursor === shapes[i / 4])
      precondition(item.images.count == (rainbow ? 32 : 1))
      precondition(item === frame.ghosts[4 * (i / 4)].2)
      let layer = view.ghostLayers[i]
      precondition(layer.bounds.size == item.art.size)
      precondition(abs(layer.anchorPoint.x * item.art.size.width - item.art.hotSpot.x) < 0.001)
    }
    engine.sampler.read = { nil }
    let last = engine.step(raw: CGPoint(x: 801, y: 36), now: 2.1)
    precondition(last.ghosts.isEmpty)
  }
}
print("Cursor shapes, tint, cache, hotspots and missing cursor OK")
var m = Config().applying("motion", saved: [:])
m.followCursor = false
let sim = TrailEngine(m, mouse: .zero)
var frame = FrameData()
for i in 1...1800 {
  let t = Double(i) / 120
  frame = sim.step(raw: CGPoint(x: 300 + 210 * sin(10 * t), y: 150 + 95 * sin(12 * t)), now: t)
  precondition(frame.ghosts.count <= 110)
  precondition(frame.ghosts.allSatisfy { $0.1 >= 0 && $0.1 <= 1 })
}
precondition(!frame.ghosts.isEmpty)
precondition(sim.step(raw: sim.lastMouse, now: 15.3).ghosts.isEmpty)
precondition(sim.step(raw: CGPoint(x: 1800, y: 200), now: 15.32).ghosts.isEmpty)
var queue = GhostBuffer()
for i in 0..<4000 { queue.append(Sample(p: .zero, t: Double(i))) }
precondition(queue.count == 1280 && queue[0].t == 2720 && queue.last!.t == 3999)
print("Motion interpolation, fade, discontinuities and ring buffer OK")
var c = Config()
c.skipText = true
let sampler = CursorSampler(c)
sampler.read = { NSCursor.iBeam }
_ = sampler.sample(1)
precondition(sampler.suppressed)
for id in Library.presets {
  let v = try Library.validated(JSONEncoder().encode(c.applying(id, saved: [:])))
  precondition(v.preset == id && v.skipText)
}
let overlay = TrailView(frame: screen)
overlay.screenFrame = screen
c.halo = true
c.dragHighlight = true
overlay.highlight(CGPoint(x: 25, y: 50), drag: true, c: c)
precondition(!overlay.haloLayer.isHidden)
overlay.highlight(nil, drag: false, c: c)
precondition(overlay.haloLayer.isHidden)
overlay.pulse(.zero, color: RGB(hex: c.leftColor).cg(1), radius: 30)
precondition(overlay.layer!.sublayers!.contains { $0.name == "pulse" })
RunLoop.main.run(until: Date().addingTimeInterval(0.65))
precondition(!overlay.layer!.sublayers!.contains { $0.name == "pulse" })
print("Exclusions, presets, halo and drag OK")
if CommandLine.arguments.contains("--ui") {
  var pref = Config().applying("motion", saved: [:])
  pref.clicks = true
  Store.shared.c = pref
  func capture<V: View>(_ view: V, _ name: String) {
    let host = NSHostingView(rootView: view)
    let w = NSWindow(
      contentRect: NSRect(origin: NSPoint(x: -15000, y: -10000), size: host.fittingSize),
      styleMask: .borderless, backing: .buffered, defer: false)
    w.appearance = NSAppearance(named: .darkAqua)
    w.backgroundColor = .windowBackgroundColor
    w.contentView = host
    w.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    let out = URL(fileURLWithPath: ".git/" + name + ".png")
    try! rep.representation(using: .png, properties: [:])!.write(to: out)
    w.orderOut(nil)
  }
  capture(Palette(), "palette")
  capture(SettingsView(), "settings")
}

let original=Config()
var imported=original
imported.rules=["test.app":"off"]
imported.hotkeyEnabled=true
imported.clicks=true
let safe=original.applying("sample",saved:["sample":imported])
precondition(safe.rules.isEmpty && !safe.hotkeyEnabled && safe.clicks)
imported.exposure=0
let invalid=try JSONEncoder().encode(imported)
precondition((try? Library.validated(invalid)) == nil)
let output=TrailView(frame:screen)
output.screenFrame=screen
let model=TrailEngine(m,mouse:CGPoint(x:100,y:120))
var next=FrameData()
for i in 1...15 {
  next=model.step(raw:CGPoint(x:100+i*7,y:120),now:Double(i)/120)
}
output.render(next,m,model.derived)
precondition(output.ghostLayers.contains{!$0.isHidden})
output.screenFrame=screen.offsetBy(dx:1500,dy:0)
output.render(next,m,model.derived)
precondition(output.ghostLayers.allSatisfy{$0.isHidden})
print("Import bounds, global settings and off-screen cleanup OK")
for screen in NSScreen.screens {
  let area=screen.visibleFrame
  for x in [area.minX,area.midX,area.maxX] {
    for h:CGFloat in [450,500,580,2500] {
      let rect=TrailPanel.placement(NSRect(x:x,y:area.maxY,width:0,height:0),visible:area,height:h)
      precondition(area.contains(rect) && rect.maxY == floor(area.maxY-8))
    }
  }
}
print("Palette placement OK on",NSScreen.screens.count,"screens")
