import AppKit
import AppleArchive

@main struct BackupTest {
  static let fm = FileManager.default
  static func check(_ ok: Bool, _ what: String, line: UInt = #line) {
    if !ok { fatalError(what, line: line) }
  }
  static func contents(_ folder: URL) -> [String: Data] {
    var result = [String: Data]()
    for name in (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] {
      result[name] = try? Data(contentsOf: folder.appendingPathComponent(name))
    }
    return result
  }
  static func json(_ m: Board) -> Data { try! Data(contentsOf: m.file) }
  static func stored(_ m: Board) -> Library {
    try! JSONDecoder().decode(Library.self, from: json(m))
  }
  static func safetyCopies(_ m: Board) -> [String] {
    try! fm.contentsOfDirectory(atPath: m.root.path).filter { $0.hasPrefix("Stand-vor-Import-") }
      .sorted()
  }

  static func stickers(_ tmp: URL) throws {
    let m = Board(root: tmp.appendingPathComponent("StickerGeraet"))
    let name = UUID().uuidString + ".bin"
    try Data("bild".utf8).write(to: m.assets.appendingPathComponent(name))
    check(m.saveSticker("Mit Bild", [Item(kind: .image, asset: name)]), "gespeichert")
    m.save()
    let own = try m.stickers()
    let file = tmp.appendingPathComponent("Sticker.notizwerk")
    check(try Backup.pack(json(m), assets: m.assets, stickers: JSONEncoder().encode(own), to: file) == 0, "nichts fehlt")
    let staged = try Backup.open(file)
    check(try Board.readStickers(staged.folder.appendingPathComponent("Sticker.json")) == own, "in der Sicherung")

    // Copy: adds, a second time adds nothing, a differing medium gets its own name.
    let other = Board(root: tmp.appendingPathComponent("StickerAnderes"))
    check(other.saveSticker("Schon da", [Item(kind: .rect)]), "eigener")
    try Data("anders".utf8).write(to: other.assets.appendingPathComponent(name))
    try other.merge(staged.folder)
    var list = try other.stickers()
    check(list.map(\.name) == ["Schon da", "Mit Bild"], "hinzugefügt")
    let renamed = list[1].items[0].asset
    check(renamed != name && contents(other.assets)[renamed] == Data("bild".utf8), "Medium")
    check(contents(other.assets)[name] == Data("anders".utf8), "nicht überschrieben")
    let same = Board(root: tmp.appendingPathComponent("StickerGleich"))
    try same.merge(staged.folder)
    try same.merge(staged.folder)
    check(try same.stickers() == own, "nicht doppelt")
    check(contents(same.assets)[name] == Data("bild".utf8), "Medium ohne Seite")

    // Replace: the stickers of the backup, the former ones in a safety copy.
    try other.replace(staged)
    list = try other.stickers()
    check(list.map(\.name) == ["Mit Bild"], "ersetzt · \(other.error ?? "")")
    check(contents(other.assets)[list[0].items[0].asset] == Data("bild".utf8), "Medium nach Ersetzen")
    check(try fm.contentsOfDirectory(atPath: other.root.path).contains { $0.hasPrefix("Sticker-vor-Import-") }, "Sicherheitskopie")
    check(!fm.fileExists(atPath: other.assets.appendingPathComponent("Sticker.json").path), "nicht bei den Medien")

    // A backup without stickers keeps the own ones, in both ways.
    let old = tmp.appendingPathComponent("Ohne.notizwerk")
    _ = try Backup.pack(json(m), assets: m.assets, to: old)
    let without = try Backup.open(old)
    sleep(1)  // Safety copies are named by the second.
    try other.replace(without)
    try other.merge(without.folder)
    check(try other.stickers() == list && other.error == nil, "bleiben")

    // A damaged own file is left alone.
    try Data("kaputt".utf8).write(to: other.stickerFile)
    sleep(1)
    try other.replace(staged)
    check(other.error != nil && contents(other.root)["Sticker.json"] == Data("kaputt".utf8), "unberührt")

    // Moving the library takes them along.
    let parent = tmp.appendingPathComponent("Umzug")
    try fm.createDirectory(at: parent, withIntermediateDirectories: true)
    let defaults = UserDefaults(suiteName: "StickerTest-" + UUID().uuidString)!
    m.relocate(to: parent, defaults: defaults)
    let limit = Date() + 20
    while m.copying && Date() < limit { RunLoop.main.run(until: Date() + 0.05) }
    check(m.root.lastPathComponent == "Notizwerk-Bibliothek", "umgezogen · " + m.transferStatus)
    check(try m.stickers() == own, "Sticker mitgenommen")
    print("Sticker in Sicherung, Kopie, Ersetzen und Umzug OK")
  }

