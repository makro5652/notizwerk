import SwiftUI

extension Item {
  // Split in world space, then re-center each piece without losing the original transform.
  func fragments(at point: CGPoint, radius: CGFloat) -> [Item] {
    guard isStroke, points.count > 1 else { return [] }
    let samples = filtered
    // Freeze the visible width per point. Direction-dependent nibs and pressure survive the cut.
    let widths = strokeWidths(samples) ?? (tiltWidths?.count == samples.count ? tiltWidths : nil)
    struct Piece {
      var points = [CGPoint](), widths = [Double](), start = 0.0
    }
    var pieces = [Piece]()
    var piece = Piece()
    var travelled = 0.0
    let matrix = transform
    func world(_ p: CGPoint) -> CGPoint {
      CGPoint(x: box.minX + p.x, y: box.minY + p.y).applying(matrix)
    }
    func close() {
      if piece.points.count > 1 { pieces.append(piece) }
      piece = Piece()
    }
    let r = radius + ink.width / 2 * max(abs(sx ?? 1), abs(sy ?? 1))
    for i in 1..<samples.count {
      let a = samples[i - 1]
      let b = samples[i]
      let p = world(a)
      let q = world(b)
      let dx = q.x - p.x
      let dy = q.y - p.y
      let x = p.x - point.x
      let y = p.y - point.y
      let l = dx * dx + dy * dy
      if l < 1e-12 { continue }
      let segment = Double(hypot(b.x - a.x, b.y - a.y))
      let begin = travelled
      travelled += segment
      func add(_ t: Double) {
        if piece.points.isEmpty { piece.start = begin + segment * t }
        piece.points.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
        if let widths { piece.widths.append(widths[i - 1] * (1 - t) + widths[i] * t) }
      }
      let proj = -(dx * x + dy * y) / l
      let d2 = pow(x + dx * proj, 2) + pow(y + dy * proj, 2)
      let half = sqrt(max(0, r * r - d2) / l)
      let lo = max(0, proj - half)
      let hi = min(1, proj + half)
      if piece.points.isEmpty && (lo >= hi || lo > 0) { add(0) }
      if lo >= hi {
        add(1)
        continue
      }
      if lo > 0 { add(lo) }
      close()
      if hi < 1 {
        add(hi)
        add(1)
      }
    }
    close()
    let length = strokeLength ?? travelled
    return pieces.compactMap { part in
      var t = self
      t.id = UUID()
      t.ink.enabled = false
      t.fill = nil
      t.tiltWidths = widths == nil ? nil : part.widths
      if t.ink.nib == "fountain" || t.ink.nib == "brush" { t.ink.nib = nil }
      if ink.tip != nil {
        t.strokeStart = (strokeStart ?? 0) + part.start
        t.strokeLength = length
      }
      t.points = part.points
      t.finish()
      if let anchor = grain ?? points.first {
        t.grain = CGPoint(x: anchor.x - t.box.minX, y: anchor.y - t.box.minY)
      }
      // A gap between two stamps of a pattern brush would leave an invisible object.
      if ink.tip != nil && t.brushSamples(t.points).isEmpty { return nil }
      let p = world(t.box.center)
      t.box = t.box.offsetBy(dx: p.x - t.box.midX, dy: p.y - t.box.midY)
      return t
    }
  }
  mutating func recognizeShape() {
    guard kind == .pen, points.count >= 4, let first = points.first, let last = points.last else {
      return
    }
    let d = hypot(last.x - first.x, last.y - first.y)
    if d > 35,
      points.allSatisfy({
        abs(($0.x - first.x) * (last.y - first.y) - ($0.y - first.y) * (last.x - first.x)) / d
          < max(2.5, d * 0.025)
      })
    {
      kind = .line
      points = [first, last]
      tiltWidths = nil
      return
    }
    if let outline = Polygons.detect(points) {
      let origin = box.origin
      points = outline.map { CGPoint(x: origin.x + $0.x, y: origin.y + $0.y) }
      kind = .line
      ink.enabled = false
      tiltWidths = nil
      finish()
      return
    }
    guard min(box.width, box.height) > 30, d < max(box.width, box.height) * 0.22 else { return }
    let norm = points.map { CGPoint(x: 2 * $0.x / box.width - 1, y: 2 * $0.y / box.height - 1) }
    guard Set(norm.map { ($0.x < 0 ? 1 : 0) + ($0.y < 0 ? 2 : 0) }).count == 4 else { return }
    let oval = norm.reduce(0.0) { $0 + abs(hypot($1.x, $1.y) - 1) } / Double(norm.count)
    let rect = norm.reduce(0.0) { $0 + abs(max(abs($1.x), abs($1.y)) - 1) } / Double(norm.count)
    if min(oval, rect) < 0.11 {
      kind = oval < rect ? .oval : .rect
      tiltWidths = nil
      points = []
    }
  }
}
extension Canvas {
  func copySelection() {
    let list = m.selected
    guard !list.isEmpty else { return }
    let paste = NSPasteboard.general
    paste.clearContents()
    let token = UUID().uuidString
    m.copied = list
    m.copyToken = token
    paste.setString(token, forType: .init("de.tafelwerk.selection"))
    if list.count == 1, let t = list.first, t.kind == .text {
      paste.setString(t.value, forType: .string)
    }
  }
  func inputStrength(_ e: NSEvent) -> Double {
    max(0.2, min(1.65, Double(e.pressure) * 1.5 + 0.15))
  }
}
extension Board {
  func pasteItems() -> Bool {
    guard let token = copyToken,
      NSPasteboard.general.string(forType: .init("de.tafelwerk.selection")) == token,
      !copied.isEmpty
    else { return false }
    let b = copied.reduce(CGRect.null) { $0.union($1.bounds) }
    let p = middle
    let items = uniqueGroups(copied).map { old -> Item in
      var t = old
      t.id = UUID()
      t.layer = layer
      t.box = t.box.offsetBy(dx: p.x - b.midX, dy: p.y - b.midY)
      return t
    }
    edit { $0.items += items }
    selection = Set(items.map { $0.id })
    tool = .select
    return true
  }
  func movePage(_ amount: Int) {
    let indices = lib.pages.indices.filter { lib.pages[$0].node == page.node }
    guard let p = indices.firstIndex(of: current), indices.indices.contains(p + amount) else {
      return
    }
    let j = indices[p + amount]
    if page.course != nil {
      let next = amount < 0 ? j : p + 2 < indices.count ? indices[p + 2] : nil
      if let node = page.node { move(page.id, to: node, before: next.map { lib.pages[$0].id }) }
      return
    }
    checkpoint()
    lib.pages.swapAt(current, j)
    current = j
    changed()
  }
  #if os(macOS)
  func present() {
    if let w = projector {
      w.makeKeyAndOrderFront(nil)
      return
    }
    let screen = NSScreen.screens.first { $0 != canvas?.window?.screen } ?? NSScreen.main
    let w = NSWindow(
      contentRect: CGRect(x: 0, y: 0, width: 900, height: 620),
      styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered,
      defer: false, screen: screen)
    w.isReleasedWhenClosed = false
    w.title = "Notizwerk · Klasse"
    w.collectionBehavior = [.fullScreenPrimary]
    let view = Audience(self)
    w.contentView = view
    if let screen, screen != canvas?.window?.screen {
      w.setFrame(screen.visibleFrame, display: true)
    } else {
      w.center()
    }
    projector = w
    w.makeKeyAndOrderFront(nil)
  }
  #endif
}
final class Audience: NSView {
  weak var board: Board?
  let paint: Paint
  init(_ m: Board) {
    board = m
    paint = Paint(m.assets, screen: true)
    super.init(frame: .zero)
  }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override func draw(_ dirtyRect: NSRect) {
    NSColor(hex: "E3E9ED").setFill()
    bounds.fill()
    guard let m = board, let editor = m.canvas, editor.bounds.width > 1, editor.bounds.height > 1
    else { return }
    if m.blackout {
      NSColor.black.setFill()
      bounds.fill()
      return
    }
    let f = min(bounds.width / editor.bounds.width, bounds.height / editor.bounds.height)
    let c = NSGraphicsContext.current!.cgContext
    c.saveGState()
    defer { c.restoreGState() }
    c.translateBy(x: bounds.midX - editor.bounds.midX * f, y: bounds.midY - editor.bounds.midY * f)
    c.scaleBy(x: f, y: f)
    c.clip(to: editor.bounds)
    editor.paintContent(c, forClass: true)
  }
}

