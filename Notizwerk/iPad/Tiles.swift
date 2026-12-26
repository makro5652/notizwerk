import UIKit

// Shows the sheet as image tiles. Moving and zooming only moves finished images. Background
// threads draw new tiles and the parts that changed. The unfinished stroke, the selection and
// objects being dragged live on a separate transparent view above the tiles.
final class PadTiles {
  private static let side: CGFloat = 320

  private final class Tile {
    let layer = CALayer()
    let area: CGRect  // In sheet coordinates.
    var dirty: CGRect?  // Sheet area to draw, not started yet.
    var busy = false
    init(_ area: CGRect) {
      self.area = area
      dirty = area
    }
  }
  private struct Spot: Hashable { let x: Int, y: Int }
  // All tiles of one zoom step.
  private final class Level {
    let scale: CGFloat
    let layer = CALayer()
    var tiles = [Spot: Tile]()
    init(_ s: CGFloat) {
      scale = s
      layer.anchorPoint = .zero
    }
  }
  private struct Worker {
    let paint: Paint
    let queue: DispatchQueue
  }
  // Everything that decides which objects are visible. Comparing it is cheap.
  private struct Source: Equatable {
    var page: UUID, off: [String]?, forClass: Bool, editing: UUID?, lifted: Set<UUID>
    var replay: Double?, cropping: UUID?
  }

  private unowned let canvas: Canvas
  private let overlay: PadOverlay
  private let sheet = CALayer()  // Paper color below the tiles.
  private let stack = CALayer()
  private var level: Level
  private var previous: Level?  // Stays visible until the new zoom step is complete.
  private var rescale: DispatchWorkItem?
  private var scene = PageScene(paper: .free, grid: .plain, tint: nil, items: [], playing: nil)
  private var source: Source?
  private var raw = [Item]()  // Keeps the storage alive, so an equal address means no change.
  private let workers: [Worker]
  private var density: CGFloat { max(1, canvas.traitCollection.displayScale) }

  init(_ c: Canvas) {
    canvas = c
    level = Level(c.m.scale)
    overlay = PadOverlay(c)
    workers = (0..<3).map {
      Worker(
        paint: Paint(c.m.assets, screen: true, megabytes: 48),
        queue: DispatchQueue(label: "Kacheln \($0)", qos: .userInteractive))
    }
    c.clipsToBounds = true
    sheet.anchorPoint = .zero
    c.layer.insertSublayer(sheet, at: 0)
    c.layer.insertSublayer(stack, above: sheet)
    stack.addSublayer(level.layer)
    c.insertSubview(overlay, at: 0)
    c.layer.insertSublayer(overlay.layer, above: stack)
  }

  // Runs once per frame at most.
  func update() {
    guard canvas.bounds.width > 0, canvas.bounds.height > 0 else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    canvas.backgroundColor = canvas.backdrop
    readBoard()
    if abs(canvas.m.scale / level.scale - 1) > 0.0005 { planRescale() }
    place()
    fill()
    finishLevel()
    if overlay.frame != canvas.bounds { overlay.frame = canvas.bounds }
    overlay.refresh()
  }

