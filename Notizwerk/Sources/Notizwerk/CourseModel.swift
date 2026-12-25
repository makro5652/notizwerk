import CryptoKit
import SwiftUI

// Marks nodes and pages that belong to a course notebook on the server.
struct CourseTag: Codable, Equatable {
  var account: String, course: String, staff: Bool
  var area: String?  // library, prep or student. Missing on the notebook and the list of students.
  var owner: String?
  var heading = false  // Exists only in the app: notebook, areas, student books.
  var fixed = false
  var me: String { account.components(separatedBy: "|").dropFirst().first ?? "" }
  var writable: Bool {
    staff ? area == "library" || area == "prep" : area == "student" && owner == me
  }
}
struct CoursePage: Codable, Equatable {
  var tag: CourseTag
  var rev = 0, version = 0, correction = 0
  var state: String?
  var title = ""
  var original = false  // The editable source lives in this library.
  var loaded: Int?  // Version of the shown content.
  var loadedCorrection = 0
  var signature: String?  // Own part as the server knows it.
  var aside = [UUID]()  // Shown, but not part of what this account writes.
  var shown = -1  // Revision whose state and feedback are known.
  var bodies = [String](), answers = [String]()
  var feedback = "", stale = false
  var correcting: Bool { tag.staff && tag.area == "student" }
  var editable: Bool {
    if correcting { return loaded != nil }
    if tag.staff { return original }
    return tag.writable && loaded != nil && [nil, "open", "returned"].contains(state)
  }
  var stateName: String {
    ["submitted": "Abgegeben", "returned": "Zur Überarbeitung", "reviewed": "Korrigiert"][
      state ?? ""] ?? "In Arbeit"
  }
}
struct Question: Identifiable {
  let id = UUID()
  var title: String, button: String
  let action: () -> Void
  var second: (title: String, action: () -> Void)?
}

extension Library {
  // Gives a page or node a new identity. Links follow.
  mutating func renumber(_ old: UUID, _ new: UUID) {
    for i in (nodes ?? []).indices {
      if nodes![i].id == old {
        nodes![i].key = nodes![i].tag
        nodes![i].id = new
      }
      if nodes![i].parent == old { nodes![i].parent = new }
    }
    let (a, b) = (NodeLink.string(old), NodeLink.string(new))
    for i in pages.indices {
      if pages[i].id == old { pages[i].id = new }
      if pages[i].node == old { pages[i].node = new }
      for j in pages[i].items.indices where pages[i].items[j].value == a {
        pages[i].items[j].value = b
      }
    }
  }
  // Undo changes own contents. The outline of a course and its state on the server stay.
  mutating func keepCourses(from now: Library) {
    let present = Set(
      (now.nodes ?? []).compactMap { $0.course?.area == nil ? $0.course?.course : nil })
    let archived = Set((trashNodes ?? []).compactMap { $0.course?.course })
    let mine = { (t: CourseTag?) in t.map { present.contains($0.course) } ?? false }
    nodes = (nodes ?? []).filter { !mine($0.course) }
    nodes! += (now.nodes ?? []).filter { mine($0.course) && !archived.contains($0.course!.course) }
    var old = [UUID: Sheet]()
    for s in now.pages where mine(s.course?.tag) { old[s.id] = s }
    var seen = Set<UUID>()
    pages = pages.compactMap { s in
      guard let n = old[s.id] else { return mine(s.course?.tag) ? nil : s }
      seen.insert(s.id)
      guard s.course?.aside == n.course?.aside || s.course == nil else { return n }
      var s = s
      s.course = n.course
      s.node = n.node
      return s
    }
    pages += now.pages.filter {
      old[$0.id] != nil && !seen.contains($0.id) && !archived.contains($0.course!.tag.course)
    }
  }
}

