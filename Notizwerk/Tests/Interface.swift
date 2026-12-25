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
