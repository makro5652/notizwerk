import SwiftUI

// Heading of a new page like in OneNote: a title that names the page, and the date below.
enum Heading {
  static let key = "NWSeitenkopf"
  static let title = "title", date = "date"
  static let left = 40.0
  static func text(_ now: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "de_DE")
    f.dateFormat = "EEEE, d. MMMM yyyy"
    return f.string(from: now)
  }
}
extension Sheet {
  var titleItem: Item? { items.first { $0.role == Heading.title } }
  // Nothing on it but an unchanged heading.
  var onlyHeading: Bool { items.allSatisfy { $0.role != nil } }
  mutating func setTitle(_ text: String) {
    guard let i = items.firstIndex(where: { $0.role == Heading.title }), items[i].value != text else { return }
    items[i].value = text
    items[i].rich = nil
    items[i].box.size = items[i].titleSize(items[i].styled)
    clearDate()
  }
  // A title over several lines pushes the date down.
  mutating func clearDate() {
    guard let t = titleItem, let i = items.firstIndex(where: { $0.role == Heading.date }) else { return }
    let hidden = items[i].box.minY < t.box.maxY + 8 && items[i].box.maxY > t.box.minY
    if hidden { items[i].box.origin.y = t.box.maxY + 8 }
  }
}
extension Item {
  // The whole line belongs to the title, also while it is empty.
  func titleSize(_ text: NSAttributedString) -> CGSize {
    let width = textWidth ?? 400
    return CGSize(width: width, height: max(ink.width * 1.4, Item.textSize(text, width).height))
  }
}
extension Board {
  func headed(_ sheet: Sheet, _ now: Date = .now) -> Sheet {
    guard headings else { return sheet }
    var s = sheet
    let width = s.paper == .free ? 700 : s.paper.size.width - 2 * Heading.left
    var title = Item(kind: .text, box: CGRect(x: Heading.left, y: 30, width: width, height: 17))
    title.role = Heading.title
    title.ink.width = 12
    title.bold = true
    title.textWidth = width
    var date = Item(kind: .text, value: Heading.text(now))
    date.role = Heading.date
    date.ink.color = "5F6875"
    date.ink.width = 9
    date.box = CGRect(origin: CGPoint(x: Heading.left, y: title.box.maxY + 8), size: Item.textSize(date.styled, width))
    s.items = [title, date] + s.items
    if s.name == Sheet().name { s.name = date.value }
    return s
  }
  func editTitle() {
    guard let t = page.titleItem, !readOnly, !focusMode, !privacy else { return }
    let before = (tool, ribbon)
    beginWord(t)
    beforeTitle = before
  }
  // Fingers move the sheet, but a tap on the title opens it.
  func tapTitle(_ p: CGPoint) {
    if let t = page.titleItem, page.visible(t), !t.locked, t.hit(p, 8 / scale) { editTitle() }
  }
  // Belongs to the same undo step as the typing.
  func nameFromTitle() {
    guard let t = page.titleItem else { return }
    page.clearDate()
    let name = String((t.value.split(whereSeparator: \.isNewline).first ?? "").trimmingCharacters(in: .whitespaces).prefix(150))
    guard !name.isEmpty, name != page.name else { return }
    if let c = page.course, !(c.original && c.tag.staff) {
      if c.tag.writable && !c.tag.fixed { course("renameNode", page.id, ["title": name]) }
      return
    }
    page.name = name
    lib.relabel(page.id, name)
    changed()
  }
}
