import SwiftUI

let typefaces =
  ["System"] + NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }.sorted()
final class WordSession: NSObject, ObservableObject, NSTextViewDelegate {
  let view = NSTextView()
  var changed: (() -> Void)?
  var finish: (() -> Void)?
  var read: (() -> Void)?
  let item: Item
  @Published var name = "System"
  @Published var size = 18.0
  @Published var color = "202B3C"
  @Published var flags = NSFontTraitMask()
  @Published var under = false
  @Published var strike = false
  @Published var width = 420.0
  @Published var count = 0
  @Published var searching = false
  @Published var term = ""
  @Published var replacement = ""
  @Published var notFound = false
  init(_ t: Item) {
    item = t
    super.init()
    width = t.textWidth ?? max(180, min(680, t.box.width > 0 ? max(420, t.box.width) : 420))
    view.isRichText = true
    view.importsGraphics = false
    view.allowsUndo = true
    view.usesFindBar = true
    view.isIncrementalSearchingEnabled = true
    view.isContinuousSpellCheckingEnabled = true
    view.isAutomaticQuoteSubstitutionEnabled = false
    view.appearance = NSAppearance(named: .aqua)
    view.backgroundColor = .white
    view.textStorage?.setAttributedString(t.styled)
    view.textContainerInset = NSSize(width: 0, height: 0)
    view.isVerticallyResizable = true
    view.isHorizontallyResizable = false
    view.autoresizingMask = []
    view.maxSize = NSSize(
      width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    view.textContainer?.lineFragmentPadding = 0
    view.textContainer?.widthTracksTextView = true
    view.delegate = self
    view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0))
    if t.value.isEmpty || t.box.width == 0 { view.typingAttributes = t.attributes }
    sync()
  }
  func sync() {
    let r = view.selectedRange()
    guard let storage = view.textStorage else { return }
    let attrs =
      r.length > 0 && r.location < storage.length
      ? storage.attributes(at: r.location, effectiveRange: nil) : view.typingAttributes
    let font = attrs[.font] as? NSFont ?? .systemFont(ofSize: 18)
    // Runs for every key. Setting equal values would rebuild the toolbar each time.
    func set<T: Equatable>(_ key: ReferenceWritableKeyPath<WordSession, T>, _ value: T) {
      if self[keyPath: key] != value { self[keyPath: key] = value }
    }
    let family: String? = font.familyName
    set(\.name, font.fontName.hasPrefix(".") ? "System" : family ?? "System")
    set(\.size, font.pointSize)
    set(\.flags, NSFontManager.shared.traits(of: font))
    set(\.color, (attrs[.foregroundColor] as? NSColor)?.hex ?? "202B3C")
    set(\.under, (attrs[.underlineStyle] as? Int ?? 0) != 0)
    set(\.strike, (attrs[.strikethroughStyle] as? Int ?? 0) != 0)
    set(\.count, view.string.split(whereSeparator: { $0.isWhitespace }).count)
  }
  func textDidChange(_ notification: Notification) {
    sync()
    changed?()
  }
  func textViewDidChangeSelection(_ notification: Notification) { sync() }
  func focus() { view.window?.makeFirstResponder(view) }
  func replace(_ r: NSRange, _ value: NSAttributedString, selection: NSRange) {
    view.insertText(value, replacementRange: r)
    if NSMaxRange(selection) <= view.string.utf16.count { view.setSelectedRange(selection) }
    focus()
    sync()
  }
  func format(_ fn: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]) {
    let r = view.selectedRange()
    if r.length == 0 {
      view.typingAttributes = fn(view.typingAttributes)
      focus()
      sync()
      return
    }
    let a = view.attributedString().attributedSubstring(from: r)
    let b = NSMutableAttributedString(attributedString: a)
    a.enumerateAttributes(in: NSRange(location: 0, length: a.length)) { attrs, run, _ in
      b.setAttributes(fn(attrs), range: run)
    }
    replace(r, b, selection: r)
  }
  func property(_ key: NSAttributedString.Key, _ value: Any?) {
    format { attrs in
      var a = attrs
      a[key] = value
      return a
    }
  }
  func font(_ change: (NSFont) -> NSFont) {
    format { attrs in
      var a = attrs
      a[.font] = change(a[.font] as? NSFont ?? .systemFont(ofSize: self.size))
      return a
    }
  }
  func trait(_ mask: NSFontTraitMask) {
    let on = flags.contains(mask)
    font { f in
      on
        ? NSFontManager.shared.convert(f, toNotHaveTrait: mask)
        : NSFontManager.shared.convert(f, toHaveTrait: mask)
    }
  }
  func family(_ s: String) {
    font { f in
      if s != "System" { return NSFontManager.shared.convert(f, toFamily: s) }
      return NSFontManager.shared.convert(
        NSFont.systemFont(ofSize: f.pointSize), toHaveTrait: NSFontManager.shared.traits(of: f))
    }
  }
  func resize(_ n: Double) {
    font { NSFontManager.shared.convert($0, toSize: min(200, max(6, n))) }
  }
  func paragraph(_ action: (NSMutableParagraphStyle) -> Void) {
    let sel = view.selectedRange()
    let r = (view.string as NSString).paragraphRange(for: sel)
    view.setSelectedRange(r)
    format { attrs in
      var a = attrs
      let style =
        (attrs[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle
        ?? NSMutableParagraphStyle()
      action(style)
      a[.paragraphStyle] = style
      return a
    }
    view.setSelectedRange(sel)
  }
  func list(_ prefix: String) {
    let r = (view.string as NSString).paragraphRange(for: view.selectedRange())
    let a = NSMutableAttributedString(
      attributedString: view.attributedString().attributedSubstring(from: r))
    _ = Lists.apply(
      a, range: NSRange(location: 0, length: a.length), prefix: prefix,
      attributes: view.typingAttributes)
    let single = view.selectedRange().length == 0
    replace(
      r, a,
      selection: NSRange(
        location: single ? r.location + a.length : r.location, length: single ? 0 : a.length))
  }
  func script(_ n: Int) {
    format { attrs in
      var a = attrs
      let old = (attrs[.superscript] as? NSNumber)?.intValue ?? 0
      a[.superscript] = old == n ? nil : n
      return a
    }
  }
  func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
    if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
      finish?()
      return true
    }
    let range = view.selectedRange()
    let body = view.string as NSString
    let para = body.paragraphRange(for: range)
    let part = body.substring(with: para) as NSString
    let m = part.range(of: Lists.pattern, options: .regularExpression)
    guard m.location != NSNotFound else { return false }
    if commandSelector == #selector(NSResponder.insertTab(_:))
      || commandSelector == #selector(NSResponder.insertBacktab(_:))
    {
      indent(commandSelector == #selector(NSResponder.insertTab(_:)) ? 20 : -20)
      return true
    }
    guard commandSelector == #selector(NSResponder.insertNewline(_:)), range.length == 0,
      range.location >= para.location + m.length
    else { return false }
    let prefix = part.substring(with: m).trimmingCharacters(in: .whitespaces)
    if part.substring(from: m.length).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      list("")
      return true
    }
    let next =
      Int(prefix.dropLast()).map { "\(min($0,99_999_999)+1)." } ?? (prefix == "☑" ? "☐" : prefix)
    view.insertText(
      NSAttributedString(string: "\n" + next + " ", attributes: view.typingAttributes),
      replacementRange: range)
    return true
  }
  func indent(_ delta: Double) {
    paragraph { p in
      p.headIndent = max(0, min(160, p.headIndent + delta))
      p.firstLineHeadIndent = p.headIndent
    }
  }
  func search(_ replace: Bool = false) {
    guard !term.isEmpty else { return }
    let selected = view.selectedRange()
    let body = view.string as NSString
    if replace && selected.length > 0
      && body.substring(with: selected).caseInsensitiveCompare(term) == .orderedSame
    {
      let newText = NSAttributedString(
        string: replacement,
        attributes: view.attributedString().attributes(at: selected.location, effectiveRange: nil))
      self.replace(
        selected, newText,
        selection: NSRange(location: selected.location + newText.length, length: 0))
    }
    let start = NSMaxRange(view.selectedRange())
    let s = view.string as NSString
    var hit = s.range(
      of: term, options: .caseInsensitive,
      range: NSRange(location: start, length: max(0, s.length - start)))
    if hit.location == NSNotFound { hit = s.range(of: term, options: .caseInsensitive) }
    notFound = hit.location == NSNotFound
    if !notFound {
      focus()
      view.setSelectedRange(hit)
      view.scrollRangeToVisible(hit)
    }
  }
  func result() throws -> Item {
    var t = item
    let text = view.attributedString()
    try t.setStyled(text)
    t.textWidth = width
    let bounds = text.boundingRect(
      with: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin, .usesFontLeading])
    let aligned =
      text.length > 0
      && ((text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?
        .alignment ?? .left) != .left
    t.box.size = CGSize(
      width: aligned || text.string.contains("\n") ? width : min(width, ceil(bounds.width) + 6),
      height: ceil(bounds.height) + 6)
    return t
  }
}