  static func main() throws {
    setvbuf(stdout, nil, _IONBF, 0)
    let tmp = fm.temporaryDirectory.appendingPathComponent("BackupTest-" + UUID().uuidString)
    defer { try? fm.removeItem(at: tmp) }
    try stickers(tmp)

    let m = Board(root: tmp.appendingPathComponent("Geraet"))
    func medium(_ count: Int) throws -> String {
      let name = UUID().uuidString + ".bin"
      var data = Data(count: count)
      data.withUnsafeMutableBytes {
        if let base = $0.baseAddress { arc4random_buf(base, count) }
      }
      try data.write(to: m.assets.appendingPathComponent(name))
      return name
    }
    // Larger than one read buffer, empty, and one that only an old version uses.
    let big = try medium(5_000_000)
    let empty = try medium(0)
    let old = try medium(100)
    m.lib.pages[0].items = [
      Item(kind: .file, value: "a", asset: big), Item(kind: .file, value: "b", asset: empty),
    ]
    m.lib.versions = [Sheet(name: "Stand", items: [Item(kind: .file, asset: old)])]
    m.lib.templates = [Sheet(name: "Vorlage")]
    m.lib.trash = [Sheet(name: "Weg")]
    m.newNode(.book, "Chemie", in: nil)
    m.lib.cards = [Card(book: m.page.book, front: "?", back: "!")]
    m.lib.colors = [m.page.book: "FF0000"]
    m.lib.presets = ["Meiner": Ink(color: "123456")]
    m.save()
    let before = m.lib
    let media = contents(m.assets)

    let file = tmp.appendingPathComponent("Sicherung.notizwerk")
    check(try Backup.pack(json(m), assets: m.assets, to: file) == 0, "nichts fehlt")
    let goal = tmp.appendingPathComponent("Ziel.notizwerk")
    try Data("alt".utf8).write(to: goal)
    try Backup.deliver(file, to: goal)
    check(fm.contentsEqual(atPath: file.path, andPath: goal.path), "überschreiben")
    check(
      (try? Backup.deliver(tmp.appendingPathComponent("fehlt"), to: goal)) == nil
        && fm.contentsEqual(atPath: file.path, andPath: goal.path), "alte Sicherung bleibt")
    let staged = try Backup.open(file)
    check(staged.library == before, "gleicher Inhalt")
    check(contents(staged.folder.appendingPathComponent("Medien")) == media, "Medien bytegenau")
    print("Export OK ·", staged.summary)

    // Add as a copy into an empty library.
    let other = Board(root: tmp.appendingPathComponent("Anderes"))
    try other.merge(staged.folder, missing: staged.missing)
    other.save()
    check(other.lib.pages.count == before.pages.count + 1, "hinzugefügt")
    let copied = other.lib.pages.flatMap(\.items).filter { !$0.asset.isEmpty }.map { contents(other.assets)[$0.asset]! }
    check(copied == before.pages.flatMap(\.items).filter { !$0.asset.isEmpty }.map { media[$0.asset]! }, "Medien der Kopie")
    print("Hinzufügen OK")

    // Change, then replace.
    m.go(0)
    m.lib.pages[0].items = []
    m.lib.pages.removeLast()
    m.lib.presets = [:]
    m.lib.cards = nil
    m.add(Sheet(name: "Später"))
    try fm.removeItem(at: m.assets.appendingPathComponent(old))
    m.save()
    let changed = m.lib
    try m.replace(staged)
    check(m.lib == before, "alter Stand mit gleichen Kennungen")
    check(try JSONDecoder().decode(Library.self, from: json(m)) == before, "gespeichert")
    check(contents(m.assets) == media, "Medien wieder da")
    check(safetyCopies(m).count == 1, "Sicherheitskopie")
    check(
      try JSONDecoder().decode(
        Library.self, from: Data(contentsOf: m.root.appendingPathComponent(safetyCopies(m)[0])))
        == changed, "Sicherheitskopie enthält den Stand davor")
    m.undo()
    check(m.lib == changed, "Rückgängig")
    print("Ersetzen und Rückgängig OK")

    // The safety copy cannot be written: nothing changes. Then a differing medium.
    try Data("anders".utf8).write(to: m.assets.appendingPathComponent(big))
    m.save()
    var (lib0, disk0, files0) = (m.lib, stored(m), contents(m.assets))
    try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: m.root.path)
    check((try? m.replace(staged)) == nil, "ohne Sicherheitskopie abbrechen")
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: m.root.path)
    check(m.lib == lib0 && stored(m) == disk0 && contents(m.assets) == files0, "unverändert")
    sleep(1)
    try m.replace(staged)
    let now = m.lib.pages[0].items[0].asset
    check(now != big && contents(m.assets)[now] == media[big], "neue Datei")
    check(contents(m.assets)[big] == Data("anders".utf8), "nicht überschrieben")
    print("Fehlende Sicherheitskopie und abweichende Mediendatei OK")

    // Nothing changes on a broken backup.
    let good = try Data(contentsOf: file)
    func rejected(_ what: String, _ url: URL) {
      let (lib, disk, files) = (m.lib, json(m), contents(m.assets))
      var message = ""
      do { _ = try Backup.open(url) } catch { message = error.localizedDescription }
      check(!message.isEmpty, what + " angenommen")
      check(m.lib == lib && json(m) == disk && contents(m.assets) == files, what + " änderte etwas")
      print("Abgelehnt:", what, "·", message)
    }
    let bad = tmp.appendingPathComponent("Kaputt.notizwerk")
    for cut in [0, 10, good.count / 3, good.count / 2, good.count - 200] {
      try good.prefix(cut).write(to: bad)
      rejected("abgeschnitten nach \(cut) Byte", bad)
    }
    // Every shorter file must be refused or still be complete.
    for cut in (good.count - 200)..<good.count {
      try good.prefix(cut).write(to: bad)
      if let s = try? Backup.open(bad) {
        check(
          s.library == before && contents(s.folder.appendingPathComponent("Medien")) == media,
          "unvollständig angenommen bei \(cut)")
      }
    }
    var flipped = good
    flipped[good.count / 2] ^= 0xFF
    try flipped.write(to: bad)
    rejected("ein Byte verändert", bad)
    try Data("kein Archiv".utf8).write(to: bad)
    rejected("fremde Datei", bad)

    var lib = Library()
    lib.pages = [Sheet(items: [Item(kind: .file, asset: UUID().uuidString + ".bin")])]
    func craft(_ entries: [(String, Data, ArchiveHeader.EntryType)]) throws {
      try Backup.archive(bad) { out in
        for (path, data, type) in entries { try Backup.add(out, path, data, type: type) }
      }
    }
    let plain = try JSONEncoder().encode(Library())
    try craft([("Bibliothek.json", plain, .regularFile)])
    check((try? Backup.open(bad)) != nil, "selbst gebaute Datei ist lesbar")
    try craft([("Bibliothek.json", JSONEncoder().encode(lib), .regularFile)])
    rejected("fehlendes Medium", bad)
    for path in [
      "../draussen", "Medien/../../draussen", "/tmp/draussen", "Medien/..", "Medien/.versteckt",
      "Medien/a/b", "Fehlt/..", "anderes",
    ] {
      try craft([(path, Data("x".utf8), .regularFile), ("Bibliothek.json", plain, .regularFile)])
      rejected("Pfad " + path, bad)
    }
    try craft([("Medien/a", Data(), .link), ("Bibliothek.json", plain, .regularFile)])
    rejected("symbolischer Link", bad)
    lib.pages[0].items[0].asset = "../Bibliothek.json"
    try craft([("Bibliothek.json", JSONEncoder().encode(lib), .regularFile)])
    rejected("Verweis mit ..", bad)

    // Media that were already gone do not make the backup unusable.
    let holes = Board(root: tmp.appendingPathComponent("Luecke"))
    holes.lib.pages[0].items = [Item(kind: .file, asset: UUID().uuidString + ".bin")]
    holes.save()
    check(try Backup.pack(json(holes), assets: holes.assets, to: bad) == 1, "eine fehlt")
    let partial = try Backup.open(bad)
    try other.merge(partial.folder, missing: partial.missing)
    try holes.replace(partial)
    print("Schon vorher fehlendes Medium OK")

    // A failure while copying media leaves everything as it was.
    (lib0, disk0, files0) = (m.lib, stored(m), contents(m.assets))
    var broken = try Backup.open(file)
    broken.folder = tmp.appendingPathComponent("gibtesnicht")
    sleep(1)
    check((try? m.replace(broken)) == nil, "Fehler gemeldet")
    check(m.lib == lib0 && stored(m) == disk0 && contents(m.assets) == files0, "unverändert")
    sleep(1)
    let target = try Backup.open(file)
    try Data("neu".utf8).write(to: target.folder.appendingPathComponent("Medien/neu.bin"))
    try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: m.assets.path)
    check((try? m.replace(target)) == nil, "Medien nicht schreibbar")
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: m.assets.path)
    check(m.lib == lib0 && stored(m) == disk0, "unverändert ohne Schreibrecht")
    print("Fehler beim Ersetzen OK")

    // Course notebooks of the device stay, course content of the backup arrives privately.
    let tag = CourseTag(account: "s|u", course: "c", staff: true, heading: true)
    let school = Board(root: tmp.appendingPathComponent("Kurs"))
    let course = Node(kind: .book, title: "Kurs · Bio", key: "Kurs · Bio", course: tag)
    var shared = Sheet(name: "Kursseite")
    shared.node = course.id
    shared.course = CoursePage(tag: tag)
    var gone = Sheet(name: "Nur in der Sicherung")
    gone.node = course.id
    gone.course = CoursePage(tag: tag)
    var link = Item(kind: .link, value: NodeLink.string(gone.id))
    link.label = "x"
    school.lib.pages[0].items = [link]
    school.lib.nodes = (school.lib.nodes ?? []) + [course]
    school.lib.pages += [shared, gone]
    school.lib.courseBooks = ["s|uc": "Kurs · Bio"]
    school.lib.cards = [Card(book: "Kurs · Bio", front: "alt", back: "")]
    school.save()
    let first = school.lib.pages[0].id
    _ = try Backup.pack(json(school), assets: school.assets, to: bad)
    school.lib.pages.removeAll { $0.id == gone.id }
    school.lib.pages[1].name = "Neuer Kursinhalt"
    school.lib.cards = [Card(book: "Kurs · Bio", front: "neu", back: "")]
    var mine = Sheet(name: "Privat danach")
    mine.node = school.lib.pages[0].node
    school.lib.pages.append(mine)
    school.save()
    let device = school.lib
    try school.replace(Backup.open(bad))
    let after = school.lib
    check(
      after.nodes!.first { $0.id == course.id } == device.nodes!.first { $0.id == course.id },
      "Kursheft")
    check(
      after.pages.first { $0.id == shared.id } == device.pages.first { $0.id == shared.id },
      "Kursseite")
    check(!after.pages.contains { $0.id == mine.id }, "Privates aus der Sicherung")
    let copy = after.pages.first { $0.name == "Nur in der Sicherung" }!
    check(copy.id != gone.id && copy.course == nil, "private Kopie")
    check(after.nodes!.first { $0.id == copy.node }!.course == nil, "außerhalb des Kurses")
    check(after.pages.first { $0.id == first }!.items[0].value == NodeLink.string(copy.id), "Link folgt")
    check(after.cards!.map(\.front) == ["neu"], "Kurskarten")
    check(after.courseBooks == device.courseBooks, "Bindung")
    check(Set(after.pages.map(\.id)).count == after.pages.count, "eindeutig")
    school.undo()
    check(school.lib == device, "Rückgängig mit Kurs")
    school.undo(true)
    check(school.lib == after, "Wiederholen mit Kurs")
    // A second time the same result, not a second copy.
    sleep(1)
    try school.replace(Backup.open(bad))
    check(school.lib.pages.count == after.pages.count, "kein Doppel")
    // Published since the backup: the old private state must not share the identity.
    var published = school.lib
    let i = published.pages.firstIndex { $0.id == first }!
    published.pages[i].node = course.id
    published.pages[i].course = CoursePage(tag: tag)
    let mixed = Library.restored(try Backup.open(bad).library, over: published)
    check(Set(mixed.pages.map(\.id)).count == mixed.pages.count, "nach Veröffentlichen eindeutig")
    print("Kursheft bleibt erhalten OK")

    // A backup folder of earlier versions.
    let folder = tmp.appendingPathComponent("Notizwerk-ABC")
    try fm.copyItem(at: school.root, to: folder)
    let legacy = try Backup.open(folder)
    check(legacy.library == school.lib, "alter Ordner")
    try other.merge(legacy.folder, missing: legacy.missing)
    try fm.createSymbolicLink(
      at: folder.appendingPathComponent("Medien/link"), withDestinationURL: m.file)
    rejected("alter Ordner mit symbolischem Link", folder)
    print("Sicherung vollständig geprüft")
  }
}
