import AppleArchive
import CryptoKit
import SwiftUI
import System
import UniformTypeIdentifiers

// One file with all notebooks: Apple Archive (LZFSE) holding Medien/ and, last, Bibliothek.json.
enum Backup {
  static var type: UTType { UTType(filenameExtension: "notizwerk", conformingTo: .data) ?? .data }
  static var broken: NSError { failure("Die Sicherung ist beschädigt oder unvollständig.") }
  static func failure(_ text: String) -> NSError {
    NSError(domain: "Notizwerk.Backup", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
  }
  static func stamp(_ format: String, _ date: Date = .now) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = format
    return f.string(from: date)
  }
  static func temporary() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(
      "Notizwerk-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(
      at: url.appendingPathComponent("Medien"), withIntermediateDirectories: true)
    return url
  }
  // A plain file name that cannot leave the media folder.
  static func safe(_ name: String) -> Bool {
    !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains("\0")
  }
  static func media(_ lib: Library) -> Set<String> {
    var names = Set<String>()
    func walk(_ items: [Item]) {
      for t in items {
        if !t.asset.isEmpty && t.asset != Board.linkMark { names.insert(t.asset) }
        for list in (t.marks ?? [:]).values { walk(list) }
      }
    }
    for s in lib.pages + (lib.trash ?? []) + (lib.versions ?? []) + (lib.templates ?? []) {
      walk(s.items)
    }
    return names
  }

  // MARK: Writing

  static func key(_ name: String) -> ArchiveHeader.FieldKey { ArchiveHeader.FieldKey(name) }
  static func add(
    _ out: ArchiveStream, _ path: String, _ data: Data,
    type: ArchiveHeader.EntryType = .regularFile
  ) throws {
    let header = ArchiveHeader()
    header.append(.uint(key: key("TYP"), value: UInt64(type.rawValue)))
    header.append(.string(key: key("PAT"), value: path))
    header.append(.timespec(key: key("MTM"), value: timespec(tv_sec: time(nil), tv_nsec: 0)))
    header.append(
      .hash(key: key("SH2"), hashFunction: .sha256, value: ContiguousArray(SHA256.hash(data: data))))
    header.append(.blob(key: key("DAT"), size: UInt64(data.count)))
    try out.writeHeader(header)
    if !data.isEmpty { try data.withUnsafeBytes { try out.writeBlob(key: key("DAT"), from: $0) } }
  }
  static func archive(_ url: URL, _ fill: (ArchiveStream) throws -> Void) throws {
    guard
      let file = ArchiveByteStream.fileStream(
        path: FilePath(url.path), mode: .writeOnly, options: [.create, .truncate],
        permissions: FilePermissions(rawValue: 0o644)),
      let packed = ArchiveByteStream.compressionStream(using: .lzfse, writingTo: file),
      let out = ArchiveStream.encodeStream(writingTo: packed)
    else { throw failure("Die Sicherungsdatei konnte nicht angelegt werden.") }
    do { try fill(out) } catch {
      try? out.close()
      try? packed.close()
      try? file.close()
      throw error
    }
    // A full disk often only shows while closing.
    try out.close()
    try packed.close()
    try file.close()
  }
  // Writes the file and reads it back completely. Returns the number of media that were already gone.
  static func pack(_ json: Data, assets: URL, stickers: Data? = nil, to url: URL) throws -> Int {
    let fm = FileManager.default
    let lib = try JSONDecoder().decode(Library.self, from: json)
    var missing = media(lib)
    try archive(url) { out in
      for name in try fm.contentsOfDirectory(atPath: assets.path).sorted()
      where safe(name) && name != stickerName {
        let file = assets.appendingPathComponent(name)
        guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
          throw failure("Unbekannter Dateityp in den Medien: " + name)
        }
        // Read completely, so that hash and content match even if the file is still growing.
        try autoreleasepool { try add(out, "Medien/" + name, Data(contentsOf: file)) }
        missing.remove(name)
      }
      // Among the media, so that older versions still accept the file.
      if let stickers { try add(out, "Medien/" + stickerName, stickers) }
      // Media lost before this backup are noted, so that the rest can still be restored.
      for name in missing { try add(out, "Fehlt/" + name, Data()) }
      try add(out, "Bibliothek.json", json)
    }
    try fm.removeItem(at: try open(url).folder)
    return missing.count
  }
  // Puts the finished file in place. An older backup of that name survives a failure.
  static func deliver(_ source: URL, to url: URL) throws {
    let fm = FileManager.default
    let part = url.deletingLastPathComponent().appendingPathComponent(
      ".Notizwerk-" + UUID().uuidString)
    defer { try? fm.removeItem(at: part) }
    try fm.copyItem(at: source, to: part)
    if fm.fileExists(atPath: url.path) {
      _ = try fm.replaceItemAt(url, withItemAt: part)
    } else {
      try fm.moveItem(at: part, to: url)
    }
  }

  // MARK: Reading

  struct Staged {
    var folder: URL, library: Library, missing: Set<String>, date: Date
    var summary: String {
      let books = (library.nodes ?? []).filter { $0.kind == .book }.count
      return "\(books) \(books == 1 ? "Heft" : "Hefte"), \(library.pages.count) "
        + "\(library.pages.count == 1 ? "Seite" : "Seiten"), vom " + stamp("dd.MM.yyyy", date)
    }
  }
  // Unpacks a backup file or copies an old backup folder, and checks everything before use.
  static func open(_ url: URL) throws -> Staged {
    let fm = FileManager.default
    let folder = try temporary()
    do {
      var missing = Set<String>()
      var date = Date.now
      var isFolder: ObjCBool = false
      guard fm.fileExists(atPath: url.path, isDirectory: &isFolder) else {
        throw CocoaError(.fileReadNoSuchFile)
      }
      if isFolder.boolValue {
        date = try copyFolder(url, to: folder)
      } else {
        try extract(url, to: folder, &missing, &date)
      }
      let stickers = folder.appendingPathComponent("Medien/" + stickerName)
      if fm.fileExists(atPath: stickers.path) {
        try fm.moveItem(at: stickers, to: folder.appendingPathComponent(stickerName))
      }
      let json = folder.appendingPathComponent("Bibliothek.json")
      var library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: json))
      guard !library.pages.isEmpty else { throw broken }
      for name in media(library) {
        guard safe(name),
          missing.contains(name)
            || fm.fileExists(atPath: folder.appendingPathComponent("Medien/" + name).path)
        else { throw failure("In der Sicherung fehlt eine Datei oder ihr Name ist ungültig.") }
      }
      library.adopt()
      return Staged(folder: folder, library: library, missing: missing, date: date)
    } catch {
      try? fm.removeItem(at: folder)
      throw error is ArchiveError || error is DecodingError ? broken : error
    }
  }
  private static func copyFolder(_ url: URL, to folder: URL) throws -> Date {
    let fm = FileManager.default
    func copy(_ name: String) throws {
      let file = url.appendingPathComponent(name)
      let v = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      guard v.isRegularFile == true, v.isSymbolicLink != true else { throw broken }
      try fm.copyItem(at: file, to: folder.appendingPathComponent(name))
    }
    try copy("Bibliothek.json")
    let assets = url.appendingPathComponent("Medien")
    if fm.fileExists(atPath: assets.path) {
      guard try assets.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
        throw broken
      }
      for name in try fm.contentsOfDirectory(atPath: assets.path) where safe(name) {
        try copy("Medien/" + name)
      }
    }
    return try fm.attributesOfItem(atPath: url.appendingPathComponent("Bibliothek.json").path)[
      .modificationDate] as? Date ?? .now
  }
  // Every entry is checked here. Nothing is left to the path handling of the framework.
  private static func extract(
    _ url: URL, to folder: URL, _ missing: inout Set<String>, _ date: inout Date
  ) throws {
    guard
      let file = ArchiveByteStream.fileStream(
        path: FilePath(url.path), mode: .readOnly, options: [], permissions: []),
      let plain = ArchiveByteStream.decompressionStream(readingFrom: file),
      let input = ArchiveStream.decodeStream(readingFrom: plain)
    else { throw broken }
    defer {
      try? input.close()
      try? plain.close()
      try? file.close()
    }
    var seen = Set<String>()
    var buffer = [UInt8](repeating: 0, count: 1 << 20)
    while let header = try input.readHeader() {
      guard case .uint(_, let type)? = header.field(forKey: key("TYP")),
        type == UInt64(ArchiveHeader.EntryType.regularFile.rawValue),
        case .string(_, let path)? = header.field(forKey: key("PAT")),
        case .blob(_, let size, _)? = header.field(forKey: key("DAT")),
        case .hash(_, _, let hash)? = header.field(forKey: key("SH2")),
        seen.insert(path).inserted
      else { throw broken }
      let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
      let lost = parts.count == 2 && parts[0] == "Fehlt" && safe(parts[1])
      guard
        lost || path == "Bibliothek.json"
          || (parts.count == 2 && parts[0] == "Medien" && safe(parts[1]))
      else { throw failure("Die Sicherung enthält einen ungültigen Pfad.") }
      if lost {
        guard size == 0 else { throw broken }
        missing.insert(parts[1])
        continue
      }
      let target = folder.appendingPathComponent(path)
      guard FileManager.default.createFile(atPath: target.path, contents: nil) else {
        throw CocoaError(.fileWriteUnknown)
      }
      let handle = try FileHandle(forWritingTo: target)
      defer { try? handle.close() }
      var hasher = SHA256()
      var left = size
      while left > 0 {
        let count = Int(min(left, UInt64(buffer.count)))
        try buffer.withUnsafeMutableBytes {
          let part = UnsafeMutableRawBufferPointer(rebasing: $0[0..<count])
          try input.readBlob(key: key("DAT"), into: part)
          hasher.update(bufferPointer: UnsafeRawBufferPointer(part))
          try handle.write(contentsOf: Data(part))
        }
        left -= UInt64(count)
      }
      try handle.close()
      guard ContiguousArray(hasher.finalize()) == hash else { throw broken }
      if path == "Bibliothek.json", case .timespec(_, let t)? = header.field(forKey: key("MTM")) {
        date = Date(timeIntervalSince1970: TimeInterval(t.tv_sec))
      }
    }
    // It is written last, so a truncated file lacks it.
    guard seen.contains("Bibliothek.json") else { throw broken }
  }
}

