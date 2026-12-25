import AVFoundation
import AppKit
import SwiftUI

extension Board {
  func example() {
    guard let folder = Bundle.main.resourceURL?.appendingPathComponent("Testmaterial") else {
      return
    }
    let before = lib
    let oldPast = past
    let oldFuture = future
    let oldIndex = current
    do {
      let first = lib.pages.count
      try load(folder.appendingPathComponent("Arbeitsblatt.pdf"), at: .zero)
      try load(folder.appendingPathComponent("Farbprobe.png"), at: CGPoint(x: 138, y: 285))
      try load(folder.appendingPathComponent("Testton.wav"), at: CGPoint(x: 200, y: 685))
      var s = page
      let book = "Probestunde · Licht"
      s.book = book
      s.node = nil
      s.section = nil
      s.name = "01  Licht und Farbe"
      s.items[1].box = CGRect(x: 68, y: 570, width: 62, height: 62)
      func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
      func line(_ a: CGPoint, _ b: CGPoint, _ color: String, _ w: Double = 3) {
        var t = Item(kind: .line, ink: Ink(color: color, width: w), points: [a, b])
        t.finish()
        s.items.append(t)
      }
      let top = point(270, 206)
      let left = point(184, 376)
      let right = point(356, 376)
      for (a, b) in [(top, left), (left, right), (right, top)] { line(a, b, "327C8A") }
      line(point(75, 298), point(224, 298), "D69B16", 5)
      func note(_ x: CGFloat, _ y: CGFloat, _ str: String, _ size: Double, _ hidden: Bool = false) {
        let b = CGRect(
          origin: point(x, y),
          size: (str as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size)]))
        s.items.append(
          Item(
            kind: .text, box: b, ink: Ink(color: "163E59", width: size), value: str, hidden: hidden)
        )
      }
      note(78, 263, "Weißes Licht", 16)
      note(242, 391, "Prisma", 17)
      note(74, 446, "Welche Farben erwartest du?", 20)
      note(74, 504, "Lösung  ·  Rot bis Violett. Violett wird stärker abgelenkt.", 15, true)
      note(148, 577, "Bildprobe und kurzer Testton", 16)
      note(148, 604, "Mit der Auswahl auf ▶ klicken.", 14)
      page = s
      lib.pages[first + 1].book = book
      lib.pages[first + 1].node = nil
      lib.pages[first + 1].section = nil
      lib.pages[first + 1].name = "02  Beobachtungen"
      past = oldPast
      past.append(before)
      future = []
      go(first)
      tool = .pen
      changed()
    } catch {
      current = 0
      lib = before
      past = oldPast
      future = oldFuture
      go(oldIndex)
      changed()
      self.error = error.localizedDescription
    }
  }
  func neighbor(_ d: Int) {
    let indices = treePages(page.book)
    if let p = indices.firstIndex(of: current), indices.indices.contains(p + d) {
      go(indices[p + d])
    }
  }
  func importBackup() {
    let p = NSOpenPanel()
    p.canChooseDirectories = true
    p.canChooseFiles = false
    p.prompt = "Als Kopie hinzufügen"
    guard p.runModal() == .OK, let url = p.url else { return }
    do { try merge(url) } catch {
      self.error = "Sicherung nicht lesbar. " + error.localizedDescription
    }
  }
  func merge(_ url: URL) throws {
    var other = try JSONDecoder().decode(
      Library.self, from: Data(contentsOf: url.appendingPathComponent("Bibliothek.json")))
    guard !other.pages.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    other.adopt()
    let tags = Dictionary((other.nodes ?? []).map { ($0.tag, $0.id) }, uniquingKeysWith: { a, _ in a })
    let copy = Library.copies(other.nodes ?? [], other.pages)
    other.pages = copy.pages
    let nodes = copy.nodes.map { old in
      var n = old
      if n.parent == nil { n.title += " · Kopie" }
      return n
    }
    var map = [String: String]()
    for i in other.pages.indices {
      for j in other.pages[i].items.indices {
        other.pages[i].items[j].id = UUID()
        let name = other.pages[i].items[j].asset
        if name.isEmpty { continue }
        guard !name.contains("/"), !name.hasPrefix("."),
          UUID(uuidString: (name as NSString).deletingPathExtension) != nil
        else { throw CocoaError(.fileReadCorruptFile) }
        if map[name] == nil {
          let file = url.appendingPathComponent("Medien").appendingPathComponent(name)
          let v = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
          guard v.isRegularFile == true, v.isSymbolicLink != true else {
            throw CocoaError(.fileReadCorruptFile)
          }
          let dest = UUID().uuidString + "." + file.pathExtension
          try FileManager.default.copyItem(at: file, to: assets.appendingPathComponent(dest))
          map[name] = dest
        }
        other.pages[i].items[j].asset = map[name]!
      }
    }
    for i in other.pages.indices {
      for j in other.pages[i].items.indices {
        if let rec = other.pages[i].items[j].recordingID {
          other.pages[i].items[j].recordingID = map[rec]
        }
      }
    }
    let first = lib.pages.count
    checkpoint()
    lib.nodes = (lib.nodes ?? []) + nodes
    lib.pages += other.pages
    adopt()
    for var card in other.cards ?? [] {
      card.id = UUID()
      if let id = tags[card.book], let new = copy.map[id] {
        card.book = new.uuidString
      } else {
        card.book += " · Kopie"
      }
      lib.cards = (lib.cards ?? []) + [card]
    }
    for (name, ink) in other.presets where lib.presets[name] == nil { lib.presets[name] = ink }
    go(first)
    changed()
  }
}
