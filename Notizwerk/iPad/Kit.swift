import SwiftUI
import UIKit

// The shared sources are written against AppKit names. This file maps the few that are used to UIKit.
typealias NSColor = UIColor
typealias NSFont = UIFont
typealias NSImage = UIImage
typealias NSBezierPath = UIBezierPath
typealias NSRect = CGRect
typealias NSSize = CGSize
typealias NSWindow = UIWindow

extension UIColor {
  convenience init(srgbRed r: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
    self.init(red: r, green: green, blue: blue, alpha: alpha)
  }
  static func dynamic(light: String, dark: String) -> UIColor {
    UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) }
  }
  enum Space { case sRGB }
  func usingColorSpace(_ space: Space) -> UIColor? { self }
  private var parts: [CGFloat] {
    var (r, g, b, a) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
    getRed(&r, green: &g, blue: &b, alpha: &a)
    // Wide gamut colors reach beyond 0...1.
    return [r, g, b].map { min(1, max(0, $0)) }
  }
  var redComponent: CGFloat { parts[0] }
  var greenComponent: CGFloat { parts[1] }
  var blueComponent: CGFloat { parts[2] }
  static var textBackgroundColor: UIColor { .systemBackground }
  static var windowBackgroundColor: UIColor { .systemBackground }
  static var controlBackgroundColor: UIColor { .secondarySystemBackground }
}
extension Color { init(nsColor: UIColor) { self.init(uiColor: nsColor) } }
extension Image { init(nsImage: UIImage) { self.init(uiImage: nsImage) } }
extension CGRect { func fill() { UIRectFill(self) } }

extension UIBezierPath {
  convenience init(roundedRect r: CGRect, xRadius: CGFloat, yRadius: CGFloat) {
    self.init(
      roundedRect: r, byRoundingCorners: .allCorners,
      cornerRadii: CGSize(width: xRadius, height: yRadius))
  }
  func line(to p: CGPoint) { addLine(to: p) }
  func appendOval(in r: CGRect) { append(UIBezierPath(ovalIn: r)) }
}
extension UIImage {
  enum Operation { case sourceOver }
  convenience init(cgImage: CGImage, size: CGSize) { self.init(cgImage: cgImage) }
  func jpeg(_ quality: Double) -> Data? { jpegData(compressionQuality: quality) }
  convenience init?(contentsOf url: URL) { self.init(contentsOfFile: url.path) }
  func draw(
    in r: CGRect, from: CGRect, operation: Operation, fraction: CGFloat, respectFlipped: Bool,
    hints: [String: Any]?
  ) { draw(in: r, blendMode: .normal, alpha: fraction) }
}

final class NSGraphicsContext {
  let cgContext: CGContext
  init(cgContext: CGContext, flipped: Bool) { self.cgContext = cgContext }
  // Every save is matched by at most one new current context, as in AppKit.
  // The current context belongs to a thread, so the bookkeeping does too.
  private static var depth: [Int] {
    get { Thread.current.threadDictionary["NSGraphicsContext"] as? [Int] ?? [] }
    set { Thread.current.threadDictionary["NSGraphicsContext"] = newValue }
  }
  static func saveGraphicsState() { depth.append(0) }
  static func restoreGraphicsState() {
    for _ in 0..<(depth.popLast() ?? 0) { UIGraphicsPopContext() }
  }
  static var current: NSGraphicsContext? {
    get { UIGraphicsGetCurrentContext().map { NSGraphicsContext(cgContext: $0, flipped: true) } }
    set {
      guard let c = newValue?.cgContext, !depth.isEmpty else { return }
      UIGraphicsPushContext(c)
      depth[depth.count - 1] += 1
    }
  }
}

func inLight(_ draw: () -> Void) { UITraitCollection(userInterfaceStyle: .light).performAsCurrent(draw) }

