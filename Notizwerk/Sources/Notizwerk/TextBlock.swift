import SwiftUI

// Text blocks: formatting rules, geometry, frame and grips. The floating bar is in TextBar.swift.

enum TextRules {
  static let sizes: [Double] = [8, 9, 10, 11, 12, 14, 16, 18, 20, 22, 24, 26, 28, 32, 36, 40, 48, 54, 64, 72, 96]
  static func step(_ size: Double, _ up: Bool) -> Double {
    (up ? sizes.first { $0 > size } : sizes.last { $0 < size }) ?? (up ? min(200, size + 8) : max(6, size - 1))
  }
  static let styles = ["Titel", "Überschrift 1", "Überschrift 2", "Überschrift 3", "Standard", "Code", "Zitat"]
  static let quoteColor = "5A6570"
  // NSFontManager leaves the bold italic system font at its old size.
  static func sized(_ f: NSFont, _ size: Double) -> NSFont {
    let next: NSFont? = NSFont(descriptor: f.fontDescriptor, size: size)
    return next ?? f
  }
  static func allowed(_ url: URL) -> Bool {
    ["http", "https", "mailto", String(NodeLink.prefix.dropLast(3))].contains(url.scheme?.lowercased() ?? "")
  }
  // What the user typed as an address. Nil for anything that must not become a link.
  static func link(_ input: String) -> URL? {
    var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty || s.contains(" ") { return nil }
    if !s.contains(":") { s = (s.contains("@") ? "mailto:" : "https://") + s }
    guard let u = URL(string: s), allowed(u) else { return nil }
    if ["http", "https"].contains(u.scheme?.lowercased()), u.host == nil { return nil }
    return u
  }
  static func url(_ value: Any?) -> URL? {
    (value as? URL) ?? (value as? String).flatMap { URL(string: $0) }
  }
  // Foreign text keeps emphasis, lists, alignment and safe links. Size, font and colours follow the cursor.
  static func clean(_ source: NSAttributedString, into base: [NSAttributedString.Key: Any]) -> NSAttributedString {
    let out = NSMutableAttributedString()
    let font = base[.font] as? NSFont ?? .systemFont(ofSize: 18)
    source.enumerateAttributes(in: NSRange(location: 0, length: source.length)) { a, r, _ in
      let text = source.attributedSubstring(from: r).string.replacingOccurrences(of: "\u{FFFC}", with: "")
      var b = base
      b[.link] = nil
      if let f = a[.font] as? NSFont {
        let traits = NSFontManager.shared.traits(of: f).intersection([.boldFontMask, .italicFontMask])
        b[.font] = traits.isEmpty ? font : NSFontManager.shared.convert(font, toHaveTrait: traits)
      }
      for key in [NSAttributedString.Key.underlineStyle, .strikethroughStyle, .superscript] {
        if let v = a[key] as? NSNumber, v.intValue != 0 { b[key] = v }
      }
      if let u = url(a[.link]), allowed(u) { b[.link] = u }
      if let p = a[.paragraphStyle] as? NSParagraphStyle {
        let style = (base[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
        style.alignment = p.alignment
        b[.paragraphStyle] = style
      }
      out.append(NSAttributedString(string: text, attributes: b))
    }
    return out
  }
}

enum ListStyle {
  // Wrapped lines of a list item start below its text, not below the marker.
  static func hang(_ text: NSMutableAttributedString) {
    let body = text.string as NSString
    var at = 0
    while at < body.length {
      let para = body.paragraphRange(for: NSRange(location: at, length: 0))
      let part = body.substring(with: para) as NSString
      let marker = part.range(of: Lists.pattern, options: .regularExpression)
      let attrs = text.attributes(at: para.location, effectiveRange: nil)
      let style = (attrs[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
      var width = 0.0
      if marker.location != NSNotFound {
        let words = part.substring(with: marker).drop { $0 == " " || $0 == "\t" }
        width = ceil((String(words) as NSString).size(withAttributes: [.font: attrs[.font] ?? NSFont.systemFont(ofSize: 18)]).width)
      }
      style.headIndent = style.firstLineHeadIndent + width
      text.addAttribute(.paragraphStyle, value: style, range: para)
      at = NSMaxRange(para)
    }
  }
}

extension Item {
  var isTextBlock: Bool { kind == .text && formula != true }
  // Size of a block for its text and width.
  static func textSize(_ text: NSAttributedString, _ width: Double) -> CGSize {
    let bounds = text.boundingRect(
      with: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin, .usesFontLeading])
    let aligned = text.length > 0
      && ((text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.alignment ?? .left) != .left
    return CGSize(
      width: aligned || text.string.contains("\n") ? width : min(width, ceil(bounds.width) + 6),
      height: ceil(bounds.height) + 6)
  }
  // Where the text starts on the sheet.
  var textOrigin: CGPoint { box.origin.applying(transform) }
  // The box turns and scales around its middle. Keeps the start of the text where it was.
  mutating func pin(_ p: CGPoint) {
    let half = CGPoint(x: box.width / 2 * (sx ?? 1), y: box.height / 2 * (sy ?? 1))
      .applying(CGAffineTransform(rotationAngle: angle ?? 0))
    box.origin = CGPoint(x: p.x + half.x - box.width / 2, y: p.y + half.y - box.height / 2)
  }
  mutating func reflow(_ width: Double) {
    let origin = textOrigin
    textWidth = width
    box.size = Item.textSize(styled, width)
    pin(origin)
  }
  var wrapWidth: Double { textWidth ?? max(60, box.width) }
  // Sheet rectangle of the text area before turning.
  var textFrame: CGRect {
    let w = wrapWidth * abs(sx ?? 1)
    let h = box.height * abs(sy ?? 1)
    let half = CGPoint(x: wrapWidth / 2 * (sx ?? 1), y: box.height / 2 * (sy ?? 1))
      .applying(CGAffineTransform(rotationAngle: angle ?? 0))
    let o = textOrigin
    return CGRect(x: o.x + half.x - w / 2, y: o.y + half.y - h / 2, width: w, height: h)
  }
  private var textLayout: (NSTextStorage, NSLayoutManager, NSTextContainer) {
    let storage = NSTextStorage(attributedString: styled)
    let layout = NSLayoutManager()
    let container = NSTextContainer(
      size: CGSize(width: textWidth ?? 100_000, height: CGFloat.greatestFiniteMagnitude))
    container.lineFragmentPadding = 0
    layout.addTextContainer(container)
    storage.addLayoutManager(layout)
    layout.ensureLayout(for: container)
    return (storage, layout, container)
  }
  // Character below a sheet point.
  func character(at p: CGPoint) -> Int? {
    let local = p.applying(transform.inverted())
    let q = CGPoint(x: local.x - box.minX, y: local.y - box.minY)
    let (storage, layout, container) = textLayout
    return withExtendedLifetime(storage) { layout.character(at: q, in: container) }
  }
  // Line starts and their position, to compare what is typed with what is drawn.
  var textLines: [(Int, CGRect)] {
    let (storage, layout, container) = textLayout
    return withExtendedLifetime(storage) { layout.lines(in: container) }
  }
}
extension NSLayoutManager {
  func lines(in container: NSTextContainer) -> [(Int, CGRect)] {
    var out = [(Int, CGRect)]()
    enumerateLineFragments(forGlyphRange: glyphRange(for: container)) { _, used, _, glyphs, _ in
      out.append((self.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil).location, used))
    }
    return out
  }
  func character(at q: CGPoint, in container: NSTextContainer) -> Int? {
    guard numberOfGlyphs > 0 else { return nil }
    let glyph = glyphIndex(for: q, in: container)
    let r = boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
    return r.insetBy(dx: -3, dy: -1).contains(q) ? characterIndexForGlyph(at: glyph) : nil
  }
}

// MARK: - While typing

extension WordSession {
  var selectedText: NSRange { view.selectedRange() }
  // Attributes of every part of the marking, or what gets typed next.
  var runs: [[NSAttributedString.Key: Any]] {
    let r = view.selectedRange()
    let text = view.attributedString()
    guard r.length > 0, NSMaxRange(r) <= text.length else { return [view.typingAttributes] }
    var out = [[NSAttributedString.Key: Any]]()
    text.enumerateAttributes(in: r) { a, _, _ in out.append(a) }
    return out
  }
  var paragraphs: NSRange { (view.string as NSString).paragraphRange(for: view.selectedRange()) }
  // Changes whole paragraphs as one undo step and keeps the marking.
  func rewrite(_ action: (NSMutableAttributedString) -> Void) {
    let r = paragraphs
    let sel = view.selectedRange()
    let text = NSMutableAttributedString(attributedString: view.attributedString().attributedSubstring(from: r))
    action(text)
    if r.length > 0 { replace(r, text, selection: sel) }
  }
  func set(_ mask: NSFontTraitMask, _ on: Bool) {
    font { f in
      on ? NSFontManager.shared.convert(f, toHaveTrait: mask) : NSFontManager.shared.convert(f, toNotHaveTrait: mask)
    }
  }
  func script(_ n: Int, _ on: Bool) {
    format { attrs in
      var a = attrs
      a[.superscript] = on ? n : nil
      return a
    }
  }
  func larger(_ up: Bool) {
    font { TextRules.sized($0, TextRules.step($0.pointSize, up)) }
  }
  private var blockColor: NSColor { NSColor(hex: item.ink.color) }
  func clearFormat() {
    let base = NSFont.systemFont(ofSize: 17)
    format { a in
      var out: [NSAttributedString.Key: Any] = [.font: base, .foregroundColor: self.blockColor]
      out[.paragraphStyle] = a[.paragraphStyle]
      return out
    }
  }
  func style(_ name: String) {
    let sizes: [String: Double] = ["Titel": 36, "Überschrift 1": 28, "Überschrift 2": 22, "Überschrift 3": 18, "Code": 15]
    let size = sizes[name] ?? 17
    var font = name == "Code"
      ? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
      : NSFont.systemFont(ofSize: size, weight: name == "Standard" || name == "Zitat" ? .regular : .bold)
    if name == "Zitat" { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
    let color = blockColor
    func change(_ a: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any] {
      var out = a
      out[.font] = font
      let p = (a[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
      let quoted = (a[.foregroundColor] as? NSColor)?.hex == TextRules.quoteColor
      if name == "Zitat" {
        p.firstLineHeadIndent = 24
        p.headIndent = 24
        out[.foregroundColor] = NSColor(hex: TextRules.quoteColor)
      } else if quoted {
        p.firstLineHeadIndent = 0
        p.headIndent = 0
        out[.foregroundColor] = color
      }
      out[.paragraphStyle] = p
      return out
    }
    let typing = change(view.typingAttributes)
    let caret = view.selectedRange().length == 0
    rewrite { text in
      text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { a, r, _ in
        text.setAttributes(change(a), range: r)
      }
    }
    if caret { view.typingAttributes = typing }
    sync()
  }
  // The link around the cursor or in the marking.
  var linkRange: NSRange? {
    let r = view.selectedRange()
    let text = view.attributedString()
    guard text.length > 0 else { return nil }
    let at = min(r.location, text.length - 1)
    var found = NSRange()
    guard text.attribute(.link, at: at, longestEffectiveRange: &found, in: NSRange(location: 0, length: text.length)) != nil
    else { return nil }
    return found
  }
  var linked: URL? {
    linkRange.flatMap { TextRules.url(view.attributedString().attribute(.link, at: $0.location, effectiveRange: nil)) }
  }
  // False if the address is not allowed.
  @discardableResult func link(_ input: String) -> Bool {
    if input.trimmingCharacters(in: .whitespaces).isEmpty {
      if let r = linkRange {
        if view.selectedRange().length == 0 { view.setSelectedRange(r) }
        format { a in
          var out = a
          out[.link] = nil
          out[.underlineStyle] = nil
          out[.foregroundColor] = self.blockColor
          return out
        }
      }
      return true
    }
    guard let url = TextRules.link(input) else { return false }
    let add = { (a: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any] in
      var out = a
      out[.link] = url
      out[.underlineStyle] = 1
      out[.foregroundColor] = NSColor(hex: "0B5FCC")
      return out
    }
    if view.selectedRange().length == 0, let r = linkRange { view.setSelectedRange(r) }
    if view.selectedRange().length == 0 {
      let at = view.selectedRange()
      let typing = view.typingAttributes
      let text = NSAttributedString(string: url.absoluteString, attributes: add(typing))
      replace(at, text, selection: NSRange(location: at.location + text.length, length: 0))
      view.typingAttributes = typing
    } else {
      format(add)
    }
    return true
  }
  func insert(_ text: NSAttributedString) {
    let r = view.selectedRange()
    replace(r, text, selection: NSRange(location: r.location + text.length, length: 0))
  }
  // Rich text stays rich only if it comes from Notizwerk itself.
  func paste(rtf: Data?, plain: String?, own: Bool, asPlain: Bool = false) {
    var typing = view.typingAttributes
    typing[.link] = nil
    if !asPlain, let rtf, let rich = NSAttributedString(rtf: Item.portable(rtf), documentAttributes: nil) {
      if own {
        let text = NSMutableAttributedString(attributedString: rich)
        text.enumerateAttribute(.link, in: NSRange(location: 0, length: text.length)) { v, r, _ in
          if v != nil, TextRules.url(v).map(TextRules.allowed) != true { text.removeAttribute(.link, range: r) }
        }
        insert(text)
      } else {
        insert(TextRules.clean(rich, into: typing))
      }
    } else if let plain {
      insert(NSAttributedString(string: plain, attributes: typing))
    }
  }
  // "- " and "1. " at the start of a line become a list. A step of its own, so one undo keeps the characters.
  func autoList() {
    let sel = view.selectedRange()
    let body = view.string as NSString
    guard sel.length == 0, sel.location <= body.length else { return }
    let para = body.paragraphRange(for: sel)
    let head = body.substring(with: NSRange(location: para.location, length: sel.location - para.location))
    guard head.range(of: #"^[\t ]*(-|1\.) $"#, options: .regularExpression) != nil else { return }
    let dash = head.hasSuffix("- ")
    view.breakUndoCoalescing()
    rewrite { text in
      if dash { text.replaceCharacters(in: NSRange(location: head.utf16.count - 2, length: 1), with: "•") }
      ListStyle.hang(text)
    }
    view.breakUndoCoalescing()
  }
  // Toggles the box at the character, false if there is none.
  @discardableResult func check(_ index: Int) -> Bool {
    let body = view.string as NSString
    guard index >= 0, index < body.length else { return false }
    let c = body.substring(with: NSRange(location: index, length: 1))
    guard c == "☐" || c == "☑",
      body.substring(with: NSRange(location: body.paragraphRange(for: NSRange(location: index, length: 0)).location,
        length: index - body.paragraphRange(for: NSRange(location: index, length: 0)).location))
        .allSatisfy({ $0 == " " || $0 == "\t" })
    else { return false }
    let sel = view.selectedRange()
    let r = NSRange(location: index, length: 1)
    replace(r, NSAttributedString(string: c == "☐" ? "☑" : "☐", attributes: view.attributedString().attributes(at: index, effectiveRange: nil)), selection: sel)
    return true
  }
  // Marking is done. A waiting format painter applies now, the bar appears.
  func settled() {
    if let painter = board?.textBar.painter, view.selectedRange().length > 0 {
      board?.textBar.painter = nil
      paint(painter)
    }
    board?.updateTextBar()
  }
  static let painted: [NSAttributedString.Key] = [.font, .foregroundColor, .backgroundColor, .underlineStyle, .strikethroughStyle, .superscript]
  func paint(_ source: [NSAttributedString.Key: Any]) {
    format { a in
      var out = a
      for key in Self.painted { out[key] = source[key] }
      return out
    }
  }
  var painter: [NSAttributedString.Key: Any] {
    let r = view.selectedRange()
    let text = view.attributedString()
    return r.length > 0 && r.location < text.length ? text.attributes(at: r.location, effectiveRange: nil) : view.typingAttributes
  }
}

#if os(macOS)
  // The editor of a block: marking, pasting, check boxes and links.
  final class BlockTextView: NSTextView {
    static let ownType = NSPasteboard.PasteboardType("de.tafelwerk.text")
    weak var session: WordSession?
    private(set) var marking = false
    override func mouseDown(with event: NSEvent) {
      if let lm = layoutManager, let box = textContainer,
        let i = lm.character(at: convert(event.locationInWindow, from: nil), in: box), session?.check(i) == true
      {
        return
      }
      marking = true
      session?.board?.updateTextBar()
      super.mouseDown(with: event)  // Returns when the button is released.
      marking = false
      session?.settled()
    }
    override func clicked(onLink link: Any, at charIndex: Int) {
      if NSApp.currentEvent?.modifierFlags.contains(.command) == true, let u = TextRules.url(link) {
        session?.board?.openLink(u)
      } else {
        setSelectedRange(NSRange(location: charIndex, length: 0))
      }
    }
    override var writablePasteboardTypes: [NSPasteboard.PasteboardType] { super.writablePasteboardTypes + [Self.ownType] }
    override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
      type == Self.ownType ? pboard.setString("1", forType: type) : super.writeSelection(to: pboard, type: type)
    }
    // Paste and drop both end here. HTML is never parsed: it would load remote pictures.
    func read(_ pboard: NSPasteboard, plain: Bool = false) -> Bool {
      var rtf = pboard.data(forType: .rtf)
      if rtf == nil, let d = pboard.data(forType: .rtfd), let a = NSAttributedString(rtfd: d, documentAttributes: nil) {
        rtf = try? a.data(from: NSRange(location: 0, length: a.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
      }
      let text = pboard.string(forType: .string)
      guard let session, rtf != nil || text != nil else { return false }
      session.paste(rtf: rtf, plain: text, own: pboard.types?.contains(Self.ownType) == true, asPlain: plain)
      return true
    }
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.rtf, .rtfd, .string, Self.ownType] }
    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool { read(pboard) }
    override func paste(_ sender: Any?) { _ = read(.general) }
    override func pasteAsPlainText(_ sender: Any?) { _ = read(.general, plain: true) }
    override func pasteAsRichText(_ sender: Any?) { _ = read(.general) }
  }
#endif

// MARK: - Board

// State of the floating bar. Separate, so that marking does not rebuild the whole interface.
final class TextBarState: ObservableObject {
  @Published var session: WordSession?
  @Published var anchor: CGRect?  // Marked text or blocks in canvas coordinates.
  @Published var painter: [NSAttributedString.Key: Any]?
  var pending = false
  // Above or below the anchor, never on top of it, inside the visible area.
  static func place(_ anchor: CGRect, _ bar: CGSize, in area: CGRect, below: Bool, gap: CGFloat = 8) -> CGPoint {
    let x = min(max(area.minX + 4, anchor.midX - bar.width / 2), max(area.minX + 4, area.maxX - bar.width - 4))
    // Leaves room for the frame's grip bar above and for the system menu of the iPad.
    let over = anchor.minY - bar.height - (below ? 60 : gap + 14)
    let under = anchor.maxY + gap
    let fits = [over >= area.minY + 4, under + bar.height <= area.maxY - 4]
    var y = below ? (fits[1] ? under : over) : (fits[0] ? over : under)
    if !fits[0] && !fits[1] { y = anchor.midY > area.midY ? area.minY + 4 : area.maxY - bar.height - 4 }
    return CGPoint(x: x, y: min(max(area.minY + 4, y), max(area.minY + 4, area.maxY - bar.height - 4)))
  }
}

// Frame of a block: bar on top moves it, grip on the right sets the width.
struct BlockFrame {
  var item: Item, rect: CGRect, zoom: CGFloat
  init(_ t: Item, _ zoom: CGFloat) {
    item = t
    rect = t.textFrame
    self.zoom = zoom
  }
  #if os(macOS)
    static let touch: CGFloat = 12
  #else
    static let touch: CGFloat = 30
  #endif
  var matrix: CGAffineTransform {
    CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: item.angle ?? 0).translatedBy(x: -rect.midX, y: -rect.midY)
  }
  var bar: CGRect {
    CGRect(x: rect.minX - 3 / zoom, y: rect.minY - (Self.touch + 3) / zoom, width: rect.width + 6 / zoom, height: Self.touch / zoom)
  }
  var handle: CGRect {
    CGRect(x: rect.maxX + 3 / zoom, y: rect.midY - 14 / zoom, width: Self.touch / zoom, height: 28 / zoom)
  }
  func grip(_ p: CGPoint) -> Grip? {
    let q = p.applying(matrix.inverted())
    if handle.contains(q) { return .edge(1) }
    if bar.contains(q) { return .move }
    return nil
  }
  func draw(_ c: CGContext) {
    c.saveGState()
    defer { c.restoreGState() }
    c.concatenate(matrix)
    let color = NSColor(hex: "007D74")
    c.setStrokeColor(color.withAlphaComponent(0.55).cgColor)
    c.setLineWidth(1 / zoom)
    c.stroke(rect.insetBy(dx: -3 / zoom, dy: -3 / zoom))
    c.setFillColor(color.withAlphaComponent(0.22).cgColor)
    c.fill(bar)
    c.setFillColor(color.cgColor)
    for i in -2...2 {
      c.fillEllipse(in: CGRect(x: bar.midX + CGFloat(i) * 6 / zoom, y: bar.midY - 1.5 / zoom, width: 3 / zoom, height: 3 / zoom))
    }
    c.fill(CGRect(x: rect.maxX + 4 / zoom, y: rect.midY - 12 / zoom, width: 6 / zoom, height: 24 / zoom))
  }
}

extension Canvas {
  // The block being written and the one below the pointer.
  var frames: [BlockFrame] {
    var list = [BlockFrame]()
    let editing = m.writing.flatMap { w in m.page.items.first { $0.id == w.item.id } }
    if let t = editing, moving.isEmpty || !m.selection.contains(t.id) { list.append(BlockFrame(t, m.scale)) }
    if let id = hovered, id != editing?.id, moving.isEmpty, !m.selection.contains(id),
      [Tool.select, .text].contains(m.tool), !m.readOnly,
      let t = m.page.items.first(where: { $0.id == id }), t.isTextBlock, !t.locked, m.page.visible(t)
    {
      list.append(BlockFrame(t, m.scale))
    }
    return list
  }
  func hover(_ p: CGPoint?) {
    let next = p.flatMap { p in
      // The pointer may rest on the frame outside of the text.
      frames.first { $0.grip(p) != nil }?.item.id ?? hit(p).flatMap { $0.isTextBlock ? $0.id : nil }
    }
    if next != hovered {
      hovered = next
      needsDisplay = true
    }
  }
  // A press on a frame moves or widens the block with the machinery of the selection.
  func pressFrame(_ p: CGPoint) -> Bool {
    guard !m.readOnly, let (frame, action) = frames.lazy.compactMap({ f in f.grip(p).map { (f, $0) } }).first
    else { return false }
    let id = frame.item.id
    let caret = m.writing?.item.id == id ? m.writing?.view.selectedRange() : nil
    m.finishInline()
    window?.makeFirstResponder(self)
    guard let t = m.page.items.first(where: { $0.id == id }) else { return true }
    m.selection = [id]
    moving = [t]
    hull = SelectionBox([t], m.scale)
    grip = action
    start = p
    reopen = caret.map { (id, $0) }
    needsDisplay = true
    return true
  }
}

extension Board {
  var textBlocks: [Item] { selected.filter(\.isTextBlock) }
  // All selected objects are text blocks.
  var onlyTextSelected: Bool { !selection.isEmpty && selected.count == selection.count && textBlocks.count == selection.count }
  func reopen(_ id: UUID, _ caret: NSRange) {
    guard let t = page.items.first(where: { $0.id == id }) else { return }
    selection = []
    beginWord(t)
    if let w = writing, NSMaxRange(caret) <= w.view.string.utf16.count { w.view.setSelectedRange(caret) }
  }
  // Applies to the marking, or to the whole of every selected block.
  func formatText(_ action: (WordSession) -> Void) {
    if let w = writing {
      action(w)
      w.focus()
      return
    }
    let targets = textBlocks
    var done = [UUID: Item]()
    for t in targets {
      let s = WordSession(t)
      s.view.setSelectedRange(NSRange(location: 0, length: s.view.string.utf16.count))
      action(s)
      if let result = try? s.result(), result.rich != t.rich || result.value != t.value { done[t.id] = result }
    }
    if done.isEmpty { return }
    edit { s in for i in s.items.indices { if let t = done[s.items[i].id] { s.items[i] = t } } }
  }
  // Appends the lower blocks to the topmost one.
  func mergeText() {
    finishInline()
    let list = textBlocks.sorted { ($0.bounds.minY, $0.bounds.minX) < ($1.bounds.minY, $1.bounds.minX) }
    guard list.count > 1 else { return }
    let text = NSMutableAttributedString()
    for t in list {
      if text.length > 0 {
        text.append(NSAttributedString(string: "\n", attributes: text.attributes(at: text.length - 1, effectiveRange: nil)))
      }
      text.append(t.styled)
    }
    var first = list[0]
    let origin = first.textOrigin
    do { try first.setStyled(text) } catch {
      self.error = error.localizedDescription
      return
    }
    first.textWidth = list.map(\.wrapWidth).max()
    first.box.size = Item.textSize(text, first.wrapWidth)
    first.pin(origin)
    let gone = Set(list.dropFirst().map(\.id))
    edit { s in
      s.items.removeAll { gone.contains($0.id) }
      if let i = s.items.firstIndex(where: { $0.id == first.id }) { s.items[i] = first }
    }
    selection = [first.id]
  }
  // What follows the cursor becomes its own block below.
  func splitText() {
    guard let w = writing else { return }
    let all = w.view.attributedString()
    let at = w.view.selectedRange().location
    let body = all.string as NSString
    var head = NSRange(location: 0, length: at)
    var tail = NSRange(location: at, length: max(0, body.length - at))
    if head.length > 0, body.character(at: head.length - 1) == 10 { head.length -= 1 }
    if tail.length > 0, body.character(at: tail.location) == 10 {
      tail.location += 1
      tail.length -= 1
    }
    guard head.length > 0, tail.length > 0 else { return }
    let id = w.item.id
    finishInline()
    guard let old = page.items.first(where: { $0.id == id }) else { return }
    var first = old
    var second = old
    second.id = UUID()
    let origin = old.textOrigin
    do {
      try first.setStyled(all.attributedSubstring(from: head))
      try second.setStyled(all.attributedSubstring(from: tail))
    } catch {
      self.error = error.localizedDescription
      return
    }
    first.box.size = Item.textSize(first.styled, first.wrapWidth)
    first.pin(origin)
    second.textWidth = first.textWidth
    second.box.size = Item.textSize(second.styled, second.wrapWidth)
    let down = CGPoint(x: 0, y: (first.box.height + 8) * (old.sy ?? 1)).applying(CGAffineTransform(rotationAngle: old.angle ?? 0))
    second.pin(CGPoint(x: origin.x + down.x, y: origin.y + down.y))
    edit { s in
      guard let i = s.items.firstIndex(where: { $0.id == id }) else { return }
      s.items[i] = first
      s.items.insert(second, at: i + 1)
    }
    selection = [id, second.id]
  }
  func openLink(_ url: URL) {
    guard TextRules.allowed(url) else { return }
    if let id = NodeLink.target(url.absoluteString) {
      finishInline()
      follow(id)
    } else {
      NSWorkspace.shared.open(url)
    }
  }
  // A click on a check box or a link of a finished block. False leaves the click to the tool.
  func textClick(_ p: CGPoint, open: Bool) -> Bool {
    guard let t = canvas?.hit(p), t.isTextBlock, let i = t.character(at: p) else { return false }
    let text = t.styled
    if open || readOnly, let u = TextRules.url(text.attribute(.link, at: i, effectiveRange: nil)) {
      openLink(u)
      return true
    }
    guard ["☐", "☑"].contains((text.string as NSString).substring(with: NSRange(location: i, length: 1))) else { return false }
    let s = WordSession(t)
    guard s.check(i), let next = try? s.result() else { return false }
    edit { page in if let k = page.items.firstIndex(where: { $0.id == t.id }) { page.items[k] = next } }
    return true
  }

  // MARK: Floating bar

  // Later, because selection changes arrive while SwiftUI updates its views.
  func updateTextBar() {
    guard !textBar.pending else { return }
    textBar.pending = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.textBar.pending = false
      self.placeTextBar()
    }
  }
  func placeTextBar() {
    var session: WordSession?
    var anchor: CGRect?
    if let w = writing {
      session = w
      #if os(macOS)
        let marking = (w.view as? BlockTextView)?.marking == true
      #else
        let marking = false
      #endif
      let r = w.view.selectedRange()
      if !marking, r.length > 0, let canvas, let lm = w.view.layoutManager, let box = w.view.textContainer {
        let glyphs = lm.glyphRange(forCharacterRange: r, actualCharacterRange: nil)
        anchor = w.view.convert(lm.boundingRect(forGlyphRange: glyphs, in: box), to: canvas)
      }
    } else if tool == .select, !readOnly, !privacy, onlyTextSelected, canvas?.moving.isEmpty != false {
      let targets = textBlocks
      if textBar.session != nil, textBarItems == targets {
        session = textBar.session
      } else {
        textBarItems = targets
        let all = NSMutableAttributedString()
        targets.forEach { all.append($0.styled) }
        let s = WordSession(targets[0])
        s.view.textStorage?.setAttributedString(all)
        s.view.setSelectedRange(NSRange(location: 0, length: all.length))
        s.sync()
        session = s
      }
      let union = targets.reduce(CGRect.null) { $0.union($1.bounds) }
      anchor = CGRect(
        x: union.minX * scale + offset.x, y: union.minY * scale + offset.y, width: union.width * scale,
        height: union.height * scale)
    }
    if textBar.session !== session { textBar.session = session }
    if textBar.anchor != anchor { textBar.anchor = anchor }
  }
}
