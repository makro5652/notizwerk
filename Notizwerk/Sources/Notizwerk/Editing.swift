import SwiftUI

let typefaces =
  ["System"] + NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }.sorted()
final class WordSession: NSObject, ObservableObject, NSTextViewDelegate {
  #if os(macOS)
    let view: NSTextView = BlockTextView()
  #else
    let view = NSTextView()
  #endif
  weak var board: Board?
  private let history = UndoManager()
  private var spaced = false
  var changed: (() -> Void)?
  var finish: (() -> Void)?
  var read: (() -> Void)?
  let item: Item
  @Published var name = "System"
  @Published var size = 18.0
  @Published var color = "000000"
  @Published var flags = NSFontTraitMask()
  @Published var under = false
  @Published var strike = false
  @Published var sup = false
  @Published var sub = false
  @Published var mixedSize = false
  @Published var mixedName = false
  @Published var mixedColor = false
  var width = 420.0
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
    #if os(macOS)
      (view as? BlockTextView)?.session = self
      view.linkTextAttributes = [.foregroundColor: NSColor.linkColor, .underlineStyle: 1]
    #else
      view.session = self
    #endif
    view.delegate = self
    view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0))
    if t.value.isEmpty || t.box.width == 0 { view.typingAttributes = t.attributes }
    sync()
  }
  func sync() {
    // Runs for every key. Setting equal values would rebuild the toolbar each time.
    func set<T: Equatable>(_ key: ReferenceWritableKeyPath<WordSession, T>, _ value: T) {
      if self[keyPath: key] != value { self[keyPath: key] = value }
    }
    let runs = runs
    let fonts = runs.map { $0[.font] as? NSFont ?? .systemFont(ofSize: 18) }
    let names = fonts.map { f -> String in
      let family: String? = f.familyName
      return f.fontName.hasPrefix(".") ? "System" : family ?? "System"
    }
    let colors = runs.map { ($0[.foregroundColor] as? NSColor)?.hex ?? "000000" }
    set(\.name, names[0])
    set(\.mixedName, names.contains { $0 != names[0] })
    set(\.size, fonts[0].pointSize)
    set(\.mixedSize, fonts.contains { $0.pointSize != fonts[0].pointSize })
    set(\.flags, fonts.dropFirst().reduce(NSFontManager.shared.traits(of: fonts[0])) { $0.intersection(NSFontManager.shared.traits(of: $1)) })
    set(\.color, colors[0])
    set(\.mixedColor, colors.contains { $0 != colors[0] })
    set(\.under, runs.allSatisfy { ($0[.underlineStyle] as? Int ?? 0) != 0 })
    set(\.strike, runs.allSatisfy { ($0[.strikethroughStyle] as? Int ?? 0) != 0 })
    set(\.sup, runs.allSatisfy { ($0[.superscript] as? NSNumber)?.intValue == 1 })
    set(\.sub, runs.allSatisfy { ($0[.superscript] as? NSNumber)?.intValue == -1 })
  }
  var count: Int { view.string.split(whereSeparator: { $0.isWhitespace }).count }
  func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?) -> Bool {
    spaced = replacementString == " " && !(view.undoManager?.isUndoing ?? false) && !(view.undoManager?.isRedoing ?? false)
    return true
  }
  #if os(macOS)
    func undoManager(for view: NSTextView) -> UndoManager? { history }
    func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
      var at = 0
      func add(_ title: String, _ action: Selector) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.insertItem(item, at: at)
        at += 1
      }
      add("Vorlesen", #selector(readMarked))
      add("Ohne Formatierung einfügen", #selector(pastePlain))
      if linked != nil { add("Link öffnen", #selector(openHere)) }
      add("Block hier teilen", #selector(splitHere))
      menu.insertItem(.separator(), at: at)
      return menu
    }
  #endif
  @objc func readMarked() { read?() }
  @objc func splitHere() { board?.splitText() }
  @objc func openHere() { if let u = linked { board?.openLink(u) } }
  @objc func pastePlain() {
    paste(rtf: nil, plain: NSPasteboard.general.string(forType: .string), own: false, asPlain: true)
  }
  func textDidChange(_ notification: Notification) {
    sync()
    changed?()
    if spaced {
      spaced = false
      DispatchQueue.main.async { [weak self] in self?.autoList() }
    }
  }
  func textViewDidChangeSelection(_ notification: Notification) {
    sync()
    #if os(macOS)
      if (view as? BlockTextView)?.marking != true { settled() }
    #else
      // Handles are dragged in many small steps. Wait until they rest.
      board?.textBar.anchor = nil
      NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(rested), object: nil)
      perform(#selector(rested), with: nil, afterDelay: 0.35)
    #endif
  }
  @objc private func rested() { settled() }
  func focus() { view.window?.makeFirstResponder(view) }
  func replace(_ r: NSRange, _ value: NSAttributedString, selection: NSRange) {
    view.breakUndoCoalescing()
    #if os(macOS)
      // insertText keeps the old font size, so the storage is changed by hand, with undo.
      if view.shouldChangeText(in: r, replacementString: value.string) {
        view.textStorage?.replaceCharacters(in: r, with: value)
        view.didChangeText()
      }
    #else
      view.insertText(value, replacementRange: r)
    #endif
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
    font { TextRules.sized($0, min(200, max(6, n))) }
  }
  func paragraph(_ action: (NSMutableParagraphStyle) -> Void) {
    func change(_ a: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any] {
      var out = a
      let style =
        (a[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle
        ?? NSMutableParagraphStyle()
      action(style)
      out[.paragraphStyle] = style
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
  }
  func list(_ prefix: String) {
    let r = paragraphs
    let a = NSMutableAttributedString(
      attributedString: view.attributedString().attributedSubstring(from: r))
    _ = Lists.apply(
      a, range: NSRange(location: 0, length: a.length), prefix: prefix,
      attributes: view.typingAttributes)
    ListStyle.hang(a)
    let single = view.selectedRange().length == 0
    replace(
      r, a,
      selection: NSRange(
        location: single ? r.location + a.length - (a.string.hasSuffix("\n") ? 1 : 0) : r.location,
        length: single ? 0 : a.length))
    if single, a.length > 0 {
      view.typingAttributes = a.attributes(at: a.length - 1, effectiveRange: nil)
    } else if a.length == 0 {
      // An emptied line must not keep the indent of its marker.
      let style = (view.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle
      style?.headIndent = style?.firstLineHeadIndent ?? 0
      view.typingAttributes[.paragraphStyle] = style
    }
  }
  func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
    if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
      finish?()
      return true
    }
    if item.role == Heading.title, commandSelector == #selector(NSResponder.insertNewline(_:)) {
      finish?()
      return true
    }
    let range = view.selectedRange()
    let body = view.string as NSString
    let para = body.paragraphRange(for: range)
    let part = body.substring(with: para) as NSString
    let m = part.range(of: Lists.pattern, options: .regularExpression)
    let first = (view.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.firstLineHeadIndent ?? 0
    if m.location == NSNotFound {
      // Shift-Tab also takes back the indent of an ordinary paragraph.
      if commandSelector == #selector(NSResponder.insertBacktab(_:)), first > 0 {
        indent(-20)
        return true
      }
      return false
    }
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
      if first > 0 { indent(-20) } else { list("") }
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
      let hang = p.headIndent - p.firstLineHeadIndent
      p.firstLineHeadIndent = max(0, min(160, p.firstLineHeadIndent + delta))
      p.headIndent = p.firstLineHeadIndent + hang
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
    let origin = item.textOrigin
    let text = view.attributedString()
    try t.setStyled(text)
    t.textWidth = width
    t.box.size = t.role == Heading.title ? t.titleSize(text) : Item.textSize(text, width)
    t.pin(origin)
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