final class NSAppearance {
  enum Name { case aqua }
  init?(named: Name) {}
}
class NSView: UIView {
  override init(frame: CGRect) {
    super.init(frame: frame)
    contentMode = .redraw
    isOpaque = false
  }
  required init?(coder: NSCoder) { super.init(coder: coder) }
  var isFlipped: Bool { true }
  var acceptsFirstResponder: Bool { false }
  override var canBecomeFirstResponder: Bool { acceptsFirstResponder }
  var needsDisplay: Bool {
    get { false }
    set { if newValue { setNeedsDisplay() } }
  }
  var appearance: NSAppearance? { didSet { overrideUserInterfaceStyle = .light } }
  func mouseDown(with e: NSEvent) {}
  func mouseDragged(with e: NSEvent) {}
  func mouseUp(with e: NSEvent) {}
}
extension UIView {
  func outline(_ width: CGFloat, _ color: NSColor, fill: NSColor? = nil) {
    layer.borderWidth = width
    layer.borderColor = color.cgColor
    if let fill { backgroundColor = fill }
  }
  // Shows content of the given size scaled into the frame.
  func fit(_ rect: CGRect, content size: CGSize, angle: CGFloat = 0) {
    guard size.width > 0, size.height > 0 else { return }
    bounds = CGRect(origin: .zero, size: size)
    center = CGPoint(x: rect.midX, y: rect.midY)
    transform = CGAffineTransform(scaleX: rect.width / size.width, y: rect.height / size.height)
      .concatenating(CGAffineTransform(rotationAngle: angle))
  }
}
final class NSScrollView: NSView {
  var documentView: UIView?
  var hasHorizontalScroller = false, hasVerticalScroller = false, autohidesScrollers = false
  var drawsBackground = false
}
enum NSApp { static var currentEvent: NSEvent? { nil } }
typealias NSApplication = UIApplication
extension UIWindow {
  @discardableResult func makeFirstResponder(_ r: UIResponder?) -> Bool {
    r?.becomeFirstResponder() ?? false
  }
  func invalidateCursorRects(for view: UIView) {}
  var firstResponder: UIResponder? { nil }
  var contentView: NSView? { nil }
}

final class NSEvent {
  struct ModifierFlags: OptionSet {
    let rawValue: Int
    static let shift = ModifierFlags(rawValue: 1)
    static let option = ModifierFlags(rawValue: 2)
    static let command = ModifierFlags(rawValue: 4)
    static let control = ModifierFlags(rawValue: 8)
  }
  enum Subtype { case mouseEvent, tabletPoint }
  var locationInWindow = CGPoint.zero
  var modifierFlags: ModifierFlags = []
  var clickCount = 1
  var pressure: Float = 0.5
  var subtype = Subtype.mouseEvent
  init(at p: CGPoint, clicks: Int = 1, pressure: Float? = nil, flags: ModifierFlags = []) {
    locationInWindow = p
    clickCount = max(1, clicks)
    modifierFlags = flags
    if let pressure {
      self.pressure = pressure
      subtype = .tabletPoint
    }
  }
}

// Representables of the shared code work unchanged.
protocol NSViewRepresentable: UIViewRepresentable where UIViewType == NSViewType {
  associatedtype NSViewType: UIView
  func makeNSView(context: Context) -> NSViewType
  func updateNSView(_ view: NSViewType, context: Context)
}
extension NSViewRepresentable {
  func makeUIView(context: Context) -> NSViewType { makeNSView(context: context) }
  func updateUIView(_ view: NSViewType, context: Context) { updateNSView(view, context: context) }
}

final class NSWorkspace {
  static let shared = NSWorkspace()
  func open(_ url: URL) { UIApplication.shared.open(url) }
}

final class NSPasteboard {
  struct PasteboardType: Equatable {
    let rawValue: String
    init(_ s: String) { rawValue = s }
    static let string = PasteboardType("public.utf8-plain-text")
    static let png = PasteboardType("public.png")
    static let tiff = PasteboardType("public.tiff")
  }
  static let general = NSPasteboard()
  private let board = UIPasteboard.general
  enum ReadingOptionKey { case urlReadingFileURLsOnly }
  func readObjects(forClasses: [AnyClass], options: [ReadingOptionKey: Any]) -> [Any]? { nil }
  func clearContents() { board.items = [] }
  func setString(_ s: String, forType t: PasteboardType) {
    let entry: [String: Any] = [t.rawValue: t == .string ? s : Data(s.utf8)]
    if board.numberOfItems == 0 { board.items = [entry] } else { board.addItems([entry]) }
  }
  func string(forType t: PasteboardType) -> String? {
    if t == .string { return board.hasStrings ? board.string : nil }
    for item in board.items {
      if let s = item[t.rawValue] as? String { return s }
      if let d = item[t.rawValue] as? Data { return String(data: d, encoding: .utf8) }
    }
    return nil
  }
  func data(forType t: PasteboardType) -> Data? {
    t == .png && board.hasImages ? board.image?.pngData() : nil
  }
}

