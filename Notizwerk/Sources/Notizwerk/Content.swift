import SwiftUI

private let styledCache: NSCache<NSData, NSAttributedString> = {
  let cache = NSCache<NSData, NSAttributedString>()
  cache.countLimit = 160
  return cache
}()
extension Item {
  // Mac and iPad store the system font under names the other one does not know.
  // Both understand .AppleSystemUIFont. Without this the text turns into Helvetica.
  static func portable(_ rtf: Data) -> Data {
    guard rtf.range(of: Data(".SF".utf8)) != nil, let s = String(data: rtf, encoding: .isoLatin1)
    else { return rtf }
    let plain = s.replacingOccurrences(
      of: #"\.SF(NS|UI)[A-Za-z]*-(Semibold|Bold|Heavy|Black)[A-Za-z]*;"#,
      with: ".AppleSystemUIFontBold;", options: .regularExpression
    ).replacingOccurrences(
      of: #"\.SF(NS|UI)(Text|Display)?(-[A-Za-z]+)?;"#, with: ".AppleSystemUIFont;",
      options: .regularExpression)
    return plain.data(using: .isoLatin1) ?? rtf
  }
  var styled: NSAttributedString {
    if let rich {
      if let cached = styledCache.object(forKey: rich as NSData) { return cached }
      if let value = NSAttributedString(rtf: Item.portable(rich), documentAttributes: nil) {
        styledCache.setObject(value, forKey: rich as NSData)
        return value
      }
    }
    return NSAttributedString(string: value, attributes: attributes)
  }
  mutating func setStyled(_ text: NSAttributedString) throws {
    let range = NSRange(location: 0, length: text.length)
    // The RTF writer turns the system font into Helvetica Neue, and the drawn text would differ from
    // the typed one. A weight of the monospaced font that nothing else uses stands in while writing.
    let marked = NSMutableAttributedString(attributedString: text)
    text.enumerateAttribute(.font, in: range) { v, r, _ in
      guard let f = v as? NSFont, f.fontName.hasPrefix("."), !f.fontName.contains("Mono") else { return }
      let traits = NSFontManager.shared.traits(of: f)
      var stand = NSFont.monospacedSystemFont(
        ofSize: f.pointSize, weight: traits.contains(.boldFontMask) ? .heavy : .light)
      if traits.contains(.italicFontMask) { stand = NSFontManager.shared.convert(stand, toHaveTrait: .italicFontMask) }
      marked.addAttribute(.font, value: stand, range: r)
    }
    let data = try marked.data(
      from: range, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    let names = String(data: data, encoding: .isoLatin1)?.replacingOccurrences(
      of: #"\.(AppleSystemUIFontMonospaced|SF(NS|UI)Mono)-(Light|Heavy)[A-Za-z]*;"#,
      with: ".AppleSystemUIFont;", options: .regularExpression)
    rich = names?.data(using: .isoLatin1) ?? data
    value = text.string
    let size = text.size()
    box.size = CGSize(width: ceil(size.width) + 8, height: ceil(size.height) + 8)
  }
}
struct CellStyle: Codable, Equatable {
  var face = "System", size = 14.0, fg = "000000", bg = "FFFFFF", bold = false, italic = false,
    underline = false, align = 0
  var attrs: [NSAttributedString.Key: Any] {
    var font = NSFont(name: face, size: size) ?? .systemFont(ofSize: size)
    if bold { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
    if italic { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
    let p = NSMutableParagraphStyle()
    p.alignment = align == 1 ? .center : align == 2 ? .right : .left
    return [
      .font: font, .foregroundColor: NSColor(hex: fg), .paragraphStyle: p,
      .underlineStyle: underline ? 1 : 0,
    ]
  }
}
struct Cell: Codable, Equatable {
  var value = ""
  var style = CellStyle()
}
struct CellGrid: Codable, Equatable {
  var data: [[Cell]]
  var widths: [Double]
  var rows: Int { data.count }
  var cols: Int { widths.count }
  init(_ t: Item) {
    let input = t.value.isEmpty ? Array(repeating: ["", "", ""], count: 3) : t.rows
    let count = max(1, input.map { $0.count }.max() ?? 1)
    widths = Array(
      repeating: t.box.width > 0 ? max(40, t.box.width / Double(count)) : 138, count: count)
    data = input.enumerated().map { i, row in
      (0..<count).map { j in
        Cell(
          value: j < row.count ? row[j] : "",
          style: CellStyle(fg: t.ink.color, bg: i == 0 ? "D8EFEC" : "FFFFFF", bold: i == 0))
      }
    }
  }
  var heights: [Double] {
    data.map { row in
      max(
        34,
        row.enumerated().map { j, c in
          let r = (c.value as NSString).boundingRect(
            with: CGSize(width: widths[j] - 14, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: c.style.attrs)
          return max(ceil(r.height), ceil(c.style.size * 1.25)) + 14
        }.max() ?? 34)
    }
  }
  var size: CGSize { CGSize(width: widths.reduce(0, +), height: heights.reduce(0, +)) }
  mutating func row(after i: Int) {
    let source = data[i]
    let cells = source.map { c -> Cell in
      var style = c.style
      if i == 0 {
        style.bold = false
        style.bg = "FFFFFF"
      }
      return Cell(style: style)
    }
    data.insert(cells, at: i + 1)
  }
  mutating func column(after j: Int) {
    widths.insert(widths[j], at: j + 1)
    for i in data.indices {
      let style = data[i][j].style
      data[i].insert(Cell(style: style), at: j + 1)
    }
  }
  mutating func tab(_ r: Int, _ c: Int, back: Bool, expand: Bool) -> (Int, Int) {
    if expand {
      column(after: c)
      return (r, c + 1)
    }
    if back { return c > 0 ? (r, c - 1) : r > 0 ? (r - 1, cols - 1) : (0, 0) }
    if c + 1 < cols { return (r, c + 1) }
    if r + 1 == rows { row(after: r) }
    return (r + 1, 0)
  }
  func location(_ p: CGPoint, _ b: CGRect) -> (Int, Int) {
    let hs = heights
    func index(_ x: Double, _ sizes: [Double]) -> Int {
      var sum = 0.0
      for (i, w) in sizes.enumerated() {
        sum += w
        if sum > x { return i }
      }
      return sizes.count - 1
    }
    return (
      index((p.y - b.minY) / max(1, b.height) * hs.reduce(0, +), hs),
      index((p.x - b.minX) / max(1, b.width) * widths.reduce(0, +), widths)
    )
  }
  func draw(in box: CGRect) {
    let cg = NSGraphicsContext.current!.cgContext
    let hs = heights
    cg.saveGState()
    defer { cg.restoreGState() }
    cg.translateBy(x: box.minX, y: box.minY)
    cg.scaleBy(x: box.width / widths.reduce(0, +), y: box.height / hs.reduce(0, +))
    var y = 0.0
    for i in data.indices {
      var x = 0.0
      for j in widths.indices {
        let cell = data[i][j]
        let rect = CGRect(x: x, y: y, width: widths[j], height: hs[i])
        cg.setFillColor(NSColor(hex: cell.style.bg).cgColor)
        cg.fill(rect)
        cg.setStrokeColor(NSColor(hex: "86ABAC").cgColor)
        cg.stroke(rect, width: 0.7)
        cg.saveGState()
        cg.clip(to: rect)
        (cell.value as NSString).draw(
          with: rect.insetBy(dx: 7, dy: 6), options: [.usesLineFragmentOrigin, .usesFontLeading],
          attributes: cell.style.attrs)
        cg.restoreGState()
        x += widths[j]
      }
      y += hs[i]
    }
  }
  func apply(to t: inout Item) {
    let fresh = t.box.size == .zero
    t.cells = self
    t.value = data.map { $0.map { $0.value }.joined(separator: " | ") }.joined(separator: "\n")
    t.box.size = size
    if fresh { t.box = t.box.offsetBy(dx: -t.box.width / 2, dy: -t.box.height / 2) }
  }
}

enum Lists {
  static let pattern = "^([\\t ]*)([•☐☑]|[0-9]+\\.)[\\t ]+"
  static func apply(
    _ string: NSMutableAttributedString, range: NSRange, prefix: String,
    attributes: [NSAttributedString.Key: Any]
  ) -> NSRange {
    let body = string.string as NSString
    let lines = body.paragraphRange(for: range)
    var cursor = lines.location
    var starts = [NSRange]()
    repeat {
      let para = body.paragraphRange(for: NSRange(location: cursor, length: 0))
      let part = body.substring(with: para) as NSString
      let match = part.range(of: pattern, options: .regularExpression)
      let indent = part.range(of: "^[\\t ]*", options: .regularExpression).length
      starts.append(
        NSRange(
          location: cursor + indent,
          length: match.location == NSNotFound ? 0 : max(0, match.length - indent)))
      if para.length == 0 { break }
      cursor = NSMaxRange(para)
    } while cursor < NSMaxRange(lines)
    var delta = 0
    for (i, r) in starts.enumerated().reversed() {
      let value = prefix == "#" ? "\(i+1). " : prefix
      let attrs =
        r.location < string.length
        ? string.attributes(at: r.location, effectiveRange: nil) : attributes
      string.replaceCharacters(in: r, with: NSAttributedString(string: value, attributes: attrs))
      delta += value.utf16.count - r.length
    }
    return NSRange(location: lines.location, length: max(0, lines.length + delta))
  }
}
