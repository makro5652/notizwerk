import SwiftUI
import PDFKit

extension Item {
  var media: Bool { kind == .image || (kind == .pdf && pdfCount != nil) }
  var mediaMatrix: CGAffineTransform { transform.translatedBy(x: box.minX, y: box.minY) }
  func localMark(_ t: Item) -> Item {
    let inv = mediaMatrix.inverted()
    var mark = t
    mark.points = t.points.map { CGPoint(x: $0.x + t.box.minX, y: $0.y + t.box.minY).applying(inv) }
    mark.ink.width /= max(0.001, sqrt(abs((sx ?? 1) * (sy ?? 1))))
    mark.finish()
    return mark
  }
}
extension Board {
  var annotated: Item? {
    guard let id = annotationID else { return nil }
    return page.items.first {
      $0.id == id && !$0.locked && page.visible($0) && (!privacy || !$0.hidden)
    }
  }
  func annotate(_ item: Item) {
    annotationID = item.id
    selection = []
    tool = .pen
    ribbon = "Zeichnen"
    focusMedia(item)
  }
  func focusMedia(_ item: Item) {
    guard let size = canvas?.bounds.size else { return }
    let b = item.bounds
    scale = min(12, max(0.001, min((size.width - 90) / b.width, (size.height - 85) / b.height)))
    offset = CGPoint(x: size.width / 2 - b.midX * scale, y: size.height / 2 - b.midY * scale)
  }
  func endMarks() {
    if let t = annotated { selection = [t.id] }
    annotationID = nil
    tool = .select
  }
  func changeMedia(_ id: UUID, _ update: (inout Item) -> Void) {
    edit { s in if let i = s.items.firstIndex(where: { $0.id == id }) { update(&s.items[i]) } }
  }
  func pdfStep(_ item: Item, _ amount: Int) {
    let next = item.index + amount
    guard (1...(item.pdfCount ?? 1)).contains(next) else { return }
    changeMedia(item.id) { $0.index = next }
  }
  func resizeMedia(_ item: Item, _ factor: Double) {
    guard item.bounds.width * factor >= 10, item.bounds.width * factor < 100000 else { return }
    changeMedia(item.id) { $0 = item.around(item.box.center, factor: factor) }
  }
  func resolvePDF(_ embedded: Bool) {
    guard !incoming.isEmpty else { return }
    let request = incoming.removeFirst()
    if let i = lib.pages.firstIndex(where: { $0.id == request.pageID }), i != current { go(i) }
    do { try load(request.url, at: request.point, embedded: embedded) } catch {
      self.error = error.localizedDescription
    }
  }
}
struct PendingPDF {
  let url: URL, pageID: UUID, point: CGPoint
}
