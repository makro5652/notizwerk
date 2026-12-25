import SwiftUI

// Coordinates are in page points, with the origin at the top left.
// axis is the common horizontal math axis for operators and fraction bars.
struct MathBox {
  let width: CGFloat, height: CGFloat, axis: CGFloat
  let paint: (CGPoint, NSColor) -> Void
  var size: CGSize { CGSize(width: width, height: height) }
  typealias Child = (box: MathBox, x: CGFloat, y: CGFloat)

  static func group(_ children: [Child], _ width: CGFloat, _ height: CGFloat, _ axis: CGFloat)
    -> MathBox
  {
    MathBox(width: width, height: height, axis: axis) { at, color in
      for (b, x, y) in children { b.paint(CGPoint(x: at.x + x, y: at.y + y), color) }
    }
  }
  static func glyph(_ text: String, _ size: CGFloat, italic: Bool = false) -> MathBox {
    let font =
      NSFont(name: italic ? "TimesNewRomanPS-ItalicMT" : "TimesNewRomanPSMT", size: size)
      ?? NSFont.systemFont(ofSize: size)
    let w = (text as NSString).size(withAttributes: [.font: font]).width
    let inset = size * (italic ? 0.065 : 0.03)
    return MathBox(
      width: w + 2 * inset, height: font.ascender - font.descender + font.leading,
      axis: font.ascender - size * 0.26
    ) { at, color in
      (text as NSString).draw(
        at: CGPoint(x: at.x + inset, y: at.y),
        withAttributes: [.font: font, .foregroundColor: color])
    }
  }
  static func row(_ parts: [MathBox], gap: CGFloat = 0) -> MathBox {
    let axis = parts.map(\.axis).max() ?? 0
    let h = axis + (parts.map { $0.height - $0.axis }.max() ?? 0)
    var x: CGFloat = 0
    let items: [Child] = parts.map { b in
      defer { x += b.width + gap }
      return (b, x, axis - b.axis)
    }
    return group(items, max(0, x - gap), h, axis)
  }
  static func line(_ p: [CGPoint], _ thickness: CGFloat, _ at: CGPoint, _ color: NSColor) {
    let path = NSBezierPath()
    for (i, q) in p.enumerated() {
      let point = CGPoint(x: at.x + q.x, y: at.y + q.y)
      if i == 0 { path.move(to: point) } else { path.line(to: point) }
    }
    path.lineWidth = thickness
    color.setStroke()
    path.stroke()
  }
  func over(_ lower: MathBox, _ em: CGFloat) -> MathBox {
    let width = max(self.width, lower.width) + em * 0.42
    let axis = self.height + em * 0.1
    let y = axis + em * 0.1
    let body = Self.group(
      [(self, (width - self.width) / 2, 0), (lower, (width - lower.width) / 2, y)], width,
      y + lower.height, axis)
    return MathBox(width: width, height: body.height, axis: axis) { at, color in
      body.paint(at, color)
      Self.line(
        [.init(x: em * 0.06, y: axis), .init(x: width - em * 0.06, y: axis)], em * 0.055, at, color)
    }
  }
  func radical(_ em: CGFloat, index: MathBox? = nil) -> MathBox {
    let x = max(0, (index?.width ?? 0) - em * 0.28)
    let w = x + em * 0.72 + width + em * 0.1
    let h = height + em * 0.19
    return MathBox(width: w, height: h, axis: axis + em * 0.19) { at, color in
      self.paint(.init(x: at.x + x + em * 0.72, y: at.y + em * 0.19), color)
      index?.paint(at, color)
      Self.line(
        [
          .init(x: x, y: h * 0.6), .init(x: x + em * 0.15, y: h * 0.53),
          .init(x: x + em * 0.32, y: h * 0.93), .init(x: x + em * 0.62, y: em * 0.06),
          .init(x: w, y: em * 0.06),
        ], em * 0.055, at, color)
    }
  }
  func scripts(_ upper: MathBox?, _ lower: MathBox?, limits: Bool = false) -> MathBox {
    let w = max(upper?.width ?? 0, lower?.width ?? 0)
    let total = limits ? max(w, width) : width + w
    let top = max(0, (upper?.height ?? 0) - (limits ? 0 : axis * 0.64))
    let bottom = top + (limits ? height : max(axis + height * 0.16, height * 0.64))
    var items: [Child] = [(self, (limits ? (total - width) / 2 : 0), top)]
    if let upper { items.append((upper, limits ? (total - upper.width) / 2 : width, 0)) }
    if let lower { items.append((lower, limits ? (total - lower.width) / 2 : width, bottom)) }
    return Self.group(items, total, max(top + height, bottom + (lower?.height ?? 0)), top + axis)
  }
  static func matrix(_ rows: [[MathBox]], _ em: CGFloat) -> MathBox {
    let n = rows.map(\.count).max() ?? 0
    var widths = Array(repeating: CGFloat(0), count: n)
    for row in rows { for (i, b) in row.enumerated() { widths[i] = max(widths[i], b.width) } }
    var y: CGFloat = 0
    var items = [Child]()
    for row in rows {
      let r = Self.row(row)
      var x: CGFloat = 0
      for (i, b) in row.enumerated() {
        items.append((b, x + (widths[i] - b.width) / 2, y + r.axis - b.axis))
        x += widths[i] + em * 0.6
      }
      y += r.height + em * 0.2
    }
    let h = y - em * 0.2
    return group(items, widths.reduce(0, +) + CGFloat(n - 1) * em * 0.6, h, h / 2)
  }
}
struct MathError: LocalizedError {
  var errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

struct FormulaParser {
  private final class Cached: NSObject {
    var box: MathBox
    init(_ box: MathBox) { self.box = box }
  }
  private static let cache: NSCache<NSString, Cached> = {
    let c = NSCache<NSString, Cached>()
    c.countLimit = 256
    return c
  }()
  static func layout(_ source: String, size: CGFloat) throws -> MathBox {
    let key = ("\(size)|" + source) as NSString
    if let existing = cache.object(forKey: key) { return existing.box }
    let result = try parse(source, size: size)
    cache.setObject(Cached(result), forKey: key)
    return result
  }
  private static let symbols = [
    "times": "×", "cdot": "·", "div": "÷", "plusminus": "±", "minusplus": "∓", "+-": "±", "-+": "∓",
    "<=": "≤", ">=": "≥", "<>": "≠", "!=": "≠", "approx": "≈", "neq": "≠", "le": "≤", "ge": "≥",
    "equiv": "≡",
    "infinity": "∞", "infty": "∞", "in": "∈", "notin": "∉", "subset": "⊂", "union": "∪",
    "intersection": "∩",
    "rightarrow": "→", "leftarrow": "←", "leftrightarrow": "↔", "->": "→", "=>": "⇒",
    "partial": "∂", "nabla": "∇",
    "setR": "ℝ", "setN": "ℕ", "setZ": "ℤ", "setQ": "ℚ", "setC": "ℂ", "sum": "∑", "prod": "∏",
    "int": "∫", "lim": "lim", "-": "−", "*": "·",
    "%alpha": "α", "%beta": "β", "%gamma": "γ", "%delta": "δ", "%epsilon": "ε", "%zeta": "ζ",
    "%eta": "η", "%theta": "θ", "%iota": "ι", "%kappa": "κ", "%lambda": "λ", "%mu": "μ", "%nu": "ν",
    "%xi": "ξ", "%omicron": "ο", "%pi": "π", "%rho": "ρ", "%sigma": "σ", "%tau": "τ",
    "%upsilon": "υ", "%phi": "φ", "%chi": "χ", "%psi": "ψ", "%omega": "ω", "pi": "π",
  ]
  private var tokens: [String] = []
  private var pos = 0
  private var current: String { pos < tokens.count ? tokens[pos] : "" }
  private mutating func take() -> String {
    defer { pos += 1 }
    return current
  }
  static func parse(_ source: String, size: CGFloat) throws -> MathBox {
    guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw MathError("Term eingeben")
    }
    guard source.utf8.count <= 4096 else { throw MathError("Der Term ist zu lang.") }
    var parser = FormulaParser()
    let pattern = #""[^"]*"|%?[A-Za-z]+|[0-9]+(?:[.,][0-9]+)?|##|<=|>=|<>|!=|\+-|-\+|->|=>|\S"#
    let regex = try NSRegularExpression(pattern: pattern)
    parser.tokens = regex.matches(in: source, range: NSRange(source.startIndex..., in: source)).map
    { (source as NSString).substring(with: $0.range) }
    parser.tokens.removeAll { $0 == "left" || $0 == "right" }
    guard parser.tokens.count <= 512 else { throw MathError("Bitte den Term aufteilen.") }
    let value = try parser.sequence(size, 0)
    guard parser.current.isEmpty else {
      throw MathError("Unerwartetes Zeichen „" + parser.current + "“")
    }
    guard value.width < 20000, value.height < 20000 else {
      throw MathError("Die Formel ist zu groß.")
    }
    return value
  }
  private mutating func sequence(_ em: CGFloat, _ depth: Int) throws -> MathBox {
    var rows = [[MathBox]]()
    var parts = [MathBox]()
    while !["", "}", ")", "]", "#", "##"].contains(current) {
      if current == "newline" {
        guard !parts.isEmpty else { throw MathError("Leere Formelzeile") }
        _ = take()
        rows.append([.row(parts)])
        parts = []
        continue
      }
      var base = try term(em, depth)
      if current == "over" {
        _ = take()
        let denominator = try term(em, depth)
        base = base.over(denominator, em)
      }
      parts.append(base)
    }
    guard !parts.isEmpty else { throw MathError("Ein Ausdruck fehlt.") }
    if rows.isEmpty { return .row(parts) }
    rows.append([.row(parts)])
    return .matrix(rows, em)
  }
  private mutating func term(_ em: CGFloat, _ depth: Int) throws -> MathBox {
    let limits = ["sum", "prod", "int", "lim"].contains(current)
    let base = try atom(em, depth)
    var upper: MathBox?
    var lower: MathBox?
    while ["^", "_", "sup", "sub", "from", "to"].contains(current) {
      let up = ["^", "sup", "to"].contains(take())
      guard up ? upper == nil : lower == nil else {
        throw MathError("Doppelter Index. Bitte mit { } gruppieren.")
      }
      let arg = try atom(max(6, em * 0.68), depth + 1)
      if up { upper = arg } else { lower = arg }
    }
    return upper == nil && lower == nil ? base : base.scripts(upper, lower, limits: limits)
  }
  private mutating func atom(_ em: CGFloat, _ depth: Int) throws -> MathBox {
    guard depth < 36 else { throw MathError("Zu viele verschachtelte Gruppen.") }
    guard
      !["", "}", ")", "]", "#", "##", "^", "_", "over", "from", "to", "sup", "sub", "newline"]
        .contains(current)
    else { throw MathError("Ein Ausdruck fehlt.") }
    let word = take()

    if let close = ["{": "}", "(": ")", "[": "]"][word] {
      let content = try sequence(em, depth + 1)
      guard current == close else { throw MathError("„" + close + "“ fehlt.") }
      _ = take()
      if word == "{" { return content }
      let scale = max(em, content.height * 0.95)
      return .row([.glyph(word, scale), content, .glyph(close, scale)])
    }
    if word == "frac" {
      let numerator = try atom(em, depth + 1)
      return try numerator.over(atom(em, depth + 1), em)
    }
    if word == "sqrt" || word == "nroot" {
      let index = word == "nroot" ? try atom(max(6, em * 0.55), depth + 1) : nil
      return try atom(em, depth + 1).radical(em, index: index)
    }
    if word == "matrix" || word == "stack" {
      guard current == "{" else { throw MathError("Nach " + word + " fehlt { … }.") }
      _ = take()
      var rows = [[MathBox]]()
      var row = [MathBox]()
      while true {
        row.append(try sequence(em, depth + 1))
        if current == "#" && word == "matrix" {
          _ = take()
          continue
        }
        if let n = rows.first?.count, n != row.count {
          throw MathError("Die Matrixzeilen brauchen gleich viele Spalten.")
        }
        rows.append(row)
        row = []
        if current == "}" {
          _ = take()
          break
        }
        guard current == "##" || (current == "#" && word == "stack") else {
          throw MathError("„}“ fehlt.")
        }
        _ = take()
      }
      return .matrix(rows, em)
    }
    if word.hasPrefix("\"") {
      guard word.count >= 2 else { throw MathError("Anführungszeichen schließen.") }
      return .glyph(String(word.dropFirst().dropLast()), em)
    }
    if word.hasPrefix("%"), let symbol = Self.symbols[word.lowercased()] {
      return .glyph(word == word.uppercased() ? symbol.uppercased() : symbol, em)
    }
    let mapped = Self.symbols[word] ?? word
    let padded = [
      "=", "+", "−", "×", "·", "÷", "±", "∓", "≤", "≥", "<", ">", "≠", "≈", "→", "↔", "⇒", "∈",
    ].contains(mapped)
    return .glyph(
      padded ? " " + mapped + " " : mapped, ["sum", "prod", "int"].contains(word) ? em * 1.5 : em,
      italic: word.count == 1 && word.first?.isLetter == true)
  }
}