  private func readBoard() {
    let m = canvas.m
    let now = Source(
      page: m.page.id, off: m.page.off, forClass: m.privacy, editing: m.editingID,
      lifted: canvas.moving.isEmpty ? [] : m.selection,
      replay: m.replay ? m.player?.currentTime : nil, cropping: m.cropping?.item.id)
    let old = scene
    let same = m.page.items.withUnsafeBufferPointer { a in
      raw.withUnsafeBufferPointer { b in a.baseAddress == b.baseAddress && a.count == b.count }
    }
    if source?.page != now.page {
      raw = m.page.items
      source = now
      scene = canvas.scene(forClass: m.privacy, lifted: false)
      overlay.held = []
      replaceLevel(keepOld: false)
      return
    }
    if !same || source != now {
      raw = m.page.items
      source = now
      scene = canvas.scene(forClass: m.privacy, lifted: false)
      let change = Self.changes(old.items, scene.items)
      // New and changed objects stay on the overlay until their tiles are ready.
      let fresh = Set(change.new.map(\.id))
      let ids = Set(scene.items.map(\.id))
      overlay.held =
        overlay.held.filter { !fresh.contains($0.id) && ids.contains($0.id) }
        + (change.new.count < 200 ? change.new : [])
      for t in change.old + change.new { invalidate(t.bounds.insetBy(dx: -24, dy: -24)) }
    }
    scene.paper = m.page.paper
    scene.grid = m.page.grid
    scene.tint = m.page.tint
    scene.playing = m.playing
    if old.paper != scene.paper || old.grid != scene.grid || old.tint != scene.tint
      || old.playing != scene.playing
    {
      invalidate(nil)
    }
  }
  // Objects whose picture changed. Unchanged ones at the start and end are skipped quickly.
  static func changes(_ a: [Item], _ b: [Item]) -> (old: [Item], new: [Item]) {
    var start = 0
    while start < min(a.count, b.count), a[start] == b[start] { start += 1 }
    var (x, y) = (a.count, b.count)
    while x > start, y > start, a[x - 1] == b[y - 1] {
      x -= 1
      y -= 1
    }
    let (p, q) = (Array(a[start..<x]), Array(b[start..<y]))
    let before = Dictionary(p.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    let after = Set(q.map(\.id))
    // A new stacking order can change every overlap.
    guard
      p.lazy.map(\.id).filter(after.contains).elementsEqual(
        q.lazy.map(\.id).filter { before[$0] != nil })
    else { return (p, q) }
    let new = q.filter { before[$0.id] != $0 }
    let changed = Set(new.map(\.id))
    return (p.filter { !after.contains($0.id) || changed.contains($0.id) }, new)
  }
  private func invalidate(_ area: CGRect?) {
    for l in [level, previous].compactMap({ $0 }) {
      for t in l.tiles.values {
        let part = area.map { $0.intersection(t.area) } ?? t.area
        if !part.isNull && !part.isEmpty { t.dirty = t.dirty?.union(part) ?? part }
      }
    }
  }

  private func planRescale() {
    let ratio = canvas.m.scale / level.scale
    rescale?.cancel()
    // Far from the drawn step the old tiles get blurry or far too many.
    if (ratio > 2.5 || ratio < 0.5) && previous == nil {
      replaceLevel(keepOld: true)
      return
    }
    let work = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.replaceLevel(keepOld: true)
      self.canvas.needsDisplay = true
    }
    rescale = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
  }
  private func replaceLevel(keepOld: Bool) {
    rescale?.cancel()
    if keepOld && previous == nil {
      previous = level
    } else {
      if !keepOld {
        previous?.layer.removeFromSuperlayer()
        previous = nil
      }
      level.layer.removeFromSuperlayer()
    }
    level = Level(canvas.m.scale)
    stack.addSublayer(level.layer)
  }
  private func place() {
    let m = canvas.m
    for l in [level, previous].compactMap({ $0 }) {
      l.layer.position = m.offset
      let f = m.scale / l.scale
      l.layer.setAffineTransform(CGAffineTransform(scaleX: f, y: f))
    }
    sheet.backgroundColor = NSColor(hex: scene.tint ?? "FFFFFF").cgColor
    sheet.frame =
      scene.paper == .free
      ? canvas.bounds
      : CGRect(
        x: m.offset.x, y: m.offset.y, width: scene.paper.size.width * m.scale,
        height: scene.paper.size.height * m.scale)
  }

  private func spots(_ area: CGRect, _ l: Level) -> [Spot] {
    let part =
      scene.paper == .free
      ? area : area.intersection(CGRect(origin: .zero, size: scene.paper.size))
    guard !part.isNull, !part.isEmpty else { return [] }
    let step = Self.side / l.scale
    let (x0, x1) = (Int(floor(part.minX / step)), Int(floor(part.maxX / step)))
    let (y0, y1) = (Int(floor(part.minY / step)), Int(floor(part.maxY / step)))
    guard (x1 - x0 + 1) * (y1 - y0 + 1) < 400 else { return [] }
    return (y0...y1).flatMap { y in (x0...x1).map { Spot(x: $0, y: y) } }
  }
  private func fill() {
    let view = canvas.viewport
    let margin = Self.side / level.scale
    let visible = spots(view, level)
    let near = spots(view.insetBy(dx: -margin, dy: -margin), level)
    let keep = Set(spots(view.insetBy(dx: -2 * margin, dy: -2 * margin), level))
    for (spot, tile) in level.tiles where !keep.contains(spot) {
      tile.layer.removeFromSuperlayer()
      level.tiles[spot] = nil
    }
    // What is on screen comes first.
    let first = Set(visible)
    for spot in visible + near.filter({ !first.contains($0) }) {
      let tile: Tile
      if let known = level.tiles[spot] {
        tile = known
      } else {
        let step = Self.side / level.scale
        tile = Tile(
          CGRect(x: CGFloat(spot.x) * step, y: CGFloat(spot.y) * step, width: step, height: step))
        tile.layer.frame = CGRect(
          x: CGFloat(spot.x) * Self.side, y: CGFloat(spot.y) * Self.side, width: Self.side,
          height: Self.side)
        level.layer.addSublayer(tile.layer)
        level.tiles[spot] = tile
      }
      draw(tile, spot, level)
    }
  }
  private func draw(_ tile: Tile, _ spot: Spot, _ l: Level) {
    guard !tile.busy, let part = tile.dirty else { return }
    tile.busy = true
    tile.dirty = nil
    let (scene, scale, density) = (scene, l.scale, density)
    let old = tile.layer.contents.map { $0 as! CGImage }
    let worker = workers[abs(spot.x &+ spot.y &* 2) % workers.count]
    worker.queue.async { [weak self] in
      let image = Self.render(
        scene, tile.area, part, scale: scale, density: density, over: old, worker.paint)
      DispatchQueue.main.async {
        tile.busy = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tile.layer.contents = image
        CATransaction.commit()
        guard let self else { return }
        // Something changed meanwhile, or this was the last missing tile.
        if tile.dirty != nil || self.complete { self.canvas.needsDisplay = true }
      }
    }
  }
  static func render(
    _ scene: PageScene, _ area: CGRect, _ part: CGRect, scale: CGFloat, density: CGFloat,
    over old: CGImage?, _ paint: Paint
  ) -> CGImage? {
    let pixels = Int(side * density)
    let z = CGFloat(pixels) / area.width
    guard
      let c = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
          | CGBitmapInfo.byteOrder32Little.rawValue)
    else { return old }
    let full = CGRect(x: 0, y: 0, width: pixels, height: pixels)
    c.translateBy(x: 0, y: CGFloat(pixels))
    c.scaleBy(x: 1, y: -1)
    // Whole pixels, so no seam remains around the redrawn part.
    let box = CGRect(
      x: (part.minX - area.minX) * z, y: (part.minY - area.minY) * z, width: part.width * z,
      height: part.height * z
    ).integral.intersection(full)
    if let old, box != full {
      c.saveGState()
      c.translateBy(x: 0, y: CGFloat(pixels))
      c.scaleBy(x: 1, y: -1)
      c.setBlendMode(.copy)
      c.interpolationQuality = .none
      c.draw(old, in: full)
      c.restoreGState()
      c.clip(to: box)
      c.clear(box)
    }
    c.scaleBy(x: z, y: z)
    c.translateBy(x: -area.minX, y: -area.minY)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    let target =
      old == nil
      ? area
      : CGRect(
        x: area.minX + box.minX / z, y: area.minY + box.minY / z, width: box.width / z,
        height: box.height / z)
    scene.draw(paint, c, target, scale)
    NSGraphicsContext.restoreGraphicsState()
    return c.makeImage()
  }
  // Every visible tile shows the current state.
  var complete: Bool {
    spots(canvas.viewport, level).allSatisfy {
      guard let t = level.tiles[$0] else { return false }
      return !t.busy && t.dirty == nil
    }
  }
  var drawnItems: Int { scene.items.count }
  // Nothing left to draw or to swap.
  var settled: Bool {
    source != nil && complete && previous == nil && overlay.held.isEmpty
      && abs(canvas.m.scale / level.scale - 1) <= 0.0005
  }
  private func finishLevel() {
    guard previous != nil || !overlay.held.isEmpty, complete else { return }
    previous?.layer.removeFromSuperlayer()
    previous = nil
    overlay.held = []
  }
}