struct PenPreset {
  let name: String, symbol: String, tool: Tool, ink: Ink
  init(
    _ name: String, _ symbol: String, _ tool: Tool, _ color: String, _ width: Double,
    _ smooth: Double, _ pressure: Bool, _ nib: String
  ) {
    self.name = name
    self.symbol = symbol
    self.tool = tool
    self.ink = Ink(
      color: color, width: width, smooth: smooth, enabled: smooth > 0, nib: nib, presetTool: tool,
      pressure: pressure)
  }
  static let defaults = [
    PenPreset("Füller", "pencil.tip", .pen, "000000", 2.5, 35, true, "fountain"),
    PenPreset("Kugelschreiber", "pencil", .pen, "000000", 1.4, 18, false, "ball"),
    PenPreset("Bleistift", "pencil.line", .pen, "515968", 1.7, 8, true, "pencil"),
    PenPreset("Pinsel", "paintbrush.pointed", .pen, "00877A", 5.2, 52, true, "brush"),
    PenPreset("Korrekturstift", "pencil.and.outline", .pen, "D33548", 2.2, 26, false, "ball"),
    PenPreset("Filzstift", "paintbrush", .felt, "7743B6", 1.9, 22, false, "felt"),
    PenPreset("Textmarker", "highlighter", .marker, "FFCF12", 3.3, 12, false, "marker"),
  ]
}
extension Board {
  func usePen(_ style: Ink) {
    chooseTool(style.presetTool ?? .pen)
    ink = style
    pressure = style.pressure ?? true
    selection = []
  }
  // Marker and felt pen are broader than the chosen width.
  var penInk: Ink {
    var style = ink
    if tool == .marker { style.width *= 5 }
    if tool == .felt { style.width *= 2.5 }
    return style
  }
  var savedPen: Ink {
    var style = ink
    style.presetTool = [.pen, .felt, .marker].contains(tool) ? tool : .pen
    style.pressure = pressure
    return style
  }
}
extension Item {
  // A virtual slanted nib keeps direction-sensitive strokes available with a mouse.
  func strokeWidths(_ samples: [CGPoint]) -> [Double]? {
    guard kind == .pen, samples.count > 1 else { return nil }
    let pressure = tiltWidths?.count == samples.count ? tiltWidths : nil
    guard ink.nib == "fountain" || ink.nib == "brush" else { return pressure }
    var way = [0.0]
    for (p, q) in zip(samples, samples.dropFirst()) {
      way.append(way.last! + Double(hypot(q.x - p.x, q.y - p.y)))
    }
    let taper = max(0.001, min(way.last! * 0.35, ink.width * 2.5))
    let raw = samples.indices.map { i in
      let p = samples[max(0, i - 1)]
      let q = samples[min(samples.count - 1, i + 1)]
      let a = Double(atan2(q.y - p.y, q.x - p.x))
      return ink.nib == "fountain" ? 0.5 + 0.78 * abs(sin(a - 0.42)) : 0.65 + 0.66 * abs(sin(a))
    }
    return samples.indices.map { i in
      // Mouse positions are whole pixels. Without an average the width would flicker.
      let near = raw[max(0, i - 3)...min(raw.count - 1, i + 3)]
      let factor = (pressure?[i] ?? 1) * near.reduce(0, +) / Double(near.count)
      if ink.nib == "fountain" { return factor }
      let edge = min(1, min(way[i], way.last! - way[i]) / taper)
      return factor * (0.2 + 0.8 * sin(edge * .pi / 2))
    }
  }
  var varies: Bool {
    ink.nib == "fountain" || ink.nib == "brush" || tiltWidths?.count == points.count
  }
  // Points of a pen along its curve, close enough together to look round.
  var penSamples: [BrushPoint] {
    let pts = filtered
    guard let first = pts.first else { return [] }
    let widths = strokeWidths(pts)
    func radius(_ i: Int) -> CGFloat { ink.width / 2 * CGFloat(widths?[i] ?? 1) }
    var result = [BrushPoint(p: first, angle: 0, radius: radius(0), distance: 0, index: 0)]
    let curve = StrokeCurve(pts)
    for i in pts.indices.dropFirst() where pts[i] != pts[i - 1] {
      let n = curve.pieces(i)
      for k in 1...n {
        let f = CGFloat(k) / CGFloat(n)
        let (p, angle) = curve.at(i, f)
        result.append(
          .init(
            p: p, angle: angle, radius: radius(i - 1) * (1 - f) + radius(i) * f, distance: 0,
            index: result.count))
      }
    }
    return result
  }
}
