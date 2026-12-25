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
}

private func readMenu(_ read: (() -> Void)?, _ others: [UIMenuElement]) -> UIMenu? {
  guard let read else { return nil }
  let entry = UIAction(title: "Vorlesen", image: UIImage(systemName: "speaker.wave.2")) { _ in read() }
  return UIMenu(children: [entry] + others)
}

// Text view that sends Tab and Escape of a hardware keyboard to its owner.
private final class PadTextView: UITextView {
  var command: ((Selector) -> Bool)?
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
    return v
  }()
  weak var delegate: NSTextViewDelegate?
  var read: (() -> Void)?  // Extra entry of the edit menu.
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
  func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement])
    -> UIMenu?
  { readMenu(read, suggestedActions) }
  func textViewDidChangeSelection(_ textView: UITextView) {
    delegate?.textViewDidChangeSelection(note)
  }
  func textView(
    _ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText s: String
  ) -> Bool {
    guard s == "\n" else { return true }
    return delegate?.textView(self, doCommandBy: #selector(NSResponder.insertNewline(_:))) != true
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
