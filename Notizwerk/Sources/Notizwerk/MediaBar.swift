import SwiftUI

extension Desk {
  @ViewBuilder func mediaBar(_ item: Item) -> some View {
    if item.kind == .pdf {
      icon("chevron.left", "Vorheriges PDF-Blatt") { m.pdfStep(item, -1) }.disabled(item.index <= 1)
      Text("\(item.index) / \(item.pdfCount ?? 1)").monospacedDigit()
      icon("chevron.right", "Nächstes PDF-Blatt") { m.pdfStep(item, 1) }.disabled(
        item.index >= (item.pdfCount ?? 1))
    }
    if m.annotationID == nil {
      Button("Beschriften") { m.annotate(item) }.buttonStyle(.borderedProminent)
      if item.kind == .image { Button("Zuschneiden") { m.startCrop(item) } }
      icon("minus.magnifyingglass", "Objekt verkleinern") { m.resizeMedia(item, 0.8) }
      icon("plus.magnifyingglass", "Objekt vergrößern") { m.resizeMedia(item, 1.25) }
    } else {
      Text("Am Objekt zeichnen").fontWeight(.semibold)
      icon("minus", "Ansicht verkleinern") { m.zoom(0.8) }
      icon("plus", "Ansicht vergrößern") { m.zoom(1.25) }
      Button("Einpassen") { m.focusMedia(item) }
      Button("Fertig") { m.endMarks() }.buttonStyle(.borderedProminent)
    }
  }
}