extension Board {
  // The course part that a place belongs to. New nodes inherit it from their parent.
  func courseTag(_ node: UUID?, _ o: Outline? = nil) -> CourseTag? {
    (o ?? outline).chain(node).last { $0.course != nil }?.course
  }
  func mayWrite(_ node: UUID?) -> Bool { courseTag(node)?.writable ?? true }
  // New pages never land on the notebook itself or in foreign parts.
  func landing(_ node: UUID?) -> UUID? {
    guard let t = courseTag(node), !t.writable else { return node }
    return (lib.nodes ?? []).first {
      guard let c = $0.course, c.heading, c.course == t.course, c.account == t.account else {
        return false
      }
      return t.staff ? c.area == "prep" : c.writable
    }?.id ?? node
  }
  var readOnly: Bool { page.course.map { !$0.editable } ?? false }
  // Explains once per page why nothing happens.
  func refuse() {
    guard refused != page.id else { return }
    refused = page.id
    let c = page.course
    error =
      c?.loaded == nil && c?.original != true
      ? "Diese Seite ist noch nicht geladen. Dafür wird eine Verbindung zum Kurs gebraucht."
      : c?.tag.area == "student"
        ? "Abgegeben. Die Seite lässt sich erst nach der Rückgabe wieder bearbeiten."
        : "Diese Kursseite ist nur zum Lesen. Über „Kopie anlegen“ kannst du damit weiterarbeiten."
  }
  func course(_ op: String, _ id: UUID, _ args: [String: Any] = [:]) {
    guard let courseCall else {
      error = "Zum Ändern der Kursgliederung bitte im Kurs anmelden."
      return
    }
    courseCall(op, args.merging(["id": id.uuidString.lowercased()]) { a, _ in a })
  }
  func coursePlace(_ node: UUID) -> [String: Any] {
    let n = lib.nodes?.first { $0.id == node }
    let area = courseTag(node)?.area ?? ""
    return n?.course?.heading == true
      ? ["area": area, "parent": NSNull()]
      : ["area": area, "parent": node.uuidString.lowercased()]
  }
  func isCourseNode(_ id: UUID) -> Bool { lib.nodes?.first { $0.id == id }?.course != nil }

  // nil: ordinary move inside the library.
  func canMoveCourse(_ id: UUID, to parent: UUID?) -> Bool? {
    let o = outline
    let target = courseTag(parent, o)
    if let n = o.nodes[id], let t = n.course {
      if t.heading { return t.area == nil && t.owner == nil && n.parent.flatMap { courseTag($0, o) } == nil && target == nil && n.kind == .book ? nil : false }
      return !t.fixed && t.writable && target?.course == t.course && target?.writable == true
        && target?.owner == t.owner
    }
    if let s = lib.pages.first(where: { $0.id == id }), let c = s.course {
      guard let target else { return c.original && c.tag.staff }
      return !c.tag.fixed && c.tag.writable && target.course == c.tag.course && target.writable
        && target.owner == c.tag.owner
    }
    return target.map(\.writable)
  }
  // Moves that concern a course. Returns false if it is an ordinary move.
  func moveCourse(_ id: UUID, to parent: UUID?, before sibling: UUID?) -> Bool {
    let from = lib.pages.first { $0.id == id }?.course?.tag ?? lib.nodes?.first { $0.id == id }?.course
    let target = courseTag(parent)
    if let from, from.area != nil {
      guard let parent, let target else {
        question = Question(
          title: "Die Seite verschwindet aus dem Kurs und bleibt nur bei dir. Verteilte Kopien bleiben erhalten.",
          button: "Aus dem Kurs nehmen"
        ) { [weak self] in
          guard let self, self.courseCall != nil else { return }
          let fresh = UUID()
          self.course("deleteNode", id)
          self.rearrange {
            guard let i = $0.pages.firstIndex(where: { $0.id == id }) else { return }
            $0.pages[i].node = parent
            $0.pages[i].course = nil
            $0.renumber(id, fresh)
          }
        }
        return true
      }
      var args = coursePlace(parent)
      if let sibling { args["before"] = sibling.uuidString.lowercased() }
      let act = { [weak self] in self?.course("moveNode", id, args) ?? () }
      if from.area == "prep" && target.area == "library" { publish(id, act) } else { act() }
      return true
    }
    if from == nil, target?.area == "library", !publishing {
      publish(id) { [weak self] in
        self?.publishing = true
        self?.move(id, to: parent, before: sibling)
        self?.publishing = false
      }
      return true
    }
    return false
  }
  private func publish(_ id: UUID, _ action: @escaping () -> Void) {
    question = Question(
      title: "„\(title(of: id) ?? "")“ ist danach für den ganzen Kurs sichtbar.",
      button: "Veröffentlichen", action: action)
  }
  // A private copy, or one in the own student book.
  func copyCourse(_ s: Sheet) {
    var copy = Library.copies([], [s]).pages[0]
    copy.name += " Kopie"
    copy.node = s.course.map { $0.tag.staff } == false ? landing(s.node) : nil
    if copy.node == nil { copy.book = "Unterricht" }
    copy.section = nil
    for i in copy.items.indices where copy.items[i].kind != .frame && copy.items[i].asset != Self.linkMark {
      copy.items[i].locked = copy.items[i].kind == .image
    }
    add(copy)
  }
  // Locked link fields of course pages. The picture below already shows them.
  static let linkMark = "kurslink"
  func courseLink(at p: CGPoint) -> UUID? {
    page.items.last { $0.asset == Self.linkMark && $0.box.contains(p) }.flatMap {
      NodeLink.target($0.value)
    }
  }

