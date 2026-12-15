// CursorTrail: scia del puntatore per macOS, ispirata al mod Windhawk "Cursor Trail".
// Finestre trasparenti sopra tutti gli schermi, che ignorano i clic. La scia e' fatta di
// livelli Core Animation (niente bitmap ridisegnate dalla CPU) e il disegno si ferma
// quando non c'e' niente da animare.
import AppKit
import SwiftUI
import QuartzCore
import Carbon.HIToolbox

// ================================================================ configurazione
enum Style: String, Codable, CaseIterable { case line, ghost, motion }
enum TrailMode: String, Codable, CaseIterable { case time, size }
enum ReplaceMode: String, Codable, CaseIterable { case auto, whole, custom }

// Valori predefiniti = quelli del mod Windhawk (tranne lo stile, che parte da "fantasmi")
struct Config: Codable, Equatable {
    var enabled = true
    var style: Style = .ghost
    // Linea
    var lineMode: TrailMode = .time
    var lineDuration = 500.0          // ms
    var lineLength = 2000.0           // punti (modalita' lunghezza)
    var lineTimeout = 2000.0          // ms di inattivita' prima di sfumare (0 = sempre visibile)
    var lineWidths = "2,1"            // testa -> coda
    var lineColors = ["00A2FF", "8B00FF"]
    var lineBlend = 100.0             // % di sfumatura tra un colore e l'altro
    var lineOpacities = "100,80"
    // Copie fantasma
    var ghostMode: TrailMode = .time
    var followCursor = true
    var exposure=62.0, blurStrength=78.0, blurLength=126.0
    var clicks=false, doublePulse=true, dragHighlight=false, halo=false, locate=false
    var leftColor="46B6FF", rightColor="FF8465", clickRadius=32.0, haloOpacity=12.0
    var skipText=false, skipHands=false, skipCrosshair=false, hideMissing=true
    var skipFullscreen=false, adaptive=true, batterySaver=true
    var rules=[String:String]()
    var preset="custom"
    var ghostDuration = 300.0
    var ghostCount = 20.0
    var ghostTimeout = 2000.0
    var ghostSpacing = 10.0           // 0 = automatica
    var ghostSizes = "1,0"
    var ghostOpacities = "50,20"
    var ghostColors: [String] = []    // vuoto = colori originali del cursore
    var ghostBlend = 100.0
    var ghostReplace: ReplaceMode = .auto
    var ghostCustomColor = "FFFFFF"
    // Effetti
    var rainbow = false
    var rainbowSpeed = 0.5            // giri di colore al secondo
    var minSpeed = 0.0                // punti/secondo sotto cui la scia non cresce
    // Generale
    var offsetX = 0.0, offsetY = 0.0
    var alwaysOnTop = true
    var fps = 0.0                     // 0 = frequenza dello schermo
    var hotkeyEnabled = false
    var hotkeyKey = "T"
    var hotkeyCtrl = true, hotkeyOpt = true, hotkeyShift = false, hotkeyCmd = false
    var hotkeyAnimate = true

    // Carica unendo il salvato ai predefiniti: le chiavi nuove non azzerano il resto
    static func load() -> Config {
        let base = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(Config()))) as? [String: Any] ?? [:]
        let saved = UserDefaults.standard.data(forKey: "config")
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let merged = base.merging(saved) { _, new in new }
        guard let data = try? JSONSerialization.data(withJSONObject: merged),
              let c = try? JSONDecoder().decode(Config.self, from: data) else { return Config() }
        return c
    }
    func save() { if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: "config") } }
}

final class Store: ObservableObject {
    static let shared = Store()
    @Published var c = Config.load() {
        didSet { if c != oldValue { c.save(); onChange?(oldValue) } }
    }
    @Published var launchAtLogin = LoginItem.isOn {
        didSet { LoginItem.set(launchAtLogin) }
    }
    @Published var saved: [String:Config] = Library.load() {didSet {Library.save(saved)}}
    @Published var currentApp = ""
    @Published var status = ""
    var onChange: ((Config) -> Void)?
}

// Avvio al login tramite LaunchAgent utente (non serve copiare l'app in /Applicazioni)
enum LoginItem {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/LaunchAgents/local.cursortrail.plist")
    static var isOn: Bool { FileManager.default.fileExists(atPath: url.path) }
    static func set(_ on: Bool) {
        if on, let exe = Bundle.main.executablePath {
            let plist: [String: Any] = ["Label": "local.cursortrail", "ProgramArguments": [exe],
                                        "RunAtLoad": true, "LimitLoadToSessionType": "Aqua"]
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            (plist as NSDictionary).write(to: url, atomically: true)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }
}

// ================================================================ colori e rampe
struct RGB: Equatable {
    var r, g, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        if s.count == 6, let v = UInt32(s, radix: 16) {
            self.init(Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
        } else { self.init(0, 0, 0) }            // come il mod: valore non valido = nero
    }
    static func hue(_ h: Double) -> RGB {
        let c = NSColor(hue: CGFloat(h - floor(h)), saturation: 1, brightness: 1, alpha: 1).usingColorSpace(.sRGB)!
        return RGB(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
    }
    func mix(_ o: RGB, _ f: Double) -> RGB { RGB(r + (o.r - r) * f, g + (o.g - g) * f, b + (o.b - b) * f) }
    func cg(_ a: Double) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    var hex: String { String(format: "%02X%02X%02X", Int(r * 255 + 0.5), Int(g * 255 + 0.5), Int(b * 255 + 0.5)) }
}

func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

// Valori "testa -> coda" a quote uguali, come nel mod: il valore i sta a i/(n-1).
// blend = % di ogni passaggio dedicata alla sfumatura (0 = fasce nette).
func rampIndex(_ n: Int, _ t: Double, blend: Double = 100) -> (Int, Int, Double) {
    guard n > 1 else { return (0, 0, 0) }
    let x = min(max(t, 0), 1) * Double(n - 1)
    let i = min(Int(x), n - 2), u = x - Double(i), w = blend / 100
    let f = w <= 0 ? (u < 0.5 ? 0 : 1) : min(max((u - (1 - w) / 2) / w, 0), 1)
    return (i, i + 1, f)
}
func ramp(_ v: [Double], _ t: Double) -> Double {
    guard !v.isEmpty else { return 0 }
    let (i, j, f) = rampIndex(v.count, t); return lerp(v[i], v[j], f)
}
func ramp(_ v: [RGB], _ t: Double, blend: Double) -> RGB {
    guard !v.isEmpty else { return RGB(0, 0, 0) }
    let (i, j, f) = rampIndex(v.count, t, blend: blend); return v[i].mix(v[j], f)
}
func numbers(_ s: String, scale: Double = 1, lo: Double = 0, hi: Double = .infinity, fallback: [Double]) -> [Double] {
    let v = s.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == " " })
        .compactMap { Double($0.replacingOccurrences(of: ",", with: ".")) }.filter { $0.isFinite }.map { min(max($0 * scale, lo), hi) }
    return v.isEmpty ? fallback : v
}

// ================================================================ cursore ricolorato
// Prepara in anticipo le varianti colorate della freccia (come il mod, max 64), cosi'
// a ogni frame si cambia solo l'immagine del livello.
final class CursorArt {
    static let arrow = CursorArt(.arrow)
    let cursor: NSCursor
    init(_ cursor: NSCursor) { self.cursor = cursor }
    var size: CGSize { cursor.image.size }
    var hotSpot: NSPoint { cursor.hotSpot }