struct EquationDraft: Identifiable {
  let id = UUID()
  let page: UUID
  let original: Item?
  let center: CGPoint
}
extension Board {
  func formula(_ old: Item? = nil) {
    finishInline()
    equation = EquationDraft(
      page: page.id, original: old,
      center: old.map { CGPoint(x: $0.box.midX, y: $0.box.midY) } ?? middle)
  }
  func commitFormula(_ draft: EquationDraft, source: String, size: CGFloat) throws {
    guard draft.page == page.id else { throw MathError("Seite gewechselt.") }
    let result = try FormulaParser.parse(source, size: size)
    var t = draft.original ?? Item(kind: .text, ink: ink)
    t.formula = true
    t.value = source
    t.ink.width = size
    t.box = CGRect(
      x: draft.center.x - result.width / 2, y: draft.center.y - result.height / 2,
      width: result.width, height: result.height)
    if draft.original == nil && page.paper != .free {
      let paper = page.paper.size
      guard result.width <= paper.width - 16, result.height <= paper.height - 16 else {
        throw MathError(
          "Formel zu groß für dieses Blatt. Schriftgröße verringern oder mit newline umbrechen.")
      }
      t.box.origin.x = min(max(8, t.box.minX), paper.width - result.width - 8)
      t.box.origin.y = min(max(8, t.box.minY), paper.height - result.height - 8)
    }
    if let old = draft.original {
      guard let i = page.items.firstIndex(where: { $0.id == old.id && !$0.locked }) else {
        throw MathError("Formel nicht verfügbar.")
      }
      edit { $0.items[i] = t }
      selection = [t.id]
    } else {
      insert(t)
    }
    equation = nil
    canvas?.window?.makeFirstResponder(canvas)
  }
}
