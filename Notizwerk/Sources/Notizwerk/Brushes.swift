import SwiftUI

enum BrushTip: String, Codable, CaseIterable {
  case nib = "Tusche"
  case reed = "Bandzug"
  case ribbon = "Doppelspur"
  case bristle = "Borsten"
  case charcoal = "Kohle"
  case chalk = "Kreide"
  case wash = "Lasur"
  case air = "Airbrush"
  case spray = "Sprühfarbe"
  case dot = "Perlen"
  case dash = "Striche"
  case star = "Sterne"
  case cross = "Kreuze"
  case hatch = "Schraffur"
  case glow = "Licht"
  case wave = "Welle"

  var style: Ink {
    let sizes: [BrushTip: Double] = [
      .nib: 6, .reed: 14, .ribbon: 10, .bristle: 20, .charcoal: 14, .chalk: 12, .air: 42, .wash: 36,
      .spray: 38, .star: 24, .glow: 21, .dash: 8, .wave: 14,
    ]
    var ink = Ink(
      width: sizes[self] ?? 12, smooth: 36, nib: "studio", presetTool: .pen, pressure: true)
    ink.tip = self
    ink.opacity = self == .wash ? 0.47 : self == .air ? 0.72 : 1
    ink.spacing = [.dash, .star, .dot, .cross].contains(self) ? 1.32 : self == .hatch ? 0.46 : 0.17
    ink.texture = 0.58
    ink.taper = self == .nib ? 0.65 : 0
    return ink
  }
}
struct BrushPoint {
  var p: CGPoint, angle: CGFloat, radius: CGFloat, distance: CGFloat, index: Int
}

// Sample by distance, independent of the event rate. Limit work on very long strokes.
extension Item {
  func brushSamples(_ pts: [CGPoint]) -> [BrushPoint] {
    guard let first = pts.first else { return [] }
    let w = max(0.001, ink.width)
    let step = max(w * max(0.05, ink.spacing ?? 0.17), 0.24)
    var distances: [CGFloat] = [0]
    for (a, b) in zip(pts, pts.dropFirst()) {
      distances.append(distances.last! + hypot(b.x - a.x, b.y - a.y))
    }
    let length = distances.last!
    guard length.isFinite else { return [] }
    if length < 0.00001 {
      return [.init(p: first, angle: 0, radius: w * 0.5, distance: 0, index: 0)]
    }
    // Pieces of an erased stroke keep sampling on the grid of the original stroke.
    let offset = CGFloat(strokeStart ?? 0)
    let total = max(CGFloat(strokeLength ?? 0), offset + length)
    let interval = max(step, total / 4096)
    let discrete =
      ink.tip.map { [.dot, .dash, .cross, .star, .spray, .hatch].contains($0) } ?? false
    let epsilon = interval * 0.0001
    var stops = [(CGFloat, Int)]()
    if discrete {
      var n = Int(ceil((offset - epsilon) / interval))
      while CGFloat(n) * interval <= offset + length + epsilon {
        stops.append((min(length, max(0, CGFloat(n) * interval - offset)), n))
        n += 1
      }
    } else {
      var n = Int(floor((offset + epsilon) / interval))
      stops.append((0, n))
      n += 1
      while CGFloat(n) * interval < offset + length - epsilon {
        stops.append((CGFloat(n) * interval - offset, n))
        n += 1
      }
      stops.append((length, n))
    }
    var result = [BrushPoint]()
    result.reserveCapacity(stops.count)
    var i = 1
    let pressure = tiltWidths?.count == pts.count ? tiltWidths : nil
    let taperLength = max(0.001, min(total * 0.36, w * 3))
    for (d, n) in stops {
      while i + 1 < pts.count && (distances[i] < d || distances[i] == distances[i - 1]) { i += 1 }
      let a = pts[i - 1]
      let b = pts[i]
      let f = (d - distances[i - 1]) / max(0.000001, distances[i] - distances[i - 1])
      let p = CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
      let force = (pressure?[i - 1] ?? 1) * (1 - f) + (pressure?[i] ?? 1) * f
      let global = offset + d
      let edge = min(1, max(0, min(global, total - global)) / taperLength)
      let taper = 1 - (1 - edge) * (ink.taper ?? 0)
      result.append(
        .init(
          p: p, angle: atan2(b.y - a.y, b.x - a.x),
          radius: w * 0.5 * max(0.05, min(1.5, force)) * max(0.05, taper), distance: global,
          index: n))
    }
    return result
  }
  var closedPath: CGPath? {
    if kind == .rect { return CGPath(rect: box, transform: nil) }
    if kind == .oval { return CGPath(ellipseIn: box, transform: nil) }
    guard isStroke || kind == .line, points.count >= 4, let a = points.first, let b = points.last,
      hypot(a.x - b.x, a.y - b.y) <= max(4, ink.width * 0.6)
    else { return nil }
    let path = CGMutablePath()
    path.addLines(between: filtered.map { CGPoint(x: $0.x + box.minX, y: $0.y + box.minY) })
    path.closeSubpath()
    return path
  }
}