    func bitmap() -> (ctx: CGContext, w: Int, h: Int)? {
        let s = size, scale = 2.0
        let w = Int(s.width * scale), h = Int(s.height * scale)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        ctx.scaleBy(x: scale, y: scale)
        cursor.image.draw(in: NSRect(origin: .zero, size: s))
        NSGraphicsContext.restoreGraphicsState()
        return (ctx, w, h)
    }

    var original: CGImage? { bitmap()?.ctx.makeImage() }

    // tints: un colore per variante. Ritorna le immagini nello stesso ordine.
    func baked(_ tints: [RGB], mode: ReplaceMode, custom: RGB) -> [CGImage] {
        guard let (ctx0, w, h) = bitmap(), let base = ctx0.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        let n = w * h
        func px(_ i: Int) -> (RGB, Double) {
            let a = Double(base[i * 4 + 3]) / 255
            guard a > 0 else { return (RGB(0, 0, 0), 0) }
            return (RGB(Double(base[i * 4]) / 255 / a, Double(base[i * 4 + 1]) / 255 / a, Double(base[i * 4 + 2]) / 255 / a), a)
        }
        // Peso di sostituzione per ogni pixel (0..1)
        var weight = [Double](repeating: 0, count: n)
        func similar(to target: RGB) {
            for i in 0..<n {
                let (c, a) = px(i); guard a > 0 else { continue }
                let d = sqrt(pow(c.r - target.r, 2) + pow(c.g - target.g, 2) + pow(c.b - target.b, 2)) / sqrt(3)
                weight[i] = min(max(1 - d / 0.3, 0), 1)
            }
        }
        switch mode {
        case .whole:
            for i in 0..<n where base[i * 4 + 3] > 0 { weight[i] = 1 }
        case .custom:
            similar(to: custom)
        case .auto:
            // Contorno = colore piu' frequente sui pixel che toccano il trasparente;
            // riempimento = colore interno piu' frequente diverso dal contorno.
            func key(_ c: RGB) -> Int { Int(c.r * 7.99) << 6 | Int(c.g * 7.99) << 3 | Int(c.b * 7.99) }
            func opaque(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < w && y < h && base[(y * w + x) * 4 + 3] >= 128 }
            var edge = [Int: Int](), inner = [Int: Int](), all = [Int: Int](), sum = [Int: (RGB, Int)]()
            for y in 0..<h { for x in 0..<w where opaque(x, y) {
                let (c, _) = px(y * w + x), k = key(c)
                let isEdge = !opaque(x - 1, y) || !opaque(x + 1, y) || !opaque(x, y - 1) || !opaque(x, y + 1)
                if isEdge { edge[k, default: 0] += 1 } else { inner[k, default: 0] += 1 }
                all[k, default: 0] += 1
                let s = sum[k] ?? (RGB(0, 0, 0), 0)
                sum[k] = (RGB(s.0.r + c.r, s.0.g + c.g, s.0.b + c.b), s.1 + 1)
            } }
            let outline = edge.max { $0.value < $1.value }?.key
            let fill = inner.filter { $0.key != outline }.max { $0.value < $1.value }?.key
                ?? all.max { $0.value < $1.value }?.key
            if let f = fill, let (s, cnt) = sum[f] { similar(to: RGB(s.r / Double(cnt), s.g / Double(cnt), s.b / Double(cnt))) }
        }
        return tints.compactMap { tint in
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let out = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            for i in 0..<n {
                let (c, a) = px(i); let wt = weight[i]
                let m = c.mix(tint, wt)
                out[i * 4] = UInt8(min(255, m.r * a * 255)); out[i * 4 + 1] = UInt8(min(255, m.g * a * 255))
                out[i * 4 + 2] = UInt8(min(255, m.b * a * 255)); out[i * 4 + 3] = base[i * 4 + 3]
            }
            return ctx.makeImage()
        }
    }
}

// ================================================================ dati pronti per il disegno
// Ricalcolati solo quando cambiano le impostazioni, non a ogni frame.
struct Derived {
    var lineW: [Double] = [], lineO: [Double] = [], lineC: [RGB] = []
    var ghostS: [Double] = [], ghostO: [Double] = []
    var ghostRainbow = false

    init() {}
    init(_ c: Config) {
        lineW = numbers(c.lineWidths, lo: 0.5, fallback: [2, 1])
        lineO = numbers(c.lineOpacities, scale: 0.01, lo: 0, hi: 1, fallback: [1, 0.8])
        lineC = c.lineColors.isEmpty ? [RGB(hex: "00A2FF")] : c.lineColors.map { RGB(hex: $0) }
        ghostS = numbers(c.ghostSizes, lo: 0, hi: 4, fallback: [1, 0])
        ghostO = numbers(c.ghostOpacities, scale: 0.01, lo: 0, hi: 1, fallback: [0.5, 0.2])
        ghostRainbow = c.rainbow
    }
}

final class Sprite {
    let art: CursorArt
    var images: [CGImage] = []
    init(_ art: CursorArt, _ c: Config) {
        self.art = art
        let custom = RGB(hex: c.ghostCustomColor)
        if c.rainbow {
            images = art.baked((0..<32).map { RGB.hue(Double($0) / 32) }, mode: c.ghostReplace, custom: custom)
        } else if c.ghostColors.isEmpty {
            images = art.original.map { [$0] } ?? []
        } else {
            let cols = c.ghostColors.map { RGB(hex: $0) }
            let k = cols.count == 1 ? 1 : 32
            images = art.baked((0..<k).map { ramp(cols, k == 1 ? 0 : Double($0) / Double(k - 1), blend: c.ghostBlend) },
                                          mode: c.ghostReplace, custom: custom)
        }
    }
}

// ================================================================ modello della scia
// System cursor is best-effort. Limit polling to moving, eligible ghost samples.
final class CursorSampler {
    let fallback: Sprite
    let cfg: Config
    var read: () -> NSCursor? = { NSCursor.currentSystem }
    private(set) var suppressed=false
    private var lastRead = -Double.infinity
    private var recent: Sprite?
    private var cache: [(Data, CGPoint, CGSize, Sprite)] = []
    init(_ c: Config) {cfg = c; fallback = Sprite(.arrow, c)}
    func sample(_ time: Double) -> Sprite {
        guard cfg.followCursor || cfg.skipText || cfg.skipHands || cfg.skipCrosshair else {return fallback}
        if time-lastRead < 1.0/30 - 0.0001 {return recent ?? fallback}
        lastRead = time
        suppressed=false
        guard let cursor = read() else {suppressed=cfg.hideMissing; recent=nil;return fallback}
        guard cursor.image.size.width > 0, cursor.image.size.height > 0,
              cursor.image.size.width <= 96, cursor.image.size.height <= 96,
              let data = cursor.image.tiffRepresentation else {recent=nil; return fallback}
        if cfg.skipText || cfg.skipHands || cfg.skipCrosshair {
            suppressed=CursorFilter.blocks(cursor,data,cfg)
        }
        guard cfg.followCursor && !suppressed else {recent=nil;return fallback}
        if let i=cache.firstIndex(where: {$0.0 == data && $0.1 == cursor.hotSpot && $0.2 == cursor.image.size}) {
            if i != 0 {cache.insert(cache.remove(at:i),at:0)}
            recent=cache[0].3
            return cache[0].3
        }
        if cfg.hideMissing && CursorFilter.transparent(cursor) {suppressed=true;recent=nil;return fallback}
        // Avoid allocating a full rainbow palette for large animated cursors.
        var style=cfg
        if cursor.image.size.width*cursor.image.size.height>4096 {
            style.rainbow=false;style.ghostColors=[]
        }
        let sprite=Sprite(CursorArt(cursor),style)
        guard !sprite.images.isEmpty else {recent=nil;return fallback}
        if cache.count == 8 {cache.removeLast()}
        cache.insert((data,cursor.hotSpot,cursor.image.size,sprite),at:0)
        recent=sprite
        return sprite
    }
}

