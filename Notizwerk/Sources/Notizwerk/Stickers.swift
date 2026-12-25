import SwiftUI

// Own stickers live in one file next to the library. Their media lie with all other media.
struct Sticker: Codable, Identifiable, Equatable {
  var id = UUID()
  var name: String
  var items: [Item]
}
extension Backup {
  static let stickerName = "Sticker.json"
}
extension Board {
  var stickerFile: URL { root.appendingPathComponent(Backup.stickerName) }
  static func readStickers(_ url: URL) throws -> [Sticker] {
    guard FileManager.default.fileExists(atPath: url.path) else { return [] }
    do { return try JSONDecoder().decode([Sticker].self, from: Data(contentsOf: url)) } catch {
      throw Backup.failure(
        "Die Sticker-Datei ist beschädigt und bleibt unverändert. " + url.path)
    }
  }
  func stickers() throws -> [Sticker] { try Self.readStickers(stickerFile) }
  // Always starts from the file, so a damaged one is never overwritten.
  @discardableResult func changeStickers(_ change: (inout [Sticker]) -> Void) -> Bool {
    guard !damaged else {
      error = "Sticker lassen sich gerade nicht speichern."
      return false
    }
    do {
      var list = try stickers()
      change(&list)
      try JSONEncoder().encode(list).write(to: stickerFile, options: .atomic)
      return true
    } catch {
      self.error = error.localizedDescription
      return false
    }
  }
  var stickerSelection: [Item] {
    selected.filter { $0.kind != .frame && $0.asset != Board.linkMark }
  }
  @discardableResult func saveSticker(_ name: String, _ source: [Item]) -> Bool {
    let items = source.map { old in
      var t = old
      t.recordingID = nil
      t.second = nil
      return t
    }
    guard !items.isEmpty else {
      error = "Wähle zuerst etwas aus, das ein Sticker werden soll."
      return false
    }
    // The file is read and written as a whole.
    guard let data = try? JSONEncoder().encode(items), data.count <= 4_000_000 else {
      error = "Die Auswahl ist zu groß für einen Sticker. Bitte weniger auswählen."
      return false
    }
    return changeStickers { $0.append(Sticker(name: name, items: items)) }
  }
  func promptSticker() {
    let items = stickerSelection
    guard !items.isEmpty else {
      error = "Wähle zuerst etwas aus, das ein Sticker werden soll."
      return
    }
    prompt("Name des Stickers") { [self] name in
      if saveSticker(name, items) { notice = nil }
    }
  }
  func insertSticker(_ sticker: Sticker) {
    finishInline()
    annotationID = nil
    guard !readOnly else {
      refuse()
      return
    }
    let area = sticker.items.reduce(CGRect.null) { $0.union($1.bounds) }
    guard !area.isNull else { return }
    var goal = middle
    if page.paper != .free {
      goal.x = min(max(goal.x, 0), page.paper.size.width)
      goal.y = min(max(goal.y, 0), page.paper.size.height)
    }
    let group = sticker.items.count > 1 ? UUID() : nil
    let items = sticker.items.map { old in
      var t = newItem(old)
      t.id = UUID()
      t.group = group
      t.locked = false
      t.box = t.box.offsetBy(dx: goal.x - area.midX, dy: goal.y - area.midY)
      for key in (t.marks ?? [:]).keys {
        for i in t.marks![key]!.indices { t.marks![key]![i].id = UUID() }
      }
      return t
    }
    edit { s in
      s.off?.removeAll { $0 == layer }
      s.items += items
    }
    tool = .select
    selection = Set(items.map(\.id))
  }

  // MARK: Backups

  private static func renamed(_ list: [Sticker], _ names: [String: String]) -> [Sticker] {
    var lib = Library()
    lib.pages = list.map { Sheet(items: $0.items) }
    lib.renameMedia(names)
    return zip(list, lib.pages).map { Sticker(id: $0.id, name: $0.name, items: $1.items) }
  }
  // nil: the backup has none, so the own ones stay.
  func stagedStickers(_ folder: URL, _ names: [String: String]) -> [Sticker]? {
    let list = (try? Self.readStickers(folder.appendingPathComponent(Backup.stickerName))) ?? []
    return list.isEmpty ? nil : Self.renamed(list, names)
  }
  func replaceStickers(_ list: [Sticker]) {
    do {
      _ = try stickers()  // A damaged file stays as it is.
      if FileManager.default.fileExists(atPath: stickerFile.path) {
        try FileManager.default.copyItem(
          at: stickerFile,
          to: root.appendingPathComponent(
            "Sticker-vor-Import-" + Backup.stamp("yyyyMMdd-HHmmss") + "-" + UUID().uuidString
              + ".json"))
      }
      changeStickers { $0 = list }
    } catch { self.error = "Die Sticker wurden nicht geladen. " + error.localizedDescription }
  }
  // Adds what is new. Media of the backup never overwrite own files.
  func addStickers(from folder: URL) {
    do {
      var incoming = try Self.readStickers(folder.appendingPathComponent(Backup.stickerName))
      guard !incoming.isEmpty else { return }
      let own = try stickers()
      let fm = FileManager.default
      var names = [String: String]()
      for name in Set(incoming.flatMap { Sheet(items: $0.items).media }) {
        let from = folder.appendingPathComponent("Medien/" + name)
        guard fm.fileExists(atPath: from.path) else { continue }
        var to = assets.appendingPathComponent(name)
        if fm.fileExists(atPath: to.path) {
          if fm.contentsEqual(atPath: from.path, andPath: to.path) { continue }
          names[name] = UUID().uuidString + "." + from.pathExtension
          to = assets.appendingPathComponent(names[name]!)
        }
        try fm.copyItem(at: from, to: to)
      }
      incoming = Self.renamed(incoming, names).filter { !own.contains($0) }
      for i in incoming.indices where own.contains(where: { $0.id == incoming[i].id }) {
        incoming[i].id = UUID()
      }
      changeStickers { $0 += incoming }
    } catch { self.error = "Die Sticker wurden nicht geladen. " + error.localizedDescription }
  }
}
