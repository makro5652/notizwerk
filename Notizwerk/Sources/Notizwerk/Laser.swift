import SwiftUI

// The laser leaves a glowing trail for as long as it is pressed. It then fades and is never saved.
struct LaserTrail {
  static let fade = 0.7
  var points = [CGPoint](), released: Date?
  // 1 while pressed, 0 when gone.
  func strength(_ now: Date = .now) -> CGFloat {
    guard let released else { return points.isEmpty ? 0 : 1 }
    return max(0, 1 - now.timeIntervalSince(released) / Self.fade)
  }
  func draw(_ c: CGContext, _ zoom: CGFloat, dot: CGPoint?) {
    let light = strength()
    guard light > 0, let last = points.last else { return }
    c.saveGState()
    defer { c.restoreGState() }
    c.setLineCap(.round)
    c.setLineJoin(.round)
    let path = StrokeCurve(points).path
    let red = NSColor(hex: "FF2D3F")
    let glow = stride(from: 21.0, to: 6, by: -2).map { ($0, 0.05) }
    for (width, alpha) in glow + [(5.0, 1.0)] where points.count > 1 {
      c.addPath(path)
      c.setLineWidth(width / zoom)
      c.setStrokeColor(red.withAlphaComponent(alpha * light).cgColor)
      c.strokePath()
    }
    if points.count > 1 {
      c.addPath(path)
      c.setLineWidth(1.6 / zoom)
      c.setStrokeColor(NSColor(hex: "FFD9DC").withAlphaComponent(light).cgColor)
      c.strokePath()
    }
    guard dot != nil else { return }
    for (width, color) in [
      (26.0, red.withAlphaComponent(0.18)), (19.0, red.withAlphaComponent(0.25)), (12.0, red), (4.5, NSColor(hex: "FFD9DC")),
    ] {
      let r = width / 2 / zoom
      c.setFillColor(color.cgColor)
      c.fillEllipse(in: CGRect(x: last.x - r, y: last.y - r, width: 2 * r, height: 2 * r))
    }
  }
}
extension Canvas {
  func releaseLaser() {
    trail.released = .now
    let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
      guard let self, trail.released != nil else { return timer.invalidate() }
      if trail.strength() == 0 {
        trail = LaserTrail()
        timer.invalidate()
      }
      needsDisplay = true
    }
    RunLoop.main.add(timer, forMode: .common)
  }
}
