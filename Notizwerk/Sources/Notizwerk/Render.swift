import ImageIO
import SwiftUI
import PDFKit

final class Paint {
  let images = NSCache<NSString, NSImage>(), pdfs = NSCache<NSString, PDFDocument>()
  let brushes = NSCache<NSUUID, BrushGeometry>()
  let assets: URL
  // On screen, finished brush strokes are reused as images. Exports always stay vector based.
  let screen: Bool
  var drafting = false
  static let marker = 0.45  // Opacity of the highlighter.
  init(_ url: URL, screen: Bool = false, megabytes: Int = 256) {
    assets = url
    self.screen = screen
    brushes.totalCostLimit = (screen ? megabytes : 32) * 1024 * 1024
    images.countLimit = 28
    pdfs.countLimit = 6
  }
  func cached(_ asset: String) -> NSImage? {
    if let i = images.object(forKey: asset as NSString) { return i }
    guard let i = NSImage(contentsOf: assets.appendingPathComponent(asset)) else { return nil }
    images.setObject(i, forKey: asset as NSString)
    return i
  }
  // Upright like on screen, whatever the camera noted in the file.
  static func upright(_ url: URL) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(
      source, 0,
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 16384,
      ] as CFDictionary)
  }
  // A cropped picture is cut before drawing, so exports do not carry what was removed.
  func picture(_ t: Item) -> NSImage? {
    guard let crop = t.crop else { return cached(t.asset) }
    let key = "\(t.asset)|\(crop.minX),\(crop.minY),\(crop.width),\(crop.height)" as NSString
    if let i = images.object(forKey: key) { return i }
    guard let whole = Self.upright(assets.appendingPathComponent(t.asset)) else { return nil }
    let (w, h) = (CGFloat(whole.width), CGFloat(whole.height))
    let part = CGRect(
      x: (crop.minX * w).rounded(), y: (crop.minY * h).rounded(),
      width: max(1, (crop.width * w).rounded()), height: max(1, (crop.height * h).rounded()))
    guard let cut = whole.cropping(to: part) else { return nil }
    let image = NSImage(cgImage: cut, size: part.size)
    images.setObject(image, forKey: key)
    return image
  }
  func pdf(_ asset: String) -> PDFDocument? {
    if let i = pdfs.object(forKey: asset as NSString) { return i }
    guard let i = PDFDocument(url: assets.appendingPathComponent(asset)) else { return nil }
    pdfs.setObject(i, forKey: asset as NSString)
    return i
  }
  func paper(_ grid: Grid, _ rect: CGRect, _ zoom: CGFloat, _ tint: String? = nil) {
    NSColor(hex: tint ?? "FFFFFF").setFill()
    rect.fill()
    guard grid != .plain else { return }
    var step = 5 * 72.0 / 25.4
    while step * zoom < 6 { step *= 5 }
    let startX = floor(rect.minX / step) * step
    let startY = floor(rect.minY / step) * step
    let path = NSBezierPath()
    NSColor(hex: grid == .dots ? "BBCBDD" : "D9E3ED").set()
    if grid == .dots {
      for x in stride(from: startX, through: rect.maxX, by: step) {
        for y in stride(from: startY, through: rect.maxY, by: step) {
          path.appendOval(in: CGRect(x: x - 0.65, y: y - 0.65, width: 1.3, height: 1.3))
        }
      }
      path.fill()
    } else {
      if grid == .squares {
        for x in stride(from: startX, through: rect.maxX, by: step) {
          path.move(to: .init(x: x, y: rect.minY))
          path.line(to: .init(x: x, y: rect.maxY))
        }
      }
      for y in stride(from: startY, through: rect.maxY, by: step) {
        path.move(to: .init(x: rect.minX, y: y))
        path.line(to: .init(x: rect.maxX, y: y))
      }
      path.lineWidth = 0.5
      path.stroke()
    }
  }
  func label(_ str: String, _ p: CGPoint, _ size: CGFloat, _ color: NSColor, _ bold: Bool = false) {
    (str as NSString).draw(
      at: p,
      withAttributes: [
        .font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular),
        .foregroundColor: color,
      ])
  }
  func drawPDF(_ t: Item, _ b: CGRect, _ c: CGContext) {
    if let pg = pdf(t.asset)?.page(at: t.index - 1)?.pageRef {
      c.clip(to: b)
      c.setFillColor(NSColor.white.cgColor)
      c.fill(b)
      c.translateBy(x: b.minX, y: b.maxY)
      c.scaleBy(x: 1, y: -1)
      c.concatenate(
        pg.getDrawingTransform(
          .cropBox, rect: CGRect(origin: .zero, size: b.size), rotate: 0,
          preserveAspectRatio: true))
      c.drawPDFPage(pg)
    } else {
      label("PDF fehlt", b.origin, 16, .red)
    }
  }
  func draw(_ t: Item, _ active: Bool = false) {
    let c = NSGraphicsContext.current!.cgContext
    let b = t.box
    c.saveGState()
    defer { c.restoreGState() }
    c.concatenate(t.transform)
    let col = NSColor(hex: t.ink.color)
    if t.media {
      c.saveGState()
      defer {
        c.restoreGState()
        c.clip(to: b)
        c.translateBy(x: b.minX, y: b.minY)
        for mark in t.marks?[t.index] ?? [] { draw(mark) }
      }
      if t.kind == .image {
        if let img = picture(t) {
          img.draw(
            in: b, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
            hints: nil)
        } else {
          label("Bild fehlt", b.origin, 16, .red)
        }
      } else {
        drawPDF(t, b, c)
      }
      return
    }
    if let fill = t.fill, let path = t.closedPath {
      c.addPath(path)
      c.setFillColor(NSColor(hex: fill).cgColor)
      c.fillPath()
    }
    switch t.kind {
    case .pdf: drawPDF(t, b, c)
    case .link where t.asset == Board.linkMark: break  // Part of the picture below.
    case .audio, .link, .file:
      c.clip(to: b)
      NSColor(hex: "E3F4F1").setFill()
      NSBezierPath(roundedRect: b, xRadius: 12, yRadius: 12).fill()
      let fg = NSColor(hex: "006E63")
      label(
        t.kind == .file ? "↧" : t.kind == .link ? "↗" : active ? "Ⅱ" : "▶",
        CGPoint(x: b.minX + 14, y: b.midY - 13), 21, fg, true)
      label(
        t.kind == .file ? "ANHANG" : t.kind == .link ? (t.label == nil ? "WEBLINK" : "NOTIZWERK") : "AUDIO",
        CGPoint(x: b.minX + 49, y: b.minY + 9), 10, fg, true)
      label(t.label ?? t.value, CGPoint(x: b.minX + 49, y: b.minY + 25), 13, NSColor(hex: "143444"))
    case .text:
      if t.formula == true, let layout = try? FormulaParser.layout(t.value, size: t.ink.width) {
        layout.paint(b.origin, col)
      } else {
        if t.role == Heading.title {
          c.setFillColor(NSColor(hex: "BFC6D0").cgColor)
          c.fill(CGRect(x: b.minX, y: b.maxY + 2, width: b.width, height: 1))
        }
        // The sheet is light in every appearance, also the colour of its links.
        inLight {
          if let w = t.textWidth {
            t.styled.draw(
              with: CGRect(origin: b.origin, size: CGSize(width: w, height: b.height)),
              options: [.usesLineFragmentOrigin, .usesFontLeading])
          } else {
            t.styled.draw(at: b.origin)
          }
        }
      }
    case .table: (t.cells ?? CellGrid(t)).draw(in: b)
    case .frame:
      c.setLineDash(phase: 0, lengths: [7, 5])
      c.setStrokeColor(NSColor.systemTeal.cgColor)
      c.stroke(b, width: 1)
    default:
      c.translateBy(x: b.minX, y: b.minY)
      // Everything that is more than a line of constant width.
      if t.kind == .pen, t.ink.tip != nil || t.ink.nib == "pencil" || t.varies {
        let id = t.id as NSUUID
        let brush: BrushGeometry
        if let cached = brushes.object(forKey: id), cached.matches(t) {
          brush = cached
        } else {
          brush = BrushGeometry(t)
          brushes.setObject(brush, forKey: id, cost: brush.cost)
        }
        let m = c.ctm
        let before = brush.pictureCost
        let scale = sqrt(abs(m.a * m.d - m.b * m.c))
        // Handwriting stays sharp as an outline. Only the elaborate brushes become images.
        if !drafting, screen ? t.ink.tip != nil || brush.painterly : brush.painterly,
          let (image, area) = brush.screenImage(
            b.size, scale: screen ? scale : max(3, scale), always: !screen)
        {
          if brush.pictureCost != before {
            brushes.setObject(brush, forKey: id, cost: brush.cost + brush.pictureCost)
          }
          c.interpolationQuality = .high
          c.draw(image, in: area)
        } else {
          brush.draw(c, b.size)
        }
        return
      }
      c.setLineCap(.round)
      c.setLineJoin(.round)
      c.setLineWidth(t.ink.width)
      c.setStrokeColor(col.cgColor)
      if t.kind == .marker {
        c.setAlpha(Self.marker)
        c.setBlendMode(.multiply)
      }
      let r = CGRect(origin: .zero, size: b.size)
      if t.kind == .rect {
        c.addRect(r)
      } else if t.kind == .oval {
        c.addEllipse(in: r)
      } else {
        let pts = t.filtered
        guard let p = pts.first, let q = pts.last else { return }
        if t.isStroke {
          c.addPath(StrokeCurve(pts).path)
        } else {
          c.addLines(between: pts)
        }
        if pts.count == 1 || (pts.count == 2 && p == q) {
          c.addLine(to: CGPoint(x: p.x + 0.01, y: p.y))
        }
        if t.kind == .arrow {
          let a = atan2(q.y - p.y, q.x - p.x)
          let l = max(12, t.ink.width * 4)
          for d in [-0.48, 0.48] {
            c.move(to: q)
            c.addLine(to: CGPoint(x: q.x - l * cos(a + d), y: q.y - l * sin(a + d)))
          }
        }
      }
      if t.ink.gradient,
        let g = CGGradient(
          colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
          colors: [col.cgColor, NSColor(hex: t.ink.end).cgColor] as CFArray, locations: nil)
      {
        c.replacePathWithStrokedPath()
        c.clip()
        c.drawLinearGradient(
          g, start: .zero, end: CGPoint(x: b.width, y: b.height),
          options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
      } else {
        c.strokePath()
      }
    }
  }
}
extension Board {
  func printRects(_ sheet: Sheet) -> [CGRect] { Self.printRects(sheet) }
  static func printRects(_ sheet: Sheet) -> [CGRect] {
    let frames = sheet.items.filter { sheet.visible($0) && $0.kind == .frame && !$0.hidden }.map {
      $0.box
    }
    if !frames.isEmpty { return frames }
    if sheet.paper != .free { return [CGRect(origin: .zero, size: sheet.paper.size)] }
    let b = sheet.extent
    return [b.isNull ? CGRect(origin: .zero, size: a4) : b.insetBy(dx: -18, dy: -18)]
  }
  func exportPDF(_ url: URL, _ pages: [Sheet], grid: Bool = true, flat: Bool = false) throws {
    // Links work inside the PDF if their target is part of it.
    let exported = Set(pages.map(\.id))
    let tree = outline
    func destination(_ value: String) -> String? {
      guard let id = NodeLink.target(value) else { return nil }
      if exported.contains(id) { return id.uuidString }
      return tree.treePages(id).lazy.map { self.lib.pages[$0].id }.first(where: exported.contains)?
        .uuidString
    }
    try Self.writePDF(url, pages, assets, grid: grid, flat: flat, destination: destination)
  }
  // Touches nothing of the open library, so it may run in the background.
  static func writePDF(
    _ url: URL, _ pages: [Sheet], _ assets: URL, grid: Bool = true, flat: Bool = false,
    picture: ((CGRect, [UUID]) -> Void)? = nil,
    destination: (String) -> String? = { _ in nil }
  ) throws {
    guard let c = CGContext(url as CFURL, mediaBox: nil, nil) else {
      throw CocoaError(.fileWriteUnknown)
    }
    let paint = Paint(assets)
    for s in pages {
      // In the browser an endless page keeps its size and starts with room to write.
      let endless = picture != nil && s.paper == .free
        && !s.items.contains { s.visible($0) && $0.kind == .frame && !$0.hidden }
      for (n, area) in printRects(s).enumerated() {
        let b = endless ? area.union(CGRect(origin: .zero, size: a4)) : area
        let shrink = min(1, 14_000 / max(b.width, b.height))
        var drawn = [UUID]()
        let size =
          endless ? CGSize(width: b.width * shrink, height: b.height * shrink)
          : (s.paper == .landscape || (s.paper == .free && b.width > b.height))
          ? Paper.landscape.size : a4
        var r = CGRect(origin: .zero, size: size)
        let data = NSData(bytes: &r, length: MemoryLayout<CGRect>.size)
        c.beginPDFPage([kCGPDFContextMediaBox as String: data] as CFDictionary)
        if n == 0 {
          c.addDestination(s.id.uuidString as CFString, at: CGPoint(x: 0, y: size.height))
        }
        func renderPage(_ c: CGContext) {
          c.saveGState()
          c.translateBy(x: 0, y: size.height)
          c.scaleBy(x: 1, y: -1)
          let z = min(size.width / b.width, size.height / b.height)
          c.translateBy(x: size.width / 2 - b.midX * z, y: size.height / 2 - b.midY * z)
          c.scaleBy(x: z, y: z)
          c.clip(to: b)
          NSGraphicsContext.saveGraphicsState()
          NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
          paint.paper(grid ? s.grid : .plain, b, z, s.tint)
          for t in s.items
          where s.visible(t) && !t.hidden && t.kind != .frame
            && b.intersects(t.bounds.insetBy(dx: -12, dy: -12))
          {
            // The browser finds every object by its mark and can leave it out.
            if picture != nil { CGPDFContextBeginTag(c, .span, [:] as CFDictionary) }
            paint.draw(t)
            if picture != nil { CGPDFContextEndTag(c) }
            drawn.append(t.id)
          }
          NSGraphicsContext.restoreGraphicsState()
          c.restoreGState()
        }
        if flat {
          guard
            let bitmap = CGContext(
              data: nil, width: Int(ceil(size.width * 3)), height: Int(ceil(size.height * 3)),
              bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
          else { throw CocoaError(.fileWriteUnknown) }
          bitmap.scaleBy(
            x: CGFloat(bitmap.width) / size.width, y: CGFloat(bitmap.height) / size.height)
          bitmap.setFillColor(NSColor.white.cgColor)
          bitmap.fill(r)
          renderPage(bitmap)
          guard let image = bitmap.makeImage() else { throw CocoaError(.fileWriteUnknown) }
          c.draw(image, in: r)
        } else {
          renderPage(c)
        }
        if !flat {
          let factor = min(size.width / b.width, size.height / b.height)
          for t in s.items
          where t.kind == .link && !t.hidden && s.visible(t) && t.bounds.intersects(b) {
            let part = t.bounds.intersection(b)
            let area = CGRect(
              x: size.width / 2 + (part.minX - b.midX) * factor,
              y: size.height / 2 - (part.maxY - b.midY) * factor, width: part.width * factor,
              height: part.height * factor)
            if let name = destination(t.value) {
              c.setDestination(name as CFString, for: area)
            } else if let u = URL(string: t.value), ["http", "https"].contains(u.scheme) {
              c.setURL(u as CFURL, for: area)
            }
          }
        }
        c.endPDFPage()
        picture?(b, drawn)
      }
    }
    c.closePDF()
    guard PDFDocument(url: url)?.pageCount == pages.reduce(0, { $0 + printRects($1).count }) else {
      throw CocoaError(.fileWriteUnknown)
    }
  }
  func export(_ pages: [Sheet], grid: Bool = true, flat: Bool = false, name: String? = nil) {
    guard !pages.isEmpty else { return }
    let name = (name ?? (pages.count == 1 ? pages[0].name : bookTitle(page.book)))
      .replacingOccurrences(of: "/", with: "-")
    saveFile(name + ".pdf", type: .pdf, reveal: true) { [self] url in
      let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString + ".pdf")
      defer { try? FileManager.default.removeItem(at: tmp) }
      try exportPDF(tmp, pages, grid: grid, flat: flat)
      try Data(contentsOf: tmp).write(to: url, options: .atomic)
    }
  }
}
