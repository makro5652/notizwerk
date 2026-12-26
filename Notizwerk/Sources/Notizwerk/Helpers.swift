import SwiftUI

struct WorkspaceState: Codable {
  struct Position: Codable {
    var zoom: Double
    var origin: CGPoint
  }
  var current: UUID
  var views: [UUID: Position]
  var standard: Bool?  // Views from before 0.22 were fitted automatically and are left out once.
  var tabs: [UUID]
  var ink: Ink
  var pens: [String: Ink]?
  var collapsed: Set<String>
  var pinnedBooks: [String]?, recentBooks: [String]?, lastPages: [String: UUID]?, showSide: Bool?
}

enum Arrange: String, CaseIterable {
  case left = "Links"
  case center = "Horizontal zentrieren"
  case right = "Rechts"
  case top = "Oben"
  case middle = "Vertikal zentrieren"
  case bottom = "Unten"
  case horizontal = "Horizontal verteilen"
  case vertical = "Vertikal verteilen"
}

enum Chemistry: String, CaseIterable {
  case ring = "Benzol · Kreis"
  case kekule = "Benzol · Doppelbindungen"
  case cyclohexane = "Cyclohexan"
  case pentagon = "Fünfring"
  case double = "Doppelbindung"
  case triple = "Dreifachbindung"
  case equilibrium = "Gleichgewichtspfeil"
  func objects(at p: CGPoint, ink: Ink) -> [Item] {
    let group = UUID()
    var items = [Item]()
    var style = ink
    style.enabled = false
    func line(_ path: [CGPoint], _ arrow: Bool = false) {
      var t = Item(kind: arrow ? .arrow : .line, ink: style, points: path)
      t.finish()
      items.append(t)
    }
    func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: p.x + x, y: p.y + y) }
    switch self {
    case .double, .triple:
      for y in self == .double ? [-4.0, 4.0] : [-8.0, 0, 8.0] {
        line([point(-35, y), point(35, y)])
      }
    case .equilibrium:
      line([point(-58, -6), point(58, -6)], true)
      line([point(58, 6), point(-58, 6)], true)
    default:
      let n = self == .pentagon ? 5 : 6
      line(Polygons.regular(n, p, 70, n == 5 ? -.pi / 2 : 0))
      if self == .ring {
        items.append(
          Item(
            kind: .oval, box: CGRect(x: p.x - 39, y: p.y - 39, width: 78, height: 78), ink: style))
      }
      if self == .kekule {
        let inner = Polygons.regular(6, p, 57, 0)
        for i in [0, 2, 4] { line([inner[i], inner[i + 1]]) }
      }
    }
    if items.count > 1 { for i in items.indices { items[i].group = group } }
    return items
  }
}
extension Board {
  var workspaceFile: URL { root.appendingPathComponent("Fenster.json") }
  func keepWorkspace() {
    guard !damaged else { return }
    rememberBook()
    positions[page.id] = (scale, offset)
    let ids = Set(lib.pages.map { $0.id })
    let state = WorkspaceState(
      current: page.id,
      views: positions.filter { ids.contains($0.key) }.mapValues {
        .init(zoom: $0.0, origin: $0.1)
      }, standard: true, tabs: tabs.filter { ids.contains($0) }, ink: ink,
      pens: Dictionary(uniqueKeysWithValues: pens.map { ($0.key.rawValue, $0.value) }), collapsed: collapsed,
      pinnedBooks: pinnedBooks, recentBooks: recentBooks, lastPages: lastPages, showSide: showSide)
    do { try JSONEncoder().encode(state).write(to: workspaceFile, options: .atomic) } catch {
      status = "Ansicht nicht gesichert"
    }
  }
  func resumeWorkspace() {
    guard let data = try? Data(contentsOf: workspaceFile),
      let state = try? JSONDecoder().decode(WorkspaceState.self, from: data)
    else {
      unplaced = true
      return
    }
    positions = (state.standard == true ? state.views : [:]).mapValues { (max(0.001, min(12, $0.zoom)), $0.origin) }
    tabs = state.tabs.filter { id in lib.pages.contains { $0.id == id } }
    current = lib.pages.firstIndex { $0.id == state.current } ?? 0
    showPosition()
    for (name, ink) in state.pens ?? [:] { if let t = Tool(rawValue: name) { pens[t] = ink } }
    if let preset = state.ink.presetTool { tool = preset }  // Before the ink, it brings its own.
    ink = state.ink
    // Once: the former standard blue becomes the new standard black.
    if !UserDefaults.standard.bool(forKey: "NWSchwarz") {
      UserDefaults.standard.set(true, forKey: "NWSchwarz")
      if ink.color == "194B98" { ink.color = Ink().color }
    }
    pressure = ink.pressure ?? true
    collapsed = state.collapsed
    let books = Set((lib.nodes ?? []).map(\.tag))
    pinnedBooks = (state.pinnedBooks ?? []).filter(books.contains)
    recentBooks = (state.recentBooks ?? []).filter(books.contains)
    lastPages = (state.lastPages ?? [:]).filter { books.contains($0.key) }
    showSide = state.showSide ?? true
    rememberBook()
  }
  func addChemistry(_ kind: Chemistry) {
    finishInline()
    let items = kind.objects(at: middle, ink: ink).map { newItem($0) }
    edit { s in
      s.off?.removeAll { $0 == layer }
      s.items += items
    }
    selection = Set(items.map { $0.id })
    tool = .select
    canvas?.window?.makeFirstResponder(canvas)
  }
  func expandGroups(_ ids: Set<UUID>) -> Set<UUID> {
    let groups = Set(page.items.compactMap { ids.contains($0.id) ? $0.group : nil })
    if groups.isEmpty { return ids }
    return ids.union(
      page.items.compactMap { t in
        guard let group = t.group, groups.contains(group), !t.locked, page.visible(t),
          !privacy || !t.hidden
        else { return nil }
        return t.id
      })
  }
  func groupSelection(_ together: Bool) {
    guard !selected.isEmpty else { return }
    let id = together ? UUID() : nil
    changeSelected { $0.group = id }
  }
  var grouped: Bool { selected.contains { $0.group != nil } }
  func uniqueGroups(_ list: [Item]) -> [Item] {
    var map = [UUID: UUID]()
    return list.map { t in
      var copy = t
      if let g = t.group {
        let new = map[g] ?? UUID()
        map[g] = new
        copy.group = new
      }
      return copy
    }
  }
  func nudge(_ dx: Double, _ dy: Double) {
    guard !selected.isEmpty else { return }
    changeSelected { $0.box = $0.box.offsetBy(dx: dx, dy: dy) }
  }
  var units: [UUID: CGRect] {
    Dictionary(grouping: selected, by: { $0.group ?? $0.id }).mapValues {
      $0.reduce(CGRect.null) { $0.union($1.bounds) }
    }
  }
  func arrange(_ kind: Arrange) {
    let blocks = units
    guard blocks.count > 1 else { return }
    let all = blocks.values.reduce(CGRect.null) { $0.union($1) }
    var shifts = [UUID: CGPoint]()
    if kind == .horizontal || kind == .vertical {
      let horizontal = kind == .horizontal
      let order = blocks.sorted {
        horizontal ? $0.value.midX < $1.value.midX : $0.value.midY < $1.value.midY
      }
      let lengths = order.reduce(0.0) { $0 + (horizontal ? $1.value.width : $1.value.height) }
      let gap = ((horizontal ? all.width : all.height) - lengths) / Double(order.count - 1)
      var position = horizontal ? all.minX : all.minY
      for (id, r) in order {
        shifts[id] =
          horizontal ? CGPoint(x: position - r.minX, y: 0) : CGPoint(x: 0, y: position - r.minY)
        position += (horizontal ? r.width : r.height) + gap
      }
    } else {
      for (id, r) in blocks {
        var p = CGPoint.zero
        switch kind {
        case .left: p.x = all.minX - r.minX
        case .center: p.x = all.midX - r.midX
        case .right: p.x = all.maxX - r.maxX
        case .top: p.y = all.minY - r.minY
        case .middle: p.y = all.midY - r.midY
        case .bottom: p.y = all.maxY - r.maxY
        default: break
        }
        shifts[id] = p
      }
    }
    changeSelected { t in
      if let p = shifts[t.group ?? t.id] { t.box = t.box.offsetBy(dx: p.x, dy: p.y) }
    }
  }
  func focusSelection() {
    let r = selected.reduce(CGRect.null) { $0.union($1.bounds) }
    guard !r.isNull, let size = canvas?.bounds.size else { return }
    scale = max(
      0.001, min(8, (size.width - 100) / max(1, r.width), (size.height - 100) / max(1, r.height)))
    offset = CGPoint(x: size.width / 2 - r.midX * scale, y: size.height / 2 - r.midY * scale)
  }
  func chooseTool(_ t: Tool) {
    finishInline()
    tool = t
    if !focusMode { ribbon = "Zeichnen" }
    canvas?.window?.makeFirstResponder(canvas)
  }
  func toggleFocus() {
    finishInline()
    focusMode.toggle()
    canvas?.window?.makeFirstResponder(canvas)
  }
}