struct Sample { var sprite: Sprite? = nil; let p: CGPoint; let t: CFTimeInterval; var breakBefore = false }

// Cio' che le viste devono disegnare in questo frame (coordinate globali)
struct FrameData {
    var segments: [(CGPoint, CGPoint, Double)] = []   // (da, a, t) con t 0 = testa, 1 = coda
    var ghosts: [(CGPoint, Double, Sprite)] = []
    var fade = 1.0
    var bounds: CGRect? = nil
    var now: CFTimeInterval = 0
}

// ================================================================ disegno (una vista per schermo)
final class TrailView: NSView {
    static let bands = 48                 // fasce del gradiente della linea
    var lineLayers: [CAShapeLayer] = []
    let haloLayer = CAShapeLayer()
    var rendered = false
    var ghostLayers: [CALayer] = []

    var lineWasVisible = false
    var screenFrame: CGRect = .zero       // rettangolo globale coperto da questa vista

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()                 // vista "layer-hosting": il contenuto lo gestiamo noi
        wantsLayer = true
        for _ in 0..<Self.bands {
            let l = CAShapeLayer()
            l.fillColor = nil; l.lineCap = .butt; l.lineJoin = .round
            layer?.addSublayer(l); lineLayers.append(l)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    func local(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x - screenFrame.minX, y: p.y - screenFrame.minY)
    }

    func render(_ f: FrameData, _ c: Config, _ d: Derived) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let here = f.bounds.map { $0.intersects(screenFrame) } ?? false
        if !here && !rendered {return}
        rendered=here
        renderLine(here && c.style == .line ? f : nil, c, d)
        renderGhosts(here && c.style != .line ? f : nil, c, d)
    }

    func renderLine(_ f: FrameData?, _ c: Config, _ d: Derived) {
        guard let f, !f.segments.isEmpty else {
            if lineWasVisible { lineLayers.forEach { $0.path = nil }; lineWasVisible = false }
            return
        }
        lineWasVisible = true
        let n = Self.bands
        let paths = (0..<n).map { _ in CGMutablePath() }
        // Ogni fascia e' una polilinea continua: niente estremita' sovrapposte che,
        // con colori semitrasparenti, lascerebbero "puntini" piu' scuri.
        var tip = [CGPoint?](repeating: nil, count: n)
        for (a, b, t) in f.segments {               // dalla testa verso la coda: b del segmento = a del precedente
            let k = min(n - 1, Int(t * Double(n)))
            let pa = local(a), pb = local(b)
            if tip[k] != pb { paths[k].move(to: pb) }
            paths[k].addLine(to: pa); tip[k] = pa
        }
        for (k, l) in lineLayers.enumerated() {
            guard !paths[k].isEmpty else { if l.path != nil { l.path = nil }; continue }
            let t = (Double(k) + 0.5) / Double(n)
            let col = c.rainbow ? RGB.hue(f.now * c.rainbowSpeed - t) : ramp(d.lineC, t, blend: c.lineBlend)
            l.strokeColor = col.cg(ramp(d.lineO, t) * f.fade)
            l.lineWidth = ramp(d.lineW, t)
            l.path = paths[k]
        }
    }

    func renderGhosts(_ f: FrameData?, _ c: Config, _ d: Derived) {
        let g = f?.ghosts ?? []
        while ghostLayers.count < g.count {
            let l = CALayer()
            layer?.addSublayer(l); ghostLayers.append(l)
        }
        for (i, l) in ghostLayers.enumerated() {
            guard i < g.count, let f else {if !l.isHidden {l.isHidden=true;l.contents=nil};continue}
            let (p,t,sprite) = g[i]
            let imgs = sprite.images
            guard !imgs.isEmpty else {l.isHidden=true;continue}
            let k = c.style == .motion ? 1 : max(0.001, ramp(d.ghostS, t))
            let v: Int
            if d.ghostRainbow {
                let h = f.now * c.rainbowSpeed - t
                v = Int((h - floor(h)) * Double(imgs.count)) % imgs.count
            } else {
                v = imgs.count == 1 ? 0 : Int(t * Double(imgs.count - 1) + 0.5)
            }
            if (l.contents as AnyObject?) !== imgs[v] {
                let size=sprite.art.size, hs=sprite.art.hotSpot
                l.bounds=CGRect(origin:.zero,size:size)
                l.anchorPoint=CGPoint(x:hs.x/size.width,y:1-hs.y/size.height)
                l.contents=imgs[v]
            }
            l.isHidden = false
            l.position = local(p)
            l.transform = CATransform3DMakeScale(k, k, 1)
            l.opacity = Float((c.style == .motion ? 0.26 * pow(1-t,1.45) : ramp(d.ghostO, t)) * f.fade)
        }
    }

    // Cerchio che si espande (spegnimento) o si restringe (accensione), come nel mod
    func toggleAnimation(at p: CGPoint, on: Bool, color: CGColor) {
        let l = CAShapeLayer()
        l.path = CGPath(ellipseIn: CGRect(x: -20, y: -20, width: 40, height: 40), transform: nil)
        l.fillColor = nil; l.strokeColor = color; l.lineWidth = 2
        l.position = local(p)
        layer?.addSublayer(l)
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = on ? 1.0 : 0.05; scale.toValue = on ? 0.05 : 1.0
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = on ? 0.0 : 1.0; fade.toValue = on ? 1.0 : 0.0
        let g = CAAnimationGroup(); g.animations = [scale, fade]; g.duration = 0.35
        g.timingFunction = CAMediaTimingFunction(name: .easeOut)
        l.opacity = 0
        CATransaction.begin()
        CATransaction.setCompletionBlock { l.removeFromSuperlayer() }
        l.add(g, forKey: "toggle")
        CATransaction.commit()
    }
}

// ================================================================ motore della scia
// Stato e logica, senza finestre: lo usano sia l'app sia il generatore di GIF.
final class TrailEngine {
    lazy var sampler=CursorSampler(cfg)
    var cfg: Config { didSet {
        derived = Derived(cfg)
        if cfg != oldValue {sampler=CursorSampler(cfg)}
        clear()
    } }
    private(set) var derived: Derived
    var samples: [Sample] = []
    var ghosts = GhostBuffer()
    var lastGhostAt: CGPoint?
    var lastMouse: CGPoint
    var lastFrameAt: CFTimeInterval = 0
    var lastMoveAt: CFTimeInterval = 0
    var slowBreak = false