extension Library {
  // Private content comes from the backup, course content stays as it is on this device.
  static func restored(_ backup: Library, over device: Library) -> Library {
    func course(_ lib: Library) -> (node: (UUID?) -> Bool, sheet: (Sheet) -> Bool, o: Outline) {
      var all = Library()
      all.pages = []
      all.nodes = (lib.nodes ?? []) + (lib.trashNodes ?? [])
      let o = Outline(all)
      let node = { (id: UUID?) in o.chain(id).contains { $0.course != nil } }
      return (node, { $0.course != nil || node($0.node) }, o)
    }
    var b = backup
    b.adopt()
    let mine = course(device)
    let theirs = course(b)
    var kept = Library()
    kept.nodes = (device.nodes ?? []).filter { mine.node($0.id) }
    kept.pages = device.pages.filter(mine.sheet)
    kept.trashNodes = (device.trashNodes ?? []).filter { mine.node($0.id) }
    kept.trash = (device.trash ?? []).filter(mine.sheet)
    kept.versions = (device.versions ?? []).filter(mine.sheet)
    kept.templates = (device.templates ?? []).filter(mine.sheet)
    let nodeIDs = Set((kept.nodes! + kept.trashNodes!).map(\.id))
    let sheetIDs = Set((kept.pages + kept.trash!).map(\.id))

    // Course content of the backup that this device lacks arrives as a private copy.
    let extra = b.pages.filter { theirs.sheet($0) && !sheetIDs.contains($0.id) }
    var seen = Set<UUID>()
    let above = extra.flatMap { theirs.o.chain($0.node) }.filter { seen.insert($0.id).inserted }
    let copy = Library.copies(above, extra)
    let copiedNodes = copy.nodes.map { old in
      var n = old
      if n.parent == nil { n.title += " · aus dem Kurs" }
      return n
    }
    // The same for old states and discarded pages.
    func loose(_ list: [Sheet]?, _ existing: [Sheet]?) -> [Sheet] {
      let there = Set((existing ?? []).map(\.id))
      return (list ?? []).filter { theirs.sheet($0) && !there.contains($0.id) }.map {
        var s = $0
        s.course = nil
        s.assignment = nil
        s.node = nil
        return s
      }
    }
    let looseTrash = loose(b.trash, kept.trash)
    let looseVersions = loose(b.versions, kept.versions)
    let looseTemplates = loose(b.templates, kept.templates)

    var result = b
    result.nodes = (b.nodes ?? []).filter { !theirs.node($0.id) }
    result.pages = b.pages.filter { !theirs.sheet($0) }
    result.trashNodes = b.trashNodes?.filter { !theirs.node($0.id) }
    result.trash = b.trash?.filter { !theirs.sheet($0) }
    // A page published since the backup must not exist twice.
    for id in (result.nodes ?? []).map(\.id) where nodeIDs.contains(id) {
      result.renumber(id, UUID())
    }
    for id in result.pages.map(\.id) where sheetIDs.contains(id) { result.renumber(id, UUID()) }
    for i in (result.trash ?? []).indices where sheetIDs.contains(result.trash![i].id) {
      result.trash![i].id = UUID()
    }
    // Links into copied course pages follow the copies.
    for i in result.pages.indices {
      for j in result.pages[i].items.indices {
        if let id = NodeLink.target(result.pages[i].items[j].value), let new = copy.map[id] {
          result.pages[i].items[j].value = NodeLink.string(new)
        }
      }
    }
    func join<T>(_ a: [T]?, _ extra: [T]) -> [T]? {
      a == nil && extra.isEmpty ? nil : (a ?? []) + extra
    }
    result.nodes = result.nodes! + copiedNodes + kept.nodes!
    result.pages += copy.pages + kept.pages
    result.trashNodes = join(result.trashNodes, kept.trashNodes!)
    result.trash = join(result.trash, looseTrash + kept.trash!)
    result.versions = join(
      b.versions?.filter { !theirs.sheet($0) }, looseVersions + kept.versions!)
    result.templates = join(
      b.templates?.filter { !theirs.sheet($0) }, looseTemplates + kept.templates!)
    let present = Set(result.nodes!.map(\.id))
    for i in result.nodes!.indices {
      if let p = result.nodes![i].parent, !present.contains(p) { result.nodes![i].parent = nil }
    }
    // Bindings of the device only. A foreign one would count as a deleted course notebook.
    result.courseBooks = device.courseBooks
    if let own = device.sharedPages {
      result.sharedPages = (b.sharedPages ?? [:]).merging(own) { _, d in d }
    }
    let tags = Set(kept.nodes!.map(\.tag))
    let renamed = Dictionary(
      above.compactMap { n in copy.map[n.id].map { (n.tag, $0.uuidString) } },
      uniquingKeysWith: { a, _ in a })
    var colors = [String: String]()
    for (tag, hex) in b.colors ?? [:] where !tags.contains(tag) { colors[renamed[tag] ?? tag] = hex }
    for (tag, hex) in device.colors ?? [:] where tags.contains(tag) { colors[tag] = hex }
    result.colors = b.colors == nil && colors.isEmpty ? nil : colors
    let cards = (b.cards ?? []).filter { !tags.contains($0.book) }.map { old in
      var c = old
      c.book = renamed[c.book] ?? c.book
      return c
    }
    let ownCards = (device.cards ?? []).filter { tags.contains($0.book) }
    result.cards = b.cards == nil && ownCards.isEmpty ? nil : cards + ownCards
    if result.pages.isEmpty { result.pages = [Sheet()] }
    result.adopt()
    return result
  }
}

