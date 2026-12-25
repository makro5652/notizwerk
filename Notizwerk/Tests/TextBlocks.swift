import AppKit

// Text blocks: formatting, lists, block actions, layout while typing against what gets drawn.
enum TextBlockTests {
  static func spin() { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
  static func same(_ a: NSAttributedString, _ b: NSAttributedString, _ r: NSRange) -> Bool {
    a.attributedSubstring(from: r).isEqual(to: b.attributedSubstring(from: r))
  }
  static func font(_ s: NSAttributedString, _ i: Int) -> NSFont { s.attribute(.font, at: i, effectiveRange: nil) as! NSFont }
  static func style(_ s: NSAttributedString, _ i: Int) -> NSParagraphStyle {
    s.attribute(.paragraphStyle, at: i, effectiveRange: nil) as? NSParagraphStyle ?? NSParagraphStyle()
  }
  static func pixels(_ width: Int, _ height: Int, _ draw: () -> Void) -> [UInt8] {
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    bytes.withUnsafeMutableBytes { buffer in
      let c = CGContext(
        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      c.translateBy(x: 0, y: CGFloat(height))
      c.scaleBy(x: 1, y: -1)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
      draw()
      NSGraphicsContext.restoreGraphicsState()
    }
    return bytes
  }

  static func run(_ root: URL) throws {
    let m = Board(root: root)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let canvas = Canvas(m)
    canvas.frame = window.contentLayoutRect
    window.contentView = canvas
    m.canvas = canvas
    m.page.paper = .portrait
    m.page.items = []
    m.scale = 1
    m.offset = .zero
    m.fontSize = 18

    func open(_ value: String, width: Double = 420) -> WordSession {
      var t = Item(kind: .text, box: CGRect(x: 60, y: 60, width: 0, height: 0), ink: Ink(color: "203040", width: 18), value: value)
      t.textWidth = width
      m.beginWord(t)
      spin()
      return m.writing!
    }
    func text() -> NSAttributedString { NSAttributedString(attributedString: m.writing!.view.attributedString()) }
    func block(_ i: Int = 0) -> Item { m.page.items[i] }

    // Every format changes the marked part only.
    var w = open("vorne MITTE hinten")
    let middle = NSRange(location: 6, length: 5)
    let formats: [(String, (WordSession) -> Void)] = [
      ("Fett", { $0.set(.boldFontMask, true) }), ("Kursiv", { $0.set(.italicFontMask, true) }),
      ("Unterstrichen", { $0.property(.underlineStyle, 1) }), ("Durchgestrichen", { $0.property(.strikethroughStyle, 1) }),
      ("Farbe", { $0.property(.foregroundColor, NSColor(hex: "C00000")) }),
      ("Marker", { $0.property(.backgroundColor, NSColor(hex: "FFEE88")) }), ("Größe", { $0.resize(33) }),
      ("Schrift", { $0.family("Times New Roman") }), ("Hoch", { $0.script(1, true) }), ("Tief", { $0.script(-1, true) }),
      ("Größer", { $0.larger(true) }), ("Link", { $0.link("example.org") }),
    ]
    for (name, format) in formats {
      let before = text()
      w.view.setSelectedRange(middle)
      m.formatText(format)
      spin()
      let after = text()
      precondition(!same(before, after, middle), "\(name) ändert nichts")
      precondition(same(before, after, NSRange(location: 0, length: 6)), "\(name) ändert den Anfang")
      precondition(same(before, after, NSRange(location: 11, length: 7)), "\(name) ändert das Ende")
      precondition(w.view.selectedRange() == middle, "\(name) verliert die Markierung")
      precondition(window.firstResponder === w.view, "\(name) verliert den Fokus")
      // Step by step back and forth inside the block.
      m.performUndo(false)
      spin()
      precondition(same(before, text(), NSRange(location: 0, length: before.length)), "\(name): Rückgängig")
      m.performUndo(true)
      spin()
      precondition(text().isEqual(to: after), "\(name): Wiederholen")
    }
    m.finishInline()
    spin()
    precondition(block().value == "vorne MITTE hinten")
    precondition((block().styled.attribute(.link, at: 7, effectiveRange: nil) as? URL)?.absoluteString == "https://example.org")
    precondition(block().styled.attribute(.link, at: 1, effectiveRange: nil) == nil)
    m.performUndo(false)
    precondition(m.page.items.isEmpty, "Ein Rückgängig nimmt den ganzen Block zurück")

    // Mixed state and relative sizes.
    w = open("klein GROSS")
    w.view.setSelectedRange(NSRange(location: 6, length: 5))
    m.formatText { $0.resize(36); $0.set(.boldFontMask, true); $0.property(.foregroundColor, NSColor.red) }
    w.view.setSelectedRange(NSRange(location: 0, length: 11))
    precondition(w.mixedSize && w.mixedColor && !w.flags.contains(.boldFontMask) && !w.mixedName)
    m.formatText { $0.larger(true) }
    precondition(font(text(), 0).pointSize == 20 && font(text(), 7).pointSize == 40, "A+ verhältnisweise")
    m.formatText { $0.larger(false) }
    precondition(font(text(), 0).pointSize == 18 && font(text(), 7).pointSize == 36)
    let on = !w.flags.contains(.boldFontMask)
    m.formatText { $0.set(.boldFontMask, on) }
    precondition(w.flags.contains(.boldFontMask), "Ein Klick macht alles fett")
    m.formatText { $0.resize(24) }
    precondition(!w.mixedSize && w.size == 24)
    // Nothing marked: applies to what is typed next.
    w.view.setSelectedRange(NSRange(location: 11, length: 0))
    m.formatText { $0.resize(12) }
    w.view.insertText("x", replacementRange: w.view.selectedRange())
    spin()
    precondition(font(text(), 11).pointSize == 12 && font(text(), 10).pointSize == 24)
    precondition(TextRules.step(72, true) == 96 && TextRules.step(8, false) == 7)
    m.finishInline()

    // Paragraph styles take the whole paragraph.
    m.page.items = []
    w = open("Erste Zeile\nZweite Zeile\nDritte")
    w.view.setSelectedRange(NSRange(location: 15, length: 2))
    let before = text()
    m.formatText { $0.style("Überschrift 3") }
    precondition(font(text(), 12).pointSize == 18 && font(text(), 23).pointSize == 18)
    precondition(NSFontManager.shared.traits(of: font(text(), 12)).contains(.boldFontMask))
    precondition(same(before, text(), NSRange(location: 0, length: 12)) && same(before, text(), NSRange(location: 25, length: 6)))
    precondition(w.view.selectedRange() == NSRange(location: 15, length: 2))
    m.formatText { $0.style("Zitat") }
    precondition(style(text(), 13).firstLineHeadIndent == 24 && style(text(), 0).firstLineHeadIndent == 0)
    m.formatText { $0.style("Standard") }
    precondition(style(text(), 13).firstLineHeadIndent == 0 && (text().attribute(.foregroundColor, at: 13, effectiveRange: nil) as! NSColor).hex == "203040")
    w.view.setSelectedRange(NSRange(location: 0, length: 4))
    m.formatText { $0.set(.italicFontMask, true); $0.clearFormat() }
    precondition(!NSFontManager.shared.traits(of: font(text(), 1)).contains(.italicFontMask))
    m.finishInline()

    // Automatic lists: typed, continued, indented, ended, undone.
    func type(_ s: String) {
      let v = m.writing!.view
      for c in s {
        if c == "\n" {
          if !m.writing!.textView(v, doCommandBy: #selector(NSResponder.insertNewline(_:))) {
            v.insertText("\n", replacementRange: v.selectedRange())
          }
        } else {
          v.insertText(String(c), replacementRange: v.selectedRange())
        }
        spin()
      }
    }
    for (typed, marker) in [("- ", "• "), ("1. ", "1. ")] {
      m.page.items = []
      w = open("")
      type(typed)
      precondition(w.view.string == marker, "\(typed) → '\(w.view.string)'")
      precondition(style(text(), 0).headIndent > 5, "hängender Einzug")
      m.performUndo(false)
      spin()
      precondition(w.view.string == typed && style(text(), 0).headIndent == 0, "Ein ⌘Z gibt die Zeichen zurück: '\(w.view.string)'")
      m.performUndo(true)
      spin()
      precondition(w.view.string == marker && style(text(), 0).headIndent > 5)
      type("Wasser\n")
      precondition(w.view.string == marker + "Wasser\n" + (typed == "- " ? "• " : "2. "), "weiterführen: \(w.view.string)")
      _ = w.textView(w.view, doCommandBy: #selector(NSResponder.insertTab(_:)))
      let inner = style(text(), text().length - 1)
      precondition(inner.firstLineHeadIndent == 20 && inner.headIndent > 25 && style(text(), 0).firstLineHeadIndent == 0, "Tab rückt ein")
      _ = w.textView(w.view, doCommandBy: #selector(NSResponder.insertBacktab(_:)))
      precondition(style(text(), text().length - 1).firstLineHeadIndent == 0)
      _ = w.textView(w.view, doCommandBy: #selector(NSResponder.insertTab(_:)))
      type("\n")
      precondition(style(text(), text().length - 1).firstLineHeadIndent == 0, "leerer Punkt rückt zuerst aus")
      type("\nEnde")
      precondition(w.view.string.hasSuffix("Wasser\nEnde") && style(text(), text().length - 1).headIndent == 0, "Liste beendet: \(w.view.string)")
      m.finishInline()
    }

    // Check boxes, while writing and on the finished block.
    m.page.items = []
    w = open("Aufgabe eins\nAufgabe zwei")
    w.view.setSelectedRange(NSRange(location: 0, length: w.view.string.utf16.count))
    m.formatText { $0.list("☐ ") }
    precondition(w.view.string.hasPrefix("☐ Aufgabe") && w.check(0) && w.view.string.hasPrefix("☑ "))
    precondition(!w.check(3))
    m.finishInline()
    m.tool = .select
    m.selection = []
    spin()
    func boxPoint() -> CGPoint {
      let line = block().textLines[1].1
      return CGPoint(x: block().box.minX + 5, y: block().box.minY + line.midY)
    }
    let steps = m.past.count
    precondition(m.textClick(boxPoint(), open: false) && block().value.contains("\n☐ ") == false && m.past.count == steps + 1)
    m.performUndo(false)
    precondition(block().value.contains("\n☐ "))
    precondition(!m.textClick(CGPoint(x: block().box.minX + 80, y: block().box.midY), open: false))

    // Widening by the right grip wraps anew, stays editable, one undo step; the frame moves the block.
    m.page.items = []
    w = open("Säuren geben Protonen ab, Basen nehmen Protonen auf. So entstehen konjugierte Paare.")
    m.finishInline()
    m.tool = .select
    func event(_ type: NSEvent.EventType, _ p: CGPoint) -> NSEvent {
      NSEvent.mouseEvent(
        with: type, location: canvas.convert(p, to: nil), modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0.5)!
    }
    func drag(_ a: CGPoint, _ b: CGPoint) {
      canvas.mouseDown(with: event(.leftMouseDown, a))
      canvas.mouseDragged(with: event(.leftMouseDragged, b))
      canvas.mouseUp(with: event(.leftMouseUp, b))
      spin()
    }
    for turned in [false, true] {
      var t = block()
      let start = t.textOrigin
      if turned {
        t.angle = 0.4
        t.sx = 1.3
        t.sy = 1.3
        t.pin(start)
        m.page.items[0] = t
      }
      m.selection = [t.id]
      var count = m.past.count
      let lines = block().textLines.count
      let box = SelectionBox([block()], m.scale)
      let right = box.edges[1].applying(box.matrix)
      let pull = CGPoint(x: -200 * cos(block().angle ?? 0), y: -200 * sin(block().angle ?? 0))
      drag(right, CGPoint(x: right.x + pull.x, y: right.y + pull.y))
      precondition(block().textWidth! < 300 && block().textLines.count > lines, "Breite bricht neu um")
      precondition(hypot(block().textOrigin.x - start.x, block().textOrigin.y - start.y) < 0.01, "Textanfang bleibt")
      precondition(m.past.count == count + 1)
      // Grip bar above the block while writing: move it, keep cursor and writing.
      m.selection = []
      m.beginWord(block())
      spin()
      m.writing!.view.setSelectedRange(NSRange(location: 3, length: 4))
      count = m.past.count
      let frame = BlockFrame(block(), m.scale)
      let grab = CGPoint(x: frame.bar.midX, y: frame.bar.midY).applying(frame.matrix)
      let old = block().textOrigin
      drag(grab, CGPoint(x: grab.x + 30, y: grab.y + 40))
      precondition(abs(block().textOrigin.x - old.x - 30) < 0.01 && abs(block().textOrigin.y - old.y - 40) < 0.01, "Verschieben")
      precondition(m.writing?.view.selectedRange() == NSRange(location: 3, length: 4), "Markierung bleibt beim Verschieben")
      precondition(m.past.count == count + 1)
      // Right grip while writing.
      let narrow = block().textWidth!
      let handle = BlockFrame(block(), m.scale)
      let at = CGPoint(x: handle.handle.midX, y: handle.handle.midY).applying(handle.matrix)
      let push = CGPoint(x: 150 * cos(block().angle ?? 0), y: 150 * sin(block().angle ?? 0))
      drag(at, CGPoint(x: at.x + push.x, y: at.y + push.y))
      precondition(block().textWidth! > narrow && m.writing != nil, "Griff beim Schreiben")
      m.finishInline()
      spin()
    }

    // What is typed breaks and lies like what is drawn: mixed sizes, hanging list, scripts, turned.
    m.page.items = []
    w = open("Ein längerer Absatz mit ganz verschiedenen Größen, der umbrechen muss, H2O inklusive.\nListenpunkt, der auch über mehrere Zeilen geht und hängend einrückt\nSchluss", width: 260)
    w.view.setSelectedRange(NSRange(location: 4, length: 12))
    m.formatText { $0.resize(32) }
    w.view.setSelectedRange(NSRange(location: (w.view.string as NSString).range(of: "H2O").location + 1, length: 1))
    m.formatText { $0.script(-1, true) }
    w.view.setSelectedRange(NSRange(location: (w.view.string as NSString).range(of: "Listen").location, length: 0))
    m.formatText { $0.list("• ") }
    w.view.setSelectedRange(NSRange(location: 0, length: 3))
    m.formatText { $0.link("https://example.org/a"); $0.property(.backgroundColor, NSColor.yellow) }
    w.view.setSelectedRange(NSRange(location: 0, length: 0))
    spin()
    let typed = w.view.layoutManager!.lines(in: w.view.textContainer!)
    let paint = Paint(root)
    let editor = pixels(300, 600) {
      let lm = w.view.layoutManager!
      let glyphs = lm.glyphRange(for: w.view.textContainer!)
      NSAppearance(named: .aqua)!.performAsCurrentDrawingAppearance {
        lm.drawBackground(forGlyphRange: glyphs, at: .zero)
        lm.drawGlyphs(forGlyphRange: glyphs, at: .zero)
      }
    }
    m.finishInline()
    spin()
    var flat = block()
    precondition(flat.textLines.count == typed.count && typed.count > 5, "Zeilenzahl \(flat.textLines.count) \(typed.count)")
    for (a, b) in zip(typed, flat.textLines) {
      precondition(a.0 == b.0 && abs(a.1.minY - b.1.minY) < 0.01 && abs(a.1.minX - b.1.minX) < 0.01 && abs(a.1.width - b.1.width) < 0.01, "Zeile \(a) \(b)")
    }
    flat.box.origin = .zero
    let drawn = pixels(300, 600) { paint.draw(flat) }
    let different = zip(editor, drawn).filter { abs(Int($0) - Int($1)) > 40 }.count
    precondition(editor.contains { $0 < 100 } && different < 200, "Schreiben und Zeichnen weichen ab: \(different)")
    // Turned and scaled: opening, typing and finishing keeps the start of the text.
    var t = block()
    t.angle = 0.5
    t.sx = 1.4
    t.sy = 0.8
    t.pin(t.textOrigin)
    m.page.items = [t]
    let origin = t.textOrigin
    m.beginWord(t)
    spin()
    let host = m.inlineHost!
    let shown = host.convert(CGPoint.zero, to: canvas)
    let there = CGPoint(x: origin.x + m.offset.x, y: origin.y + m.offset.y)
    precondition(hypot(shown.x - there.x, shown.y - there.y) < 0.5, "Editor liegt nicht auf dem Text: \(shown) \(origin)")
    let corner = host.convert(CGPoint(x: 100, y: 0), to: canvas)
    precondition(hypot(corner.x - there.x - CGFloat(140 * cos(0.5)), corner.y - there.y - CGFloat(140 * sin(0.5))) < 0.5, "Drehung im Editor: \(corner)")
    m.writing!.view.setSelectedRange(NSRange(location: m.writing!.view.string.utf16.count, length: 0))
    type("\nnoch eine Zeile")
    m.finishInline()
    precondition(hypot(block().textOrigin.x - origin.x, block().textOrigin.y - origin.y) < 0.01, "Text springt beim Beenden")

    // Split and merge keep the formatting, one undo step each.
    m.page.items = []
    w = open("Oben fett\nUnten rot")
    w.view.setSelectedRange(NSRange(location: 0, length: 4))
    m.formatText { $0.set(.boldFontMask, true) }
    w.view.setSelectedRange(NSRange(location: 16, length: 3))
    m.formatText { $0.property(.foregroundColor, NSColor(hex: "FF0000")) }
    m.finishInline()
    spin()
    m.beginWord(block())
    spin()
    m.writing!.view.setSelectedRange(NSRange(location: 10, length: 0))
    var count = m.past.count
    m.splitText()
    precondition(m.page.items.count == 2 && block(0).value == "Oben fett" && block(1).value == "Unten rot", "Teilen")
    precondition(NSFontManager.shared.traits(of: font(block(0).styled, 0)).contains(.boldFontMask))
    precondition((block(1).styled.attribute(.foregroundColor, at: 7, effectiveRange: nil) as! NSColor).hex == "FF0000")
    precondition(block(1).textOrigin.y > block(0).textOrigin.y + 10 && m.past.count == count + 1)
    m.tool = .select
    m.selection = Set(m.page.items.map(\.id))
    count = m.past.count
    m.mergeText()
    precondition(m.page.items.count == 1 && block().value == "Oben fett\nUnten rot" && m.past.count == count + 1, "Zusammenführen")
    precondition(NSFontManager.shared.traits(of: font(block().styled, 0)).contains(.boldFontMask))
    precondition((block().styled.attribute(.foregroundColor, at: 17, effectiveRange: nil) as! NSColor).hex == "FF0000")
    m.performUndo(false)
    precondition(m.page.items.count == 2)
    m.performUndo(true)

    // A selected block without cursor is formatted as a whole.
    m.selection = [block().id]
    m.placeTextBar()
    precondition(m.textBar.session != nil && m.textBar.anchor != nil && m.textBar.session!.mixedColor)
    count = m.past.count
    m.formatText { $0.set(.italicFontMask, true) }
    precondition(m.past.count == count + 1)
    for i in [0, 8, 12] {
      precondition(NSFontManager.shared.traits(of: font(block().styled, i)).contains(.italicFontMask))
    }
    // Empty blocks vanish.
    m.page.items = []
    _ = open("x")
    type("")
    m.writing!.view.insertText("  ", replacementRange: NSRange(location: 0, length: 1))
    spin()
    m.finishInline()
    precondition(m.page.items.isEmpty, "Leerer Block bleibt")
    // With the text tool the next click starts the next block.
    m.tool = .text
    canvas.mouseDown(with: event(.leftMouseDown, CGPoint(x: 100, y: 100)))
    spin()
    type("eins")
    canvas.mouseDown(with: event(.leftMouseDown, CGPoint(x: 100, y: 400)))
    spin()
    precondition(m.writing != nil && m.page.items.count == 1 && m.tool == .text)
    m.finishInline()
    precondition(m.selection.isEmpty)

    // Foreign text: no giant fonts, colours, background or pictures; emphasis and safe links stay.
    let base: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 18), .foregroundColor: NSColor(hex: "203040")]
    let web = NSMutableAttributedString(string: "Riesig \u{FFFC}böse gut", attributes: [
      .font: NSFont.boldSystemFont(ofSize: 90), .backgroundColor: NSColor.yellow, .foregroundColor: NSColor.gray,
    ])
    web.addAttribute(.link, value: URL(string: "file:///etc/passwd")!, range: NSRange(location: 8, length: 4))
    web.addAttribute(.link, value: URL(string: "https://example.org")!, range: NSRange(location: 13, length: 3))
    let clean = TextRules.clean(web, into: base)
    precondition(clean.string == "Riesig böse gut" && font(clean, 0).pointSize == 18)
    precondition(NSFontManager.shared.traits(of: font(clean, 0)).contains(.boldFontMask))
    precondition(clean.attribute(.backgroundColor, at: 0, effectiveRange: nil) == nil)
    precondition((clean.attribute(.foregroundColor, at: 0, effectiveRange: nil) as! NSColor).hex == "203040")
    precondition(clean.attribute(.link, at: 8, effectiveRange: nil) == nil && clean.attribute(.link, at: 13, effectiveRange: nil) != nil)
    let rtf = try web.data(from: NSRange(location: 0, length: web.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    m.page.items = []
    w = open("")
    let board = NSPasteboard(name: .init("NotizwerkTest"))
    board.clearContents()
    board.setData(rtf, forType: .rtf)
    board.setString("nur Text", forType: .string)
    precondition((w.view as! BlockTextView).read(board))
    precondition(font(text(), 0).pointSize == 18 && text().attribute(.backgroundColor, at: 0, effectiveRange: nil) == nil)
    precondition((w.view as! BlockTextView).read(board, plain: true) && w.view.string.hasSuffix("nur Text"))
    board.setString("1", forType: BlockTextView.ownType)
    board.releaseGlobally()
    precondition(TextRules.link("javascript:alert(1)") == nil && TextRules.link("file:///x") == nil && TextRules.link("zwei Worte") == nil)
    precondition(TextRules.link("example.org")?.absoluteString == "https://example.org" && TextRules.link("a@b.de")?.scheme == "mailto")
    precondition(TextRules.link(NodeLink.string(UUID())) != nil)
    m.finishInline()

    // The bar never covers the marked text and stays inside.
    let area = CGRect(x: 0, y: 40, width: 600, height: 500), size = CGSize(width: 480, height: 40)
    for anchor in [CGRect(x: 0, y: 45, width: 90, height: 20), CGRect(x: 560, y: 515, width: 40, height: 20), CGRect(x: 250, y: 280, width: 90, height: 60)] {
      for below in [false, true] {
        let r = CGRect(origin: TextBarState.place(anchor, size, in: area, below: below), size: size)
        precondition(!r.intersects(anchor) && area.contains(r), "Leiste \(anchor) \(r)")
      }
    }
    window.orderOut(nil)
    print("Textblöcke: Formate, Listen, Kästchen, Umbruch, Verschieben, Teilen, Zusammenführen, Einfügen OK")
  }
}
