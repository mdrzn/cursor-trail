import AppKit
import QuartzCore

// Bounded storage, including the cursor shape in effect at each position.
struct GhostBuffer: RandomAccessCollection {
  private var slots = [Sample?](repeating: nil, count: 1280)
  private var head = 0
  private(set) var endIndex = 0
  var startIndex: Int { 0 }
  subscript(index: Int) -> Sample { slots[(head + index) % slots.count]! }
  mutating func append(_ value: Sample) {
    if endIndex == slots.count { removeFirst() }
    slots[(head + endIndex) % slots.count] = value
    endIndex += 1
  }
  mutating func removeFirst(_ n: Int = 1) {
    for _ in 0..<Swift.min(n, endIndex) {
      slots[head] = nil
      head = (head + 1) % slots.count
      endIndex -= 1
    }
  }
  mutating func removeAll() { removeFirst(endIndex) }
}

extension TrailEngine {
  // Integrate the pointer along its recent path, not along the chord between endpoints.
  // More distance in the exposure interval produces a longer blur. Limit work per frame.
  func motion(_ f: inout FrameData, _ c: Config) {
    let exposure = c.exposure / 1000
    while ghosts.count > 1 && ghosts[1].t <= f.now - exposure { ghosts.removeFirst() }
    guard let last = ghosts.last, f.now - last.t < exposure else {
      ghosts.removeAll()
      return
    }
    guard ghosts.count > 1 else { return }
    var distance = 0.0
    var margin = 0.0
    for i in stride(from: ghosts.count - 1, through: 1, by: -1) {
      let a = ghosts[i - 1]
      let b = ghosts[i]
      let length = hypot(b.p.x - a.p.x, b.p.y - a.p.y)
      guard length > 0, length < 480, b.t > a.t, b.t - a.t < 0.09, !b.breakBefore else { break }
      let age = (f.now - b.t) / exposure
      let available = min(
        length * min(1, (1 - age) * exposure / (b.t - a.t)), c.blurLength - distance)
      guard available > 0 else { break }
      let strideLength = max(1.45, c.blurLength / 90)
      let n = max(1, Int(ceil(available / strideLength)))
      let sprite = b.sprite ?? sampler.fallback
      margin = max(margin, sprite.art.size.width, sprite.art.size.height)
      for j in 0..<n {
        let u = available / length * (Double(j) + 0.5) / Double(n)
        let t = max(0, min(1, age + u * (b.t - a.t) / exposure))
        let p = CGPoint(x: lerp(b.p.x, a.p.x, u), y: lerp(b.p.y, a.p.y, u))
        f.ghosts.append((p, t, sprite))
      }
      distance += available
      if distance >= c.blurLength || f.ghosts.count >= 94 { break }
    }
    f.ghosts.reverse()
    f.fade = min(1, distance / 22) * c.blurStrength / 100
    f.bounds = box(f.ghosts.map { $0.0 }, margin: margin + 2)
  }
}

extension TrailView {
  func pulse(_ point: CGPoint, color: CGColor, radius: Double, delay: Double = 0) {
    let ring = CAShapeLayer()
    ring.path = CGPath(
      ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius),
      transform: nil)
    ring.position = local(point)
    ring.fillColor = nil
    ring.strokeColor = color
    ring.lineWidth = 2.6
    ring.shadowOpacity = 0.45
    ring.shadowRadius = 1
    ring.shadowOffset = .zero
    ring.opacity = 0
    let grow = CABasicAnimation(keyPath: "transform.scale")
    grow.fromValue = 0.22
    grow.toValue = 1
    let fade = CAKeyframeAnimation(keyPath: "opacity")
    fade.values = [0.95, 0.84, 0]
    let group = CAAnimationGroup()
    group.animations = [grow, fade]
    group.duration = 0.44
    group.beginTime = CACurrentMediaTime() + delay
    group.timingFunction = CAMediaTimingFunction(name: .easeOut)
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak ring] in ring?.removeFromSuperlayer() }
    ring.name = "pulse"
    layer?.addSublayer(ring)
    ring.add(group, forKey: "pulse")
    CATransaction.commit()
  }
  func highlight(_ point: CGPoint?, drag: Bool, c: Config) {
    guard let p = point, screenFrame.insetBy(dx: -90, dy: -90).contains(p),
      c.halo || (drag && c.dragHighlight)
    else {
      if !haloLayer.isHidden { haloLayer.isHidden = true }
      return
    }
    let dragging = drag && c.dragHighlight
    let radius = c.clickRadius * (dragging ? 0.66 : 1)
    let color = RGB(hex: c.leftColor)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if haloLayer.superlayer == nil { layer?.insertSublayer(haloLayer, at: 0) }
    if haloLayer.isHidden || haloLayer.bounds.width != radius * 2
      || haloLayer.lineWidth != (dragging ? 2 : 1)
    {
      haloLayer.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
      haloLayer.path = CGPath(ellipseIn: haloLayer.bounds, transform: nil)
      haloLayer.fillColor = color.cg(dragging ? 0.24 : c.haloOpacity / 100)
      haloLayer.strokeColor = color.cg(dragging ? 0.95 : 0.52)
      haloLayer.lineWidth = dragging ? 2 : 1
    }
    haloLayer.position = local(p)
    haloLayer.isHidden = false
    CATransaction.commit()
  }
}