extension Board {
  func backup() {
    guard !copying else {
      error = "Es läuft noch ein Kopiervorgang. Bitte gleich noch einmal versuchen."
      return
    }
    finishInline()
    save()
    guard status == "Gesichert", let json = try? Data(contentsOf: file) else {
      error = "Keine Sicherung erstellt, weil das Speichern nicht geklappt hat. " + (error ?? "")
      return
    }
    copying = true
    transferStatus = "Sichere alle Notizbücher …"
    let assets = assets
    var stickers: Data?
    var damagedStickers = false
    do {
      let list = try self.stickers()
      if !list.isEmpty { stickers = try JSONEncoder().encode(list) }
    } catch { damagedStickers = true }
    let name = "Notizwerk-" + Backup.stamp("yyyy-MM-dd") + ".notizwerk"
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { () -> (URL, Int) in
        let folder = try Backup.temporary()
        let url = folder.appendingPathComponent(name)
        do { return (url, try Backup.pack(json, assets: assets, stickers: stickers, to: url)) } catch {
          try? FileManager.default.removeItem(at: folder)
          throw error
        }
      }
      DispatchQueue.main.async { [self] in
        copying = false
        transferStatus = ""
        switch result {
        case .success((let url, let lost)):
          saveFile(name, type: Backup.type) { try Backup.deliver(url, to: $0) }
          try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
          var notes = [String]()
          if lost > 0 {
            notes.append(
              "\(lost) Mediendatei(en) fehlten schon vorher auf diesem Gerät und sind nicht enthalten.")
          }
          if damagedStickers {
            notes.append("Die Sticker-Datei ist beschädigt, eigene Sticker sind nicht enthalten.")
          }
          if !notes.isEmpty { error = "Hinweis zur Sicherung: " + notes.joined(separator: " ") }
        case .failure(let e):
          error = "Keine Sicherung erstellt. " + e.localizedDescription
        }
      }
    }
  }
  func importBackup() {
    guard !copying, !damaged, !recording else {
      error = "Eine Sicherung lässt sich gerade nicht laden. Beende Aufnahme und Kopiervorgänge."
      return
    }
    pickFiles([.folder, Backup.type], prompt: "Sicherung laden") { [self] urls in
      guard let url = urls.first else { return }
      let scoped = url.startAccessingSecurityScopedResource()
      copying = true
      transferStatus = "Prüfe Sicherung …"
      DispatchQueue.global(qos: .userInitiated).async {
        // Coordination fetches a file that is still in the cloud.
        var coordination: NSError?
        var result: Result<Backup.Staged, Error> = .failure(Backup.broken)
        NSFileCoordinator().coordinate(readingItemAt: url, error: &coordination) { local in
          result = Result { try Backup.open(local) }
        }
        if let coordination { result = .failure(coordination) }
        if scoped { url.stopAccessingSecurityScopedResource() }
        DispatchQueue.main.async { [self] in
          copying = false
          transferStatus = ""
          switch result {
          case .success(let staged): offer(staged)
          case .failure(let e):
            error = "Sicherung nicht geladen, nichts geändert. " + e.localizedDescription
          }
        }
      }
    }
  }
  private func offer(_ staged: Backup.Staged) {
    question = Question(
      title: "Sicherung: " + staged.summary
        + ". „Alles ersetzen“ tauscht deine privaten Notizbücher aus, Kurse bleiben.",
      button: "Als Kopie hinzufügen",
      action: { [weak self] in
        guard let self, !self.copying, !self.damaged else { return }
        defer { try? FileManager.default.removeItem(at: staged.folder) }
        do { try self.merge(staged.folder, missing: staged.missing) } catch {
          self.error = "Nicht hinzugefügt. " + error.localizedDescription
        }
      },
      second: (
        "Alles ersetzen",
        { [weak self] in
          defer { try? FileManager.default.removeItem(at: staged.folder) }
          do { try self?.replace(staged) } catch {
            self?.error = "Nicht ersetzt, deine Notizbücher sind unverändert. "
              + error.localizedDescription
          }
        }
      ))
  }
  // shortcut: copies media on the main thread, instant on the same APFS volume. Move to the
  // background if libraries on external drives make this noticeable.
  func replace(_ staged: Backup.Staged) throws {
    guard !damaged, !copying, !recording else {
      throw Backup.failure("Beende zuerst Aufnahme und Kopiervorgänge.")
    }
    finishInline()
    save()
    guard status == "Gesichert" else { throw Backup.failure("Speichern ist fehlgeschlagen.") }
    let fm = FileManager.default
    try fm.copyItem(
      at: file,
      to: root.appendingPathComponent(
        "Stand-vor-Import-" + Backup.stamp("yyyyMMdd-HHmmss") + ".json"))
    let source = staged.folder.appendingPathComponent("Medien")
    var added = [URL]()
    var renamed = [String: String]()
    do {
      for name in try fm.contentsOfDirectory(atPath: source.path) {
        let from = source.appendingPathComponent(name)
        var to = assets.appendingPathComponent(name)
        if fm.fileExists(atPath: to.path) {
          if fm.contentsEqual(atPath: from.path, andPath: to.path) { continue }
          // Never overwrite. The differing file of the backup gets its own name.
          renamed[name] = UUID().uuidString + "." + from.pathExtension
          to = assets.appendingPathComponent(renamed[name]!)
        }
        added.append(to)
        try fm.copyItem(at: from, to: to)
      }
      var incoming = staged.library
      if !renamed.isEmpty { incoming.renameMedia(renamed) }
      let stickers = stagedStickers(staged.folder, renamed)
      var next = Library.restored(incoming, over: lib)
      next.sync = nil  // An old state must not pass for the current one of the server.
      next.adopt()
      let data = try JSONEncoder().encode(next)
      try disk.sync { try data.write(to: file, options: .atomic) }
      let id = page.id
      checkpoint()
      stop()
      selection = []
      annotationID = nil
      editor = nil
      equation = nil
      current = 0
      lib = next
      current = next.pages.firstIndex { $0.id == id } ?? 0
      tabs = tabs.filter { t in next.pages.contains { $0.id == t } }
      showPosition()
      changed()
      notice = "Sicherung geladen"
      if let stickers { replaceStickers(stickers) }
    } catch {
      for url in added { try? fm.removeItem(at: url) }
      throw error
    }
  }
}

extension Library {
  mutating func renameMedia(_ map: [String: String]) {
    func walk(_ items: inout [Item]) {
      for i in items.indices {
        items[i].asset = map[items[i].asset] ?? items[i].asset
        if let r = items[i].recordingID { items[i].recordingID = map[r] ?? r }
        for k in (items[i].marks ?? [:]).keys { walk(&items[i].marks![k]!) }
      }
    }
    func sheets(_ list: inout [Sheet]) { for i in list.indices { walk(&list[i].items) } }
    sheets(&pages)
    if trash != nil { sheets(&trash!) }
    if versions != nil { sheets(&versions!) }
    if templates != nil { sheets(&templates!) }
  }
}
