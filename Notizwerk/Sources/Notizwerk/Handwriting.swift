import SwiftUI

// Recognised handwriting, waiting to be checked.
struct Transcript: Identifiable {
  let id = UUID()
  var page: UUID, strokes: [Item], text: String
}
extension Board {
  // Highlighter strokes only disturb reading and stay where they are.
  var handwriting: [Item] { selected.filter { $0.isStroke && $0.kind != .marker } }
  func transcribe() {
    finishInline()
    guard !scanning, !privacy else { return }
    guard !readOnly else {
      refuse()
      return
    }
    let strokes = handwriting
    guard !strokes.isEmpty else { return }
    // Dark and plain reads best, whatever the pen looked like.
    let plain = strokes.map { old in
      var t = old
      t.ink.color = "000000"
      t.ink.gradient = false
      t.ink.tip = nil
      t.ink.nib = nil
      return t
    }
    let area = strokes.reduce(CGRect.null) { $0.union($1.bounds) }.insetBy(dx: -16, dy: -16)
    guard let image = Self.picture(plain, Paint(assets), area) else { return }
    let id = page.id
    scanning = true
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let result = Result { try Board.read(image).joined(separator: "\n") }
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.scanning = false
        guard self.page.id == id, !self.privacy else { return }
        switch result {
        case .success(let text) where !text.isEmpty:
          self.transcript = Transcript(page: id, strokes: strokes, text: text)
        case .success:
          self.error = "In der Auswahl wurde keine Schrift erkannt."
        case .failure(let e):
          self.error = "Die Schrift konnte nicht erkannt werden. " + e.localizedDescription
        }
      }
    }
  }
  // Text in size and colour of the strokes, in their place or next to it. One undo step.
  func applyTranscript(_ t: Transcript, _ text: String, replace: Bool) {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    // Only exactly the strokes that were read may go.
    let ids = Set(t.strokes.map(\.id))
    let now = page.items.filter { ids.contains($0.id) && page.visible($0) }
    guard page.id == t.page, now == t.strokes else {
      error = "Seite oder Striche haben sich geändert. Nichts wurde ersetzt, bitte erneut erkennen."
      return
    }
    guard !readOnly else {
      refuse()
      return
    }
    let area = t.strokes.reduce(CGRect.null) { $0.union($1.bounds) }
    let colors = Dictionary(t.strokes.map { ($0.ink.color, 1) }, uniquingKeysWith: +)
    var item = Item(kind: .text, ink: ink, value: text)
    item.ink.color = colors.max { ($0.value, $0.key) < ($1.value, $1.key) }!.key
    item.ink.width = min(120, max(10, area.height / Double(text.components(separatedBy: "\n").count) / 1.25))
    item.face = face
    let measured = (text as NSString).size(withAttributes: item.attributes)
    item.box = CGRect(
      origin: area.origin,
      size: CGSize(width: ceil(measured.width) + 8, height: ceil(measured.height) + 8))
    if !replace {
      item.box.origin.x = area.maxX + 16
      if page.paper != .free && item.box.maxX > page.paper.size.width {
        item.box.origin = CGPoint(x: area.minX, y: area.maxY + 8)
      }
    }
    item = newItem(item)
    item.layer = t.strokes[0].layer
    item.hidden = t.strokes.contains { $0.hidden }
    edit { s in
      if replace {
        // The text takes the place of the strokes in the stacking order too.
        let index = s.items.firstIndex { ids.contains($0.id) } ?? s.items.count
        s.items.removeAll { ids.contains($0.id) }
        s.items.insert(item, at: min(index, s.items.count))
      } else {
        s.items.append(item)
      }
    }
    tool = .select
    selection = [item.id]
  }
}
