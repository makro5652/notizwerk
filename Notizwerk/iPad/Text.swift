import UIKit

final class NSResponder: NSObject {
  @objc func cancelOperation(_ sender: Any?) {}
  @objc func insertTab(_ sender: Any?) {}
  @objc func insertBacktab(_ sender: Any?) {}
  @objc func insertTabIgnoringFieldEditor(_ sender: Any?) {}
  @objc func insertNewline(_ sender: Any?) {}
}
protocol NSTextViewDelegate: AnyObject {
  func textDidChange(_ notification: Notification)
  func textViewDidChangeSelection(_ notification: Notification)
  func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool
  func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?) -> Bool
}

private func readMenu(_ read: (() -> Void)?, _ others: [UIMenuElement]) -> UIMenu? {
  guard let read else { return nil }
  let entry = UIAction(title: "Vorlesen", image: UIImage(systemName: "speaker.wave.2")) { _ in read() }
  return UIMenu(children: [entry] + others)
}

// Text view that sends Tab and Escape of a hardware keyboard to its owner.
private final class PadTextView: UITextView, UIGestureRecognizerDelegate {
  static let ownType = "de.tafelwerk.text"
  var command: ((Selector) -> Bool)?
  weak var session: WordSession?
  override func copy(_ sender: Any?) {
    super.copy(sender)
    mark()
  }
  override func cut(_ sender: Any?) {
    super.cut(sender)
    mark()
  }
  private func mark() {
    var items = UIPasteboard.general.items
    guard !items.isEmpty else { return }
    items[0][Self.ownType] = Data("1".utf8)
    UIPasteboard.general.items = items
  }
  // HTML is never parsed: it would load remote pictures.
  override func paste(_ sender: Any?) {
    let board = UIPasteboard.general
    var rtf = board.data(forPasteboardType: "public.rtf")
    if rtf == nil, let d = board.data(forPasteboardType: "com.apple.flat-rtfd"),
      let a = try? NSAttributedString(data: d, options: [.documentType: NSAttributedString.DocumentType.rtfd], documentAttributes: nil)
    {
      rtf = try? a.data(from: NSRange(location: 0, length: a.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }
    session?.paste(rtf: rtf, plain: board.string, own: board.contains(pasteboardTypes: [Self.ownType]))
  }
  override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
    if action == #selector(paste(_:)) { return UIPasteboard.general.hasStrings }
    return super.canPerformAction(action, withSender: sender)
  }
  // A tap on a check box ticks it.
  @objc func tapped(_ g: UITapGestureRecognizer) {
    var p = g.location(in: self)
    p.x -= textContainerInset.left
    p.y -= textContainerInset.top
    if let i = layoutManager.character(at: p, in: textContainer) { session?.check(i) }
  }
  func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
  override var keyCommands: [UIKeyCommand]? {
    let list = [
      UIKeyCommand(input: "\t", modifierFlags: [], action: #selector(tab)),
      UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(backtab)),
      UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escape)),
    ]
    for c in list { c.wantsPriorityOverSystemBehavior = true }
    return list
  }
  @objc func tab() {
    if command?(#selector(NSResponder.insertTab(_:))) != true { insertText("\t") }
  }
  @objc func backtab() { _ = command?(#selector(NSResponder.insertBacktab(_:))) }
  @objc func escape() { _ = command?(#selector(NSResponder.cancelOperation(_:))) }
}

// The part of NSTextView that WordSession uses, on top of UITextView.
final class NSTextView: NSView, UITextViewDelegate {
  private let text: PadTextView = {
    let v = PadTextView(usingTextLayoutManager: false)
    v.isScrollEnabled = false
    v.textContainerInset = .zero
    v.allowsEditingTextAttributes = true
    v.smartQuotesType = .no
    let tap = UITapGestureRecognizer(target: v, action: #selector(PadTextView.tapped))
    tap.cancelsTouchesInView = false
    tap.delegate = v
    v.addGestureRecognizer(tap)
    return v
  }()
  weak var delegate: NSTextViewDelegate?
  var isRichText = true, importsGraphics = false, allowsUndo = true, usesFindBar = false
  var isIncrementalSearchingEnabled = false, isContinuousSpellCheckingEnabled = true
  var isAutomaticQuoteSubstitutionEnabled = false
  var isVerticallyResizable = true, isHorizontallyResizable = false
  var maxSize = CGSize.zero, textContainerInset = CGSize.zero
  override init(frame: CGRect) {
    super.init(frame: frame)
    text.frame = bounds
    text.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    text.delegate = self
    text.command = { [weak self] in
      guard let self else { return false }
      return self.delegate?.textView(self, doCommandBy: $0) ?? false
    }
    addSubview(text)
  }
  convenience init() { self.init(frame: .zero) }
  required init?(coder: NSCoder) { fatalError() }
  override var backgroundColor: UIColor? { didSet { text.backgroundColor = backgroundColor } }
  var drawsBackground = true
  weak var session: WordSession? {
    didSet { text.session = session }
  }
  var linkTextAttributes: [NSAttributedString.Key: Any] {
    get { text.linkTextAttributes }
    set { text.linkTextAttributes = newValue }
  }
  func breakUndoCoalescing() {}
  var textStorage: NSTextStorage? { text.textStorage }
  var textContainer: NSTextContainer? { text.textContainer }
  var layoutManager: NSLayoutManager? { text.layoutManager }
  var string: String { text.text ?? "" }
  var typingAttributes: [NSAttributedString.Key: Any] {
    get { text.typingAttributes }
    set { text.typingAttributes = newValue }
  }
  override var undoManager: UndoManager? { text.undoManager }
  override var canBecomeFirstResponder: Bool { true }
  override func becomeFirstResponder() -> Bool { text.becomeFirstResponder() }
  override var isFirstResponder: Bool { text.isFirstResponder }
  func attributedString() -> NSAttributedString { text.attributedText }
  func selectedRange() -> NSRange { text.selectedRange }
  func setSelectedRange(_ r: NSRange) { text.selectedRange = r }
  func scrollRangeToVisible(_ r: NSRange) { text.scrollRangeToVisible(r) }
  func insertText(_ value: NSAttributedString, replacementRange r: NSRange) {
    let old = text.attributedText.attributedSubstring(from: r)
    let back = NSRange(location: r.location, length: value.length)
    undoManager?.registerUndo(withTarget: self) { $0.insertText(old, replacementRange: back) }
    text.textStorage.replaceCharacters(in: r, with: value)
    text.selectedRange = NSRange(location: NSMaxRange(back), length: 0)
    if value.length > 0 {
      text.typingAttributes = value.attributes(at: value.length - 1, effectiveRange: nil)
    }
    textViewDidChange(text)
  }
  func characterIndexForInsertion(at p: CGPoint) -> Int {
    guard let pos = text.closestPosition(to: p) else { return 0 }
    return text.offset(from: text.beginningOfDocument, to: pos)
  }
  func selectWord(_ sender: Any?) {
    guard let start = text.selectedTextRange?.start,
      let word = text.tokenizer.rangeEnclosingPosition(
        start, with: .word, inDirection: .storage(.forward))
        ?? text.tokenizer.rangeEnclosingPosition(
          start, with: .word, inDirection: .storage(.backward))
    else { return }
    text.selectedTextRange = word
  }
  private let note = Notification(name: UITextView.textDidChangeNotification)
  func textViewDidChange(_ textView: UITextView) { delegate?.textDidChange(note) }
  func textViewDidChangeSelection(_ textView: UITextView) {
    delegate?.textViewDidChangeSelection(note)
  }
  func textView(
    _ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText s: String
  ) -> Bool {
    _ = delegate?.textView(self, shouldChangeTextIn: range, replacementString: s)
    guard s == "\n" else { return true }
    return delegate?.textView(self, doCommandBy: #selector(NSResponder.insertNewline(_:))) != true
  }
  // Own commands join the system menu instead of covering it with another bar.
  func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
    var own = [UIAction(title: "Vorlesen", image: UIImage(systemName: "speaker.wave.2")) { [weak self] _ in self?.text.session?.readMarked() }]
    own.append(UIAction(title: "Ohne Formatierung einfügen") { [weak self] _ in self?.text.session?.pastePlain() })
    if text.session?.linked != nil { own.append(UIAction(title: "Link öffnen") { [weak self] _ in self?.text.session?.openHere() }) }
    own.append(UIAction(title: "Block hier teilen") { [weak self] _ in self?.text.session?.splitHere() })
    return UIMenu(children: suggestedActions + own)
  }
}

class NSControl: NSView {}
protocol NSTextFieldDelegate: AnyObject {
  func controlTextDidBeginEditing(_ obj: Notification)
  func controlTextDidChange(_ obj: Notification)
  func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector)
    -> Bool
}
// Table cells and their headers.
class NSTextField: NSControl, UITextViewDelegate {
  private let text = PadTextView(usingTextLayoutManager: false)
  weak var delegate: NSTextFieldDelegate?
  override init(frame: CGRect) {
    super.init(frame: frame)
    text.frame = bounds
    text.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    text.textContainerInset = UIEdgeInsets(top: 6, left: 2, bottom: 0, right: 2)
    text.isScrollEnabled = false
    text.backgroundColor = .clear
    text.delegate = self
    text.command = { [weak self] in self?.run($0) ?? false }
    addSubview(text)
  }
  convenience init(labelWithString s: String) {
    self.init(frame: .zero)
    text.text = s
    text.textContainerInset = .zero
    isEditable = false
    isUserInteractionEnabled = false
  }
  required init?(coder: NSCoder) { fatalError() }
  var isEditable: Bool {
    get { text.isEditable }
    set { text.isEditable = newValue }
  }
  var alignment: NSTextAlignment {
    get { text.textAlignment }
    set { text.textAlignment = newValue }
  }
  var font: UIFont? {
    get { text.font }
    set { text.font = newValue }
  }
  var textColor: UIColor? {
    get { text.textColor }
    set { text.textColor = newValue }
  }
  var stringValue: String {
    get { text.text }
    set { text.text = newValue }
  }
  var attributedStringValue: NSAttributedString {
    get { text.attributedText }
    set {
      text.attributedText = newValue
      if newValue.length == 0 { text.font = font }
    }
  }
  enum FocusRing { case none }
  struct Cell { var wraps = true, isScrollable = false }
  var cell: Cell? = Cell()
  var isBordered = false, isBezeled = false, drawsBackground = false, isSelectable = true
  var focusRingType = FocusRing.none, lineBreakMode = NSLineBreakMode.byWordWrapping
  func setAccessibilityLabel(_ s: String) { text.accessibilityLabel = s }
  func currentEditor() -> UITextView? { text.isFirstResponder ? text : nil }
  func selectText(_ sender: Any?) { text.selectAll(nil) }
  override var canBecomeFirstResponder: Bool { true }
  override func becomeFirstResponder() -> Bool { text.becomeFirstResponder() }
  private func run(_ s: Selector) -> Bool {
    let copy = NSTextView()
    copy.textStorage?.setAttributedString(NSAttributedString(string: stringValue))
    return delegate?.control(self, textView: copy, doCommandBy: s) ?? false
  }
  private var note: Notification { Notification(name: .init("NSTextField"), object: self) }
  func textViewDidBeginEditing(_ textView: UITextView) {
    delegate?.controlTextDidBeginEditing(note)
  }
  func textViewDidChange(_ textView: UITextView) { delegate?.controlTextDidChange(note) }
  func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement])
    -> UIMenu?
  { readMenu((delegate as? GridSession)?.read, suggestedActions) }
  func textView(
    _ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText s: String
  ) -> Bool {
    guard s == "\n" else { return true }
    return !run(#selector(NSResponder.insertNewline(_:)))
  }
}
