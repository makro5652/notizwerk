import AVFoundation
import AppKit
import ImageIO
import PDFKit

@main struct Smoke {
  static func bitmap(_ items: [Item], screen: Bool = false) -> [UInt8] {
    let width = 800
    let height = 240
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    bytes.withUnsafeMutableBytes { buffer in
      let c = CGContext(
        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      c.translateBy(x: 0, y: CGFloat(height))
      c.scaleBy(x: 2, y: -2)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
      let paint = Paint(FileManager.default.temporaryDirectory, screen: screen)
      for t in items { paint.draw(t) }
      NSGraphicsContext.restoreGraphicsState()
    }
    return bytes
  }
  // Pixels away from the cut have to stay the same, also after a second cut.
  static func eraserKeepsAppearance(_ tmp: URL) throws {
    let styles =
      BrushTip.allCases.map { ($0.rawValue, $0.style) }
      + PenPreset.defaults.filter { $0.tool == .pen }.map { ($0.name, $0.ink) }
    for (name, style) in styles {
      var ink = style
      ink.width = min(ink.width, 16)
      ink.taper = ink.tip == nil ? nil : 0.6
      var stroke = Item(kind: .pen, ink: ink)
      for i in 0...90 {
        let x = Double(i) * 4 + 20
        stroke.points.append(CGPoint(x: x, y: 60 + 22 * sin(x / 38)))
      }
      stroke.tiltWidths = (0...90).map { 0.75 + 0.4 * sin(Double($0) / 9) }
      stroke.finish()
      let before = bitmap([stroke])
      precondition(before.contains { $0 != 255 }, name)
      let onScreen = bitmap([stroke], screen: true)
      let deviation = zip(before, onScreen).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
      let grained = BrushGeometry(stroke).coats.contains { $0.paper != nil }
      if grained {
        // Single grains are as fine as pixels and depend on the resolution. Their tone must not.
        var tone = 0
        for y in stride(from: 0, to: 240, by: 8) {
          for x in stride(from: 0, to: 800, by: 8) {
            for k in 0..<3 {
              var sum = 0
              for i in 0..<64 {
                let at = ((y + i / 8) * 800 + x + i % 8) * 4 + k
                sum += Int(before[at]) - Int(onScreen[at])
              }
              tone += abs(sum)
            }
          }
        }
        precondition(tone < before.count / 2, "\(name): Tonwert weicht ab (\(tone))")
      } else {
        precondition(deviation < before.count, "\(name): Bildschirmbild weicht ab (\(deviation))")
      }
      let first = stroke.fragments(at: CGPoint(x: 150, y: 60 + 22 * sin(150 / 38.0)), radius: 6)
      precondition(first.count == 2, "\(name): \(first.count) Teile")
      let second = first[1].fragments(
        at: CGPoint(x: 270, y: 60 + 22 * sin(270 / 38.0)), radius: 6)
      precondition(second.count == 2, "\(name): \(second.count) Teile nach zweitem Schnitt")
      let after = bitmap([first[0]] + second)
      var different = 0
      // A grain that moved changes by up to 255. Brushes drawn as images round by up to 50.
      let limit = BrushGeometry(stroke).painterly ? 64 : 24
      for y in 0..<240 {
        for x in 0..<800 {
          let world = Double(x) / 2
          if abs(world - 150) < 42 || abs(world - 270) < 42 { continue }
          let i = (y * 800 + x) * 4
          if (0..<3).contains(where: { abs(Int(before[i + $0]) - Int(after[i + $0])) > limit }) {
            different += 1
          }
        }
      }
      precondition(different <= 12, "\(name): \(different) Bildpunkte verändert")
    }
    print("Teilradierer erhält Druck, Körnung, Muster und Verjüngung bei", styles.count, "Stiften")
  }
  // Every kind of pen keeps its own colour, also through the studio and a restart.
  static func pens(_ tmp: URL) {
    let root = tmp.appendingPathComponent("stifte")
    let m = Board(root: root)
    m.usePen(PenPreset.defaults[1].ink)
    m.ink.color = "0033A0"
    m.tool = .marker
    expect(m.ink.color == "FFCF12" && !m.pressure)
    m.ink.color = "00FF00"
    m.tool = .rect
    expect(m.ink.color == "0033A0" && m.ink.width == 1.4)
    m.toggleStudio()
    expect(m.ink.tip != nil && m.tool == .pen)
    m.tool = .marker
    m.studio = false
    expect(m.tool == .marker && m.ink.color == "00FF00")
    m.toggleStudio()
    m.studio = false
    expect(m.tool == .marker && m.ink.color == "00FF00" && m.ink.tip == nil)
    m.save()
    m.keepWorkspace()
    let again = Board(root: root)
    again.resumeWorkspace()
    expect(again.tool == .marker && again.ink.color == "00FF00")
    again.tool = .pen
    expect(again.ink.color == "0033A0" && again.ink.tip == nil)

    // The curve meets the recorded points, keeps corners and rounds the rest.
    let bend = StrokeCurve([.init(x: 0, y: 0), .init(x: 40, y: 0), .init(x: 78, y: 12)])
    expect(bend.at(1, 1).p == CGPoint(x: 40, y: 0) && bend.at(1, 0.5).p.y < -0.5)
    let corner = StrokeCurve([.init(x: 0, y: 0), .init(x: 40, y: 0), .init(x: 40, y: 40)])
    expect(abs(corner.at(1, 0.5).p.y) < 0.001 && corner.pieces(1) == 1)
    let same = StrokeCurve([.zero, .zero, .zero])
    expect(same.at(1, 0.5).p == .zero && same.pieces(1) == 1)

    var trail = LaserTrail(points: [.zero])
    expect(trail.strength() == 1)
    let now = Date.now
    trail.released = now
    expect(abs(trail.strength(now + LaserTrail.fade / 2) - 0.5) < 0.01 && trail.strength(now + 9) == 0)
    print("Eigene Farbe je Stift, Kurven und Laserspur OK")
  }
  static func writerMatchesEncoder() throws {
    var lib = Library()
    let points = (0..<200).map { CGPoint(x: Double($0) * 1.37, y: Double($0 % 17) * 2.11) }
    lib.pages = (0..<150).map { n in
      Sheet(
        name: #"Seite "pages":[] \"# + String(n),
        items: (0..<20).map { _ in Item(kind: .pen, points: points) })
    }
    lib.colors = ["pages": "FF0000", "trash": "\"trash\":[]"]
    lib.trash = [Sheet(name: "Alt")]
    lib.versions = []
    let writer = LibraryWriter()
    func check(_ expected: Int) throws -> Double {
      let start = Date()
      let data = try writer.encode(lib)
      let time = Date().timeIntervalSince(start)
      let decoded = try JSONDecoder().decode(Library.self, from: data)
      precondition(decoded == lib && writer.encodedSheets == expected, "\(writer.encodedSheets)")
      return time
    }
    let full = try check(151)
    lib.pages[3].items[0].hidden = true
    let partial = try check(1)
    lib.pages.swapAt(0, 9)
    lib.trash = nil
    _ = try check(0)
    lib.pages.remove(at: 5)
    lib.templates = [Sheet(name: "Vorlage")]
    _ = try check(1)
    print(
      String(
        format: "Speichern geprüft · alles %.0f ms, eine geänderte Seite %.0f ms", full * 1000,
        partial * 1000))
  }
  // Only changes are written while working, and a crash at any point loses nothing complete.
  static func changesSurviveCrash() throws {
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent("NWChanges-" + UUID().uuidString)
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: folder) }
    let file = folder.appendingPathComponent("Bibliothek.json")
    let list = folder.appendingPathComponent(LibraryWriter.journalName)
    let aside = folder.appendingPathComponent("Aenderungen-ungenutzt.jsonl")
    var lib = Library()
    lib.pages = (0..<50).map { n in
      Sheet(name: "Seite \(n)\n", items: [Item(points: (0..<300).map { CGPoint(x: Double($0) / 3, y: Double(n)) })])
    }
    let writer = LibraryWriter()
    try writer.save(lib, to: file, whole: false)
    let first = try Data(contentsOf: file)
    var states = [lib]
    func step(_ change: (inout Library) -> Void) throws {
      change(&lib)
      try writer.save(lib, to: file, whole: false)
      states.append(lib)
    }
    try step { $0.pages[7].items[0].hidden = true }
    try step { $0.pages.swapAt(0, 9); $0.colors = ["a": "FF0000"] }
    try step { l in
      let page = l.pages.remove(at: 3)
      l.trash = [page]
      l.versions = [l.pages[7], l.pages[7]]
      l.versions![1].name = "Gleiche Kennung"
    }
    try step { $0.trash = nil; $0.pages.insert(Sheet(name: "Neu"), at: 0) }
    precondition(try! Data(contentsOf: file) == first, "Nur die Änderungen dürfen geschrieben werden")
    let journal = try Data(contentsOf: list)
    precondition(journal.count < first.count / 4, "\(journal.count) von \(first.count)")
    let ends = journal.indices.filter { journal[$0] == 10 }.map { $0 + 1 }
    precondition(ends.count == states.count)
    func open(_ changes: Data, _ base: Data) throws -> Library {
      try base.write(to: file)
      try changes.write(to: list)
      try? fm.removeItem(at: aside)
      let loaded = try LibraryWriter.load(file).library
      precondition(try! JSONDecoder().decode(Library.self, from: Data(contentsOf: file)) == loaded)
      precondition(try! LibraryWriter.load(file).library == loaded)
      return loaded
    }
    for (n, end) in ends.enumerated() {
      precondition(try! open(journal[..<end], first) == states[n])
      precondition(!fm.fileExists(atPath: aside.path))
      // Cut off in the middle of the next line.
      if n + 1 < ends.count {
        precondition(try! open(journal[..<(ends[n + 1] - 9)], first) == states[n])
        precondition(fm.fileExists(atPath: aside.path))
      }
    }
    var broken = journal
    broken[ends[1] + 100] ^= 1
    precondition(try! open(broken, first) == states[1])
    // The complete file is newer than the list, as after a crash between the two.
    precondition(try! open(journal, try JSONEncoder().encode(lib)) == lib && fm.fileExists(atPath: aside.path))
    // Somebody else touched the files: everything is written.
    try writer.save(lib, to: file, whole: false)
    precondition(try! LibraryWriter.load(file).library == lib)
    try step { $0.pages[1].name = "Danach" }
    precondition(try! LibraryWriter.load(file).library == lib)
    try step { $0.pages[2].name = "Ganz" }
    try writer.save(lib, to: file, whole: true)
    precondition(try! JSONDecoder().decode(Library.self, from: Data(contentsOf: file)) == lib)
    print("Änderungen einzeln gesichert, Absturz an jeder Stelle geprüft")
  }
  static func palette() {
    let hexes = Palette.colors.map(\.hex)
    precondition(hexes.allSatisfy { $0.count == 6 && NSColor(hex: $0).hex.count == 6 && Int($0, radix: 16) != nil && $0 == $0.uppercased() })
    precondition(Set(hexes).count == hexes.count && Set(Palette.colors.map(\.name)).count == hexes.count)
    let suite = "NWPaletteTest-" + UUID().uuidString
    let d = UserDefaults(suiteName: suite)!
    defer { d.removePersistentDomain(forName: suite) }
    Palette.remember("101820", d)
    precondition(Palette.recent(d).isEmpty)
    for i in 0..<12 { Palette.remember(String(format: "%06X", i + 1), d) }
    Palette.remember("00000a", d)
    precondition(
      Palette.recent(d) == ["00000A", "00000C", "00000B", "000009", "000008", "000007", "000006", "000005"])
    print("Palette und zuletzt benutzte Farben OK")
  }
  static func expect(_ ok: Bool, line: UInt = #line) { precondition(ok, line: line) }
  static func canvas(_ size: CGSize, _ draw: (CGContext) -> Void) -> [UInt8] {
    let (w, h) = (Int(size.width), Int(size.height))
    var bytes = [UInt8](repeating: 255, count: w * h * 4)
    bytes.withUnsafeMutableBytes { buffer in
      let c = CGContext(
        data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      c.translateBy(x: 0, y: CGFloat(h))
      c.scaleBy(x: 1, y: -1)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
      draw(c)
      NSGraphicsContext.restoreGraphicsState()
    }
    return bytes
  }
  // Unsymmetric blocks of colour, so that any shift, turn or mirroring shows.
  static func blocks(_ url: URL, orientation: Int = 1) throws {
    let c = CGContext(
      data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let colors = ["D02020", "20A040", "2040C0", "E0B000", "801090", "109090"]
    for i in 0..<6 {
      c.setFillColor(NSColor(hex: colors[i]).cgColor)
      c.fill(CGRect(x: (i % 3) * 133, y: (i / 3) * 150, width: 134, height: 150))
    }
    let out = CGImageDestinationCreateWithURL(
      url as CFURL, (url.pathExtension == "png" ? "public.png" : "public.jpeg") as CFString, 1, nil)!
    CGImageDestinationAddImage(
      out, c.makeImage()!,
      [kCGImagePropertyOrientation: orientation, kCGImageDestinationLossyCompressionQuality: 1]
        as CFDictionary)
    precondition(CGImageDestinationFinalize(out))
  }
  static func imageWidths(_ url: URL) -> [Int] {
    let text = String(data: try! Data(contentsOf: url), encoding: .isoLatin1)!
    return text.components(separatedBy: "/Subtype /Image /Width ").dropFirst().map {
      Int($0.prefix { $0.isNumber })!
    }
  }
  static func crop(_ tmp: URL) throws {
    let m = Board(root: tmp.appendingPathComponent("zuschnitt"))
    try blocks(m.assets.appendingPathComponent("bild.png"))
    try blocks(m.assets.appendingPathComponent("gedreht.jpg"), orientation: 6)
    var mark = Item(kind: .pen, ink: Ink(color: "000000", width: 6))
    mark.points = [CGPoint(x: 90, y: 60), CGPoint(x: 200, y: 140)]
    mark.finish()
    let unit = CGRect(x: 0.2, y: 0.1, width: 0.55, height: 0.7)
    let size = a4
    for (asset, angle, sx, box) in [
      ("bild.png", 0.0, 1.0, CGRect(x: 80, y: 120, width: 320, height: 240)),
      ("bild.png", 0.55, -1.3, CGRect(x: 110, y: 200, width: 320, height: 240)),
      ("gedreht.jpg", -0.4, 1.0, CGRect(x: 150, y: 200, width: 240, height: 320)),
    ] {
      var t = Item(kind: .image, box: box, asset: asset)
      t.angle = angle
      t.sx = sx
      t.marks = [1: [mark]]
      var cut = t
      cut.crop(to: unit)
      // Two cuts in a row end where one does, and resetting returns the original.
      var twice = t
      twice.crop(to: CGRect(x: 0.1, y: 0.05, width: 0.8, height: 0.9))
      twice.crop(to: unit)
      precondition(abs(twice.box.minX - cut.box.minX) < 1e-6 && abs(twice.box.width - cut.box.width) < 1e-6)
      var back = cut
      back.crop(to: Item.whole)
      precondition(back.crop == nil && abs(back.box.minX - box.minX) < 1e-6 && abs(back.box.minY - box.minY) < 1e-6)
      precondition(abs(back.marks![1]![0].box.minX - mark.box.minX) < 1e-6)
      let data = try JSONEncoder().encode(cut)
      expect(try JSONDecoder().decode(Item.self, from: data) == cut)
      expect(!String(decoding: try JSONEncoder().encode(t), as: UTF8.self).contains("\"crop\""))

      // Expected: inside the chosen part as before, outside only paper.
      let inverse = t.transform.inverted()
      let part = CGRect(
        x: box.minX + unit.minX * box.width, y: box.minY + unit.minY * box.height,
        width: unit.width * box.width, height: unit.height * box.height)
      func compare(_ before: [UInt8], _ after: [UInt8], _ what: String) {
        var wrong = 0, seen = 0, colored = 0
        for y in 0..<Int(size.height) {
          for x in 0..<Int(size.width) {
            let p = CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5).applying(inverse)
            // Edges are blended differently.
            let inside = part.insetBy(dx: 3, dy: 3).contains(p)
            guard inside || !part.insetBy(dx: -3, dy: -3).contains(p) else { continue }
            let i = (y * Int(size.width) + x) * 4
            seen += 1
            let expected = inside ? Array(before[i..<i + 3]) : [255, 255, 255]
            if inside && expected != [255, 255, 255] { colored += 1 }
            if (0..<3).contains(where: { abs(Int(after[i + $0]) - Int(expected[$0])) > 40 }) { wrong += 1 }
          }
        }
        precondition(colored > 20000 && Double(wrong) / Double(seen) < 0.004, "\(what) \(asset) \(angle): \(wrong) von \(seen)")
      }
      let paint = Paint(m.assets, screen: true)
      func screen(_ t: Item) -> [UInt8] {
        canvas(size) { c in
          PageScene(paper: .portrait, grid: .plain, tint: nil, items: [t], playing: nil)
            .draw(paint, c, CGRect(origin: .zero, size: size), 1)
        }
      }
      compare(screen(t), screen(cut), "Zeichenfläche")
      for flat in [false, true] {
        func printed(_ t: Item) throws -> [UInt8] {
          let url = tmp.appendingPathComponent("zuschnitt\(flat).pdf")
          try m.exportPDF(url, [Sheet(paper: .portrait, grid: .plain, items: [t])], flat: flat)
          if !flat && t.crop != nil {
            // Cut away content is not part of the file.
            let widest = imageWidths(url).max()!
            precondition(widest < (asset == "bild.png" ? 230 : 170), "PDF enthält das ganze Bild: \(widest)")
          }
          let page = CGPDFDocument(url as CFURL)!.page(at: 1)!
          return canvas(size) { c in
            c.translateBy(x: 0, y: size.height)
            c.scaleBy(x: 1, y: -1)
            c.drawPDFPage(page)
          }
        }
        compare(try printed(t), try printed(cut), flat ? "PDF abgeflacht" : "PDF")
      }
      // Hit testing follows what is visible.
      let gone = CGPoint(x: box.minX + 0.05 * box.width, y: box.midY).applying(t.transform)
      precondition(t.hit(gone, 1) && !cut.hit(gone, 1) && cut.hit(part.center.applying(t.transform), 1))
    }
    // Through the board: one step, copies keep the part.
    m.page.items = [Item(kind: .image, box: CGRect(x: 80, y: 120, width: 320, height: 240), asset: "bild.png")]
    let before = m.lib
    m.startCrop(m.page.items[0])
    precondition(m.cropping != nil)
    m.cropDraft?.unit = unit
    m.finishCrop()
    precondition(m.cropping == nil && m.page.items[0].crop == unit)
    m.duplicate()
    precondition(m.page.items[1].crop == unit)
    m.undo()
    m.undo()
    precondition(m.lib == before)
    m.startCrop(m.page.items[0])
    m.chooseTool(.pen)
    precondition(m.cropDraft == nil)
    print("Zuschneiden: Zeichenfläche, PDF, gedreht, gespiegelt, EXIF, Treffer und Rückgängig OK")
  }
  static func stickers(_ tmp: URL) throws {
    let fm = FileManager.default
    let m = Board(root: tmp.appendingPathComponent("sticker"))
    try blocks(m.assets.appendingPathComponent("eins.png"))
    try blocks(m.assets.appendingPathComponent("zwei.png"))
    let book = m.newNode(.book, "Chemie", in: nil)!
    m.newPage(in: book)
    var stroke = Item(kind: .pen, points: [CGPoint(x: 10, y: 10), CGPoint(x: 90, y: 40)])
    stroke.finish()
    var image = Item(kind: .image, box: CGRect(x: 20, y: 60, width: 80, height: 60), asset: "eins.png")
    image.marks = [1: [stroke]]
    image.recordingID = "ton.m4a"
    var secret = Item(kind: .text, box: CGRect(x: 0, y: 130, width: 60, height: 20), value: "Lösung")
    secret.hidden = true
    var table = Item(kind: .table, box: CGRect(x: 0, y: 160, width: 200, height: 70))
    table.cells = CellGrid(table)
    let formula = Item(kind: .text, box: CGRect(x: 0, y: 240, width: 60, height: 20), value: "x^2", formula: true)
    m.page.items = [stroke, image, secret, table, formula, Item(kind: .frame, box: CGRect(origin: .zero, size: a4))]
    m.selection = Set(m.page.items.map(\.id))
    precondition(m.saveSticker("Versuchsaufbau", m.stickerSelection), m.error ?? "")
    let list = try m.stickers()
    precondition(list.count == 1 && list[0].items.count == 5 && list[0].items[1].recordingID == nil)
    expect(try Board(root: m.root).stickers() == list)
    // The source page goes for good, the picture of the sticker stays.
    m.page.items.append(Item(kind: .image, box: image.box, asset: "zwei.png"))
    m.go(0)
    precondition(m.deleteNode(book))
    m.erase([book])
    precondition(fm.fileExists(atPath: m.assets.appendingPathComponent("eins.png").path))
    precondition(!fm.fileExists(atPath: m.assets.appendingPathComponent("zwei.png").path))
    m.insertSticker(list[0])
    let placed = m.page.items.filter { m.selection.contains($0.id) }
    precondition(placed.count == 5 && Set(placed.map(\.group)).count == 1 && placed[0].group != nil)
    precondition(Set(placed.map(\.id)).isDisjoint(with: list[0].items.map(\.id)))
    precondition(placed[1].marks![1]![0].id != stroke.id && placed[2].hidden)
    let center = placed.reduce(CGRect.null) { $0.union($1.bounds) }.center
    precondition(hypot(center.x - m.middle.x, center.y - m.middle.y) < 1)
    m.changeStickers { $0[0].name = "Aufbau" }
    expect(try m.stickers()[0].name == "Aufbau")
    // Too much is refused with a message, a damaged file stays as it is.
    var huge = stroke
    huge.points = (0..<200_000).map { CGPoint(x: Double($0) / 7, y: 1.5) }
    precondition(!m.saveSticker("Riesig", [huge]) && m.error?.contains("zu groß") == true)
    let junk = Data("{kaputt eins.png".utf8)
    try junk.write(to: m.stickerFile)
    m.error = nil
    expect((try? m.stickers()) == nil && !m.saveSticker("Neu", [stroke]) && m.error != nil)
    expect(try Data(contentsOf: m.stickerFile) == junk)
    m.changeStickers { $0 = [] }
    expect(try Data(contentsOf: m.stickerFile) == junk)
    print("Eigene Sticker: Speichern, Neustart, Einfügen, Medienschutz und beschädigte Datei OK")
  }
  static func handwriting(_ tmp: URL) throws {
    let m = Board(root: tmp.appendingPathComponent("handschrift"))
    // Block letters, written like with a pen.
    func strokes(_ lines: [[CGPoint]]) -> [Item] {
      lines.map { line in
        var t = Item(kind: .pen, ink: Ink(color: "C01020", width: 3), points: line)
        t.ink.enabled = false
        t.finish()
        return t
      }
    }
    func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: 100 + x, y: 100 + y) }
    var lines = [[CGPoint]]()
    lines += [[p(0, 0), p(0, 60)], [p(36, 0), p(36, 60)], [p(0, 30), p(36, 30)]]  // H
    lines += [[p(52, 60), p(70, 0), p(88, 60)], [p(59, 40), p(81, 40)]]  // A
    lines += [[p(104, 0), p(104, 60), p(134, 60)], [p(150, 0), p(150, 60), p(180, 60)]]  // L L
    lines.append((0...32).map { p(222 + 24 * cos(Double($0) / 32 * 2 * .pi), 30 + 30 * sin(Double($0) / 32 * 2 * .pi)) })
    var marker = Item(kind: .marker, points: [p(0, 30), p(240, 30)])
    marker.finish()
    let written = strokes(lines)
    var locked = written[0]
    locked.id = UUID()
    locked.locked = true
    m.page.items = written + [marker, locked]
    m.selection = Set(m.page.items.map(\.id))
    precondition(m.handwriting == written)
    let area = written.reduce(CGRect.null) { $0.union($1.bounds) }.insetBy(dx: -16, dy: -16)
    let read = try Board.read(Board.picture(written, Paint(m.assets), area)!)
    print("Erkennungsbeispiel:", read)
    precondition(read.joined().uppercased().contains("HALL"))
    let before = m.lib
    let t = Transcript(page: m.page.id, strokes: written, text: "Hallo")
    m.applyTranscript(t, "Hallo\n", replace: true)
    let text = m.page.items[0]
    precondition(m.page.items.count == 3 && text.kind == .text && text.value == "Hallo")
    precondition(text.ink.color == "C01020" && text.ink.width > 35 && text.ink.width < 70)
    precondition(abs(text.box.minX - (area.minX + 16)) < 0.01 && m.selection == [text.id])
    precondition(m.page.items[1] == marker && m.page.items[2] == locked)
    m.undo()
    precondition(m.lib == before)
    m.applyTranscript(t, "Hallo", replace: false)
    precondition(m.page.items.count == written.count + 3 && m.page.items.last!.box.minX > area.maxX - 16)
    m.undo()
    // Changed, hidden or locked in the meantime: nothing is deleted.
    for change: (inout Sheet) -> Void in [
      { $0.items[2].box.origin.x += 5 }, { $0.items[1].locked = true }, { $0.items.remove(at: 3) },
      { $0.off = ["Notizen"] },
    ] {
      var s = m.page
      change(&s)
      m.page = s
      m.error = nil
      m.applyTranscript(t, "Hallo", replace: true)
      precondition(m.page == s && m.error != nil)
      m.lib = before
    }
    m.add(Sheet())
    m.applyTranscript(t, "Hallo", replace: true)
    precondition(m.page.items.isEmpty && m.lib.pages[0].items.count == written.count + 2)
    print("Handschrift in Text: Ersetzen, Daneben, Rückgängig und Schutz OK")
  }
  // Title and date of new pages. The title names the page and the other way round.
  static func heading(_ tmp: URL) throws {
    precondition(Ink().color == "000000" && PenPreset.defaults[0].ink.color == "000000")
    let m = Board(root: tmp.appendingPathComponent("kopf"))
    m.headings = true
    m.tool = .pen
    let book = m.newNode(.book, "Chemie", in: nil)!
    for paper in [Paper.portrait, .free] {
      m.newPage(paper, in: book)
      let date = Heading.text(.now)
      precondition(m.page.items.map(\.role) == [Heading.title, Heading.date] && m.page.items[1].value == date)
      precondition(m.page.name == date && m.page.onlyHeading)
      m.fit()
      // Drawing goes on after typing the title.
      m.editTitle()
      precondition(m.writing != nil)
      m.finishInline()
      precondition(m.tool == .pen && m.page.items.count == 2 && m.page.name == date, "leerer Titel bleibt")
      m.editTitle()
      m.writing!.view.insertText("Säuren und Basen", replacementRange: NSRange(location: 0, length: 0))
      precondition(m.writing!.textView(m.writing!.view, doCommandBy: #selector(NSResponder.insertNewline(_:))))
      precondition(m.writing == nil && m.tool == .pen && m.selection.isEmpty)
      precondition(m.page.name == "Säuren und Basen" && m.page.titleItem!.box.width == m.page.titleItem!.textWidth!)
      precondition(m.page.items[1].box.minY >= m.page.titleItem!.box.maxY)
      m.undo()
      precondition(m.page.name == date && m.page.titleItem!.value.isEmpty, "Rückgängig nimmt Titel und Namen zurück")
      m.undo(true)
      m.renamePage(String(repeating: "Neutralisation im Alltag ", count: 5))
      precondition(m.page.titleItem!.value == m.page.name && m.page.items[1].box.minY >= m.page.titleItem!.box.maxY)
      m.write(at: CGPoint(x: 60, y: 300))
      m.writing!.view.insertText("Text", replacementRange: NSRange(location: 0, length: 0))
      m.finishInline()
      precondition(m.page.items.last!.role == nil && m.page.items.last!.ink.color == "000000" && m.page.name.hasPrefix("Neutral"))
      m.tool = .pen
    }
    // Pages open at 150 percent. Another page than the open one can be named, too.
    for paper in Paper.allCases {
      m.newPage(paper, in: book)
      precondition(m.scale == (paper == .landscape ? 1064 / a4.height : 1.5) && m.offset.y == 50, "Standardansicht \(m.scale)")
      precondition(m.page.titleItem!.ink.width == 12)
    }
    let other = m.lib.pages[m.current - 1].id
    let open = m.page
    m.renamePage("Andere", of: other)
    precondition(m.lib.pages.first { $0.id == other }!.name == "Andere" && m.page == open)
    m.headings = false
    m.newPage(in: book)
    precondition(m.page.items.isEmpty && m.page.name == "Neue Seite")
    UserDefaults.standard.removeObject(forKey: Heading.key)
    print("Seitenüberschrift: Titel, Datum, Seitenname, Rückgängig und Abschalten OK")
  }
  // What is read aloud, without speaking anything.
  static func speech(_ tmp: URL) throws {
    let m = Board(root: tmp.appendingPathComponent("vorlesen"))
    func field(_ text: String, _ x: CGFloat, _ y: CGFloat, hidden: Bool = false, layer: String? = nil) -> Item {
      var t = Item(kind: .text, ink: Ink(width: 18), value: text)
      let size = (text as NSString).size(withAttributes: t.attributes)
      t.box = CGRect(x: x, y: y, width: size.width + 8, height: size.height + 8)
      t.hidden = hidden
      t.layer = layer
      return t
    }
    func said(_ items: [Item], _ area: CGRect? = nil) -> [String] {
      Board.spoken(m.passage(items, area: area).blocks).map(\.text)
    }
    // Reading order: rows from the top, inside a row from the left.
    m.page = Sheet(items: [
      field("unten", 20, 200), field("rechts", 300, 42), field("links", 20, 40), field("privat", 20, 100, hidden: true),
      field("Ebene", 20, 150, layer: "Lösungen"),
    ])
    precondition(said(m.readable()) == ["links", "rechts", "privat", "Ebene", "unten"])
    m.page.off = ["Lösungen"]
    m.privacy = true
    precondition(said(m.readable()) == ["links", "rechts", "unten"])
    m.privacy = false
    m.page.off = nil
    // No selection: the area tool starts instead of reading the page. Nothing changes.
    let before = m.lib
    m.readAloud()
    precondition(m.reading.picking && !m.reading.speaking && m.selection.isEmpty && m.lib == before && m.past.isEmpty)
    let canvas = Canvas(m)
    canvas.escape()
    precondition(!m.reading.picking)
    // Nothing found.
    m.pickReadingArea()
    m.readArea(CGRect(x: 600, y: 600, width: 50, height: 50))
    precondition(!m.reading.picking && !m.reading.speaking && !m.reading.recognizing && m.error != nil)
    precondition(m.lib == before && m.past.isEmpty && m.selection.isEmpty)
    m.error = nil

    // A field that is cut by the area gives only the words inside.
    let fruit = field("Apfel Banane Kirsche Dattel", 40, 40)
    let two = ("Apfel Banane " as NSString).size(withAttributes: fruit.attributes).width
    precondition(said([fruit], CGRect(x: 30, y: 30, width: two + 10, height: 60)) == ["Apfel Banane"])
    precondition(said([fruit], CGRect(x: 40 + two, y: 30, width: 400, height: 60)) == ["Kirsche Dattel"])
    let lines = field("erste Zeile\nzweite Zeile", 40, 40)
    precondition(said([lines], CGRect(x: 0, y: lines.box.midY, width: 500, height: 200)) == ["zweite Zeile"])

    // Tables cell by cell, also only some of them.
    var table = Item(kind: .table, box: CGRect(x: 100, y: 100, width: 0, height: 0), value: "Hund | dog\nKatze | cat")
    CellGrid(table).apply(to: &table)
    precondition(said([table]) == ["Hund", "dog", "Katze", "cat"])
    precondition(
      said([table], CGRect(x: table.box.minX, y: table.box.minY, width: 60, height: table.box.height))
        == ["Hund", "Katze"])

    // Marked text while editing. The editor stays open and keeps the marking.
    m.page = Sheet(items: [field("eins zwei drei", 40, 40)])
    m.beginWord(m.page.items[0])
    let editor = m.writing!.view
    editor.setSelectedRange(NSRange(location: 5, length: 4))
    precondition(m.marked() == "zwei" && m.editingInline && editor.selectedRange() == NSRange(location: 5, length: 4))
    editor.setSelectedRange(NSRange(location: 2, length: 0))
    precondition(m.marked() == "eins zwei drei")
    m.finishInline()
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 500), styleMask: [.borderless], backing: .buffered,
      defer: false)
    window.contentView = canvas
    m.canvas = canvas
    m.page = Sheet(items: [table])
    m.table(table)
    let cell = m.spreadsheet!.fields[0][0]
    cell.selectText(nil)
    cell.currentEditor()!.selectedRange = NSRange(location: 1, length: 2)
    precondition(m.marked() == "un" && m.editingInline)
    cell.currentEditor()!.selectedRange = NSRange(location: 0, length: 0)
    precondition(m.marked() == "Hund")
    m.finishInline()
    m.canvas = nil

    // PDF with a text layer: as object, scaled and turned, and as page background.
    let file = m.assets.appendingPathComponent("blatt.pdf")
    var media = CGRect(x: 0, y: 0, width: 400, height: 400)
    let c = CGContext(file as CFURL, mediaBox: &media, nil)!
    c.beginPDFPage(nil)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    for (word, x, y) in [("Nordwind", 20.0, 350.0), ("Sonne", 280, 350), ("Mantel", 20, 40), ("Wanderer", 280, 40)] {
      (word as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: 24)])
    }
    NSGraphicsContext.restoreGraphicsState()
    c.endPDFPage()
    c.closePDF()
    var sheet = Item(kind: .pdf, box: CGRect(x: 100, y: 100, width: 200, height: 200), asset: "blatt.pdf", pdfCount: 1)
    for word in ["Nordwind", "Sonne", "Mantel", "Wanderer"] { precondition(said([sheet])[0].contains(word)) }
    // Upper left corner of the page.
    precondition(said([sheet], CGRect(x: 100, y: 100, width: 80, height: 50)) == ["Nordwind"])
    // Turned by a quarter and enlarged the upper left corner is at the upper right.
    sheet.angle = .pi / 2
    sheet.sx = 2
    sheet.sy = 2
    let turned = sheet.bounds
    precondition(
      said([sheet], CGRect(x: turned.maxX - 100, y: turned.minY, width: 100, height: 160)) == ["Nordwind"])
    precondition(
      said([sheet], CGRect(x: turned.minX, y: turned.maxY - 160, width: 100, height: 160)) == ["Wanderer"])
    var background = Item(kind: .pdf, box: CGRect(x: 0, y: 0, width: 400, height: 400), asset: "blatt.pdf", locked: true)
    background.index = 1
    m.page = Sheet(items: [background, field("Antwort", 150, 200)])
    precondition(said(m.readable(), CGRect(x: 0, y: 340, width: 150, height: 60)) == ["Mantel"])
    precondition(m.passage(m.readable()).scan == nil)

    // A page that only exists as a picture is recognized, the field on top of it is read once.
    let picture = CGContext(
      data: nil, width: 900, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    picture.setFillColor(NSColor.white.cgColor)
    picture.fill(CGRect(x: 0, y: 0, width: 900, height: 300))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: picture, flipped: false)
    ("Der Hund läuft schnell nach Hause" as NSString).draw(
      at: CGPoint(x: 30, y: 180), withAttributes: [.font: NSFont.systemFont(ofSize: 44), .foregroundColor: NSColor.black])
    NSGraphicsContext.restoreGraphicsState()
    let png = NSBitmapImageRep(cgImage: picture.makeImage()!).representation(using: .png, properties: [:])!
    try png.write(to: m.assets.appendingPathComponent("seite.png"))
    let image = Item(kind: .image, box: CGRect(x: 0, y: 0, width: 450, height: 150), asset: "seite.png", locked: true)
    let found = m.passage([image, field("Zusatzfeld", 30, 100)], area: CGRect(x: 0, y: 0, width: 460, height: 160))
    precondition(found.blocks.flatMap(\.texts) == ["Zusatzfeld"])
    let read = try Board.recognized(found.scan!.image, found.scan!.frame)
    let all = Board.spoken(found.blocks + read).map(\.text)
    precondition(all.count == 2 && all[0].contains("Hund läuft") && all[1] == "Zusatzfeld", "\(all)")
    precondition(read[0].frame.midY < 75)

    precondition(Reading.language("Der schnelle Hund läuft heute nach Hause.") == "de")
    precondition(Reading.language("The quick dog is running back to its house today.") == "en")
    precondition(Reading.language("the dog") == "de")
    print("Vorlesen: Markierung, Reihenfolge, Privates, Tabelle, PDF, Bereich, Bild und Sprache OK")
  }
  static func main() throws {
    palette()
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let tmp = cwd.appendingPathComponent("../../work/" + UUID().uuidString)
    let folder = cwd.appendingPathComponent("../Testmaterial")
    let m = Board(root: tmp)
    let art = Board(root: tmp.appendingPathComponent("studio"))
    let anchor = CGPoint(x: 51, y: 103)
    let before = Canvas(art).world(anchor)
    art.zoom(1.5, at: anchor)
    let after = Canvas(art).world(anchor)
    precondition(hypot(before.x - after.x, before.y - after.y) < 0.001)
    for (i, tip) in BrushTip.allCases.enumerated() {
      let y = CGFloat(i) * 37 + 30
      var stroke = Item(
        kind: .pen, ink: tip.style,
        points: [.init(x: 10, y: y), .init(x: 140, y: y + 13), .init(x: 245, y: y)])
      stroke.tiltWidths = [0.4, 1.2, 0.7]
      stroke.straighten(from: CGPoint(x: 10, y: y), to: CGPoint(x: 245, y: y + 9))
      precondition(
        stroke.points.count == 2 && stroke.points.last?.y == y && stroke.tiltWidths?.count == 2)
      stroke.finish()
      let pieces = stroke.fragments(at: CGPoint(x: 120, y: y), radius: 8)
      precondition(pieces.count == 2 && pieces.allSatisfy { $0.ink.tip == tip })
      let geometry = BrushGeometry(stroke)
      precondition(!geometry.dabs.isEmpty || geometry.layers.contains { !$0.isEmpty })
      let mirrored = stroke.reflected("Vierfach", around: anchor)
      precondition(Set(mirrored.map(\.id)).count == 4)
      art.page.items.append(stroke)
    }
    art.page.items.append(Item(kind: .rect, box: CGRect(x: 300, y: 40, width: 100, height: 100)))
    art.fillShape(at: CGPoint(x: 330, y: 80), clear: false)
    precondition(art.page.items.last?.fill == art.ink.color)
    art.undo()
    precondition(art.page.items.last?.fill == nil)
    var startPush = true
    let firstStroke = art.page.items[0]
    art.pushInk(from: .init(x: 10, y: 30), to: .init(x: 12, y: 44), checkpointNeeded: &startPush)
    precondition(!startPush && art.page.items[0] != firstStroke)
    art.undo()
    precondition(art.page.items[0] == firstStroke)
    art.page.paper = .portrait
    art.save()
    let artReloaded = Board(root: art.root)
    precondition(artReloaded.lib == art.lib)
    let samplePDF = tmp.appendingPathComponent("Studio.pdf")
    try artReloaded.exportPDF(samplePDF, [artReloaded.page])
    precondition(PDFDocument(url: samplePDF)?.pageCount == 1)
    print(
      "16 Pinsel, Shift, Winkel, Teilradierer, Spiegelungen, Füllung, Verformen, Zoom, Speichern und PDF OK"
    )
    try eraserKeepsAppearance(tmp)
    pens(tmp)
    try heading(tmp)
    try speech(tmp)
    try writerMatchesEncoder()
    try changesSurviveCrash()
    try crop(tmp)
    try stickers(tmp)
    try handwriting(tmp)
    let undo = Board(root: tmp.appendingPathComponent("undo"))
    undo.edit { $0.items = [Item(kind: .rect, box: CGRect(x: 0, y: 0, width: 20, height: 20))] }
    undo.clearType("Formen", book: false)
    precondition(undo.page.items.isEmpty && undo.notice != nil)
    undo.performUndo(false)
    precondition(undo.page.items.count == 1 && undo.notice == nil)
    undo.clearType("Formen", book: false)
    undo.edit { $0.name = "Weiter" }
    precondition(undo.notice == nil)
    let math = Board(root: tmp.appendingPathComponent("math"))
    for preset in PenPreset.defaults {
      math.usePen(preset.ink)
      precondition(math.savedPen == preset.ink && math.tool == preset.tool)
    }
    math.usePen(PenPreset.defaults[0].ink)
    math.formula()
    let source = "{a + sqrt {b^2 + c^2}} over {2 x_1}"
    try math.commitFormula(math.equation!, source: source, size: 24)
    let original = math.page.items[0]
    precondition(original.formula == true && original.box.height > 48)
    math.write(at: original.box.origin, old: original)
    try math.commitFormula(math.equation!, source: "sum from {i=1} to n i^2", size: 30)
    precondition(math.page.items.count == 1 && math.page.items[0].id == original.id)
    math.undo()
    precondition(math.page.items.first == original)
    math.save()
    precondition(Board(root: math.root).page.items.first == original)
    for invalid in [
      "x^", "sqrt {a", "a over", "matrix {1 # 2 ## 3}", "{ }",
      String(repeating: "sqrt ", count: 64) + "x",
    ] {
      precondition((try? FormulaParser.parse(invalid, size: 18)) == nil)
    }
    for i in -4...4 {
      let a = Double(i) * Double.pi / 4
      let q = AngleGuide.endpoint(
        from: .zero, to: CGPoint(x: 100 * cos(a + 0.12), y: 100 * sin(a + 0.12)))
      precondition(abs(q.x - 100 * cos(a)) < 0.00001 && abs(q.y - 100 * sin(a)) < 0.00001)
    }
    let initial = CGFloat(37) * CGFloat.pi / 180
    let snapped = AngleGuide.rotation(0.08, initial: initial)
    precondition(abs(initial + snapped - CGFloat.pi / 4) < 0.00001)
    print("Formeln, Stiftprofile, 45°-Linien und absolute 15°-Drehung OK")
    let img = folder.appendingPathComponent("Farbprobe.png")
    let pdf = folder.appendingPathComponent("Arbeitsblatt.pdf")
    let sound = folder.appendingPathComponent("Testton.wav")
    func png(_ n: Int, _ url: URL) throws {
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
      )!
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
      let ctx = NSGraphicsContext.current!.cgContext
      ctx.scaleBy(x: CGFloat(n) / 100, y: CGFloat(n) / 100)
      NSColor(hex: "007D74").setFill()
      NSBezierPath(roundedRect: CGRect(x: 5, y: 5, width: 90, height: 90), xRadius: 21, yRadius: 21)
        .fill()
      NSColor.white.setFill()
      NSBezierPath(roundedRect: CGRect(x: 24, y: 21, width: 49, height: 58), xRadius: 6, yRadius: 6)
        .fill()
      NSColor(hex: "9EB9C8").setFill()
      for y in [65, 55, 45] { CGRect(x: 32, y: y, width: 31, height: 3).fill() }
      ctx.translateBy(x: 43, y: 26)
      ctx.rotate(by: 0.82)
      NSColor(hex: "FFB834").setFill()
      CGRect(x: 0, y: 0, width: 52, height: 10).fill()
      ctx.beginPath()
      ctx.move(to: .zero)
      ctx.addLine(to: CGPoint(x: -10, y: 5))
      ctx.addLine(to: CGPoint(x: 0, y: 10))
      ctx.closePath()
      ctx.setFillColor(NSColor(hex: "142940").cgColor)
      ctx.fillPath()
      NSGraphicsContext.restoreGraphicsState()
      try rep.representation(using: .png, properties: [:])!.write(to: url)
    }
    try png(192, img)
    let pos = CGPoint(x: 80, y: 200)
    try m.load(img, at: pos)
    try m.load(sound, at: CGPoint(x: 310, y: 310))
    let clip = m.page.items[1]
    let audio = try AVAudioPlayer(contentsOf: m.assets.appendingPathComponent(clip.asset))
    precondition(audio.duration > 1)
    var pen = Item(
      kind: .pen, box: .zero, ink: Ink(gradient: true, width: 4),
      points: [.init(x: 80, y: 180), .init(x: 185, y: 120), .init(x: 320, y: 188)])
    pen.finish()
    precondition(pen.filtered.first == pen.points.first && pen.filtered.last == pen.points.last)
    m.insert(pen)
    m.undo()
    precondition(m.page.items.count == 2)
    m.undo(true)
    m.save()
    let restored = Board(root: tmp)
    precondition(restored.lib == m.lib)
    try m.exportPDF(tmp.appendingPathComponent("Medien.pdf"), [m.page])
    var sheets = [Sheet]()
    for (i, paper) in [Paper.portrait, Paper.landscape].enumerated() {
      var s = Sheet(name: "Blatt", paper: paper, grid: .plain)
      for (j, str) in [
        "Experiment 0\(i+1)   /   Licht und Farbe",
        i == 0
          ? "Zeichne den Weg des Lichtes durch ein Prisma."
          : "Füge ein Foto ein und beschrifte deine Beobachtungen.", "GEHEIM",
      ].enumerated() {
        let r = CGRect(x: 42, y: 52 + j * 42, width: 515, height: 35)
        s.items.append(
          Item(kind: .text, box: r, ink: Ink(width: j == 0 ? 24 : 15), value: str, hidden: j == 2))
      }
      s.items.append(
        Item(
          kind: .rect,
          box: CGRect(x: 42, y: 145, width: paper.size.width - 84, height: paper.size.height - 200),
          ink: Ink(color: "B3C9DB", width: 1)))
      sheets.append(s)
    }
    try m.exportPDF(pdf, sheets)
    let flat = tmp.appendingPathComponent("Flach.pdf")
    try m.exportPDF(flat, sheets, flat: true)
    let flatDoc = PDFDocument(url: flat)!
    precondition(
      flatDoc.pageCount == 2
        && (flatDoc.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    let doc = PDFDocument(url: pdf)!
    print(doc.string ?? "kein Text", doc.pageCount)
    precondition(
      doc.pageCount == 2 && doc.string?.contains("Experiment") == true
        && doc.string?.contains("GEHEIM") == false)
    precondition(abs(doc.page(at: 0)!.bounds(for: .mediaBox).width - a4.width) < 0.1)
    precondition(abs(doc.page(at: 1)!.bounds(for: .mediaBox).height - a4.width) < 0.1)
    try m.load(pdf, at: .zero)
    precondition(m.lib.pages.count == 3)
    m.insert(pen)
    m.save()
    let round = tmp.appendingPathComponent("Ergebnis.pdf")
    try m.exportPDF(round, Array(m.lib.pages.dropFirst()))
    let d = PDFDocument(url: round)!
    precondition(d.string?.contains("Experiment") == true)
    let thumb = d.page(at: 0)!.thumbnail(of: CGSize(width: 350, height: 500), for: .mediaBox)
    try NSBitmapImageRep(data: thumb.tiffRepresentation!)!.representation(
      using: .png, properties: [:])!.write(to: cwd.appendingPathComponent("../../work/preview.png"))
    let copied = Board(root: tmp.appendingPathComponent("Copy"))
    try copied.merge(tmp)
    precondition(copied.lib.pages.count == 4)
    try copied.exportPDF(tmp.appendingPathComponent("Kopie.pdf"), copied.lib.pages)
    print("Sicherung erfolgreich importiert")
    let drawing = Board(root: tmp.appendingPathComponent("Layout"))
    try drawing.load(img, at: CGPoint(x: 200, y: 215))
    drawing.insert(pen)
    drawing.selection = Set(drawing.page.items.map { $0.id })
    let group = drawing.selected
    drawing.rotateSelection(37)
    let pivot = group.reduce(CGRect.null) { $0.union($1.bounds) }.center
    for (original, t) in zip(group, drawing.selected) {
      precondition(t == original.around(pivot, by: 37 * .pi / 180))
      precondition(
        t.hit(
          t.isStroke
            ? CGPoint(x: t.box.minX + t.points[0].x, y: t.box.minY + t.points[0].y).applying(
              t.transform) : t.box.center, 3))
    }
    let v = Canvas(drawing)
    v.moving = drawing.selected
    v.hull = SelectionBox(v.moving, 1)
    let box = v.hull!
    v.start = box.rect.corners[2]
    v.grip = .corner(2)
    let end = CGPoint(x: v.start.x + box.rect.width, y: v.start.y + box.rect.height)
    let resized = drawing.selected.map { v.target($0, end) }
    precondition(abs((resized[0].sx ?? 0) - 2) < 0.001)
    v.grip = .rotate
    v.start = CGPoint(x: box.rect.midX, y: box.rect.midY - 50)
    let test = v.target(group[0], CGPoint(x: box.rect.midX + 50, y: box.rect.midY))
    precondition(abs((test.angle ?? 0) - .pi / 2) < 0.001)
    drawing.flip(true)
    drawing.undo()
    drawing.save()
    let reopened = Board(root: drawing.root)
    precondition(reopened.lib == drawing.lib)
    drawing.edit {
      $0.paper = .portrait
      $0.grid = .plain
    }
    try drawing.exportPDF(tmp.appendingPathComponent("Drehung.pdf"), [drawing.page])
    let rotatedDocument = PDFDocument(url: tmp.appendingPathComponent("Drehung.pdf"))!
    let preview = rotatedDocument.page(at: 0)!.thumbnail(
      of: CGSize(width: 420, height: 615), for: .mediaBox)
    try NSBitmapImageRep(data: preview.tiffRepresentation!)!.representation(
      using: .png, properties: [:])!.write(
        to: cwd.appendingPathComponent("../../work/rotation.png"))
    print("Gruppendrehung, Eckgriff, Drehgriff, Treffer, Spiegeln, Speichern und PDF geprüft")
    drawing.layer = "Lösungen"
    drawing.textItem("NICHTEXPORTIEREN")
    drawing.showLayer("Lösungen")
    try drawing.exportPDF(tmp.appendingPathComponent("Ebenen.pdf"), [drawing.page])
    precondition(
      PDFDocument(url: tmp.appendingPathComponent("Ebenen.pdf"))!.string?.contains(
        "NICHTEXPORTIEREN") != true)
    drawing.snapshot()
    drawing.add(Sheet())
    drawing.removePage()
    precondition(drawing.lib.trash?.count == 1 && drawing.lib.versions?.count == 1)
    drawing.restore(drawing.lib.trash![0], trash: true)
    precondition(drawing.lib.trash?.count == 0)
    print("Ebenen, Versionen und Papierkorb geprüft")
    var long = Item(kind: .pen, points: [CGPoint(x: 0, y: 15), CGPoint(x: 200, y: 15)])
    long.finish()
    let parts = long.fragments(at: CGPoint(x: 100, y: 15), radius: 9)
    precondition(parts.count == 2 && !parts.contains { $0.hit(CGPoint(x: 100, y: 15), 3) })
    precondition(parts[0].hit(CGPoint(x: 30, y: 15), 3) && parts[1].hit(CGPoint(x: 165, y: 15), 3))
    let transformed = long.around(long.box.center, by: .pi / 2)
    let halves = transformed.fragments(at: transformed.box.center, radius: 8)
    precondition(halves.count == 2 && halves[0].hit(CGPoint(x: 100, y: -55), 3))
    let link = Item(
      kind: .link, box: CGRect(x: 10, y: 10, width: 300, height: 56), value: "https://example.org")
    try drawing.exportPDF(
      tmp.appendingPathComponent("Links.pdf"), [Sheet(paper: .portrait, items: [link])])
    let linkDoc = PDFDocument(url: tmp.appendingPathComponent("Links.pdf"))!
    precondition(linkDoc.page(at: 0)!.annotations.count == 1)
    print("Teilstückradierer, rotierter Strich und PDF-Link geprüft")
    let board = Board(root: tmp.appendingPathComponent("Mac05"))
    try board.load(pdf, at: CGPoint(x: 270, y: 290), embedded: true)
    precondition(board.lib.pages.count == 1 && board.page.items.count == 1)
    let media = board.page.items[0]
    precondition(media.media && media.pdfCount == 2 && !media.locked)
    board.changeMedia(media.id) { t in t.marks = [1: [t.localMark(pen)]] }
    board.pdfStep(media, 1)
    precondition(board.page.items[0].index == 2 && board.page.items[0].marks?[2] == nil)
    board.pdfStep(board.page.items[0], -1)
    board.rotateSelection(30)
    board.resizeMedia(board.page.items[0], 0.8)
    let obj = board.page.items[0]
    precondition(obj.marks?[1]?.count == 1)
    try board.exportPDF(tmp.appendingPathComponent("Einbettung.pdf"), [board.page])
    let rich = NSMutableAttributedString(
      string: "H2O und Wasser", attributes: [.font: NSFont.systemFont(ofSize: 19)])
    rich.addAttribute(.superscript, value: -1, range: NSRange(location: 1, length: 1))
    rich.addAttribute(
      .font, value: NSFont.boldSystemFont(ofSize: 27), range: NSRange(location: 8, length: 6))
    var formatted = Item(kind: .text)
    try formatted.setStyled(rich)
    let values = formatted.styled
    precondition(values.string == rich.string)
    precondition((values.attribute(.font, at: 9, effectiveRange: nil) as? NSFont)?.pointSize == 27)
    precondition(
      (values.attribute(.superscript, at: 1, effectiveRange: nil) as? NSNumber)?.intValue == -1)
    let paragraphs = NSMutableAttributedString(string: "eins\nzwei\ndrei")
    _ = Lists.apply(
      paragraphs, range: NSRange(location: 0, length: paragraphs.length), prefix: "#",
      attributes: [:])
    precondition(paragraphs.string == "1. eins\n2. zwei\n3. drei")
    _ = Lists.apply(
      paragraphs, range: NSRange(location: 0, length: paragraphs.length), prefix: "• ",
      attributes: [:])
    precondition(paragraphs.string == "• eins\n• zwei\n• drei")
    board.insert(formatted)
    var gridItem = Item(kind: .table, box: CGRect(x: 250, y: 680, width: 0, height: 0))
    var grid = CellGrid(gridItem)
    grid.data[0][0].value = "Temperatur"
    grid.data[1][0].value = "20 °C"
    grid.data[1][0].style.bg = "ABC123"
    let next = grid.tab(2, 2, back: false, expand: false)
    precondition(next == (3, 0) && grid.rows == 4)
    let extra = grid.tab(1, 0, back: false, expand: true)
    precondition(extra == (1, 1) && grid.cols == 4)
    grid.apply(to: &gridItem)
    board.insert(gridItem)
    board.save()
    let reloaded = Board(root: board.root)
    precondition(reloaded.lib == board.lib)
    try reloaded.exportPDF(tmp.appendingPathComponent("Text-Tabelle.pdf"), [reloaded.page])
    let exam = PDFDocument(url: tmp.appendingPathComponent("Text-Tabelle.pdf"))!
    precondition(exam.string?.contains("Temperatur") == true)
    print("PDF-Objekt mit Blattwechsel und Markierung, RTF, Listen und Tabellen OK")
    var hits = 0
    for n in 3...6 {
      for trial in 0..<20 {
        let v = Polygons.regular(n, CGPoint(x: 240, y: 250), 80, Double(trial) * 0.087)
        var path = [CGPoint]()
        for j in 0..<n {
          for k in 0..<15 {
            let f = Double(k) / 15
            let wobble = 1.6 * sin(Double(k * 7 + j + trial))
            let x = v[j].x + (v[j + 1].x - v[j].x) * f + wobble
            let y = v[j].y + (v[j + 1].y - v[j].y) * f - wobble
            path.append(CGPoint(x: x, y: y))
          }
        }
        let cut = trial % 14
        path = Array(path.dropFirst(cut)) + Array(path.prefix(cut))
        var stroke = Item(kind: .pen, points: path)
        stroke.finish()
        stroke.recognizeShape()
        if stroke.kind == .line && stroke.points.count == n + 1 {
          hits += 1
        } else {
          print("Fehlklassifikation", n, trial, stroke.kind, stroke.points.count)
        }
      }
    }
    print("Polygone", hits, "/80")
    precondition(hits >= 76)
    let circle = Polygons.regular(90, CGPoint(x: 20, y: 30), 66, 0)
    var ring = Item(kind: .pen, points: circle)
    ring.finish()
    ring.recognizeShape()
    precondition(ring.kind == .oval)
    let root8 = tmp.appendingPathComponent("Navigation")
    let nav = Board(root: root8)
    nav.lib.pages = (0..<1000).map {
      Sheet(book: "Heft " + String($0 / 10), name: "Seite " + String($0 % 10))
    }
    nav.go(8)
    nav.scale = 1.75
    nav.offset = CGPoint(x: 345, y: 221)
    nav.togglePin("Heft 0")
    for i in 1..<100 {
      nav.openBook("Heft " + String(i))
      precondition(nav.current == i * 10)
    }
    nav.openBook("Heft 0")
    precondition(nav.current == 8 && nav.scale == 1.75 && nav.offset.x == 345)
    nav.go(9)
    nav.openBook("Heft 99")
    nav.showSide = false
    nav.save()
    let again = Board(root: root8)
    precondition(again.current == 990 && !again.showSide && again.recentBooks.count == 12)
    precondition(again.pinnedBooks == ["Heft 0"])
    again.openBook("Heft 0")
    precondition(again.current == 9)
    again.removePage()
    precondition(again.current == 8 && again.page.book == "Heft 0")
    again.go(0)
    again.removePage()
    precondition(again.current == 0 && again.page.name == "Seite 1")
    print("100 Hefte, 1000 Seiten, Wechsel, Zoom, Pins, Neustart und Löschen OK")
    try TextBlockTests.run(tmp.appendingPathComponent("Textbloecke"))
    print("OK", tmp.path)
  }
}