private struct Grain {
  var state: UInt64
  // Seeded per sample, so erasing one part never changes the grain elsewhere.
  init(_ index: Int) {
    state = (UInt64(bitPattern: Int64(index)) &+ 1) &* 0x9E37_79B9_7F4A_7C15
    state = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
    state ^= state >> 27
  }
  mutating func next() -> CGFloat {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return CGFloat(state >> 40) / 16_777_216
  }
}

final class BrushGeometry {
  let points: [CGPoint], widths: [Double]?, style: Ink
  let start: Double?, length: Double?
  // Each layer consists of short path sections. Filling one huge path with thousands of
  // overlapping parts is far slower than filling many small ones.
  let layers: [[CGPath]]
  let alpha: [CGFloat]
  let cost: Int
  init(_ item: Item) {
    points = item.points
    widths = item.tiltWidths
    style = item.ink
    start = item.strokeStart
    length = item.strokeLength
    let tip = style.tip ?? .nib
    switch tip {
    case .air: alpha = [0.045, 0.07, 0.11, 0.15, 0.19, 0.25, 0.28]
    case .glow: alpha = [0.09, 0.14, 0.26, 0.5, 1, 1]
    case .wash: alpha = [0.34, 0.42, 0.54, 0.33]
    case .chalk, .charcoal, .spray, .bristle: alpha = [0.28, 0.62, 0.91]
    default: alpha = [1]
    }
    var paths = alpha.map { _ in CGMutablePath() }
    var sections = alpha.map { _ in [CGPath]() }
    let samples = item.brushSamples(item.filtered)
    let grain = CGFloat(style.texture ?? 0.58)
    cost = samples.count * (paths.count * 240 + 220)
    var previous = [Int: CGPoint]()
    func disk(_ k: Int, _ p: CGPoint, _ r: CGFloat) {
      paths[k].addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
    }
    func strand(_ lane: Int, _ layer: Int, _ p: CGPoint, _ r: CGFloat) {
      if let a = previous[lane] {
        let angle = atan2(p.y - a.y, p.x - a.x)
        let x = sin(angle) * r
        let y = -cos(angle) * r
        paths[layer].addLines(between: [
          CGPoint(x: a.x + x, y: a.y + y), CGPoint(x: p.x + x, y: p.y + y),
          CGPoint(x: p.x - x, y: p.y - y), CGPoint(x: a.x - x, y: a.y - y),
        ])
        paths[layer].closeSubpath()
      }
      disk(layer, p, r)
      previous[lane] = p
    }
    for (number, s) in samples.enumerated() {
      if number > 0 && number % 40 == 0 {
        for k in paths.indices where !paths[k].isEmpty {
          sections[k].append(paths[k])
          paths[k] = CGMutablePath()
        }
      }
      let r = s.radius
      var random = Grain(s.index)
      func point(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
        CGPoint(
          x: s.p.x + r * (along * cos(s.angle) - across * sin(s.angle)),
          y: s.p.y + r * (along * sin(s.angle) + across * cos(s.angle)))
      }
      switch tip {
      case .air, .glow, .wash:
        for k in paths.indices {
          let fraction = CGFloat(k) / CGFloat(paths.count)
          let edge: CGFloat = tip == .wash ? (random.next() - 0.5) * grain * 0.35 : 0
          strand(k, k, s.p, r * (1 - fraction + edge))
        }
      case .nib:
        strand(0, 0, s.p, r * (0.33 + 0.67 * abs(sin(s.angle - 0.35))))
      case .reed:
        for k in 0..<7 {
          let t = (CGFloat(k) - 3) * 0.27 * r
          strand(k, 0, CGPoint(x: s.p.x + t * 0.84, y: s.p.y - t * 0.54), r * 0.185)
        }
      case .ribbon:
        for k in [0, 1] { strand(k, 0, point(0, k == 0 ? -0.58 : 0.58), r * 0.19) }
      case .wave:
        strand(0, 0, point(0, 0.74 * sin(s.distance * 3.8 / max(0.01, style.width))), r * 0.15)
      case .bristle:
        for k in 0..<11 {
          let drift = (random.next() - 0.5) * grain * 0.12
          if random.next() < grain * 0.13 {
            previous[k] = nil
            continue
          }
          strand(k, k % 3, point(0, (CGFloat(k) - 5) * 0.174 + drift), r * (0.1 - grain * 0.05))
        }
      case .spray, .chalk, .charcoal:
        if tip != .spray { strand(0, 0, s.p, r * (tip == .chalk ? 0.78 : 0.56)) }
        let n = tip == .spray ? 8 : 14
        for k in 0..<n {
          let radius = sqrt(random.next()) * (0.57 + grain * 0.43)
          let angle = random.next() * 2 * CGFloat.pi
          let size = (tip == .spray ? 0.08 : 0.2) * (0.22 + random.next()) * (1.16 - grain * 0.58)
          disk(k % 3, point(radius * cos(angle), radius * sin(angle)), r * size)
        }
      case .dot: disk(0, s.p, r * 0.72)
      case .star:
        for j in 0..<10 {
          let a = CGFloat(j) * CGFloat.pi / 5 - CGFloat.pi / 2
          let size = r * (j % 2 == 0 ? 1 : 0.43)
          let p = CGPoint(x: s.p.x + cos(a) * size, y: s.p.y + sin(a) * size)
          if j == 0 { paths[0].move(to: p) } else { paths[0].addLine(to: p) }
        }
        paths[0].closeSubpath()
      case .cross, .dash, .hatch:
        let bars: [CGFloat] = tip == .cross ? [0.785, -0.785] : [tip == .hatch ? -1.12 : 0]
        for angle in bars {
          let x = cos(angle) * 0.86
          let y = sin(angle) * 0.86
          let w: CGFloat = tip == .hatch ? 0.12 : 0.23
          paths[0].addLines(between: [
            point(x - y * w, y + x * w), point(x + y * w, y - x * w), point(-x + y * w, -y - x * w),
            point(-x - y * w, -y + x * w),
          ])
          paths[0].closeSubpath()
        }
      }
    }
    for k in paths.indices where !paths[k].isEmpty { sections[k].append(paths[k]) }
    layers = sections
  }
  func matches(_ t: Item) -> Bool {
    style == t.ink && start == t.strokeStart && length == t.strokeLength && points == t.points
      && widths == t.tiltWidths
  }
  func extent(_ size: CGSize) -> CGRect {
    CGRect(origin: .zero, size: size).insetBy(dx: -style.width * 0.4, dy: -style.width * 0.4)
  }
  private var picture: (image: CGImage, density: CGFloat)?
  var pictureCost: Int { picture.map { $0.image.bytesPerRow * $0.image.height } ?? 0 }
  // Screen only. Rendered at the next half power of two, so zooming rarely renders again.
  func screenImage(_ size: CGSize, scale: CGFloat) -> CGImage? {
    guard scale.isFinite, scale > 0 else { return nil }
    let density = pow(2, ceil(log2(scale) * 2 - 0.001) / 2)
    if let picture, picture.density == density { return picture.image }
    let area = extent(size)
    let width = ceil(area.width * density)
    let height = ceil(area.height * density)
    guard width >= 1, height >= 1, width < 8192, height < 8192, width * height < 6_000_000,
      let c = CGContext(
        data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    c.scaleBy(x: width / area.width, y: height / area.height)
    c.translateBy(x: -area.minX, y: -area.minY)
    draw(c, size)
    guard let image = c.makeImage() else { return nil }
    picture = (image, density)
    return image
  }
  func draw(_ c: CGContext, _ bounds: CGSize) {
    let col = NSColor(hex: style.color)
    let gradient =
      style.gradient
      ? CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors: [col.cgColor, NSColor(hex: style.end).cgColor] as CFArray, locations: nil) : nil
    c.saveGState()
    defer { c.restoreGState() }
    c.setAlpha(min(1, max(0, style.opacity ?? 1)))
    // Full-page transparency layers dominate the cost, so limit them to the stroke.
    let area = extent(bounds)
    c.clip(to: area)
    let visible = c.boundingBoxOfClipPath
    c.beginTransparencyLayer(in: area, auxiliaryInfo: nil)
    for k in layers.indices {
      c.saveGState()
      defer { c.restoreGState() }
      c.setAlpha(alpha[k])
      let core = style.tip == .glow && k == layers.count - 1
      if let gradient, !core {
        for path in layers[k] { c.addPath(path) }
        c.clip()
        c.drawLinearGradient(
          gradient, start: .zero, end: CGPoint(x: bounds.width, y: bounds.height),
          options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        continue
      }
      // Sections overlap. Group them so a translucent layer does not darken at the joints.
      let grouped = alpha[k] < 1 && layers[k].count > 1
      if grouped { c.beginTransparencyLayer(in: area, auxiliaryInfo: nil) }
      c.setFillColor(core ? NSColor.white.cgColor : col.cgColor)
      for path in layers[k] where path.boundingBoxOfPath.intersects(visible) {
        c.addPath(path)
        c.fillPath()
      }
      if grouped { c.endTransparencyLayer() }
    }
    c.endTransparencyLayer()
  }
}

extension Board {
  func fillShape(at point: CGPoint, clear: Bool) {
    guard
      let i = page.items.lastIndex(where: { item in
        !item.locked && page.visible(item) && (!privacy || !item.hidden)
          && item.closedPath?.contains(point.applying(item.transform.inverted())) == true
      })
    else {
      status = "Geschlossene Form wählen"
      return
    }
    let color = clear ? nil : ink.color
    edit { $0.items[i].fill = color }
  }

