import AppKit
import SwiftUI

extension Item {
  // Split in world space, then re-center each piece without losing the original transform.
  func fragments(at point: CGPoint, radius: CGFloat) -> [Item] {
    guard isStroke, points.count > 1 else { return [] }
    let samples = filtered
    var chunks = [[CGPoint]]()
    var chunk = [CGPoint]()
    let matrix = transform
    func world(_ p: CGPoint) -> CGPoint {
      CGPoint(x: box.minX + p.x, y: box.minY + p.y).applying(matrix)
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
      let proj = -(dx * x + dy * y) / l
      let d2 = pow(x + dx * proj, 2) + pow(y + dy * proj, 2)
      let half = sqrt(max(0, r * r - d2) / l)
      let lo = max(0, proj - half)
      let hi = min(1, proj + half)
      func at(_ t: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
      }
      if lo >= hi {
        if chunk.isEmpty { chunk.append(a) }
        chunk.append(b)
        continue
      }
      if lo > 0 {
        if chunk.isEmpty { chunk.append(a) }
        chunk.append(at(lo))
      }
      if chunk.count > 1 { chunks.append(chunk) }
      chunk = []
      if hi < 1 { chunk = [at(hi), b] }
    }
    if chunk.count > 1 { chunks.append(chunk) }
    return chunks.map { arr in
      var t = self
      t.id = UUID()
      t.ink.enabled = false
      t.tiltWidths = nil
      t.points = arr
      t.finish()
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
  @objc func copy(_ sender: Any?) {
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
  @objc func cut(_ sender: Any?) {
    copy(nil)
    m.delete()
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
    let indices = lib.pages.indices.filter { lib.pages[$0].book == page.book }
    guard let p = indices.firstIndex(of: current), indices.indices.contains(p + amount) else {
      return
    }
    let j = indices[p + amount]
    checkpoint()
    lib.pages.swapAt(current, j)
    current = j
    changed()
  }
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
}
final class Audience: NSView {
  weak var board: Board?
  let paint: Paint
  init(_ m: Board) {
    board = m
    paint = Paint(m.assets)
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