extension Board {
  func rememberBook() {
    let book = page.book
    lastPages[book] = page.id
    for n in outline.chain(page.node) { lastPages[n.tag] = page.id }
    if recentBooks.first != book {
      recentBooks = [book] + recentBooks.filter { $0 != book }.prefix(11)
    }
  }
  func togglePin(_ book: String) {
    if pinnedBooks.contains(book) {
      pinnedBooks.removeAll { $0 == book }
    } else {
      pinnedBooks.append(book)
    }
    keepWorkspace()
  }
  func openBook(_ book: String) {
    let last = lastPages[book]
    if let i = lib.pages.firstIndex(where: { $0.book == book && $0.id == last })
      ?? lib.pages.firstIndex(where: { $0.book == book })
    {
      if page.book != book { go(i) }
      rememberBook()
    }
  }
  func bookHex(_ book: String) -> String {
    let palette = ["6852C9", "167C78", "BC4D65", "346DB8", "A0621B", "7B4598", "34734C", "3B6582"]
    return lib.colors?[book] ?? palette[book.utf8.reduce(0) { ($0 * 31 + Int($1)) % palette.count }]
  }
}

// Above and to the left of its start the page holds still. A second swipe in the same direction,
// begun there within a second, lets the view go on.
struct PanEdge {
  var openX = false, openY = false
  fileprivate var armedX = false, armedY = false, atX = false, atY = false
  fileprivate var pulled = CGPoint.zero, last = 0.0, armedAt = 0.0
}
extension Board {
  // The farthest offset without a second swipe. Content above or left of the page stays in reach.
  func panLimit(_ z: CGFloat, for p: CGPoint) -> CGPoint {
    guard let canvas, canvas.bounds.width > 1 else { return CGPoint(x: CGFloat.infinity, y: .infinity) }
    let width = page.paper == .free ? 700 : page.paper.size.width
    var limit = CGPoint(
      x: max(18, (canvas.bounds.width - width * z) / 2), y: max(50, canvas.coveredTop + 18))
    // Going through all objects is only needed at the edge.
    if p.x > limit.x - 1 || p.y > limit.y - 1 {
      let b = page.extent
      if !b.isNull {
        limit.x = max(limit.x, 18 - min(0, b.minX) * z)
        limit.y = max(limit.y, max(50, canvas.coveredTop + 18) - min(0, b.minY) * z)
      }
    }
    return limit
  }
  func panBegan() {
    let limit = panLimit(scale, for: offset)
    let again = ProcessInfo.processInfo.systemUptime - edge.armedAt < 1
    edge.openX = (edge.openX && offset.x > limit.x + 0.5) || (again && edge.armedX)
    edge.openY = (edge.openY && offset.y > limit.y + 0.5) || (again && edge.armedY)
    edge.atX = !edge.openX && offset.x >= limit.x - 0.5
    edge.atY = !edge.openY && offset.y >= limit.y - 0.5
    (edge.armedX, edge.armedY, edge.pulled) = (false, false, .zero)
  }
  func pan(_ dx: CGFloat, _ dy: CGFloat) {
    edge.pulled.x += dx
    edge.pulled.y += dy
    edge.last = ProcessInfo.processInfo.systemUptime
    var p = CGPoint(x: offset.x + dx, y: offset.y + dy)
    let limit = panLimit(scale, for: p)
    if !edge.openX && dx > 0 { p.x = min(p.x, max(offset.x, limit.x)) }
    if !edge.openY && dy > 0 { p.y = min(p.y, max(offset.y, limit.y)) }
    offset = p
  }
  func panEnded() {
    let d = edge.pulled
    edge.armedX = edge.atX && d.x > 20 && d.x * 2 > abs(d.y)
    edge.armedY = edge.atY && d.y > 20 && d.y * 2 > abs(d.x)
    edge.armedAt = edge.last
  }
}
