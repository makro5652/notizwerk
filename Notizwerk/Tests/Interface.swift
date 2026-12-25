import AppKit
import SwiftUI

// Renders the real interface in an off-screen window and drives the canvas with input events.
@main struct InterfaceTest {
  @MainActor static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    Task { @MainActor in
      do {
        try await run()
        exit(0)
      } catch {
        print(error)
        exit(1)
      }
    }
    app.run()
  }
  // A course notebook as the server describes it, for both views and their dialogs.
  @MainActor static func courseViews(
    _ m: Board, _ window: NSWindow, _ out: URL, _ capture: (String) async throws -> Void
  ) async throws {
    let s = School()
    s.server = "https://kurse.example"
    s.user = ["id": "l", "name": "Frau Beispiel", "role": "teacher"]
    s.courses = [["id": "k", "title": "Chemie 9b"]]
    s.cid = "k"
    let ids = (0..<8).map { _ in UUID().uuidString.lowercased() }
    func row(_ i: Int, _ kind: String, _ title: String, _ area: String, _ parent: Int?, _ more: JSON = [:]) -> JSON {
      (["id": ids[i], "kind": kind, "title": title, "area": area, "parent": parent.map { ids[$0] } ?? "", "rev": 1, "version": 1] as JSON)
        .merging(more) { $1 }
    }
    let state: (String) -> JSON = { ["owner": "a", "state": $0, "source": ids[1], "fixed": true] }
    let detail: JSON = [
      "course": ["id": "k", "title": "Chemie 9b"], "standards": ["Mitschrift", "Hausaufgaben"],
      "members": [["id": "a", "name": "Anna Muster", "role": "student"], ["id": "b", "name": "Ben Muster", "role": "student"]],
      "groups": [["id": "g", "title": "Gruppe A", "members": ["a"]]],
      "nodes": [
        row(0, "section", "Alkane", "library", nil), row(1, "page", "Ethan", "library", 0, ["mine": true]),
        row(2, "folder", "Nächste Woche", "prep", nil), row(3, "page", "Alkene", "prep", 2),
        row(4, "section", "Hausaufgaben", "student", nil, ["owner": "a", "fixed": true]),
        row(5, "page", "Ethan", "student", 4, state("submitted")),
      ],
    ]
    s.details = ["k": detail]
    s.ensureBooks(m)
    s.mirror(m, detail)
    let page = UUID(uuidString: ids[5])!
    let i = m.lib.pages.firstIndex { $0.id == page }!
    m.lib.pages[i].course!.loaded = 1
    m.lib.pages[i].course!.answers = ["C2H6"]
    m.lib.pages[i].course!.bodies = ["Zeichne die Strukturformel von Ethan."]
    m.collapsed = []
    m.open(page)
    m.showSide = true
    m.tool = .pen
    window.setContentSize(NSSize(width: 1280, height: 860))
    try await capture("Kursnotizbuch")
    window.setContentSize(NSSize(width: 960, height: 620))
    try await capture("Kursnotizbuch-schmal")
    func picture<V: View>(_ name: String, _ size: CGSize, _ v: V) async throws {
      let host = NSHostingView(rootView: v.tint(teal).environment(\.colorScheme, .light))
      host.frame = CGRect(origin: .zero, size: size)
      let w = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
      w.isReleasedWhenClosed = false
      w.contentView = host
      try await Task.sleep(nanoseconds: 400_000_000)
      let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
      host.cacheDisplay(in: host.bounds, to: rep)
      try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
    }
    try await picture("Kursverwaltung", CGSize(width: 1000, height: 760), SchoolView(m: m, school: s, show: .constant(true)).background(.white))
    try await picture("Code", CGSize(width: 520, height: 460), CodeView(m: m, school: s, source: UUID(uuidString: ids[1])!, done: {}, active: ("ETHAN2026", Date(timeIntervalSince1970: 1_800_000_000))).background(.white))
    let crowd: [JSON] = (0..<60).map { ["id": "s\($0)", "name": "Kind\($0) Müller", "login": "kind\($0).mueller", "class": $0 < 30 ? "7a" : "7b", "role": "student"] }
    try await picture("Schuelersuche", CGSize(width: 720, height: 520), PupilView(m: m, school: s, all: crowd, search: "müller kind5", grade: "7b").padding().background(.white))
    try await picture("Verteilen", CGSize(width: 520, height: 560), DistributeView(m: m, school: s, source: UUID(uuidString: ids[1])!) {}.background(.white))
  }
  // Writing and formatting in text blocks: pictures, and real clicks on the bar at the marked text.
  @MainActor static func textBlocks(_ m: Board, _ window: NSWindow, _ view: NSHostingView<some View>, _ out: URL, redesign: (String, Bool) -> Void) async throws {
    func wait(_ ms: UInt64 = 600) async throws { try await Task.sleep(nanoseconds: ms * 1_000_000) }
    func shot(_ name: String) async throws {
      view.layoutSubtreeIfNeeded()
      try await wait()
      view.displayIfNeeded()
      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
      view.cacheDisplay(in: view.bounds, to: rep)
      try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
    }
    func frame() {
      m.scale = 1.3
      m.offset = CGPoint(x: 40, y: 140)
    }
    redesign("Aqua Modern", false)
    window.setContentSize(NSSize(width: 1280, height: 860))
    m.add(Sheet(book: "Chemie", name: "Textblöcke", paper: .portrait, grid: .squares))
    m.showSide = false
    m.tool = .text
    try await wait()
    frame()
    func block(_ y: Double, _ value: String, _ edit: (WordSession) -> Void = { _ in }) async throws {
      var t = Item(kind: .text, box: CGRect(x: 40, y: y, width: 0, height: 0), ink: Ink(color: "203040", width: 17), value: value)
      t.textWidth = 390
      m.beginWord(t)
      try await wait(150)
      edit(m.writing!)
      try await wait(150)
      m.finishInline()
    }
    func all(_ w: WordSession) { w.view.setSelectedRange(NSRange(location: 0, length: w.view.string.utf16.count)) }
    try await block(30, "Säuren und Basen") { all($0); m.formatText { $0.style("Titel") } }
    try await block(90, "Protokoll führen\nSchutzbrille tragen\nAbfälle entsorgen und den Arbeitsplatz gründlich reinigen") {
      all($0)
      m.formatText { $0.list("☐ ") }
      m.writing!.check(0)
    }
    try await block(210, "Eine Säure ist ein Protonendonator, eine Base ein Protonenakzeptor nach Brönsted. Die Reaktion heißt Protolyse.\nMerksatz für das Heft\nH2O ist ein Ampholyt, siehe example.org") { w in
      func mark(_ s: String) { w.view.setSelectedRange((w.view.string as NSString).range(of: s)) }
      mark("Protonendonator"); m.formatText { $0.set(.boldFontMask, true); $0.property(.foregroundColor, NSColor(hex: "C62828")) }
      mark("Protonenakzeptor"); m.formatText { $0.property(.backgroundColor, NSColor(hex: "FFF3A0")) }
      mark("Merksatz"); m.formatText { $0.style("Zitat") }
      mark("2"); m.formatText { $0.script(-1, true) }
      mark("example.org"); m.formatText { $0.link("example.org") }
    }
    m.tool = .select
    m.selection = []
    m.canvas!.hovered = m.page.items[1].id
    m.canvas!.needsDisplay = true
    try await shot("Text-Bloecke")
    m.canvas!.hovered = nil
    m.selection = [m.page.items[2].id]
    m.updateTextBar()
    try await shot("Text-Block-gewaehlt")
    m.selection = []
    m.tool = .text
    let target = m.page.items[2]
    m.beginWord(target)
    try await wait()
    frame()
    try await shot("Text-Schreiben")
    let w = m.writing!
    let mark = (w.view.string as NSString).range(of: "Protolyse")
    window.makeFirstResponder(w.view)
    w.view.setSelectedRange(mark)
    try await shot("Text-Leiste")
    precondition(m.textBar.anchor != nil, "Leiste fehlt")
    // A real click on the bar must keep the marking and the keyboard.
    func find(_ node: Any, _ label: String) -> NSRect? {
      guard let e = node as? NSAccessibilityProtocol else { return nil }
      if e.accessibilityLabel() == label && e.accessibilityRole() == .button { return e.accessibilityFrame() }
      for child in e.accessibilityChildren() ?? [] {
        if let r = find(child, label) { return r }
      }
      return nil
    }
    func click(_ screen: NSRect) async throws {
      let p = window.convertPoint(fromScreen: CGPoint(x: screen.midX, y: screen.midY))
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        window.sendEvent(NSEvent.mouseEvent(
          with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
        try await wait(100)
      }
    }
    func bold() -> Bool {
      NSFontManager.shared.traits(of: w.view.attributedString().attribute(.font, at: mark.location, effectiveRange: nil) as! NSFont).contains(.boldFontMask)
    }
    if let button = find(view, "Fett") {
      try await click(button)
      precondition(bold(), "Klick auf Fett in der Leiste wirkt nicht")
      precondition(w.view.selectedRange() == mark, "Markierung verloren")
      precondition(window.firstResponder === w.view, "Tastatur verloren")
      print("Klick in der Textleiste: fett, Markierung und Fokus bleiben")
      if let larger = find(view, "Schrift vergrößern (⇧⌘.)") {
        try await click(larger)
        precondition(w.view.selectedRange() == mark && window.firstResponder === w.view && w.size == 18, "A+: \(w.size)")
      } else { print("A+ nicht gefunden") }
    } else {
      print("Leiste im Bedienungshilfen-Baum nicht gefunden")
    }
    try await shot("Text-Leiste-nach-Klick")
    m.finishInline()
    window.setContentSize(NSSize(width: 960, height: 620))
    redesign("Kompakt", false)
    try await wait()
    frame()
    m.tool = .text
    m.beginWord(m.page.items[2])
    try await wait()
    frame()
    m.writing!.view.setSelectedRange(mark)
    try await shot("Text-Leiste-Kompakt")
    window.setContentSize(NSSize(width: 520, height: 700))
    try await wait()
    frame()
    m.offset = CGPoint(x: 10, y: 140)
    try await shot("Text-Leiste-schmal")
    window.setContentSize(NSSize(width: 1280, height: 860))
    redesign("Kompakt", true)
    try await wait()
    frame()
    try await shot("Text-Leiste-dunkel")
    redesign("Revu", true)
    try await wait()
    frame()
    try await shot("Text-Leiste-Revu")
    redesign("Aqua Klassik", false)
    try await wait()
    frame()
    try await shot("Text-Leiste-Klassik")
    m.finishInline()
    // Turned block while writing and finished, to compare by eye.
    var turned = m.page.items[2]
    turned.angle = 0.25
    m.page.items[2] = turned
    redesign("Aqua Modern", false)
    try await wait()
    frame()
    try await shot("Text-gedreht-fertig")
    m.tool = .text
    m.beginWord(turned)
    try await wait()
    frame()
    try await shot("Text-gedreht-Schreiben")
    m.finishInline()
    redesign("Aqua Modern", false)
  }
  @MainActor static func run() async throws {
    let out = URL(fileURLWithPath: CommandLine.arguments[1])
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let m = Board(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    UserDefaults.standard.set("Aqua Modern", forKey: "NWDesign")
    m.page = Sheet(book: "Kunst", name: "Pinselproben", paper: .landscape, grid: .plain)
    let colors = [
      "214076", "046D82", "5A45AA", "CE5F31", "46485C", "1F7989", "00715F", "2150DE", "9936BF",
      "3B8A5F", "155695", "C57400", "B54964", "0E7277", "824BD2", "2C6CC7",
    ]
    for (i, tip) in BrushTip.allCases.enumerated() {
      let x = CGFloat(i / 4) * 201 + 36
      let y = CGFloat(i % 4) * 138 + 39
      var text = Item(
        kind: .text, box: CGRect(x: x, y: y, width: 170, height: 30),
        ink: Ink(color: "253853", width: 15), value: tip.rawValue)
      text.bold = true
      m.page.items.append(text)
      var ink = tip.style
      ink.color = colors[i]
      var t = Item(kind: .pen, ink: ink)
      for n in 0...100 {
        let f = CGFloat(n) / 100
        t.points.append(.init(x: x + f * 158, y: y + 69 + sin(f * 6.28) * 19))
      }
      t.finish()
      m.page.items.append(t)
    }
    let picture = try m.document([m.page]).page(at: 0)!.thumbnail(
      of: CGSize(width: 1050, height: 800), for: .mediaBox)
    try NSBitmapImageRep(data: picture.tiffRepresentation!)!.representation(
      using: .png, properties: [:])!.write(to: out.appendingPathComponent("Pinsel.png"))

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1280, height: 860), styleMask: [.borderless],
      backing: .buffered, defer: false)
    let view = NSHostingView(
      rootView: Desk(m: m).tint(teal).environment(\.colorScheme, .light))
    window.contentView = view
    func capture(_ name: String) async throws {
      view.layoutSubtreeIfNeeded()
      try await Task.sleep(nanoseconds: 700_000_000)
      m.fit()
      try await Task.sleep(nanoseconds: 300_000_000)
      view.displayIfNeeded()
      // A larger width means the interface no longer fits the smallest window.
      precondition(view.bounds.width <= window.contentLayoutRect.width + 0.5, name)
      precondition(!name.hasSuffix("schmal") || view.bounds.width <= 960.5, "\(name) zu breit")
      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
      view.cacheDisplay(in: view.bounds, to: rep)
      try rep.representation(using: .png, properties: [:])!.write(
        to: out.appendingPathComponent(name + ".png"))
    }
    m.studio = true
    m.activateStudio(.bristle)
    try await capture("Pinselstudio")
    window.setContentSize(NSSize(width: 960, height: 620))
    try await capture("Pinselstudio-schmal")
    m.studio = false
    try await capture("Zeichnen-schmal")
    m.tool = .select
    m.selection = [m.page.items[1].id, m.page.items[3].id]
    try await capture("Auswahl-schmal")
    m.clearType("Text", book: false)
    try await capture("Hinweis-schmal")
    m.performUndo(false)
    precondition(m.page.items.count == 32)
    m.focusMode = true
    try await capture("Fokus-schmal")
    m.focusMode = false
    window.setContentSize(NSSize(width: 1280, height: 860))
    m.tool = .pen
    try await capture("Zeichnen")

    // The layout "Kompakt", light and dark, wide and at the smallest window.
    let pages = m.lib.pages, side = m.showSide
    for (name, dark) in [("Kompakt-hell", false), ("Kompakt-dunkel", true)] {
      UserDefaults.standard.set("Kompakt", forKey: "NWDesign")
      UserDefaults.standard.set(true, forKey: "NWKompaktStart")
      window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      view.rootView = Desk(m: m).tint(teal).environment(\.colorScheme, dark ? .dark : .light)
      m.showSide = false
      try await capture(name)
      window.setContentSize(NSSize(width: 960, height: 620))
      try await capture(name + "-schmal")
      m.showSide = true
      m.tool = .select
      m.selection = [m.page.items[1].id]
      try await capture(name + "-Seiten-Auswahl-schmal")
      for edge in ["oben", "unten", "rechts"] {
        UserDefaults.standard.set(edge, forKey: "NWToolEdge")
        try await capture(name + "-" + edge + "-schmal")
      }
      UserDefaults.standard.set("links", forKey: "NWToolEdge")
      m.selection = []
      m.showSide = false
      m.privacy = true
      try await capture(name + "-Klassenansicht-schmal")
      m.privacy = false
      m.tool = .pen
      window.setContentSize(NSSize(width: 1280, height: 860))
    }
    UserDefaults.standard.set("Aqua Modern", forKey: "NWDesign")
    window.appearance = nil
    view.rootView = Desk(m: m).tint(teal).environment(\.colorScheme, .light)
    m.showSide = side
    precondition(m.lib.pages == pages)

    let start = m.page.id
    let book = m.newNode(.book, "Chemie 9b", in: m.newNode(.folder, "Schuljahr 26/27", in: nil))!
    let folder = m.newNode(.folder, "Säuren und Basen", in: book)!
    m.newNode(.section, "Theorie", in: folder)
    let deep = m.newNode(.folder, "Versuche", in: folder)!
    let lab = m.newNode(.section, "Titration", in: deep)!
    m.insertLink(folder)
    try await capture("Baum")
    window.setContentSize(NSSize(width: 960, height: 620))
    try await capture("Baum-schmal")
    m.pick = .move(lab)
    try await capture("Verschieben-schmal")
    m.pick = nil
    try await courseViews(m, window, out, capture)
    m.pick = nil
    precondition(m.deleteNode(book))
    let archive = NSHostingView(rootView: ArchiveView(m: m, show: .constant(true)))
    archive.frame = NSRect(x: 0, y: 0, width: 580, height: 430)
    let sheet = NSWindow(
      contentRect: archive.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    sheet.contentView = archive
    archive.layoutSubtreeIfNeeded()
    let shot = archive.bitmapImageRepForCachingDisplay(in: archive.bounds)!
    archive.cacheDisplay(in: archive.bounds, to: shot)
    try shot.representation(using: .png, properties: [:])!.write(
      to: out.appendingPathComponent("Archiv.png"))
    m.restoreNode(book)
    let desk = NSHostingView(
      rootView: Desk(m: m, choosingBook: true).tint(teal).environment(\.colorScheme, .light))
    desk.frame = NSRect(x: 0, y: 0, width: 960, height: 620)
    sheet.setContentSize(desk.frame.size)
    sheet.contentView = desk
    desk.layoutSubtreeIfNeeded()
    try await Task.sleep(nanoseconds: 500_000_000)
    let list = desk.bitmapImageRepForCachingDisplay(in: desk.bounds)!
    desk.cacheDisplay(in: desk.bounds, to: list)
    try list.representation(using: .png, properties: [:])!.write(
      to: out.appendingPathComponent("Heftauswahl.png"))
    sheet.contentView = nil
    window.setContentSize(NSSize(width: 1280, height: 860))
    view.layoutSubtreeIfNeeded()
    precondition(m.open(start))

    try await textBlocks(m, window, view, out) { name, dark in
      UserDefaults.standard.set(name, forKey: "NWDesign")
      window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      view.rootView = Desk(m: m).tint(teal).environment(\.colorScheme, dark ? .dark : .light)
    }
    window.appearance = nil
    precondition(m.open(start))
    m.studio = true
    m.activateStudio(.bristle)
    try await Task.sleep(nanoseconds: 500_000_000)
    let canvas = m.canvas!
    func event(
      _ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, _ flags: NSEvent.ModifierFlags = []
    ) -> NSEvent {
      NSEvent.mouseEvent(
        with: type, location: canvas.convert(CGPoint(x: x, y: y), to: nil), modifierFlags: flags,
        timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
        clickCount: 1, pressure: 0.6)!
    }
    m.page.paper = .free
    let count = m.page.items.count
    canvas.mouseDown(with: event(.leftMouseDown, 30, 30))
    canvas.mouseDragged(with: event(.leftMouseDragged, 170, 95))
    canvas.mouseUp(with: event(.leftMouseUp, 280, 36, .shift))
    let line = m.page.items.last!
    precondition(line.points.count == 2 && line.points[0].y == line.points[1].y)
    precondition(m.page.items.count == count + 1)
    m.symmetry = "Vierfach"
    canvas.mouseDown(with: event(.leftMouseDown, 60, 60))
    canvas.mouseDragged(with: event(.leftMouseDragged, 90, 130))
    canvas.mouseUp(with: event(.leftMouseUp, 140, 90))
    precondition(m.page.items.count == count + 5)
    precondition(Set(m.page.items.map(\.id)).count == m.page.items.count)
    m.symmetry = "Aus"
    func middle(_ type: CGEventType, _ x: Double, _ y: Double) -> NSEvent {
      NSEvent(
        cgEvent: CGEvent(
          mouseEventSource: nil, mouseType: type, mouseCursorPosition: .init(x: x, y: y),
          mouseButton: .center)!)!
    }
    let old = m.offset
    canvas.otherMouseDown(with: middle(.otherMouseDown, 140, 120))
    canvas.otherMouseDragged(with: middle(.otherMouseDragged, 202, 151))
    canvas.otherMouseUp(with: middle(.otherMouseUp, 202, 151))
    precondition(abs(m.offset.x - old.x - 62) < 0.01 && abs(abs(m.offset.y - old.y) - 31) < 0.01)
    let zoom = m.scale
    let wheel = CGEvent(
      scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0)!
    wheel.flags = []  // A key held down on the keyboard must not change the test.
    canvas.scrollWheel(with: NSEvent(cgEvent: wheel)!)
    precondition(m.scale != zoom)
    print("Shift, Spiegeln, mittlere Maustaste und Mausrad OK")

    func frames(_ label: String) {
      let start = Date()
      for _ in 0..<10 {
        m.offset.x += 3
        let rep = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds)!
        canvas.cacheDisplay(in: canvas.bounds, to: rep)
      }
      print(label, String(format: "· %.0f ms je Bild", Date().timeIntervalSince(start) * 100))
    }
    frames("Pinselseite verschieben, erster Durchgang")
    frames("Pinselseite verschieben, mit Zwischenspeicher")

    // Cost of one preview frame for a long stroke.
    let c = CGContext(
      data: nil, width: 2400, height: 1600, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for tip in BrushTip.allCases {
      var usual = Item(kind: .pen, ink: tip.style)
      for i in 0..<300 {
        usual.points.append(CGPoint(x: Double(i) * 3 + 60, y: 300 + 90 * sin(Double(i) / 14)))
      }
      usual.finish()
      let begin = Date()
      BrushGeometry(usual).draw(c, usual.box.size)
      c.flush()
      let normal = Date().timeIntervalSince(begin) * 1000
      var long = Item(kind: .pen, ink: tip.style)
      for i in 0..<3000 {
        let a = Double(i) * 0.02
        long.points.append(
          CGPoint(x: 1200 + (200 + a * 9) * cos(a), y: 800 + (200 + a * 9) * sin(a)))
      }
      long.finish()
      let start = Date()
      let geometry = BrushGeometry(long)
      let built = Date()
      geometry.draw(c, long.box.size)
      c.flush()
      let end = Date()
      print(
        String(
          format: "%@ · %d Proben · Aufbau %.0f ms · Zeichnen %.0f ms · üblicher Strich %.0f ms", tip.rawValue,
          long.brushSamples(long.filtered).count, built.timeIntervalSince(start) * 1000,
          end.timeIntervalSince(built) * 1000, normal))
    }
  }
}