    init(_ c: Config, mouse: CGPoint) { cfg = c; derived = Derived(c); lastMouse = mouse }

    func clear() { samples.removeAll(); ghosts.removeAll(); lastGhostAt = nil; slowBreak=false }

    // Avanza di un frame con il mouse in `raw` (coordinate globali) all'istante `now`
    func step(raw: CGPoint, now: CFTimeInterval) -> FrameData {
        let c = cfg
        let p = CGPoint(x: raw.x + c.offsetX, y: raw.y - c.offsetY)    // y positivo = verso il basso
        let previous=CGPoint(x:lastMouse.x+c.offsetX,y:lastMouse.y-c.offsetY)
        let moved = raw != lastMouse
        let dt = max(now - lastFrameAt, 1.0 / 240)
        let speed = hypot(raw.x - lastMouse.x, raw.y - lastMouse.y) / dt
        if moved { lastMoveAt = now }
        lastMouse = raw; lastFrameAt = now

        if c.enabled && moved {
            if c.style == .line && (c.skipText || c.skipHands || c.skipCrosshair) {
                _=sampler.sample(now)
                if sampler.suppressed {clear();return FrameData(now:now)}
            }
            if c.style == .motion {
                let sprite=sampler.sample(now)
                if sampler.suppressed {clear()}
                else {
                    if ghosts.isEmpty && dt<0.08 {
                        ghosts.append(Sample(sprite:sprite,p:previous,t:now-dt))
                    }
                    ghosts.append(Sample(sprite:sprite,p:p,t:now,breakBefore:speed<c.minSpeed))
                }
            } else if speed >= c.minSpeed {addSample(p,now,c)} else {slowBreak=true}
        }
        var f = FrameData(now: now)
        let idle = now - lastMoveAt
        if c.style == .line { buildLine(&f, c, idle) } else if c.style == .motion {motion(&f,c)} else { buildGhosts(&f, c, idle) }
        return f
    }

    func addSample(_ p: CGPoint, _ now: CFTimeInterval, _ c: Config) {
        if c.style == .ghost {
            var spacing = c.ghostSpacing
            if spacing <= 0 { spacing = c.ghostMode == .size ? max(2, 300 / c.ghostCount) : 6 }
            if slowBreak { lastGhostAt = nil; slowBreak = false }
            if let last = lastGhostAt, hypot(p.x - last.x, p.y - last.y) < spacing { return }
            let sprite=sampler.sample(now)
            if sampler.suppressed {clear();return}
            ghosts.append(Sample(sprite:sprite,p: p, t: now)); lastGhostAt = p
        } else {
            samples.append(Sample(p: p, t: now, breakBefore: slowBreak)); slowBreak = false
        }
    }

    // Sfumatura dopo il timeout di inattivita' (modalita' lunghezza)
    func idleFade(_ idle: Double, timeoutMs: Double, durationMs: Double) -> Double {
        guard timeoutMs > 0 else { return 1 }
        let over = idle - timeoutMs / 1000
        return over <= 0 ? 1 : max(0, 1 - over / (durationMs / 1000))
    }

    func buildLine(_ f: inout FrameData, _ c: Config, _ idle: Double) {
        if c.lineMode == .time {
            samples.removeAll { f.now - $0.t > c.lineDuration / 1000 }
        } else {
            f.fade = idleFade(idle, timeoutMs: c.lineTimeout, durationMs: c.lineDuration)
            if f.fade <= 0 { samples.removeAll() }
        }
        guard samples.count >= 2 else { if samples.count == 1 && f.fade <= 0 { samples.removeAll() }; return }
        var cum = 0.0, cut = 0
        var segs: [(CGPoint, CGPoint, Double)] = []
        segs.reserveCapacity(samples.count)
        for i in stride(from: samples.count - 1, to: 0, by: -1) {
            let a = samples[i - 1], b = samples[i]
            if c.lineMode == .size {
                if cum > c.lineLength { cut = i; break }
                cum += hypot(b.p.x - a.p.x, b.p.y - a.p.y)
            }
            if b.breakBefore { continue }
            let t = c.lineMode == .time ? (f.now - b.t) / (c.lineDuration / 1000) : cum / c.lineLength
            segs.append((a.p, b.p, min(t, 1)))
        }
        if cut > 0 { samples.removeFirst(cut) }
        f.segments = segs
        f.bounds = box(samples.map(\.p), margin: (derived.lineW.max() ?? 2) + 2)
    }

    func buildGhosts(_ f: inout FrameData, _ c: Config, _ idle: Double) {
        let dur = c.ghostDuration / 1000
        if c.ghostMode == .time {
            while let first = ghosts.first, f.now-first.t > dur { ghosts.removeFirst() }
            f.ghosts = ghosts.map { ($0.p, min(1, (f.now - $0.t) / dur), $0.sprite ?? sampler.fallback) }
        } else {
            let n = Int(c.ghostCount)
            if ghosts.count > n { ghosts.removeFirst(ghosts.count - n) }
            f.fade = idleFade(idle, timeoutMs: c.ghostTimeout, durationMs: c.ghostDuration)
            if f.fade <= 0 { ghosts.removeAll() }
            let last = Double(max(n - 1, 1))
            f.ghosts = ghosts.enumerated().map { ($1.p, Double(ghosts.count - 1 - $0) / last, $1.sprite ?? sampler.fallback) }
        }
        if ghosts.isEmpty { lastGhostAt = nil }
        let margin = f.ghosts.reduce(0.0) {max($0,$1.2.art.size.width,$1.2.art.size.height)}
        f.bounds = box(ghosts.map(\.p), margin: margin * max(1, derived.ghostS.max() ?? 1))
    }

    func box(_ pts: [CGPoint], margin: Double) -> CGRect? {
        guard let first = pts.first else { return nil }
        var r = CGRect(origin: first, size: .zero)
        for p in pts { r = r.union(CGRect(origin: p, size: .zero)) }
        return r.insetBy(dx: -margin, dy: -margin)
    }

    // Colore del cerchio di attivazione/disattivazione
    var accentColor: CGColor {
        cfg.style == .line
            ? (cfg.rainbow ? RGB.hue(0) : derived.lineC.first ?? RGB(1, 1, 1)).cg(1)
            : (cfg.ghostColors.first.map { RGB(hex: $0) } ?? RGB(1, 1, 1)).cg(1)
    }
}

