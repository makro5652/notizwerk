import SwiftUI
import XCTest

@testable import Notizwerk

// A full lesson page in the real interface: 900 handwriting strokes and 60 text blocks.
@MainActor final class SpeedTests: XCTestCase {
  static func fill(_ m: Board, strokes: Int = 900, texts: Int = 60) {
    var items = [Item]()
    for i in 0..<strokes {
      var t = Item(kind: .pen, ink: PenPreset.defaults[i % 4].ink)
      let x = Double(i % 30) * 38 + 20
      let y = Double(i / 30) * 26 + 20
      t.points = (0..<50).map { k in
        let a = Double(k) / 4
        return CGPoint(x: x + a * 2.4 + sin(a * 2) * 6, y: y + cos(a * 2.3) * 9)
      }
      if t.ink.pressure == true { t.tiltWidths = t.points.indices.map { 0.7 + 0.3 * sin(Double($0)) } }
      t.finish()
      items.append(t)
    }
    for i in 0..<texts {
      var t = Item(
        kind: .text, box: CGRect(x: Double(i % 4) * 290 + 20, y: Double(i / 4) * 52 + 20, width: 280, height: 50))
      t.textWidth = 280
      try! t.setStyled(
        NSAttributedString(
          string: "Säuren geben Protonen ab, Basen nehmen sie auf. Block \(i) mit etwas mehr Text.",
          attributes: [.font: UIFont.systemFont(ofSize: 15), .foregroundColor: UIColor.black]))
      t.box.size = CGSize(width: 280, height: 50)
      items.append(t)
    }
    m.page.items = items
  }
  func testFullPageStaysSmooth() async throws {
    let m = Board(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    Self.fill(m)
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 1194, height: 834)
    window.rootViewController = UIHostingController(rootView: Desk(m: m))
    window.makeKeyAndVisible()
    try await Task.sleep(for: .seconds(1.5))
    let canvas = try XCTUnwrap(m.canvas)
    XCTAssertGreaterThan(canvas.bounds.width, 500)
    m.scale = 0.7
    m.offset = CGPoint(x: 10, y: 10)
    try await Task.sleep(for: .seconds(1))
    // Blocks the main thread exactly as long as one frame of the running app does.
    func frame(_ name: String, _ n: Int = 20, _ step: (Int) -> Void) -> Double {
      var times = [Double]()
      for i in 0..<n {
        let start = CACurrentMediaTime()
        step(i)
        RunLoop.main.run(until: Date())
        window.layoutIfNeeded()
        func show(_ l: CALayer) {
          l.displayIfNeeded()
          l.sublayers?.forEach(show)
        }
        show(canvas.layer)
        CATransaction.flush()
        times.append((CACurrentMediaTime() - start) * 1000)
      }
      times.sort()
      print(String(format: "TEMPO %@: Mittel %.1f ms, schlechtester %.1f ms", name, times[n / 2], times[n - 1]))
      return times[n / 2]
    }
    let raw = CGContext(
      data: nil, width: Int(canvas.bounds.width * 2), height: Int(canvas.bounds.height * 2),
      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    raw.scaleBy(x: 2, y: 2)
    let begin = CACurrentMediaTime()
    for _ in 0..<5 {
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: raw, flipped: true)
      canvas.paintContent(raw, forClass: false)
      NSGraphicsContext.restoreGraphicsState()
    }
    print(String(format: "TEMPO ganzes Blatt zeichnen: %.1f ms, Fläche %@", (CACurrentMediaTime() - begin) * 200, "\(canvas.bounds.size)"))
    m.usePen(PenPreset.defaults[0].ink)
    let p = CGPoint(x: 300, y: 200)
    let at = { (i: Int) in
      canvas.convert(CGPoint(x: p.x + Double(i) * 5, y: p.y + sin(Double(i) / 3) * 40), to: nil)
    }
    canvas.mouseDown(with: NSEvent(at: at(0), pressure: 0.5))
    let write = frame("Schreiben", 60) { i in
      for k in 0..<2 { canvas.mouseDragged(with: NSEvent(at: at(i * 2 + k), pressure: 0.5)) }
    }
    let lift = frame("Stift absetzen", 1) { _ in
      canvas.mouseUp(with: NSEvent(at: at(120), pressure: 0.5))
    }
    try await Task.sleep(for: .seconds(1))
    let pan = frame("Verschieben") { i in m.offset.x += i % 2 == 0 ? 7 : -3 }
    let zoom = frame("Zoomen") { _ in m.zoom(1.02) }
    try await Task.sleep(for: .seconds(1))
    m.chooseTool(.erase)
    let erase = frame("Radieren", 10) { i in
      canvas.erase(canvas.world(CGPoint(x: 100 + i * 40, y: 200)))
    }
    canvas.cancelInput()  // Ends the gesture, so the erase further down is an undo step of its own.
    m.chooseTool(.text)
    m.write(at: CGPoint(x: 200, y: 300))
    try await Task.sleep(for: .seconds(1))
    let type = frame("Tippen") { _ in
      let w = m.writing!
      w.view.insertText(
        NSAttributedString(string: "wort ", attributes: w.view.typingAttributes),
        replacementRange: w.view.selectedRange())
    }
    // The real interface must report undo to the canvas without any help.
    m.finishInline()
    m.chooseTool(.erase)
    canvas.erase(canvas.world(CGPoint(x: 100, y: 200)))
    try await Task.sleep(for: .seconds(1))
    let before = canvas.tiles.drawnItems
    m.performUndo(false)
    try await Task.sleep(for: .seconds(1))
    XCTAssertNotEqual(canvas.tiles.drawnItems, before)
    XCTAssertEqual(canvas.tiles.drawnItems, m.page.items.count)
    XCTAssertTrue(canvas.tiles.settled)
    // Longest pause of the main thread after a change: preview, saving, pending rendering.
    m.finishInline()
    var worst = 0.0
    var last = CACurrentMediaTime()
    let end = last + 1.5
    while last < end {
      RunLoop.main.run(until: Date().addingTimeInterval(0.001))
      let now = CACurrentMediaTime()
      worst = max(worst, (now - last) * 1000)
      last = now
    }
    print(String(format: "TEMPO Nacharbeit: längste Pause %.1f ms", worst))
    // Drawing the whole page for every event took 200 to 400 ms. Limits leave room for slow CI.
    for (name, time) in [("Schreiben", write), ("Verschieben", pan), ("Zoomen", zoom)] {
      XCTAssertLessThan(time, 25, name)
    }
    for (name, time) in [("Absetzen", lift), ("Radieren", erase), ("Tippen", type)] {
      XCTAssertLessThan(time, 120, name)
    }
  }
}