struct NSFontTraitMask: OptionSet {
  let rawValue: UInt
  init(rawValue: UInt) { self.rawValue = rawValue }
  static let boldFontMask = NSFontTraitMask(rawValue: 1)
  static let italicFontMask = NSFontTraitMask(rawValue: 2)
  var symbolic: UIFontDescriptor.SymbolicTraits {
    var t = UIFontDescriptor.SymbolicTraits()
    if contains(.boldFontMask) { t.insert(.traitBold) }
    if contains(.italicFontMask) { t.insert(.traitItalic) }
    return t
  }
}
final class NSFontManager {
  static let shared = NSFontManager()
  var availableFontFamilies: [String] { UIFont.familyNames }
  func traits(of f: UIFont) -> NSFontTraitMask {
    var t = NSFontTraitMask()
    if f.fontDescriptor.symbolicTraits.contains(.traitBold) { t.insert(.boldFontMask) }
    if f.fontDescriptor.symbolicTraits.contains(.traitItalic) { t.insert(.italicFontMask) }
    return t
  }
  private func apply(_ f: UIFont, _ traits: UIFontDescriptor.SymbolicTraits) -> UIFont {
    f.fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor: $0, size: f.pointSize) }
      ?? f
  }
  func convert(_ f: UIFont, toHaveTrait t: NSFontTraitMask) -> UIFont {
    apply(f, f.fontDescriptor.symbolicTraits.union(t.symbolic))
  }
  func convert(_ f: UIFont, toNotHaveTrait t: NSFontTraitMask) -> UIFont {
    apply(f, f.fontDescriptor.symbolicTraits.subtracting(t.symbolic))
  }
  func convert(_ f: UIFont, toSize s: CGFloat) -> UIFont { f.withSize(s) }
  func convert(_ f: UIFont, toFamily name: String) -> UIFont {
    guard let base = UIFont.fontNames(forFamilyName: name).first.flatMap({
      UIFont(name: $0, size: f.pointSize)
    }) else { return f }
    return convert(base, toHaveTrait: traits(of: f))
  }
}
extension View {
  func onEscape(_ f: @escaping () -> Void) -> some View {
    onKeyPress(.escape) {
      f()
      return .handled
    }
  }
}
extension NSString {
  func draw(
    with r: CGRect, options: NSStringDrawingOptions, attributes: [NSAttributedString.Key: Any]
  ) { draw(with: r, options: options, attributes: attributes, context: nil) }
  func boundingRect(
    with s: CGSize, options: NSStringDrawingOptions, attributes: [NSAttributedString.Key: Any]
  ) -> CGRect { boundingRect(with: s, options: options, attributes: attributes, context: nil) }
}
extension NSAttributedString {
  func draw(with r: CGRect, options: NSStringDrawingOptions) {
    draw(with: r, options: options, context: nil)
  }
  func boundingRect(with s: CGSize, options: NSStringDrawingOptions) -> CGRect {
    boundingRect(with: s, options: options, context: nil)
  }
}
extension NSTextContainer {
  var containerSize: CGSize {
    get { size }
    set { size = newValue }
  }
}
extension NSAttributedString {
  convenience init?(rtf: Data, documentAttributes: Any?) {
    try? self.init(
      data: rtf, options: [.documentType: DocumentType.rtf], documentAttributes: nil)
  }
}
extension NSAttributedString.Key {
  // Same name as in AppKit and in RTF data written on the Mac.
  static let superscript = NSAttributedString.Key("NSSuperScript")
}