// ================================================================ app
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = Store.shared
    var cfg: Config {effective ?? store.c}
    var effective:Config?
    let popover=TrailPanel()
    var classic=NSMenu()
    var blocked=false, dragging=false, onBattery=false
    var lastControl = -10.0, lastPower = -30.0, lastRate = 0.0
    var slow=false
    var appID=""
    var controlTimer:Timer?, controlDown=false
    var fullscreen=false
    lazy var engine = TrailEngine(store.c, mouse: NSEvent.mouseLocation)
    var views: [TrailView] = []
    var windows: [NSWindow] = []
    var link: CADisplayLink?
    var idleTimer: Timer?, wakeTimer: Timer?
    var monitors: [Any] = []
    var statusItem: NSStatusItem!
    var settingsWindow: NSWindow?
    var hotKeyRef: EventHotKeyRef?

    func applicationDidFinishLaunching(_ n: Notification) {
        if CommandLine.arguments.contains("--try-motion") {
            if store.saved["Prima di Motion"] == nil {var previous=store.c;previous.followCursor=false;previous.adaptive=false;store.saved["Prima di Motion"]=previous}
            store.c=store.c.applying("motion",saved:store.saved)
            store.c.clicks=true;store.c.dragHighlight=true
        }
        buildWindows()
        buildMenu()
        #if canImport(Sparkle)
        DispatchQueue.main.async { _ = Updates.shared }
        #endif
        installHotKeyHandler(); registerHotKey()
        store.onChange = { [weak self] _ in self?.refresh(force:true) }
        installEffects()
        refresh(force:true)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // Risveglio: eventi globali del mouse + controllo lento di riserva
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in self?.wake() }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.wake(); return e }) { monitors.append(m) }
        idleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.checkContext()
            if NSEvent.mouseLocation != self.engine.lastMouse { self.wake() }
        }
    }

    // ------------------------------------------------------------ finestre
    var overlayLevel: NSWindow.Level {
        cfg.alwaysOnTop ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.overlayWindow))) : .floating
    }

    func buildWindows() {
        link?.invalidate(); link = nil
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll(); views.removeAll()
        for screen in NSScreen.screens {
            let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.ignoresMouseEvents = true
            w.isReleasedWhenClosed = false
            w.level = overlayLevel
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            w.setFrame(screen.frame, display: false)
            let v = TrailView(frame: NSRect(origin: .zero, size: screen.frame.size))
            v.screenFrame = screen.frame
            w.contentView = v
            w.orderFrontRegardless()
            windows.append(w); views.append(v)
        }
        if let v = views.first {
            link = v.displayLink(target: self, selector: #selector(frame(_:)))
            applyFps()
            link?.add(to: .main, forMode: .common)
            link?.isPaused = true
        }
    }

    func applyFps() {
        let limit = (onBattery && cfg.batterySaver) || (cfg.adaptive && slow)
        let f = Float(limit ? 30:cfg.fps)
        link?.preferredFrameRateRange = f > 0 ? CAFrameRateRange(minimum: f, maximum: f, preferred: f) : .default
    }

    @objc func screensChanged() { popover.close(); clearTrail(); buildWindows();refresh(force:true) }

    func configChanged(from old: Config) {
        monitorControl()
        engine.cfg = cfg
        if old.alwaysOnTop != cfg.alwaysOnTop { windows.forEach { $0.level = overlayLevel } }
        applyFps()
        if (old.hotkeyEnabled, old.hotkeyKey, old.hotkeyCtrl, old.hotkeyOpt, old.hotkeyShift, old.hotkeyCmd)
            != (cfg.hotkeyEnabled, cfg.hotkeyKey, cfg.hotkeyCtrl, cfg.hotkeyOpt, cfg.hotkeyShift, cfg.hotkeyCmd) { registerHotKey() }
        updateMenu()
        redraw()
    }

    func clearTrail() { engine.clear(); redraw() }

    func wake() {
        guard !blocked, cfg.enabled, let link, link.isPaused else { return }
        link.isPaused = false
    }

    func redraw() { views.forEach { $0.render(FrameData(now: CACurrentMediaTime()), cfg, engine.derived) }; wake() }

    // ------------------------------------------------------------ un frame
    @objc func frame(_ l: CADisplayLink) {
        let c = cfg, now = CACurrentMediaTime()
        guard c.enabled && !blocked else {l.isPaused=true;return}
        let mouse=NSEvent.mouseLocation
        adjustRate(mouse,now)
        let f=engine.step(raw:mouse, now:now)
        if c.halo || dragging {views.forEach{$0.highlight(engine.sampler.suppressed ? nil:mouse,drag:dragging,c:c)}}
        views.forEach { $0.render(f, c, engine.derived) }

        // Pausa: niente da animare. In modalita' "lunghezza" la scia resta ferma a schermo
        // e il disegno riparte allo scadere del timeout (per sfumarla) o al primo movimento.
        let idle = now - engine.lastMoveAt
        guard idle > 0.2 else { return }
        let empty = f.segments.isEmpty && f.ghosts.isEmpty
        let mode = c.style == .line ? c.lineMode : (c.style == .motion ? .time:c.ghostMode)
        let timeout = (c.style == .line ? c.lineTimeout : c.ghostTimeout) / 1000
        let still = mode == .size && f.fade >= 1 && !c.rainbow
        if empty || still {
            l.isPaused = true
            wakeTimer?.invalidate()
            if still && timeout > 0 {
                let wait = engine.lastMoveAt + timeout - now
                wakeTimer = Timer.scheduledTimer(withTimeInterval: max(wait, 0.01), repeats: false) { [weak self] _ in self?.wake() }
            }
        }
    }

    // ------------------------------------------------------------ attiva/disattiva
    @objc func toggle() {
        store.c.enabled.toggle()
        guard cfg.hotkeyAnimate else { return }
        let p = NSEvent.mouseLocation
        for v in views where v.screenFrame.contains(p) {
            v.toggleAnimation(at: p, on: cfg.enabled, color: engine.accentColor)
        }
    }

    // ------------------------------------------------------------ scorciatoia globale (Carbon: nessun permesso richiesto)
    static let keyCodes: [String: Int] = [
        "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D, "E": kVK_ANSI_E, "F": kVK_ANSI_F,
        "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I, "J": kVK_ANSI_J, "K": kVK_ANSI_K, "L": kVK_ANSI_L,
        "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O, "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R,
        "S": kVK_ANSI_S, "T": kVK_ANSI_T, "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X,
        "Y": kVK_ANSI_Y, "Z": kVK_ANSI_Z, "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3,
        "4": kVK_ANSI_4, "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
    ]

    func installHotKeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { appDelegate.toggle() }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func registerHotKey() {
        if let r = hotKeyRef { UnregisterEventHotKey(r); hotKeyRef = nil }
        let c = cfg
        guard c.hotkeyEnabled, let code = Self.keyCodes[c.hotkeyKey.uppercased()] else { return }
        var mods: UInt32 = 0
        if c.hotkeyCtrl { mods |= UInt32(controlKey) }
        if c.hotkeyOpt { mods |= UInt32(optionKey) }
        if c.hotkeyShift { mods |= UInt32(shiftKey) }
        if c.hotkeyCmd { mods |= UInt32(cmdKey) }
        guard mods != 0 else { return }       // come il mod: serve almeno un modificatore
        RegisterEventHotKey(UInt32(code), mods, EventHotKeyID(signature: OSType(0x43545231), id: 1),
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    // ------------------------------------------------------------ barra dei menu
    var motionItem:NSMenuItem!, enableItem: NSMenuItem!, lineItem: NSMenuItem!, ghostItem: NSMenuItem!

    func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "cursorarrow.motionlines", accessibilityDescription: tr("Scia cursore","Cursor trail"))
        let m = NSMenu()
        enableItem = m.addItem(withTitle: tr("Scia attiva","Trail enabled"), action: #selector(toggle), keyEquivalent: "")
        m.addItem(.separator())
        motionItem=m.addItem(withTitle:"Motion Blur",action:#selector(setMotion),keyEquivalent:"")
        lineItem = m.addItem(withTitle: tr("Stile: linea","Style: line"), action: #selector(setLine), keyEquivalent: "")
        ghostItem = m.addItem(withTitle: tr("Stile: copie fantasma","Style: ghosts"), action: #selector(setGhost), keyEquivalent: "")
        m.addItem(.separator())
        m.addItem(withTitle: tr("Impostazioni…","Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        #if canImport(Sparkle)
        m.addItem(withTitle: tr("Cerca aggiornamenti…","Check for Updates…"), action:#selector(checkForUpdates), keyEquivalent:"")
        #endif
        m.addItem(withTitle: tr("Informazioni su CursorTrail","About CursorTrail"), action: #selector(about), keyEquivalent: "")
        m.addItem(.separator())
        m.addItem(withTitle: tr("Esci","Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        m.items.forEach { if $0.action != #selector(NSApplication.terminate(_:)) { $0.target = self } }
        classic=m
        statusItem.button?.target=self
        statusItem.button?.action=#selector(showPalette)
        statusItem.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        if CommandLine.arguments.contains("--show-panel") {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.6){[weak self] in self?.showPalette()}
        }
        updateMenu()
    }

    func updateMenu() {
        enableItem.state = cfg.enabled ? .on : .off
        motionItem.state = cfg.style == .motion ? .on : .off
        lineItem.state = cfg.style == .line ? .on : .off
        ghostItem.state = cfg.style == .ghost ? .on : .off
        statusItem.button?.appearsDisabled = !cfg.enabled
    }

    @objc func setMotion() {store.c=store.c.applying("motion",saved:store.saved)}
    @objc func setLine() { store.c.style = .line;store.c.preset="custom" }
    @objc func setGhost() { store.c.style = .ghost;store.c.preset="custom" }

    #if canImport(Sparkle)
    @objc func checkForUpdates() {
        DispatchQueue.main.async { Updates.shared.check() }
    }
    #endif
    @objc func about() {
        let credits = NSMutableAttributedString(string: "Made by mdrzn\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 11)])
        credits.append(NSAttributedString(string: Credits.repo + "\n\n", attributes: [.link: URL(string: Credits.repo)!, .font: NSFont.systemFont(ofSize: 11)]))
        credits.append(NSAttributedString(string: "Ispirato al mod \"Cursor Trail\" per Windhawk di Ulrizza (MIT).",
                                          attributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.secondaryLabelColor]))
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits, .applicationName: "CursorTrail"])
    }

    @objc func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = tr("CursorTrail – Impostazioni","CursorTrail – Settings")
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            settingsWindow = w
        }
        // App senza Dock: la si porta in primo piano solo mentre le impostazioni sono aperte
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ n: Notification) {
        if (n.object as? NSWindow) == settingsWindow { NSApp.setActivationPolicy(.accessory) }
    }
}

enum Credits {
    static let repo = "https://github.com/mdrzn/cursor-trail"
    static let author = "https://github.com/mdrzn"
}

// ================================================================ GIF dimostrative
// CursorTrail --demo <cartella>: disegna fuori schermo, con lo stesso motore dell'app,
// il cursore che percorre una traiettoria; salva i fotogrammi PNG di ogni scena.
enum Demo {
    static let size = CGSize(width: 480, height: 270), scale = 2.0, fps = 50.0, seconds = 3.0

    static var scenes: [(String, Config)] {
        var motion=Config().applying("motion",saved:[:])
        motion.exposure=87;motion.blurStrength=110
        var ghost=Config().applying("classic",saved:[:])
        ghost.ghostDuration=390;ghost.ghostSpacing=13
        let line=Config().applying("neon",saved:[:])
        var rainbow=Config().applying("rainbow",saved:[:])
        rainbow.ghostDuration=420;rainbow.ghostOpacities="95,5";rainbow.ghostSizes="1,0.3"
        var tinted=ghost
        tinted.ghostColors=["68E2FF","8B79FF","FF66AC"];tinted.ghostOpacities="90,20"
        let present=Config().applying("present",saved:[:])
        return [("motion",motion),("clicks",present),("fantasmi",ghost),("linea",line),
                ("arcobaleno",rainbow),("fantasmi-colorati",tinted)]
    }

    // Traiettoria a otto con accelerazioni (anello di 3 s, si ripete senza stacchi)
    static func path(_ t: Double) -> CGPoint {
        let u = t / seconds * 2 * .pi
        let w = u + 0.25 * sin(2 * u)                 // velocita' variabile
        return CGPoint(x: size.width / 2 + size.width * 0.36 * sin(w),
                       y: size.height / 2 + size.height * 0.32 * sin(2 * w))
    }

    static func run(_ out: URL) {
        let fm = FileManager.default
        let W = Int(size.width * scale), H = Int(size.height * scale)
        let cursors:[NSCursor]=[.arrow,.pointingHand,.iBeam,.openHand]
        let art=cursors.map{CursorArt($0)}
        let images=art.map{$0.original}
        for (name, cfg) in scenes {
            let dir = out.appendingPathComponent(name)
            try? fm.removeItem(at: dir); try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let engine = TrailEngine(cfg, mouse: path(0))
            var current=0
            engine.sampler.read={ cursors[current] }
            let view = TrailView(frame: NSRect(origin: .zero, size: size))
            view.screenFrame = CGRect(origin: .zero, size: size)
            let n = Int(seconds * fps)
            // un giro "a vuoto" prima di registrare, cosi' la GIF si ripete senza stacchi
            for i in 0..<(2 * n) {
                let t = Double(i) / fps
                current = name == "fantasmi" ? (i%n)*cursors.count/n : 0
                let p = path(t)
                let f = engine.step(raw: p, now: t)
                view.render(f, cfg, engine.derived)
                if cfg.halo {view.highlight(p,drag:false,c:cfg)}
                guard i >= n else { continue }
                let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                ctx.scaleBy(x: scale, y: scale)
                background(ctx)
                view.layer?.render(in: ctx)
                if cfg.clicks {
                    for (when,hex) in [(0.37,cfg.leftColor),(1.4,cfg.rightColor),(2.32,cfg.leftColor),(2.43,cfg.leftColor)] {
                        let u=(t-seconds-when)/0.44
                        if u>=0 && u<=1 {
                            let center=path(when)
                            let r=cfg.clickRadius*(0.22+0.78*(1-pow(1-u,2)))
                            ctx.setLineWidth(2.6)
                            ctx.setStrokeColor(RGB(hex:hex).cg(1-u*u))
                            ctx.strokeEllipse(in:CGRect(x:center.x-r,y:center.y-r,width:r*2,height:r*2))
                        }
                    }
                }
                let hs=art[current].hotSpot,cs=art[current].size
                guard let cursorImg=images[current] else {continue}
                ctx.draw(cursorImg, in: CGRect(x: p.x - hs.x, y: p.y - (cs.height - hs.y), width: cs.width, height: cs.height))
                caption(ctx,name)
                let url = dir.appendingPathComponent(String(format: "%04d.png", i - n))
                if let img = ctx.makeImage(), let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) {
                    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
                }
            }
            print("ok \(name)")
        }
    }

    static func background(_ ctx: CGContext) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [RGB(hex: "3E456C").cg(1), RGB(hex: "141729").cg(1)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: size.width, y: 0), options: [])
    }

    static func caption(_ ctx: CGContext,_ name:String) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .medium),
                                                    .foregroundColor: NSColor(white: 1, alpha: 0.45)]
        let labels=["motion":"Motion Blur","clicks":"Presentation","fantasmi":"Follow cursor","linea":"Neon","arcobaleno":"Rainbow","fantasmi-colorati":"Tinted ghosts"]
        let s = NSAttributedString(string: labels[name] ?? "CursorTrail", attributes: attrs)
        s.draw(at: CGPoint(x: size.width - s.size().width - 14, y: 12))
        NSGraphicsContext.restoreGraphicsState()
    }
}