  // Move control points on the active layer. Preserve object transforms and stroke identity.
  func pushInk(from a: CGPoint, to b: CGPoint, checkpointNeeded: inout Bool) {
    let radius = warpSize
    let dx = b.x - a.x
    let dy = b.y - a.y
    let square = dx * dx + dy * dy
    guard square > 0 else { return }
    var sheet = page
    var changedAny = false
    let area = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(dx), height: abs(dy)).insetBy(
      dx: -radius, dy: -radius)
    for i in sheet.items.indices {
      var t = sheet.items[i]
      guard t.isStroke, !t.locked, (t.layer ?? "Notizen") == layer, sheet.visible(t),
        !privacy || !t.hidden, t.bounds.intersects(area)
      else { continue }
      let matrix = t.transform
      let inv = matrix.inverted()
      var moved = false
      var pts = [CGPoint]()
      for sample in t.points {
        var p = CGPoint(x: sample.x + t.box.minX, y: sample.y + t.box.minY).applying(matrix)
        let u = min(1, max(0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / square))
        let d = hypot(p.x - a.x - u * dx, p.y - a.y - u * dy)
        if d < radius {
          let weight = pow(1 - d / radius, 2) * 0.86
          p.x += dx * weight
          p.y += dy * weight
          moved = true
        }
        pts.append(p.applying(inv))
      }
      if moved {
        t.points = pts
        t.finish()
        let center = t.box.center.applying(matrix)
        t.box = t.box.offsetBy(dx: center.x - t.box.midX, dy: center.y - t.box.midY)
        sheet.items[i] = t
        changedAny = true
      }
    }
    if changedAny {
      if checkpointNeeded {
        checkpoint()
        checkpointNeeded = false
      }
      page = sheet
      changed()
    }
  }
}
extension Item {
  mutating func straighten(from a: CGPoint, to b: CGPoint) {
    let end = AngleGuide.endpoint(from: a, to: b)
    points = [a, end]
    if let pressure = tiltWidths, let first = pressure.first {
      tiltWidths = [first, pressure.last ?? first]
    }
  }
  func reflected(_ mode: String, around center: CGPoint) -> [Item] {
    guard isStroke, mode != "Aus" else { return [self] }
    var copies = [self]
    for (x, y) in [(true, false), (false, true), (true, true)] {
      guard
        mode == "Vierfach" || (mode == "Links/rechts" && x && !y)
          || (mode == "Oben/unten" && y && !x)
      else { continue }
      var t = self
      t.id = UUID()
      if x {
        t.box.origin.x = 2 * center.x - box.maxX
        t.sx = -(sx ?? 1)
      }
      if y {
        t.box.origin.y = 2 * center.y - box.maxY
        t.sy = -(sy ?? 1)
      }
      copies.append(t)
    }
    return copies
  }
}

extension Board {
  func activateStudio(_ tip: BrushTip) {
    var next = tip.style
    next.color = ink.color
    next.end = ink.end
    next.gradient = ink.gradient
    usePen(next)
  }
  func toggleStudio() {
    finishInline()
    if !studio { writingPen = savedPen }
    studio.toggle()
    if studio {
      ribbon = "Zeichnen"
      if let lastBrush {
        usePen(lastBrush)
      } else if ink.tip == nil {
        activateStudio(.nib)
      } else {
        chooseTool(.pen)
      }
    }
  }
}