final class GridDocument: NSView {
  override var isFlipped: Bool { true }
}
final class GridField: NSTextField {
  var row = 0, col = 0
}
final class GridSession: NSObject, ObservableObject, NSTextFieldDelegate {
  let original: Item
  var grid: CellGrid
  let scroll = NSScrollView()
  let document = GridDocument()
  var fields = [[GridField]]()
  @Published var row = 0
  @Published var column = 0
  @Published var scope = "Zelle"
  @Published var extend = false
  var current: CellStyle { grid.data[row][column].style }
  var rebuilding = false
  var changed: (() -> Void)?
  var finish: (() -> Void)?
  var read: (() -> Void)?
  var reveal: ((CGRect) -> Void)?
  init(_ t: Item, at location: (Int, Int)) {
    original = t
    grid = t.cells ?? CellGrid(t)
    super.init()
    row = location.0
    column = location.1
    scroll.documentView = document
    scroll.hasHorizontalScroller = true
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.backgroundColor = NSColor(hex: "EFF3F6")
    scroll.drawsBackground = true
    rebuild()
  }
  func rebuild() {
    rebuilding = true
    for view in document.subviews { view.removeFromSuperview() }
    fields = []
    var y = 32.0
    let heights = grid.heights
    func header(_ str: String, _ rect: CGRect) {
      let label = NSTextField(labelWithString: str)
      label.frame = rect
      label.alignment = .center
      label.font = .systemFont(ofSize: 12, weight: .semibold)
      label.textColor = NSColor(hex: "4A6471")
      document.addSubview(label)
    }
    for i in grid.data.indices {
      let h = heights[i]
      var x = 40.0
      var items = [GridField]()
      header("\(i+1)", CGRect(x: 0, y: y + h / 2 - 8, width: 40, height: 18))
      for j in grid.widths.indices {
        let width = grid.widths[j]
        if i == 0 { header(columnName(j), CGRect(x: x, y: 9, width: width, height: 18)) }
        let field = GridField(frame: CGRect(x: x, y: y, width: width - 1, height: h - 1))
        field.row = i
        field.col = j
        field.delegate = self
        field.isBordered = false
        field.isBezeled = false
        field.appearance = NSAppearance(named: .aqua)
        field.drawsBackground = true
        field.focusRingType = .none
        field.isEditable = true
        field.isSelectable = true
        field.cell?.wraps = true
        field.cell?.isScrollable = false
        field.lineBreakMode = .byWordWrapping
        field.stringValue = grid.data[i][j].value
        field.setAccessibilityLabel(columnName(j) + "\(i+1)")
        document.addSubview(field)
        items.append(field)
        x += width
      }
      y += h
      fields.append(items)
    }
    document.frame.size = CGSize(width: grid.widths.reduce(0, +) + 60, height: y + 22)
    rebuilding = false
    refresh()
    changed?()
  }
  func columnName(_ j: Int) -> String {
    var x = j + 1
    var name = ""
    while x > 0 {
      x -= 1
      name = String(UnicodeScalar(65 + x % 26)!) + name
      x /= 26
    }
    return name
  }
  func contains(_ i: Int, _ j: Int) -> Bool {
    switch scope {
    case "Tabelle": return true
    case "Zeile": return i == row
    case "Spalte": return j == column
    default: return i == row && j == column
    }
  }
  func refresh() {
    guard !rebuilding else { return }
    for line in fields {
      for f in line {
        let s = grid.data[f.row][f.col].style
        let attrs = s.attrs
        f.backgroundColor = NSColor(hex: s.bg)
        f.font = attrs[.font] as? NSFont
        f.textColor = NSColor(hex: s.fg)
        f.alignment = s.align == 0 ? .left : s.align == 1 ? .center : .right
        if f.currentEditor() == nil {
          f.attributedStringValue = NSAttributedString(
            string: grid.data[f.row][f.col].value, attributes: attrs)
        }
        f.outline(contains(f.row, f.col) ? 2 : 0, NSColor(hex: "00877A"))
      }
    }
  }
  func focus() {
    let f = fields[row][column]
    reveal?(f.frame)
    f.window?.makeFirstResponder(f)
    f.selectText(nil)
  }
  func controlTextDidBeginEditing(_ obj: Notification) {
    guard let f = obj.object as? GridField, !rebuilding else { return }
    row = f.row
    column = f.col
    refresh()
  }
  func controlTextDidChange(_ obj: Notification) {
    guard let f = obj.object as? GridField, !rebuilding else { return }
    grid.data[f.row][f.col].value = f.stringValue
    changed?()
  }
  func sync() {
    guard fields.indices.contains(row), fields[row].indices.contains(column) else { return }
    grid.data[row][column].value = fields[row][column].stringValue
  }
  func modify(_ f: (inout CellStyle) -> Void) {
    sync()
    objectWillChange.send()
    for i in grid.data.indices {
      for j in grid.widths.indices where contains(i, j) { f(&grid.data[i][j].style) }
    }
    rebuild()
    focus()
  }
  func add(_ horizontal: Bool) {
    sync()
    if horizontal {
      grid.column(after: column)
      column += 1
    } else {
      grid.row(after: row)
      row += 1
    }
    rebuild()
    focus()
  }
  func remove(_ horizontal: Bool) {
    sync()
    if horizontal && grid.cols > 1 {
      for i in grid.data.indices { grid.data[i].remove(at: column) }
      grid.widths.remove(at: column)
      column = min(column, grid.cols - 1)
    } else if !horizontal && grid.rows > 1 {
      grid.data.remove(at: row)
      row = min(row, grid.rows - 1)
    }
    rebuild()
    focus()
  }
  func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector)
    -> Bool
  {
    if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
      finish?()
      return true
    }
    let back = commandSelector == #selector(NSResponder.insertBacktab(_:))
    let tab =
      back || commandSelector == #selector(NSResponder.insertTab(_:))
      || commandSelector == #selector(NSResponder.insertTabIgnoringFieldEditor(_:))
    let enter = commandSelector == #selector(NSResponder.insertNewline(_:))
    guard tab || enter, let field = control as? GridField else { return false }
    row = field.row
    column = field.col
    grid.data[row][column].value = textView.string
    let count = (grid.rows, grid.cols)
    if enter {
      if row == grid.rows - 1 { grid.row(after: row) }
      row += 1
    } else {
      let addColumn =
        !back
        && ((NSApp.currentEvent?.modifierFlags.contains(.option) ?? false)
          || (extend && column == grid.cols - 1))
      let next = grid.tab(row, column, back: back, expand: addColumn)
      row = next.0
      column = next.1
    }
    if count != (grid.rows, grid.cols) {
      rebuild()
    } else {
      refresh()
      changed?()
    }
    focus()
    return true
  }
}
