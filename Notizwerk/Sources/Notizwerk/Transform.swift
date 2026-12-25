import SwiftUI

extension CGRect {
  var center: CGPoint { CGPoint(x: midX, y: midY) }
  var corners: [CGPoint] {
    [
      CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: minY), CGPoint(x: maxX, y: maxY),
      CGPoint(x: minX, y: maxY),
    ]
  }
}
extension Item {
  var transform: CGAffineTransform {
    let p = box.center
    return CGAffineTransform(translationX: p.x, y: p.y).rotated(by: angle ?? 0).scaledBy(
      x: sx ?? 1, y: sy ?? 1
    ).translatedBy(x: -p.x, y: -p.y)
  }
  var bounds: CGRect { box.applying(transform) }
  func around(_ pivot: CGPoint, by radians: Double = 0, factor: Double = 1) -> Item {
    var t = self
    let delta = CGAffineTransform(translationX: pivot.x, y: pivot.y).rotated(by: radians).scaledBy(
      x: factor, y: factor
    ).translatedBy(x: -pivot.x, y: -pivot.y)
    let center = box.center.applying(delta)
    t.box = box.offsetBy(dx: center.x - box.midX, dy: center.y - box.midY)
    t.angle = ((angle ?? 0) + radians).truncatingRemainder(dividingBy: 2 * .pi)
    t.sx = (sx ?? 1) * factor
    t.sy = (sy ?? 1) * factor
    return t
  }
}
enum Grip: Equatable {
  case move, rotate
  case corner(Int)
  case edge(Int)
}
struct SelectionBox {
  var rect: CGRect, rotation: Double
  init(_ items: [Item], _ zoom: Double) {
    if items.count == 1, let t = items.first {
      let w = t.box.width * abs(t.sx ?? 1)
      let h = t.box.height * abs(t.sy ?? 1)
      rect = CGRect(x: t.box.midX - w / 2, y: t.box.midY - h / 2, width: w, height: h)
      rotation = t.angle ?? 0
    } else {
      rect = items.reduce(CGRect.null) { $0.union($1.bounds) }
      rotation = 0
    }
    rect = rect.insetBy(
      dx: -max(3 / zoom, (24 / zoom - rect.width) / 2),
      dy: -max(3 / zoom, (24 / zoom - rect.height) / 2))
  }
  var matrix: CGAffineTransform {
    CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: rotation).translatedBy(
      x: -rect.midX, y: -rect.midY)
  }
  var edges: [CGPoint] {
    [
      CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.midY),
      CGPoint(x: rect.midX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.midY),
    ]
  }
  func knob(_ z: Double) -> CGPoint { CGPoint(x: rect.midX, y: rect.minY - 28 / z) }
  // Fingers need larger targets, but the inside of a small object must stay free for moving it.
  private func reach(_ z: Double) -> Double {
    #if os(macOS)
      return 9
    #else
      return min(22, max(9, min(rect.width, rect.height) * z / 4))
    #endif
  }
  func grip(_ point: CGPoint, _ z: Double, _ single: Bool) -> Grip? {
    let reach = reach(z)
    let p = point.applying(matrix.inverted())
    func near(_ q: CGPoint) -> Bool { hypot(p.x - q.x, p.y - q.y) <= reach / z }
    if near(knob(z)) { return .rotate }
    if let i = rect.corners.firstIndex(where: near) { return .corner(i) }
    if single, let i = edges.firstIndex(where: near) { return .edge(i) }
    return nil
  }
  func display(_ c: CGContext, _ z: Double, _ single: Bool) {
    c.saveGState()
    defer { c.restoreGState() }
    c.concatenate(matrix)
    let blue = NSColor(hex: "087FE8").cgColor
    c.setLineWidth(1.5 / z)
    c.setStrokeColor(blue)
    c.stroke(rect)
    let k = knob(z)
    c.move(to: k)
    c.addLine(to: edges[0])
    c.strokePath()
    for p in rect.corners + (single ? edges : []) {
      c.setFillColor(NSColor.white.cgColor)
      let b = CGRect(x: p.x - 4.5 / z, y: p.y - 4.5 / z, width: 9 / z, height: 9 / z)
      c.fill(b)
      c.stroke(b)
    }
    c.setFillColor(blue)
    c.fillEllipse(in: CGRect(x: k.x - 8 / z, y: k.y - 8 / z, width: 16 / z, height: 16 / z))
    c.setStrokeColor(NSColor.white.cgColor)
    c.addArc(center: k, radius: 4 / z, startAngle: 0, endAngle: 5, clockwise: false)
    c.strokePath()
  }
}
extension Board {
  var selected: [Item] {
    page.items.filter {
      page.visible($0) && selection.contains($0.id) && !$0.locked && (!privacy || !$0.hidden)
    }
  }
  func rotateSelection(_ degrees: Double) {
    let pivot = selected.reduce(CGRect.null) { $0.union($1.bounds) }.center
    guard degrees.isFinite, abs(degrees) < 1e6 else { return }
    changeSelected { $0 = $0.around(pivot, by: degrees * .pi / 180) }
  }
  func flip(_ horizontal: Bool) {
    let p = selected.reduce(CGRect.null) { $0.union($1.bounds) }.center
    changeSelected { t in
      if horizontal {
        t.sx = -(t.sx ?? 1)
        t.box.origin.x += 2 * (p.x - t.box.midX)
      } else {
        t.sy = -(t.sy ?? 1)
        t.box.origin.y += 2 * (p.y - t.box.midY)
      }
      t.angle = -(t.angle ?? 0)
    }
  }
}
extension Canvas {
  func target(_ t: Item, _ p: CGPoint) -> Item {
    var copy = t
    guard let hull = hull else { return t }
    let center = hull.rect.center
    switch grip {
    case .move:
      var dx = p.x - start.x
      var dy = p.y - start.y
      if m.snap {
        let unit = 5 * 72 / 25.4
        dx = ((hull.rect.minX + dx) / unit).rounded() * unit - hull.rect.minX
        dy = ((hull.rect.minY + dy) / unit).rounded() * unit - hull.rect.minY
      }
      copy.box = t.box.offsetBy(dx: dx, dy: dy)
    case .rotate:
      var a = atan2(p.y - center.y, p.x - center.x) - atan2(start.y - center.y, start.x - center.x)
      if shift { a = AngleGuide.rotation(a, initial: hull.rotation) }
      copy = t.around(center, by: a)
    case .corner(let i):
      let anchor = hull.rect.corners[(i + 2) % 4].applying(hull.matrix)
      let dx = start.x - anchor.x
      let dy = start.y - anchor.y
      let ratio = ((p.x - anchor.x) * dx + (p.y - anchor.y) * dy) / max(0.0001, dx * dx + dy * dy)
      copy = t.around(anchor, factor: min(50, max(0.02, ratio)))
    case .edge(1) where t.isTextBlock:
      // The right grip of a text block sets its width, the text wraps anew.
      let a = start.applying(hull.matrix.inverted())
      let b = p.applying(hull.matrix.inverted())
      let width = max(60, t.wrapWidth + (b.x - a.x) / max(0.02, abs(t.sx ?? 1)))
      copy.reflow(width.rounded())
    case .edge(let i):
      let anchor = hull.edges[(i + 2) % 4]
      let a = start.applying(hull.matrix.inverted())
      let b = p.applying(hull.matrix.inverted())
      var next = center
      if i % 2 == 0 {
        let f = max(0.02, min(50, (b.y - anchor.y) / (a.y - anchor.y)))
        copy.sy = (t.sy ?? 1) * f
        next.y = anchor.y + (center.y - anchor.y) * f
      } else {
        let f = max(0.02, min(50, (b.x - anchor.x) / (a.x - anchor.x)))
        copy.sx = (t.sx ?? 1) * f
        next.x = anchor.x + (center.x - anchor.x) * f
      }
      let q = next.applying(hull.matrix)
      copy.box = t.box.offsetBy(dx: q.x - center.x, dy: q.y - center.y)
    }
    return copy
  }
}

enum AngleGuide {
  static func rotation(_ delta: CGFloat, initial: CGFloat) -> CGFloat {
    let step = CGFloat.pi / 12
    return ((initial + delta) / step).rounded() * step - initial
  }
  static func endpoint(from a: CGPoint, to b: CGPoint) -> CGPoint {
    let dx = b.x - a.x
    let dy = b.y - a.y
    let d = hypot(dx, dy)
    let sector = Int((atan2(dy, dx) * 4 / .pi).rounded())
    if sector % 4 == 0 { return CGPoint(x: a.x + (dx < 0 ? -d : d), y: a.y) }
    if sector % 2 == 0 { return CGPoint(x: a.x, y: a.y + (dy < 0 ? -d : d)) }
    let side = d / sqrt(2)
    return CGPoint(x: a.x + (dx < 0 ? -side : side), y: a.y + (dy < 0 ? -side : side))
  }
}