  // Own part of a page. Everything else only gets displayed.
  func ownItems(_ s: Sheet) -> [Item] {
    guard let aside = s.course?.aside, !aside.isEmpty else { return s.items }
    let set = Set(aside)
    return s.items.filter { !set.contains($0.id) }
  }
  func courseSignature(_ s: Sheet) throws -> String {
    let c = s.course
    var plain = Sheet(book: "", name: c?.tag.area == "student" ? "" : s.name, paper: s.paper, grid: s.grid)
    plain.id = s.id
    plain.items = ownItems(s)
    plain.tint = s.tint
    plain.off = s.off
    plain.tags = c?.tag.staff == false ? c?.answers.joined(separator: "\u{1}") : nil
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return Data(SHA256.hash(data: try encoder.encode(plain))).base64EncodedString()
  }
  // One picture for each printed sheet. Without paper it is a transparent layer.
  func coursePictures(_ s: Sheet, paper: Bool) throws -> [(image: String, landscape: Bool)] {
    let rects = printRects(s)
    guard rects.count <= 40 else { throw SchoolError("Maximal 40 Blätter je Seite.") }
    let paint = Paint(assets)
    let items = ownItems(s).filter {
      s.visible($0) && !$0.hidden && $0.kind != .frame && $0.asset != Self.linkMark
    }
    return try rects.map { b in
      let size = Self.courseSize(s, b)
      let (w, h) = (Int(size.width * 2), Int(size.height * 2))
      guard
        let c = CGContext(
          data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { throw SchoolError("Bild konnte nicht erstellt werden.") }
      if paper {
        c.setFillColor(NSColor.white.cgColor)
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
      }
      c.translateBy(x: 0, y: CGFloat(h))
      c.scaleBy(x: CGFloat(w) / size.width, y: -CGFloat(h) / size.height)
      c.concatenate(Self.courseMatrix(size, b))
      c.clip(to: b)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
      if paper { paint.paper(s.grid, b, 1, s.tint) }
      for t in items where b.intersects(t.bounds.insetBy(dx: -12, dy: -12)) { paint.draw(t) }
      NSGraphicsContext.restoreGraphicsState()
      let data = NSMutableData()
      guard let image = c.makeImage(),
        let out = CGImageDestinationCreateWithData(
          data, (paper ? "public.jpeg" : "public.png") as CFString, 1, nil)
      else { throw SchoolError("Bild konnte nicht erstellt werden.") }
      CGImageDestinationAddImage(
        out, image, [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary)
      guard CGImageDestinationFinalize(out) else {
        throw SchoolError("Bild konnte nicht erstellt werden.")
      }
      let kind = paper ? "jpeg" : "png"
      return (
        "data:image/\(kind);base64," + (data as Data).base64EncodedString(), size.width > size.height
      )
    }
  }
  static func courseSize(_ s: Sheet, _ b: CGRect) -> CGSize {
    s.paper == .landscape || (s.paper == .free && b.width > b.height) ? Paper.landscape.size : a4
  }
  static func courseMatrix(_ size: CGSize, _ b: CGRect) -> CGAffineTransform {
    let z = min(size.width / b.width, size.height / b.height)
    return CGAffineTransform(
      a: z, b: 0, c: 0, d: z, tx: size.width / 2 - b.midX * z, ty: size.height / 2 - b.midY * z)
  }
  func courseLinks(_ s: Sheet) -> [[String: Any]] {
    printRects(s).enumerated().flatMap { i, b -> [[String: Any]] in
      let size = Self.courseSize(s, b)
      return s.items.filter { $0.kind == .link && !$0.hidden && s.visible($0) }.compactMap { t in
        let part = t.bounds.intersection(b)
        guard let id = NodeLink.target(t.value), !part.isNull, !part.isEmpty else { return nil }
        let r = part.applying(Self.courseMatrix(size, b))
        let unit = { (x: CGFloat) in Double(min(1, max(0, x))) }
        return [
          "page": i, "x": unit(r.minX / size.width), "y": unit(r.minY / size.height),
          "w": unit(r.width / size.width), "h": unit(r.height / size.height),
          "target": id.uuidString.lowercased(),
        ]
      }
    }
  }
}