final class PadOverlay: UIView {
  private unowned let canvas: Canvas
  var held = [Item]()
  private var filled = false
  private var drawn = 0  // Points of the unfinished stroke already on screen.
  private var stroke: UUID?
  init(_ c: Canvas) {
    canvas = c
    super.init(frame: .zero)
    isOpaque = false
    isUserInteractionEnabled = false
    contentMode = .redraw
  }
  required init?(coder: NSCoder) { fatalError() }
  private var used: Bool {
    let (c, m) = (canvas, canvas.m)
    return !held.isEmpty || c.draft != nil || !c.moving.isEmpty || !c.lasso.isEmpty || c.gap != nil
      || c.marquee != nil || !c.trail.points.isEmpty || c.mirrorMode != "Aus"
      || (m.tool == .select && !m.selection.isEmpty)
  }
  func refresh() {
    let now = used
    defer { filled = now }
    guard now || filled else { return }
    guard let area = tip() else {
      setNeedsDisplay()
      return
    }
    setNeedsDisplay(area)
  }
  // While writing only the last points change. Everything else about the stroke stays.
  private func tip() -> CGRect? {
    let (c, m) = (canvas, canvas.m)
    guard let t = c.draft, t.isStroke, t.ink.tip == nil, !t.ink.gradient, !c.shift, held.isEmpty,
      c.mirrorMode == "Aus"
    else {
      stroke = nil
      return nil
    }
    defer {
      stroke = t.id
      drawn = t.points.count
    }
    guard stroke == t.id, drawn <= t.points.count else { return nil }
    let r = t.points[max(0, drawn - 8)...].reduce(CGRect.null) {
      $0.union(CGRect(origin: $1, size: .zero))
    }
    let pad = t.ink.width * 2 * m.scale + 4
    return CGRect(
      x: r.minX * m.scale + m.offset.x, y: r.minY * m.scale + m.offset.y,
      width: r.width * m.scale, height: r.height * m.scale
    ).insetBy(dx: -pad, dy: -pad)
  }
  override func draw(_ rect: CGRect) {
    guard used, let c = UIGraphicsGetCurrentContext() else { return }
    let m = canvas.m
    c.translateBy(x: m.offset.x, y: m.offset.y)
    c.scaleBy(x: m.scale, y: m.scale)
    if m.page.paper != .free { c.clip(to: CGRect(origin: .zero, size: m.page.paper.size)) }
    for t in held { canvas.paint.draw(t, m.playing == t.id) }
    if !canvas.moving.isEmpty {
      for t in m.page.items where m.selection.contains(t.id) && m.page.visible(t) {
        canvas.paint.draw(canvas.target(t, canvas.world(canvas.last)), m.playing == t.id)
      }
    }
    canvas.paintOverlay(c, forClass: m.privacy)
  }
}
