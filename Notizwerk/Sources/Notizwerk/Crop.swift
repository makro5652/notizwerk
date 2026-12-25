import SwiftUI

struct CropDraft: Equatable {
  var page: UUID, id: UUID, unit: CGRect
}
// Which sides of the chosen part follow the pointer. None: the whole part moves.
struct CropGrip {
  var x: Int, y: Int, from: CGPoint, rect: CGRect
}
extension Item {
  static let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
  // Where the whole picture lies, in the coordinates of box before rotating and scaling.
  var pictureBox: CGRect {
    let c = crop ?? Item.whole
    let (w, h) = (box.width / c.width, box.height / c.height)
    return CGRect(x: box.minX - c.minX * w, y: box.minY - c.minY * h, width: w, height: h)
  }
  private func part(_ unit: CGRect) -> CGRect {
    let f = pictureBox
    return CGRect(
      x: f.minX + unit.minX * f.width, y: f.minY + unit.minY * f.height,
      width: unit.width * f.width, height: unit.height * f.height)
  }
  // What stays visible keeps its place on the sheet, annotations keep their place on the picture.
  mutating func crop(to unit: CGRect) {
    let r = part(unit)
    let center = r.center.applying(transform)
    let (dx, dy) = (box.minX - r.minX, box.minY - r.minY)
    for key in (marks ?? [:]).keys {
      for i in marks![key]!.indices { marks![key]![i].box = marks![key]![i].box.offsetBy(dx: dx, dy: dy) }
    }
    box = CGRect(
      x: center.x - r.width / 2, y: center.y - r.height / 2, width: r.width, height: r.height)
    crop = unit == Item.whole ? nil : unit
  }
}
extension Board {
  // The picture that is being cropped right now.
  var cropping: (item: Item, unit: CGRect)? {
    guard let d = cropDraft, d.page == page.id, !privacy, !readOnly,
      let item = selected.first(where: { $0.id == d.id })
    else { return nil }
    return (item, d.unit)
  }
  func startCrop(_ item: Item) {
    finishInline()
    guard !readOnly else {
      refuse()
      return
    }
    guard Paint.upright(assets.appendingPathComponent(item.asset)) != nil else {
      error = "Dieses Bild lässt sich nicht zuschneiden."
      return
    }
    tool = .select
    selection = [item.id]
    cropDraft = CropDraft(page: page.id, id: item.id, unit: item.crop ?? Item.whole)
    canvas?.needsDisplay = true
  }
  func finishCrop() {
    if let c = cropping, c.unit != (c.item.crop ?? Item.whole) {
      changeMedia(c.item.id) { $0.crop(to: c.unit) }
    }
    cropDraft = nil
    canvas?.needsDisplay = true
  }
}
extension Canvas {
  // The whole picture and the chosen part, both before rotating and scaling.
  private func cropFrames(_ item: Item, _ unit: CGRect) -> (whole: Item, full: CGRect, part: CGRect) {
    var whole = item
    whole.crop(to: Item.whole)
    let f = whole.box
    return (
      whole, f,
      CGRect(
        x: f.minX + unit.minX * f.width, y: f.minY + unit.minY * f.height,
        width: unit.width * f.width, height: unit.height * f.height))
  }
  private func handles(_ r: CGRect) -> [(x: Int, y: Int, point: CGPoint)] {
    [(-1, -1), (0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0)].map {
      (
        $0.0, $0.1,
        CGPoint(x: r.midX + CGFloat($0.0) * r.width / 2, y: r.midY + CGFloat($0.1) * r.height / 2)
      )
    }
  }
  private func unitPoint(_ p: CGPoint, _ whole: Item, _ f: CGRect) -> CGPoint {
    let q = p.applying(whole.transform.inverted())
    return CGPoint(x: (q.x - f.minX) / f.width, y: (q.y - f.minY) / f.height)
  }
  func gripCrop(_ p: CGPoint) -> CropGrip? {
    guard let c = m.cropping else { return nil }
    let (whole, f, r) = cropFrames(c.item, c.unit)
    #if os(macOS)
      let reach = 10.0
    #else
      let reach = 24.0
    #endif
    let near = handles(r).map { h in
      let a = h.point.applying(whole.transform)
      return (h: h, d: hypot(p.x - a.x, p.y - a.y) * m.scale)
    }.min { $0.d < $1.d }
    let from = unitPoint(p, whole, f)
    if let near, near.d <= reach {
      return CropGrip(x: near.h.x, y: near.h.y, from: from, rect: c.unit)
    }
    return c.unit.contains(from) ? CropGrip(x: 0, y: 0, from: from, rect: c.unit) : nil
  }
  func dragCrop(_ p: CGPoint) {
    guard let grip = cropGrip, let c = m.cropping else { return }
    let (whole, f, _) = cropFrames(c.item, c.unit)
    let q = unitPoint(p, whole, f)
    let (dx, dy) = (q.x - grip.from.x, q.y - grip.from.y)
    var r = grip.rect
    if grip.x == 0 && grip.y == 0 {
      r.origin.x = min(max(0, r.minX + dx), 1 - r.width)
      r.origin.y = min(max(0, r.minY + dy), 1 - r.height)
    } else {
      // One side of the chosen part, at least a twentieth of the picture wide.
      func side(_ which: Int, _ low: CGFloat, _ high: CGFloat, _ delta: CGFloat) -> (CGFloat, CGFloat) {
        let least = min(0.05, high - low)
        if which < 0 { return (min(max(0, low + delta), high - least), high) }
        if which > 0 { return (low, max(min(1, high + delta), low + least)) }
        return (low, high)
      }
      let x = side(grip.x, r.minX, r.maxX, dx)
      let y = side(grip.y, r.minY, r.maxY, dy)
      r = CGRect(x: x.0, y: y.0, width: x.1 - x.0, height: y.1 - y.0)
    }
    m.cropDraft?.unit = r
    needsDisplay = true
  }
  func paintCrop(_ c: CGContext, _ item: Item, _ unit: CGRect) {
    let (whole, f, r) = cropFrames(item, unit)
    let z = m.scale
    c.saveGState()
    defer { c.restoreGState() }
    var t = whole.transform
    c.addPath(CGPath(rect: f, transform: &t))
    c.addPath(CGPath(rect: r, transform: &t))
    c.setFillColor(NSColor.black.withAlphaComponent(0.5).cgColor)
    c.fillPath(using: .evenOdd)
    let blue = NSColor(hex: "087FE8").cgColor
    c.setStrokeColor(blue)
    c.setLineWidth(2 / z)
    c.addPath(CGPath(rect: r, transform: &t))
    c.strokePath()
    c.setFillColor(NSColor.white.cgColor)
    c.setLineWidth(1.5 / z)
    for h in handles(r) {
      let a = h.point.applying(t)
      let box = CGRect(x: a.x - 6 / z, y: a.y - 6 / z, width: 12 / z, height: 12 / z)
      c.fill(box)
      c.stroke(box)
    }
  }
}
