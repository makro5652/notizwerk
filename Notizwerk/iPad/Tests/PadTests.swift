import PDFKit
import XCTest

@testable import Notizwerk

@MainActor final class PadTests: XCTestCase {
  var m: Board!
  var canvas: Canvas!
  var window: UIWindow!
  override func setUp() async throws {
    m = Board(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    canvas = Canvas(m)
    canvas.frame = CGRect(x: 0, y: 0, width: 800, height: 900)
    m.canvas = canvas
    window = UIWindow(frame: canvas.frame)
    window.addSubview(canvas)
    window.isHidden = false
    m.page.paper = .portrait
    m.scale = 1
    m.offset = .zero
  }
  func drag(_ a: CGPoint, _ b: CGPoint, pressure: Float? = nil, clicks: Int = 1) {
    canvas.mouseDown(with: NSEvent(at: a, clicks: clicks, pressure: pressure))
    for i in 1...10 {
      let f = CGFloat(i) / 10
      canvas.mouseDragged(
        with: NSEvent(
          at: CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f), pressure: pressure))
    }
    canvas.mouseUp(with: NSEvent(at: b, pressure: pressure))
  }
  func pixel(_ image: UIImage, _ p: CGPoint) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: 4)
    let c = CGContext(
      data: &out, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let i = image.cgImage!
    c.draw(
      i, in: CGRect(x: -p.x, y: p.y + 1 - CGFloat(i.height), width: CGFloat(i.width),
        height: CGFloat(i.height)))
    return out
  }
  var picture: UIImage {
    let f = UIGraphicsImageRendererFormat()
    f.scale = 1
    return UIGraphicsImageRenderer(bounds: canvas.bounds, format: f).image {
      canvas.layer.render(in: $0.cgContext)
    }
  }

  func testPencilStrokeIsStoredDrawnSavedAndErased() async throws {
    m.usePen(PenPreset.defaults[1].ink)
    m.pressure = true
    m.ink.width = 12
    m.ink.color = "FF0000"
    drag(CGPoint(x: 100, y: 200), CGPoint(x: 400, y: 200), pressure: 0.6)
    XCTAssertEqual(m.page.items.count, 1)
    let stroke = try XCTUnwrap(m.page.items.first)
    XCTAssertEqual(stroke.tiltWidths?.count, stroke.points.count)
    try await checkTiles("Strich")
    let hit = pixel(picture, CGPoint(x: 250, y: 200))
    XCTAssertGreaterThan(hit[0], 200)
    XCTAssertLessThan(hit[1], 60)
    XCTAssertGreaterThan(pixel(picture, CGPoint(x: 250, y: 300))[1], 200)
    XCTAssertEqual(canvas.sample(at: CGPoint(x: 250, y: 200))?.hex, "FF0000")
    m.save()
    XCTAssertEqual(Board(root: m.root).page.items, m.page.items)
    m.chooseTool(.erase)
    drag(CGPoint(x: 250, y: 150), CGPoint(x: 250, y: 250))
    XCTAssertTrue(m.page.items.isEmpty)
    m.performUndo(false)
    XCTAssertEqual(m.page.items.count, 1)
  }
  // Waits until the background threads are done and compares with a complete drawing.
  func checkTiles(_ step: String, _ limit: Double = 0.004) async throws {
    // In the app Surface reports every change of the board to the canvas.
    canvas.needsDisplay = true
    for _ in 0..<200 {
      canvas.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(20))
      canvas.layoutIfNeeded()
      if canvas.tiles.settled { break }
    }
    XCTAssertTrue(canvas.tiles.settled, step)
    let f = UIGraphicsImageRendererFormat()
    f.scale = canvas.traitCollection.displayScale
    let size = canvas.bounds.size
    let want = UIGraphicsImageRenderer(size: size, format: f).image {
      canvas.paintContent($0.cgContext, forClass: false)
    }
    let got = UIGraphicsImageRenderer(size: size, format: f).image {
      canvas.layer.render(in: $0.cgContext)
    }
    func bytes(_ i: UIImage) -> [UInt8] {
      let (w, h) = (i.cgImage!.width, i.cgImage!.height)
      var out = [UInt8](repeating: 0, count: w * h * 4)
      let c = CGContext(
        data: &out, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      c.draw(i.cgImage!, in: CGRect(x: 0, y: 0, width: w, height: h))
      return out
    }
    let (a, b) = (bytes(want), bytes(got))
    var wrong = 0
    for i in stride(from: 0, to: a.count, by: 4)
    where (0..<3).contains(where: { abs(Int(a[i + $0]) - Int(b[i + $0])) > 60 }) { wrong += 1 }
    let share = Double(wrong) / Double(a.count / 4)
    print("KACHELN \(step): \(share * 100) % abweichend")
    if share > limit {
      for (n, i) in [("soll", want), ("ist", got)] {
        let x = XCTAttachment(image: i)
        x.name = "9 \(step) \(n)"
        x.lifetime = .keepAlways
        add(x)
      }
    }
    XCTAssertLessThanOrEqual(share, limit, step)
  }
  func testTilesShowTheSameAsACompleteDrawing() async throws {
    SpeedTests.fill(m, strokes: 250, texts: 12)
    m.page.paper = .free
    m.tool = .pen
    try await checkTiles("volles Blatt")
    m.offset = CGPoint(x: -123, y: 77)
    try await checkTiles("verschoben")
    m.zoom(1.7)
    try await checkTiles("gezoomt")
    m.scale = 0.4
    m.offset = .zero
    try await checkTiles("verkleinert")
    m.scale = 1
    m.usePen(PenPreset.defaults[6].ink)
    drag(CGPoint(x: 100, y: 100), CGPoint(x: 500, y: 420), pressure: 0.5)
    try await checkTiles("Textmarker")
    m.chooseTool(.erase)
    drag(CGPoint(x: 60, y: 60), CGPoint(x: 300, y: 60))
    try await checkTiles("radiert")
    m.performUndo(false)
    try await checkTiles("rückgängig")
    m.tool = .select
    m.selection = [m.page.items[40].id]
    let c = m.page.items[40].bounds.center
    drag(c, CGPoint(x: c.x + 200, y: c.y + 150))
    try await checkTiles("bewegt")
    m.selection = []
    m.page.grid = .squares
    m.page.tint = "FFF8E0"
    canvas.needsDisplay = true
    try await checkTiles("Papier")
    m.add(Sheet(paper: .portrait))
    m.scale = 0.8
    m.offset = CGPoint(x: 90, y: 40)
    try await checkTiles("neue Seite A4")
  }
  func testObjectChangesAreFound() {
    let a = (0..<6).map { Item(kind: .rect, box: CGRect(x: $0, y: 0, width: 5, height: 5)) }
    XCTAssertTrue(PadTiles.changes(a, a).new.isEmpty)
    var b = a
    b.remove(at: 2)
    XCTAssertEqual(PadTiles.changes(a, b).old.map(\.id), [a[2].id])
    b = a
    b[1].box.origin.x = 50
    b[4].box.origin.x = 60
    XCTAssertEqual(PadTiles.changes(a, b).new.map(\.id), [a[1].id, a[4].id])
    b = [a[1], a[0]] + a[2...]
    XCTAssertEqual(PadTiles.changes(a, b).new.count, 2, "Neue Reihenfolge")
  }
  func testCancelledStrokeLeavesNothing() {
    m.usePen(PenPreset.defaults[1].ink)
    canvas.mouseDown(with: NSEvent(at: CGPoint(x: 100, y: 100)))
    canvas.mouseDragged(with: NSEvent(at: CGPoint(x: 200, y: 200)))
    canvas.cancelInput()
    XCTAssertTrue(m.page.items.isEmpty)
    XCTAssertTrue(m.past.isEmpty)
  }
  func testSmallSelectionCanBeMovedAndScaledWithFingers() {
    var t = Item(kind: .rect, box: CGRect(x: 200, y: 200, width: 60, height: 60))
    t.ink.width = 2
    m.insert(t)
    drag(CGPoint(x: 230, y: 230), CGPoint(x: 280, y: 230))
    XCTAssertEqual(m.page.items[0].box.minX, 250, accuracy: 0.1)
    drag(CGPoint(x: 316, y: 266), CGPoint(x: 376, y: 326))
    XCTAssertGreaterThan(m.page.items[0].bounds.width, 100)
  }
  func testTextEditingListAndRichTextSurvive() throws {
    m.write(at: CGPoint(x: 80, y: 80))
    var w = try XCTUnwrap(m.writing)
    w.view.insertText(
      NSAttributedString(string: "Wasser ist H2O", attributes: w.view.typingAttributes),
      replacementRange: NSRange(location: 0, length: 0))
    w.view.setSelectedRange(NSRange(location: 0, length: 6))
    w.trait(.boldFontMask)
    XCTAssertTrue(w.flags.contains(.boldFontMask))
    m.finishInline()
    XCTAssertNil(m.writing)
    let t = try XCTUnwrap(m.page.items.first)
    XCTAssertEqual(t.value, "Wasser ist H2O")
    let font = try XCTUnwrap(t.styled.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
    XCTAssertTrue(font.fontDescriptor.symbolicTraits.contains(.traitBold))
    let plain = try XCTUnwrap(t.styled.attribute(.font, at: 8, effectiveRange: nil) as? UIFont)
    XCTAssertFalse(plain.fontDescriptor.symbolicTraits.contains(.traitBold))
    m.write(at: t.box.origin, old: t)
    w = try XCTUnwrap(m.writing)
    w.view.setSelectedRange(NSRange(location: 0, length: 0))
    w.list("• ")
    w.view.setSelectedRange(NSRange(location: w.view.string.utf16.count, length: 0))
    XCTAssertTrue(w.textView(w.view, doCommandBy: #selector(NSResponder.insertNewline(_:))))
    XCTAssertEqual(w.view.string, "• Wasser ist H2O\n• ")
    m.finishInline()
  }
  func testTableEditing() throws {
    m.table(point: CGPoint(x: 300, y: 300))
    let s = try XCTUnwrap(m.spreadsheet)
    let f = s.fields[0][0]
    f.stringValue = "Stoff"
    s.controlTextDidChange(Notification(name: .init("x"), object: f))
    let rows = s.grid.rows
    s.row = rows - 1
    XCTAssertTrue(
      s.control(
        s.fields[rows - 1][0], textView: NSTextView(),
        doCommandBy: #selector(NSResponder.insertNewline(_:))))
    XCTAssertEqual(s.grid.rows, rows + 1)
    m.finishInline()
    XCTAssertEqual(m.page.items.first?.cells?.data[0][0].value, "Stoff")
  }
  func testTextWrittenOnTheMacKeepsItsLook() throws {
    // RTF as AppKit writes it, including its private name for the system font.
    let rtf =
      #"{\rtf1\ansi\ansicpg1252\cocoartf2822{\fonttbl\f0\fnil\fcharset0 .SFNS-Bold;\f1\fnil\fcharset0 .SFNS-Regular;}{\colortbl;\red255\green255\blue255;\red32\green43\blue60;}\pard\pardirnatural\f0\b\fs48 \cf2 Titel \f1\b0\fs36 Text}"#
    var t = Item(kind: .text, value: "Titel Text")
    t.rich = Data(rtf.utf8)
    let a = try XCTUnwrap(t.styled.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
    let b = try XCTUnwrap(t.styled.attribute(.font, at: 7, effectiveRange: nil) as? UIFont)
    XCTAssertEqual(a.pointSize, 24)
    XCTAssertEqual(b.pointSize, 18)
    XCTAssertTrue(a.fontDescriptor.symbolicTraits.contains(.traitBold))
    XCTAssertTrue(b.fontName.hasPrefix(".SF"), b.fontName)
    XCTAssertFalse(b.fontDescriptor.symbolicTraits.contains(.traitBold))
  }
  func testExportPreviewAndBackupRoundTrip() throws {
    m.textItem("Säure und Base")
    XCTAssertNoThrow(try m.addFormulaForTest())
    let doc = try m.document([m.page])
    XCTAssertEqual(doc.pageCount, 1)
    XCTAssertTrue(doc.page(at: 0)?.string?.contains("Säure und Base") == true)
    XCTAssertEqual(try m.coursePictures(m.page, paper: true).count, 1)
    let thumb = try XCTUnwrap(Paint(m.assets).miniature(m.page))
    XCTAssertEqual(thumb.cgImage?.width, 230)
    m.save()
    let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.copyItem(at: m.root, to: copy)
    let before = m.lib.pages.count
    try m.merge(copy)
    XCTAssertEqual(m.lib.pages.count, before * 2)
  }
  func testCopyAndPasteObjects() {
    m.textItem("Kopie")
    canvas.copySelection()
    XCTAssertTrue(m.pasteItems())
    XCTAssertEqual(m.page.items.map(\.value), ["Kopie", "Kopie"])
  }
  func testExampleLessonLoads() {
    m.example()
    XCTAssertNil(m.error)
    XCTAssertGreaterThan(m.lib.pages.count, 1)
  }
}
extension Board {
  fileprivate func addFormulaForTest() throws {
    var t = Item(kind: .text, box: CGRect(x: 50, y: 500, width: 200, height: 80))
    t.value = "{a + b} over c"
    t.formula = true
    t.ink.width = 24
    _ = try FormulaParser.layout(t.value, size: 24)
    insert(t)
  }
}
