import AVFoundation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

let a4 = CGSize(width: 210 * 72.0 / 25.4, height: 297 * 72.0 / 25.4)
enum Paper: String, Codable, CaseIterable {
  case free = "Endlos"
  case portrait = "A4 Hoch"
  case landscape = "A4 Quer"
  var size: CGSize { self == .landscape ? CGSize(width: a4.height, height: a4.width) : a4 }
}
enum Grid: String, Codable, CaseIterable {
  case plain = "Blanko"
  case dots = "Punkte"
  case squares = "Karos"
  case lines = "Linien"
}
enum Tool: String, Codable, CaseIterable {
  case pipette = "Pipette"
  case bucket = "Fläche füllen"
  case warp = "Verformen"
  case select = "Auswahl"
  case hand = "Hand"
  case pen = "Stift"
  case marker = "Textmarker"
  case erase = "Radierer"
  case text = "Text"
  case line = "Linie"
  case arrow = "Pfeil"
  case rect = "Rechteck"
  case oval = "Ellipse"
  case triangle = "Dreieck"
  case square = "Quadrat"
  case pentagon = "Fünfeck"
  case hexagon = "Sechseck"
  var sides: Int? {
    switch self {
    case .triangle: return 3
    case .square: return 4
    case .pentagon: return 5
    case .hexagon: return 6
    default: return nil
    }
  }
  case laser = "Laser"
  case frame = "Druckrahmen"
  case image = "Bild"
  case pdf = "PDF"
  case audio = "Audio"
  case link = "Link"
  case lasso = "Lasso"
  case space = "Platz einfügen"
  case felt = "Marker"
  case table = "Tabelle"
  case file = "Datei"
  var icon: String {
    switch self {
    case .pipette: return "eyedropper"
    case .bucket: return "drop.fill"
    case .warp: return "hand.draw"
    case .lasso: return "lasso"
    case .space: return "arrow.up.and.down"
    case .felt: return "paintbrush.pointed"
    case .table: return "tablecells"
    case .file: return "paperclip"
    case .select: return "cursorarrow"
    case .hand: return "hand.raised"
    case .pen: return "pencil.tip"
    case .marker: return "highlighter"
    case .erase: return "eraser"
    case .text: return "textformat"
    case .line: return "line.diagonal"
    case .arrow: return "arrow.up.right"
    case .rect: return "rectangle"
    case .oval: return "oval"
    case .triangle: return "triangle"
    case .square: return "square"
    case .pentagon: return "pentagon"
    case .hexagon: return "hexagon"
    case .laser: return "scope"
    case .frame: return "printer"
    case .image: return "photo"
    case .pdf: return "doc"
    case .audio: return "waveform"
    case .link: return "link"
    }
  }
}
struct Ink: Codable, Equatable {
  var color = "000000", end = "00A991", gradient = false, width = 2.5, smooth = 25.0, enabled = true
  var tip: BrushTip?
  var opacity: Double?, spacing: Double?, texture: Double?, taper: Double?
  var nib: String?, presetTool: Tool?, pressure: Bool?
}
extension NSColor {
  convenience init(hex: String) {
    let x = Int(hex, radix: 16) ?? 0
    self.init(
      srgbRed: Double(x >> 16) / 255, green: Double((x >> 8) & 255) / 255,
      blue: Double(x & 255) / 255, alpha: 1)
  }
  var hex: String {
    let c = usingColorSpace(.sRGB) ?? .black
    return String(
      format: "%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255),
      Int(c.blueComponent * 255))
  }
}
struct Item: Identifiable, Codable, Equatable {
  var id = UUID(), kind: Tool = .pen, box: CGRect = .zero, ink = Ink(), points = [CGPoint](),
    value = "", asset = "", index = 1, locked = false, hidden = false
  var fill: String?
  var label: String?  // Shown title of a link inside the library.
  // Position of an erased piece within its original brush stroke. Keeps grain, pattern and taper.
  var strokeStart: Double?, strokeLength: Double?
  var grain: CGPoint?  // Where the original stroke began, seen from the erased piece.
  var formula: Bool?
  var textWidth: Double?, marks: [Int: [Item]]?, pdfCount: Int?, rich: Data?, cells: CellGrid?
  var group: UUID?
  var role: String?  // Title or date in the heading of a page.
  var crop: CGRect?  // Shown part of a picture in unit coordinates. The file stays whole.
  var angle: Double?, sx: Double?, sy: Double?, layer: String?, second: Double?,
    recordingID: String?
  var bold: Bool?, italic: Bool?, underline: Bool?, face: String?, tiltWidths: [Double]?
  var isStroke: Bool { kind == .pen || kind == .marker || kind == .felt }
  mutating func finish() {
    guard let p = points.first else { return }
    var minX = p.x
    var maxX = p.x
    var minY = p.y
    var maxY = p.y
    for q in points {
      minX = min(q.x, minX)
      maxX = max(q.x, maxX)
      minY = min(q.y, minY)
      maxY = max(q.y, maxY)
    }
    let pad = ink.width * (ink.tip == nil ? 0.5 : 0.85)
    box = CGRect(
      x: minX - pad, y: minY - pad, width: maxX - minX + 2 * pad, height: maxY - minY + 2 * pad)
    points = points.map { CGPoint(x: $0.x - box.minX, y: $0.y - box.minY) }
  }
  var filtered: [CGPoint] {
    guard kind != .line, ink.enabled, ink.smooth > 0, points.count > 2 else { return points }
    var result = points
    for i in 1..<(points.count - 1) {
      let p = result[i - 1]
      let q = points[i]
      let d = hypot(q.x - p.x, q.y - p.y)
      let weight = 1 - 0.88 * ink.smooth / 100 / (1 + d / 28)
      result[i] = CGPoint(x: p.x + (q.x - p.x) * weight, y: p.y + (q.y - p.y) * weight)
    }
    return result
  }
  func hit(_ point: CGPoint, _ radius: CGFloat) -> Bool {
    let p = point.applying(transform.inverted())
    let tolerance = radius / max(0.01, min(abs(sx ?? 1), abs(sy ?? 1)))
    guard box.insetBy(dx: -tolerance, dy: -tolerance).contains(p) else { return false }
    if fill != nil, closedPath?.contains(p) == true { return true }
    if kind == .rect || kind == .frame {
      return !box.insetBy(dx: tolerance + ink.width, dy: tolerance + ink.width).contains(p)
    }
    if !isStroke && kind != .line && kind != .arrow { return true }
    var last = points.first ?? .zero
    let x = p.x - box.minX
    let y = p.y - box.minY
    for q in filtered {
      let dx = q.x - last.x
      let dy = q.y - last.y
      let t = max(
        0, min(1, ((x - last.x) * dx + (y - last.y) * dy) / max(0.00001, dx * dx + dy * dy)))
      if hypot(x - last.x - t * dx, y - last.y - t * dy) < tolerance + ink.width / 2 { return true }
      last = q
    }
    return false
  }
}
struct Assignment: Codable, Equatable {
  var feedback: String?
  var server: String, user: String, job: String, batch: UUID, index: Int, count: Int, rev: Int,
    body: String, answer: String, landscape: Bool
}
struct Sheet: Identifiable, Codable, Equatable {
  var id = UUID(), book = "Unterricht", name = "Neue Seite", paper = Paper.free, grid = Grid.dots,
    items = [Item]()
  var section: String?, assignment: Assignment?
  var course: CoursePage?
  var node: UUID?  // Place in the tree. Book and section are derived from it.
  var off: [String]?
  var pdfText: String?
  var tint: String?, star: Bool?, tags: String?
  var extent: CGRect {
    items.filter { visible($0) && !$0.hidden && $0.kind != .frame }.reduce(CGRect.null) {
      $0.union($1.bounds)
    }
  }
}
struct PageShare: Codable, Equatable {
  var account: String, course: String, section: String, remote: String, rev: Int, signature: String
}
struct Library: Codable, Equatable {
  var autoDrafts: [String: String]?
  var courseBooks: [String: String]?, sharedPages: [String: PageShare]?
  var colors: [String: String]?, cards: [Card]?
  var handouts: [String: String]?  // Templates made from private content, per account and course.
  var trash: [Sheet]?, versions: [Sheet]?, templates: [Sheet]?
  var nodes: [Node]?, trashNodes: [Node]?
  var sync: [String: BookSync]?  // Notebooks that are kept in step with the server.
  var pages = [Sheet(name: "Meine erste Tafel")], presets = [String: Ink]()
}
struct Editor: Identifiable {
  let id = UUID()
  var title: String, text: String
  let apply: (String) -> Void
}
final class ZoomLevel: ObservableObject {
  @Published fileprivate(set) var value = 100
  var percent: Int {
    get { value }
    set { if newValue != value { value = newValue } }
  }
}
final class Board: ObservableObject {
  @Published var equation: EquationDraft?
  @Published var lib = Library()
  @Published var collapsed = Set<String>()
  @Published var pinnedBooks = [String]()
  @Published var recentBooks = [String]()
  var lastPages = [String: UUID]()
  @Published var current = 0
  @Published var place: UUID?  // Last tapped node of the side column. New pages go there.
  @Published var symmetry = "Aus"
  // Short confirmation with an undo button. Any further change dismisses it.
  @Published var notice: String?
  var lastBrush: Ink?
  var writingPen: Ink?, writingTool = Tool.pen
  // Marker and felt pen keep their own colour and width. All other tools share the pen.
  var pens = [Tool: Ink]()
  func slot(_ t: Tool) -> Tool { t == .marker || t == .felt ? t : .pen }
  @Published var studio = false {
    didSet {
      if !studio && oldValue {
        if ink.tip != nil { lastBrush = ink }
        guard let pen = writingPen else { return }
        writingPen = nil
        if [.pen, .warp, .bucket, .pipette].contains(tool) { tool = writingTool }
        pens[.pen] = pen
        if slot(tool) == .pen {
          ink = pen
          pressure = pen.pressure ?? true
        }
      }
    }
  }
  @Published var warpSize = 44.0
  @Published var tool = Tool.pen {
    didSet {
      if tool != .select && cropDraft != nil { cropDraft = nil }
      let (old, new) = (slot(oldValue), slot(tool))
      if old != new {
        var kept = ink
        kept.pressure = pressure
        pens[old] = kept
        ink = pens[new] ?? PenPreset.defaults.first { $0.tool == new }!.ink
        pressure = ink.pressure ?? true
      }
      updateTextBar()
    }
  }
  @Published var ink = PenPreset.defaults[0].ink
  @Published var selection = Set<UUID>() {
    didSet {
      if let c = cropDraft, selection != [c.id] { cropDraft = nil }
      updateTextBar()
    }
  }
  @Published var cropDraft: CropDraft?
  @Published var transcript: Transcript?
  @Published var stickerPanel = false
  // Not published: moving the sheet must not rebuild the whole interface for every frame.
  let zoomLevel = ZoomLevel()
  var scale = 1.0 {
    didSet {
      zoomLevel.percent = Int(scale * 100)
      unplaced = false
      #if os(macOS)
        if let canvas { canvas.window?.invalidateCursorRects(for: canvas) }
      #endif
      viewMoved()
    }
  }
  var offset = CGPoint(x: 50, y: 50) { didSet { viewMoved() } }
  var edge = PanEdge()
  private func viewMoved() {
    canvas?.needsDisplay = true
    positionInline()
    updateTextBar()
  }
  @Published var privacy = false
  @Published var showSide = true
  @Published var incoming = [PendingPDF]()
  @Published var annotationID: UUID?
  @Published var writing: WordSession?
  @Published var spreadsheet: GridSession?
  var inlineCheckpoint = false
  var inlineHost: GridDocument?
  var inlineOrigin = CGPoint.zero
  var inlineUnit = CGSize(width: 1, height: 1)
  var inlineAngle = 0.0
  let textBar = TextBarState()
  var textBarItems = [Item]()
  var dismissing = false
  var activeCell = (0, 0)
  @Published var editor: Editor?
  @Published var naming: Naming? { didSet { if naming == nil && oldValue != nil { listRound += 1 } } }
  var tapped: UUID?  // Page chosen in the list. It is in view already, the list does not move.
  private(set) var listRound = 0  // Counts finished names, see freshList.
  var unplaced = false  // The canvas has no size yet.
  @Published var error: String?
  @Published var pick: Pick?
  @Published var lost: UUID?  // Deleted link target.
  @Published var question: Question?
  // Set while the app is connected to a course server.
  var courseCall: ((String, [String: Any]) -> Void)?
  var courseChanged: (() -> Void)?
  var courseSeek: ((UUID) -> Void)?
  var refused: UUID?
  var publishing = false
  @Published var playing: UUID?
  @Published var fontSize = 22.0
  @Published var past = [Library]()
  @Published var future = [Library]()
  @Published var status = "Lokal"
  var page: Sheet {
    get { lib.pages[current] }
    set { lib.pages[current] = newValue }
  }
  @Published var ribbon = "Zeichnen"
  @Published var recording = false
  @Published var bold = false
  @Published var italic = false
  @Published var underline = false
  @Published var face = "System"
  @Published var focusMode = false
  @Published var study = false
  @Published var clip: Clip?
  @Published var scanning = false
  @Published var replay = false
  let reading = Reading()
  @Published var blackout = false
  @Published var projector: NSWindow?
  var copied = [Item](), copyToken: String?
  @Published var headings = UserDefaults.standard.object(forKey: Heading.key) as? Bool ?? true {
    didSet { UserDefaults.standard.set(headings, forKey: Heading.key) }
  }
  var beforeTitle: (tool: Tool, ribbon: String)?  // Drawing goes on after the title.
  @Published var autoShapes = UserDefaults.standard.bool(forKey: "FormenErkennen") {
    didSet { UserDefaults.standard.set(autoShapes, forKey: "FormenErkennen") }
  }
  @Published var snap = false
  @Published var eraseMode = "Alles"
  @Published var layer = "Notizen"
  @Published var tabs = [UUID]()
  var positions = [UUID: (Double, CGPoint)]()
  @Published var pressure = true
  var recorder: AVAudioRecorder?
  var recPage: UUID?
  var player: AVAudioPlayer?
  weak var canvas: Canvas?
  @Published var root: URL
  @Published var copying = false
  @Published var transferStatus = ""
  static let storageKey = "NotizwerkBibliothekURL"
  var file: URL { root.appendingPathComponent("Bibliothek.json") }
  var pending: DispatchWorkItem?
  let disk = DispatchQueue(label: "de.tafelwerk.bibliothek", qos: .utility)
  let writer = LibraryWriter()  // Only used on the disk queue.
  var generation = 0
  var damaged = false
  var fresh = false  // The own library did not exist before this start.
  var assets: URL { root.appendingPathComponent("Medien") }
  init(root explicit: URL? = nil) {
    let custom = explicit == nil ? UserDefaults.standard.url(forKey: Board.storageKey) : nil
    let root =
      explicit ?? custom
      ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Tafelwerk")
    self.root = root
    do {
      if custom != nil
        && (!FileManager.default.fileExists(atPath: file.path)
          || !FileManager.default.fileExists(atPath: assets.path))
      {
        throw NSError(
          domain: "Bibliothek", code: 1,
          userInfo: [
            NSLocalizedDescriptionKey:
              "Speicherordner fehlt. Bitte Laufwerk verbinden und Notizwerk neu starten. "
              + root.path
          ])
      }
      try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
      if FileManager.default.fileExists(atPath: file.path) {
        let (loaded, data) = try LibraryWriter.load(file)
        guard !loaded.pages.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        lib = loaded
        if loaded.nodes == nil {
          let old = root.appendingPathComponent("Stand-vor-0.13.json")
          if !FileManager.default.fileExists(atPath: old.path) {
            try data.write(to: old, options: .withoutOverwriting)
          }
        }
        adopt()
        resumeWorkspace()
        let recovery = root.appendingPathComponent("Stand-vor-0.6.json")
        if !FileManager.default.fileExists(atPath: recovery.path) {
          try data.write(to: recovery, options: .withoutOverwriting)
        }
        try data.write(to: root.appendingPathComponent("LetzterStart.json"), options: .atomic)
      } else {
        unplaced = true
        fresh = explicit == nil
      }
      adopt()
      purgeArchive()
    } catch {
      damaged = true
      self.error = "Speicherproblem. Original bleibt geschützt. " + error.localizedDescription
    }
  }
  // Not whole: only what changed, for moments that come often.
  func save(whole: Bool = true) {
    if !damaged { adopt() }
    keepWorkspace()
    generation += 1
    pending?.cancel()
    guard !damaged else {
      status = "Speichern gesperrt"
      return
    }
    let snapshot = lib
    let destination = file
    do {
      try disk.sync { try writer.save(snapshot, to: destination, whole: whole) }
      status = "Gesichert"
    } catch {
      self.error = error.localizedDescription
      status = "Speicherfehler"
    }
  }
  func changed() {
    guard !damaged else {
      status = "Speichern gesperrt"
      return
    }
    adopt()
    status = "Sichere …"
    pending?.cancel()
    generation += 1
    let revision = generation
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.generation == revision else { return }
      let snapshot = self.lib
      let destination = self.file
      let writer = self.writer
      self.disk.async { [weak self] in
        let result = Result {
          try writer.save(snapshot, to: destination, whole: false)
        }
        DispatchQueue.main.async { [weak self] in
          guard let self, self.generation == revision else { return }
          switch result {
          case .success: self.status = "Gesichert"
          case .failure(let err):
            self.error = err.localizedDescription
            self.status = "Speicherfehler"
          }
        }
      }
    }
    pending = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
  }
  func checkpoint() {
    notice = nil
    past.append(lib)
    if past.count > 60 { past.removeFirst() }
    future = []
  }
  func edit(_ f: (inout Sheet) -> Void) {
    var s = page
    f(&s)
    if readOnly && (s.items != page.items || s.paper != page.paper || s.grid != page.grid) {
      refuse()
      return
    }
    checkpoint()
    page = s
    changed()
  }
  func undo(_ redo: Bool = false) {
    finishInline()
    notice = nil
    annotationID = nil
    let id = page.id
    let sync = lib.sync
    if redo {
      guard let l = future.popLast() else { return }
      past.append(lib)
      current = 0
      lib = l
    } else {
      guard let l = past.popLast() else { return }
      future.append(lib)
      current = 0
      lib = l
    }
    lib.sync = sync  // Undo is a new change, not a return to an old server state.
    if let now = redo ? past.last : future.last, now.nodes?.contains(where: { $0.course != nil }) == true {
      var l = lib
      l.keepCourses(from: now)
      lib = l
    }
    current = lib.pages.firstIndex { $0.id == id } ?? 0
    selection = []
    stop()
    changed()
  }
  func go(_ i: Int) {
    finishInline()
    editor = nil
    equation = nil
    annotationID = nil
    rememberBook()
    positions[page.id] = (scale, offset)
    stop()
    selection = []
    current = i
    place = page.node
    rememberBook()
    collapsed.remove(page.book)
    showPosition()
  }
  func add(_ s: Sheet) {
    checkpoint()
    var s = s
    if s.node == nil && s.section == nil && s.book == page.book { s.node = page.node }
    if let node = s.node { s.node = landing(node) }
    defer { if let node = s.node, courseTag(node) != nil { courseChanged?() } }
    lib.pages.append(s)
    adopt()  // go() needs the book of the node.
    go(lib.pages.count - 1)
    changed()
  }
  // A new page in the place that was used last and with the look of the current page.
  func newPage(_ paper: Paper? = nil, in node: UUID? = nil) {
    let chosen = place.flatMap { outline.nodes[$0]?.id }
    var s = like(Sheet(book: page.book), paper)
    s.node = landing(node ?? chosen ?? page.node)
    for n in outline.chain(s.node) { collapsed.remove(n.tag) }
    add(s)
    #if os(macOS)
      if canvas != nil { editTitle() }
    #endif
  }
  // Paper, grid and color of the current page.
  func like(_ sheet: Sheet, _ paper: Paper? = nil) -> Sheet {
    var s = sheet
    s.paper = paper ?? page.paper
    s.grid = page.grid
    s.tint = page.tint
    return headed(s)
  }
  func removePage() {
    guard lib.pages.count > 1 else { return }
    if let c = page.course {
      if c.tag.writable && !c.tag.fixed {
        course("deleteNode", page.id)
      } else {
        error =
          c.tag.staff
          ? "In Schülerheften kannst du nichts löschen."
          : "Diese Seite gehört zum Kurs und lässt sich nicht löschen."
      }
      return
    }
    checkpoint()
    let i = current
    lib.trash = (lib.trash ?? []) + [page]
    let near = lib.pages.indices.filter { $0 != i && lib.pages[$0].node == page.node }
    let peers =
      near.isEmpty
      ? lib.pages.indices.filter { $0 != i && lib.pages[$0].book == page.book } : near
    let next = peers.first { $0 > i } ?? peers.last ?? (i > 0 ? i - 1 : 1)
    go(next)
    if next > i { current = next - 1 }
    lib.pages.remove(at: i)
    changed()
    notice = "Seite in den Papierkorb gelegt"
  }
  // How a page opens: 150 percent from its top, narrower only where the sheet would not fit.
  func standardView() {
    let area = canvas?.bounds.size ?? .zero
    let known = area.width > 1
    let free = page.paper == .free
    let width = free ? 700 : page.paper.size.width
    let space = known ? area.width : 1100
    scale = min(1.5, max(0.1, (space - 36) / width))
    var start = CGPoint.zero
    // Endless pages may have everything far away from the origin.
    if free, !page.extent.isNull {
      let b = page.extent
      if !CGRect(x: 0, y: 0, width: width, height: 500).intersects(b) { start = b.origin }
    }
    offset = CGPoint(
      x: (space - width * scale) / 2 - start.x * scale,
      y: max(50, (canvas?.coveredTop ?? 0) + 18) - start.y * scale)
    unplaced = !known
    edge = PanEdge()
  }
  func fit() {
    let size = canvas?.bounds.size ?? CGSize(width: 900, height: 700)
    var b = CGRect(origin: .zero, size: page.paper.size)
    if page.paper == .free {
      b = page.items.filter { page.visible($0) && (!privacy || !$0.hidden) }.reduce(CGRect.null) {
        $0.union($1.bounds)
      }
    }
    if b.isNull || (page.paper == .free && page.onlyHeading) {
      scale = 1
      offset = CGPoint(x: 50, y: 50)
      return
    }
    scale = max(
      0.001, min(2, min((size.width - 36) / max(1, b.width), (size.height - 36) / max(1, b.height)))
    )
    offset = CGPoint(x: size.width / 2 - b.midX * scale, y: size.height / 2 - b.midY * scale)
  }
  func zoom(_ factor: CGFloat, at: CGPoint? = nil) {
    let p = at ?? CGPoint(x: (canvas?.bounds.midX ?? 400), y: (canvas?.bounds.midY ?? 300))
    let z = min(12, max(0.001, scale * factor))
    let moved = CGPoint(x: p.x + (offset.x - p.x) * z / scale, y: p.y + (offset.y - p.y) * z / scale)
    // Zooming must not slip past the start of the page either.
    let before = panLimit(scale, for: offset)
    let after = panLimit(z, for: moved)
    offset = CGPoint(
      x: !edge.openX && offset.x <= before.x + 0.5 ? min(moved.x, after.x) : moved.x,
      y: !edge.openY && offset.y <= before.y + 0.5 ? min(moved.y, after.y) : moved.y)
    scale = z
  }
  func changeSelected(_ f: (inout Item) -> Void) {
    let ids = Set(selected.map { $0.id })
    edit { s in for i in s.items.indices where ids.contains(s.items[i].id) { f(&s.items[i]) } }
  }
  func delete() {
    let ids = selection
    edit { $0.items.removeAll { ids.contains($0.id) && !$0.locked } }
    selection = []
  }
  func duplicate() {
    var copies = uniqueGroups(selected)
    for i in copies.indices {
      copies[i].id = UUID()
      copies[i].box = copies[i].box.offsetBy(dx: 22, dy: 22)
      copies[i].locked = false
    }
    edit { $0.items += copies }
    selection = Set(copies.map { $0.id })
  }
  func stop() {
    reading.stop()
    player?.stop()
    playing = nil
    player = nil
  }
  func play(_ item: Item) {
    if playing == item.id, player?.isPlaying == true {
      player?.pause()
      playing = nil
      return
    }
    do {
      let url = assets.appendingPathComponent(item.asset)
      if player?.url != url { player = try AVAudioPlayer(contentsOf: url) }
      guard player?.play() == true else { throw CocoaError(.fileReadUnknown) }
      playing = item.id
    } catch { self.error = "Audio konnte nicht abgespielt werden. " + error.localizedDescription }
  }
  func prompt(_ title: String, _ value: String = "", _ f: @escaping (String) -> Void) {
    finishInline()
    editor = Editor(title: title, text: value, apply: f)
  }
  func insert(_ source: Item) {
    finishInline()
    annotationID = nil
    let item = newItem(source)
    edit {
      $0.off?.removeAll { $0 == item.layer }
      $0.items.append(item)
    }
    selection = [item.id]
    tool = .select
  }
  func write(at p: CGPoint, old: Item? = nil, prefix: String = "") {
    finishInline()
    if let old, old.formula == true {
      formula(old)
      return
    }
    var t = old ?? Item(kind: .text, box: CGRect(origin: p, size: .zero))
    if old == nil {
      t.value = prefix
      t.ink.width = fontSize
      t.face = face
      t.bold = bold
      t.italic = italic
      t.underline = underline
    }
    beginWord(t)
  }

}

struct Card: Codable, Identifiable, Equatable {
  var id = UUID()
  var book: String, front: String, back: String
  var known = false
}