// ================================================================ finestra impostazioni
struct SettingsView: View {
    @ObservedObject var s = Store.shared

    var body: some View {
        TabView {
            general.tabItem { Label(tr("Generale","General"), systemImage: "gearshape") }
            line.tabItem { Label(tr("Linea","Line"), systemImage: "scribble") }
            ghost.tabItem { Label(tr("Fantasmi","Ghosts"), systemImage: "cursorarrow.rays") }
            InteractionSettings().tabItem {Label(tr("Clic","Clicks"),systemImage:"cursorarrow.click")}
            RulesSettings().tabItem {Label(tr("Regole","Rules"),systemImage:"switch.2")}
            effects.tabItem { Label(tr("Effetti","Effects"), systemImage: "sparkles") }
        }
        .padding()
        .frame(width: 640, height: 692)
    }

    // ---------------------------------------------------------------- generale
    var general: some View {
        Form {
            Section {
                Toggle(tr("Scia attiva","Trail enabled"), isOn: $s.c.enabled)
                Picker(tr("Stile","Style"), selection: $s.c.style) {
                    Text("Motion Blur").tag(Style.motion)
                    Text(tr("Linea","Line")).tag(Style.line)
                    Text(tr("Copie fantasma","Ghosts")).tag(Style.ghost)
                }.pickerStyle(.segmented)
            }
            #if canImport(Sparkle)
            UpdateSection()
            #endif
            Section(tr("Scorciatoia da tastiera","Keyboard shortcut")) {
                Toggle(tr("Attiva/disattiva la scia con una scorciatoia","Toggle trail with a shortcut"), isOn: $s.c.hotkeyEnabled)
                HStack {
                    Toggle("⌃", isOn: $s.c.hotkeyCtrl).toggleStyle(.button)
                    Toggle("⌥", isOn: $s.c.hotkeyOpt).toggleStyle(.button)
                    Toggle("⇧", isOn: $s.c.hotkeyShift).toggleStyle(.button)
                    Toggle("⌘", isOn: $s.c.hotkeyCmd).toggleStyle(.button)
                    Text("+")
                    TextField("", text: Binding(get: { s.c.hotkeyKey },
                                                set: { s.c.hotkeyKey = String($0.uppercased().suffix(1)) }))
                        .frame(width: 34).multilineTextAlignment(.center)
                    Spacer()
                    if !hotkeyValid { Text(tr("lettera/cifra + almeno un modificatore","letter or digit and at least one modifier")).font(.caption).foregroundStyle(.red) }
                }.disabled(!s.c.hotkeyEnabled)
                Toggle(tr("Animazione quando si attiva/disattiva","Animate when toggling"), isOn: $s.c.hotkeyAnimate)
            }
            Section(tr("Posizione e livello","Position and level")) {
                slider(tr("Spostamento orizzontale","Horizontal offset"), $s.c.offsetX, -50...50, unit: "pt")
                slider(tr("Spostamento verticale","Vertical offset"), $s.c.offsetY, -50...50, unit: "pt")
                Toggle(tr("Sopra barra dei menu e Dock","Above menu bar and Dock"), isOn: $s.c.alwaysOnTop)
            }
            Section(tr("Sistema","System")) {
                Toggle(tr("Avvia al login","Launch at login"), isOn: $s.launchAtLogin)
                HStack {
                    Spacer()
                    Button(tr("Ripristina valori predefiniti","Restore defaults")) { s.c = Config() }
                }
            }
            Section {
                HStack {
                    Text("Made by \(Text("mdrzn").bold())")
                    Spacer()
                    Link("GitHub", destination: URL(string: Credits.repo)!)
                }
                Text("Ispirato al mod \"Cursor Trail\" per Windhawk di Ulrizza.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }

    var hotkeyValid: Bool {
        App.keyCodes[s.c.hotkeyKey.uppercased()] != nil && (s.c.hotkeyCtrl || s.c.hotkeyOpt || s.c.hotkeyShift || s.c.hotkeyCmd)
    }

    // ---------------------------------------------------------------- linea
    var line: some View {
        Form {
            Section(tr("Lunghezza","Length")) {
                modePicker($s.c.lineMode, time: tr("A tempo","Time based"), size: tr("A lunghezza fissa","Fixed length"))
                if s.c.lineMode == .time {
                    slider(tr("Durata della coda","Trail duration"), $s.c.lineDuration, 20...5000, step: 10, unit: "ms")
                } else {
                    slider(tr("Lunghezza massima","Maximum length"), $s.c.lineLength, 20...5000, step: 10, unit: "pt")
                    slider(tr("Sparisce dopo (0 = mai)","Hide after (0 = never)"), $s.c.lineTimeout, 0...10000, step: 100, unit: "ms")
                    slider(tr("Durata della dissolvenza","Fade duration"), $s.c.lineDuration, 20...5000, step: 10, unit: "ms")
                }
            }
            Section {
                listField(tr("Spessore","Width"), $s.c.lineWidths, hint: tr("punti, dalla testa alla coda — es. 2,1 oppure 6,3,1","points from head to tail, e.g. 2,1 or 6,3,1"))
                listField(tr("Opacità","Opacity"), $s.c.lineOpacities, hint: tr("% dalla testa alla coda — es. 100,80 oppure 100,0","% from head to tail, e.g. 100,80 or 100,0"))
            } header: { Text(tr("Forma","Shape")) } footer: {
                Text(tr("Ogni valore occupa una parte uguale della scia; ripeterlo ne allarga la parte (es. 4,4,1).","Repeat a value to extend its section of the trail, e.g. 4,4,1.")).font(.caption)
            }
            Section(tr("Colore","Color")) {
                ColorListEditor(hexes: $s.c.lineColors, minCount: 1)
                    .disabled(s.c.rainbow)
                slider(tr("Sfumatura tra i colori","Color blending"), $s.c.lineBlend, 0...100, unit: "%")
                if s.c.rainbow { Text(tr("L'arcobaleno (scheda Effetti) sostituisce questi colori.","Rainbow in Effects overrides these colors.")).font(.caption).foregroundStyle(.secondary) }
            }
        }.formStyle(.grouped)
    }

    // ---------------------------------------------------------------- fantasmi
    var ghost: some View {
        Form {
            Section("Motion Blur") {
                slider(tr("Esposizione","Exposure"),$s.c.exposure,20...160,unit:"ms")
                slider(tr("Intensità","Strength"),$s.c.blurStrength,10...150,unit:"%")
                slider(tr("Lunghezza massima","Maximum length"),$s.c.blurLength,30...220,unit:"pt")
            }
            Section(tr("Quantità","Quantity")) {
                Toggle(tr("Segui il cursore di sistema (beta)","Follow system cursor (beta)"), isOn: $s.c.followCursor)
                modePicker($s.c.ghostMode, time: tr("A tempo","Time based"), size: tr("Numero fisso","Fixed count"))
                if s.c.ghostMode == .time {
                    slider(tr("Durata della coda","Trail duration"), $s.c.ghostDuration, 20...5000, step: 10, unit: "ms")
                } else {
                    slider(tr("Numero di copie","Number of ghosts"), $s.c.ghostCount, 2...512, unit: "")
                    slider(tr("Sparisce dopo (0 = mai)","Hide after (0 = never)"), $s.c.ghostTimeout, 0...10000, step: 100, unit: "ms")
                    slider(tr("Durata della dissolvenza","Fade duration"), $s.c.ghostDuration, 20...5000, step: 10, unit: "ms")
                }
                slider(tr("Distanza tra le copie (0 = auto)","Spacing (0 = auto)"), $s.c.ghostSpacing, 0...200, unit: "pt")
            }
            Section {
                listField(tr("Dimensione","Size"), $s.c.ghostSizes, hint: tr("1 = come il cursore — es. 1,0 oppure 1,1,0.5","1 = actual cursor size, e.g. 1,0 or 1,1,0.5"))
                listField(tr("Opacità","Opacity"), $s.c.ghostOpacities, hint: tr("% dalla testa alla coda — es. 50,20","% from head to tail, e.g. 50,20"))
            } header: { Text(tr("Forma","Shape")) } footer: {
                Text(tr("Valori sopra 1 nella dimensione rendono le copie sgranate.","Sizes above 1 can look pixelated.")).font(.caption)
            }
            Section(tr("Colore","Color")) {
                ColorListEditor(hexes: $s.c.ghostColors, minCount: 0)
                    .disabled(s.c.rainbow)
                if s.c.ghostColors.isEmpty && !s.c.rainbow {
                    Text(tr("Nessun colore: le copie mantengono i colori del cursore.","Add colors to tint the original cursor.")).font(.caption).foregroundStyle(.secondary)
                }
                slider(tr("Sfumatura tra i colori","Color blending"), $s.c.ghostBlend, 0...100, unit: "%")
                Picker(tr("Cosa ricolorare","Tint"), selection: $s.c.ghostReplace) {
                    Text(tr("Automatico (interno, non il bordo)","Automatic (interior only)")).tag(ReplaceMode.auto)
                    Text(tr("Tutto il cursore","Entire cursor")).tag(ReplaceMode.whole)
                    Text(tr("Solo un colore specifico","Specific color")).tag(ReplaceMode.custom)
                }
                if s.c.ghostReplace == .custom {
                    ColorPicker(tr("Colore da sostituire","Color to replace"), selection: hexColor($s.c.ghostCustomColor), supportsOpacity: false)
                }
            }
        }.formStyle(.grouped)
    }

    // ---------------------------------------------------------------- effetti
    var effects: some View {
        Form {
            Section {
                Toggle(tr("Arcobaleno animato","Animated rainbow"), isOn: $s.c.rainbow)
                slider(tr("Velocità dell'arcobaleno","Rainbow speed"), $s.c.rainbowSpeed, 0.05...3, step: 0.05, unit: tr("giri/s","rev/s"), decimals: 2)
                    .disabled(!s.c.rainbow)
            } header: { Text(tr("Colore","Color")) } footer: {
                Text(tr("Vale sia per la linea sia per i fantasmi e sostituisce i colori scelti.","Rainbow overrides the selected trail colors.")).font(.caption)
            }
            Section {
                slider(tr("Velocità minima","Minimum speed"), $s.c.minSpeed, 0...3000, step: 50, unit: "pt/s")
            } header: { Text(tr("Movimento","Motion")) } footer: {
                Text(tr("La scia compare solo quando il mouse si muove più veloce di così (0 = sempre).","The trail appears above this speed (0 = always).")).font(.caption)
            }
            Section {
                Toggle(tr("Riduci gli FPS nei movimenti lenti","Lower frame rate during slow movement"),isOn:$s.c.adaptive)
                Toggle(tr("Limita a 30 FPS a batteria","Limit to 30 FPS on battery"),isOn:$s.c.batterySaver)
                Picker(tr("Aggiornamenti al secondo","Frame rate"), selection: $s.c.fps) {
                    Text(tr("Come lo schermo","Display rate")).tag(0.0)
                    Text("60").tag(60.0)
                    Text("30").tag(30.0)
                }.pickerStyle(.segmented)
            } header: { Text(tr("Prestazioni","Performance")) } footer: {
                Text(tr("Meno aggiornamenti = meno consumo, ma scia meno fluida.","Lower frame rates reduce power usage.")).font(.caption)
            }
        }.formStyle(.grouped)
    }

    // ---------------------------------------------------------------- componenti
    func slider(_ title: String, _ v: Binding<Double>, _ r: ClosedRange<Double>, step: Double = 1,
                unit: String, decimals: Int = 0) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: v, in: r, step: step)
                Text("\(v.wrappedValue, specifier: "%.\(decimals)f") \(unit)")
                    .monospacedDigit().frame(width: 84, alignment: .trailing)
            }
        }
    }

    func modePicker(_ v: Binding<TrailMode>, time: String, size: String) -> some View {
        Picker(tr("Modalità","Mode"), selection: v) {
            Text(time).tag(TrailMode.time)
            Text(size).tag(TrailMode.size)
        }.pickerStyle(.segmented)
    }

    func listField(_ title: String, _ v: Binding<String>, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title) { TextField("", text: v).multilineTextAlignment(.trailing) }
            Text(hint).font(.caption).foregroundStyle(.secondary)
        }
    }
}

func hexColor(_ b: Binding<String>) -> Binding<Color> {
    Binding(get: { let c = RGB(hex: b.wrappedValue); return Color(.sRGB, red: c.r, green: c.g, blue: c.b) },
            set: { if let n = NSColor($0).usingColorSpace(.sRGB) {
                b.wrappedValue = RGB(Double(n.redComponent), Double(n.greenComponent), Double(n.blueComponent)).hex } })
}

// Lista di colori dalla testa alla coda, con aggiunta/rimozione
struct ColorListEditor: View {
    @Binding var hexes: [String]
    let minCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(hexes.enumerated()), id: \.offset) { i, hex in
                HStack {
                    Text(i == 0 ? tr("Testa","Head") : i == hexes.count - 1 ? tr("Coda","Tail") : "\(i + 1)°")
                        .frame(width: 44, alignment: .leading).foregroundStyle(.secondary)
                    ColorPicker("", selection: hexColor(Binding(
                        get: { i < hexes.count ? hexes[i] : hex },
                        set: { if i < hexes.count { hexes[i] = $0 } })), supportsOpacity: false).labelsHidden()
                    Text("#" + hex).monospaced()
                    Spacer()
                    Button { hexes.remove(at: i) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless).disabled(hexes.count <= minCount)
                }
            }
            Button { hexes.append(hexes.last ?? "FFFFFF") } label: { Label(tr("Aggiungi colore","Add color"), systemImage: "plus.circle") }
                .buttonStyle(.borderless)
        }
    }
}

// ================================================================ avvio
let app = NSApplication.shared
if let i = CommandLine.arguments.firstIndex(of: "--demo"), i + 1 < CommandLine.arguments.count {
    Demo.run(URL(fileURLWithPath: CommandLine.arguments[i + 1]))
    exit(0)
}
let appDelegate = App()
app.delegate = appDelegate
app.setActivationPolicy(.accessory)
app.run()
