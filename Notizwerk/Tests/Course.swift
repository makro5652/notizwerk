import AppKit

func check(_ ok: Bool, _ text: String, line: Int = #line) {
  guard ok else {
    print("FEHLER Zeile \(line): \(text)")
    exit(1)
  }
}
@main struct CourseTest {
  static var dirs = [URL]()
  @MainActor static func board() -> Board {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    dirs.append(dir)
    return Board(root: dir)
  }
  @MainActor static func connect(_ m: Board, _ login: String, _ password: String, _ server: String? = nil) async throws -> School {
    let s = School()
    s.server = server ?? CommandLine.arguments[1]
    s.user = try await s.call("login", ["login": login, "password": password])["user"] as! JSON
    s.attach(m)
    try await s.sync(m, all: true)
    return s
  }
  // Changes of the outline run in the background.
  @MainActor static func settle(_ s: School) async throws {
    for _ in 0..<6 {
      try await Task.sleep(nanoseconds: 30_000_000)
      while s.busy { try await Task.sleep(nanoseconds: 20_000_000) }
    }
  }
  @MainActor static func sync(_ s: School, _ m: Board) async throws {
    try await settle(s)
    s.act { try await s.sync(m, all: true) }
    try await settle(s)
    check(m.error == nil, m.error ?? "")
  }
  @MainActor static func confirm(_ m: Board, _ s: School) async throws {
    check(m.question != nil, "Rückfrage fehlt")
    m.question?.action()
    m.question = nil
    try await settle(s)
  }
  static func stroke(_ color: String, _ y: CGFloat) -> Item {
    var t = Item(kind: .pen)
    t.ink.color = color
    t.points = (0...20).map { CGPoint(x: 100 + CGFloat($0) * 15, y: y) }
    t.finish()
    return t
  }
  @MainActor static func find(_ m: Board, _ name: String, _ area: String? = nil) -> Sheet? {
    m.lib.pages.first { $0.name == name && (area == nil || $0.course?.tag.area == area) }
  }
  @MainActor static func node(_ m: Board, _ title: String) -> Node? {
    m.lib.nodes?.first { $0.title == title }
  }
  @MainActor static func color(_ m: Board, _ s: Sheet, _ p: CGPoint) throws -> [UInt8] {
    let raw = try m.coursePictures(s, paper: true)[0].image.components(separatedBy: ",")[1]
    let image = NSBitmapImageRep(data: Data(base64Encoded: raw)!)!
    let c = image.colorAt(x: Int(p.x * 2), y: Int(p.y * 2))!
    return [c.redComponent, c.greenComponent, c.blueComponent].map { UInt8($0 * 255) }
  }
  @MainActor static func main() async throws {
    defer { for d in dirs { try? FileManager.default.removeItem(at: d) } }
    let first = ProcessInfo.processInfo.environment["TEST_PASS"]!
    let setup = School()
    setup.server = CommandLine.arguments[1]
    setup.user = try await setup.call("login", ["login": "admin", "password": first])["user"] as! JSON
    let c = try await setup.call("createCourse", ["title": "Chemie"]).text("id")
    let pass = UUID().uuidString
    for login in ["anna", "ben"] {
      _ = try await setup.call(
        "createUser", ["login": login, "name": login.capitalized, "role": "student", "password": first])
      let s = School()
      s.server = setup.server
      _ = try await s.call("login", ["login": login, "password": first])
      let u = try await s.call("password", ["current": first, "password": pass])["user"] as! JSON
      _ = try await setup.call("member", ["course": c, "user": u.text("id"), "add": true])
    }

    // A library from 0.14: one shared page, one private page and a link to the shared one.
    let mac = board()
    let account = setup.server + "|" + setup.user.text("id") + "|"
    let key = "Kurs · Chemie"
    let link = try await setup.call(
      "createNode", ["course": c, "kind": "page", "title": "Tafelbild", "area": "library", "pages": [["title": "T"]]])
    var shared = Sheet(book: key, name: "Tafelbild", paper: .portrait, items: [stroke("0000FF", 200)])
    shared.section = "Ringe"
    let hidden = Sheet(book: key, name: "Nur für mich", items: [stroke("000000", 100)])
    mac.lib.pages[0].items = [Item(kind: .link, value: NodeLink.string(shared.id))]
    mac.lib.pages += [shared, hidden]
    mac.lib.courseBooks = [account + c: key]
    mac.lib.sharedPages = [
      shared.id.uuidString: PageShare(
        account: account, course: c, section: "x", remote: link.text("id"), rev: 1, signature: "alt")
    ]
    mac.adopt()
    let untouched = mac.lib
    let early = School()
    early.server = setup.server
    early.user = setup.user
    early.courses = [["id": c, "title": "Chemie"]]
    early.mirror(mac, ["course": ["id": c], "sections": [JSON](), "live": [JSON]()])
    check(mac.lib == untouched, "Alter Server ändert nichts")
    let teacher = try await connect(mac, "admin", first)
    let board1 = find(mac, "Tafelbild")!
    check(board1.id.uuidString.lowercased() == link.text("id") && board1.course?.original == true, "Kennung")
    check(board1.items.count == 1 && !board1.items[0].locked, "Original bleibt bearbeitbar")
    check(NodeLink.target(mac.lib.pages[0].items[0].value) == board1.id, "Link folgt der neuen Kennung")
    let own = find(mac, "Nur für mich")!
    check(own.course == nil && mac.bookTitle(own.book) == "Kurs · Chemie (privat)", "Privates bleibt privat")
    check(mac.courseTag(own.node) == nil, "Privates Heft gehört nicht zum Kurs")
    check(node(mac, "Vorbereitung") != nil && node(mac, "Schülerhefte") != nil && node(mac, "Anna") != nil, "Bereiche")
    try await sync(teacher, mac)
    try await sync(teacher, mac)
    check(find(mac, "Tafelbild")!.course?.rev == 2, "Genau eine Übertragung")
    check(teacher.detail.rows("nodes").filter { $0.text("kind") == "page" }.count == 1, "Nichts Privates auf dem Server")
    print("Umstellung eines alten Kurshefts OK")

    // Student library.
    let tablet = board()
    let anna = try await connect(tablet, "anna", pass)
    check(node(tablet, "Vorbereitung") == nil && node(tablet, "Ben") == nil && node(tablet, "Mein Heft") != nil, "Sicht der Schülerin")
    tablet.open(board1.id)
    check(tablet.page.course?.loaded == nil && tablet.readOnly, "Noch nicht geladen")
    try await anna.load(tablet, board1.id)
    check(tablet.page.items.count == 1 && tablet.page.items[0].locked && tablet.readOnly, "Nur lesen")
    let blue = try color(tablet, tablet.page, CGPoint(x: 200, y: 200))
    check(blue[2] > 180 && blue[0] < 90, "Bild der Tafel \(blue)")
    tablet.edit { $0.items.append(stroke("FF0000", 50)) }
    check(tablet.page.items.count == 1 && tablet.error != nil, "Schreibschutz")
    tablet.error = nil

    // New section and page in preparation, with a link into the library.
    let prep = node(mac, "Vorbereitung")!.id
    let ring = mac.newNode(.section, "Ringe", in: prep)!
    try await settle(teacher)
    check(mac.lib.nodes!.first { $0.id == ring }?.course?.area == "prep", "Abschnitt auf dem Server")
    var sheet = Sheet(name: "Aufgabe", paper: .portrait, items: [stroke("0000FF", 300)])
    sheet.node = ring
    var jump = Item(kind: .link, box: CGRect(x: 100, y: 500, width: 300, height: 50), value: NodeLink.string(board1.id))
    jump.label = "Tafelbild"
    sheet.items.append(jump)
    mac.add(sheet)
    try await sync(teacher, mac)
    check(find(mac, "Aufgabe")!.course?.rev == 1, "Neue Seite übertragen")
    try await sync(anna, tablet)
    check(find(tablet, "Aufgabe") == nil, "Vorbereitung bleibt verborgen")

    // Second device of the same person: reads, but does not replace the original.
    let pad = board()
    let second = try await connect(pad, "admin", first)
    pad.open(sheet.id)
    try await second.load(pad, sheet.id)
    check(pad.page.name == "Aufgabe" && pad.readOnly && pad.page.course?.original == false, "Zweites Gerät liest")
    pad.copyCourse(pad.page)
    check(pad.page.course == nil && !pad.readOnly && pad.courseTag(pad.page.node) == nil, "Private Kopie")

    // Search in a whole school: name in any order, class, without accents.
    let many: [JSON] = (0..<1500).map { ["id": "s\($0)", "name": "Kind\($0) Müller", "login": "k\($0)", "class": "\(5 + $0 / 250)\($0 % 2 == 0 ? "a" : "b")"] }
    let began = Date.now
    check(School.find(many, ["s3"], "", "").count == 1, "Mitglieder ohne Suche")
    check(School.find(many, [], "muller kind1499", "").count == 1, "Suche nach Namen")
    check(School.find(many, [], "", "7b").count == 125, "Suche nach Klasse")
    check(Date.now.timeIntervalSince(began) < 0.5, "Suche schnell genug")

    // For everybody with the code, until it ends.
    let end = Int(Date.now.timeIntervalSince1970) + 600
    let made = try await teacher.call("setCode", ["id": sheet.id.uuidString.lowercased(), "expires": end])
    let visitor = School()
    visitor.server = teacher.server
    check(try await visitor.call("openCode", ["code": made.text("code")]).rows("pages").count == 1, "Seite mit Code")
    _ = try await teacher.call("endCode", ["id": sheet.id.uuidString.lowercased()])
    check((try? await visitor.call("openCode", ["code": made.text("code")])) == nil, "Code beendet")

    // Distribute twice.
    let distribute: JSON = ["id": sheet.id.uuidString.lowercased(), "all": true, "section": "Allgemein"]
    check(try await teacher.call("distribute", distribute)["count"] as? Int == 2, "Verteilen")
    check(try await teacher.call("distribute", distribute)["count"] as? Int == 0, "Wiederholung")
    try await sync(anna, tablet)
    let work = find(tablet, "Aufgabe")!
    tablet.open(work.id)
    try await anna.load(tablet, work.id)
    check(!tablet.readOnly && tablet.page.course?.tag.fixed == true, "Eigene Kopie")
    check(tablet.courseLink(at: CGPoint(x: 200, y: 520)) == board1.id, "Link im Seitenbild")
    let before = tablet.lib.pages.count
    tablet.removePage()
    check(tablet.lib.pages.count == before && tablet.error != nil, "Verteilte Seite bleibt")
    tablet.error = nil
    tablet.edit { $0.items.append(stroke("00AA00", 400)) }
    tablet.page.course?.answers = ["C6H6"]
    try await sync(anna, tablet)
    try await sync(anna, tablet)
    check(tablet.page.course?.version == 1 && tablet.page.items.contains { $0.isStroke && !$0.locked }, "Objekte bleiben bearbeitbar")

    // The teacher corrects on a layer of its own.
    try await sync(teacher, mac)
    mac.open(work.id)
    try await teacher.load(mac, work.id)
    check(mac.page.course?.answers == ["C6H6"] && !mac.readOnly, "Schülerseite geöffnet")
    check(mac.page.items.allSatisfy(\.locked), "Schülerarbeit ist gesperrt")
    let green = try color(mac, { var s = mac.page; s.course = nil; return s }(), CGPoint(x: 200, y: 400))
    check(green[1] > 130 && green[0] < 90, "Schülerstrich sichtbar \(green)")
    mac.edit { $0.items.append(stroke("FF0000", 450)) }
    mac.edit { $0.items.append(stroke("FF0000", 460)) }
    mac.undo()
    try await sync(teacher, mac)
    check(mac.page.course?.correction == 1, "Korrektur übertragen")
    mac.undo()
    mac.undo(true)
    check(mac.page.course?.correction == 1 && mac.page.items.filter { !$0.locked }.count == 1, "Rückgängig behält den Serverstand")

    try await sync(anna, tablet)
    check(tablet.page.items.filter(\.locked).contains { $0.asset.hasSuffix(".png") }, "Korrektur beim Kind sichtbar")
    check(tablet.page.items.contains { $0.isStroke && !$0.locked }, "Eigener Strich bleibt")
    let sent = try await setup.call("page", ["id": work.id.uuidString.lowercased()])
    check((sent["page"] as? JSON)?["version"] as? Int == 1, "Korrektur ändert die Schülerseite nicht")
    let red = try color(tablet, tablet.page, CGPoint(x: 200, y: 450))
    check(red[1] > 200, "Korrektur ist nicht Teil der Abgabe \(red)")

    // The student goes on, the correction refers to the older state.
    tablet.edit { $0.items.append(stroke("00AA00", 600)) }
    anna.submit(tablet)
    try await settle(anna)
    check(tablet.page.course?.state == "submitted" && tablet.readOnly, "Abgegeben \(anna.notice)")
    try await sync(teacher, mac)
    check(mac.page.course?.stale == true && mac.page.items.filter { !$0.locked }.count == 1, "Hinweis auf älteren Stand")
    teacher.review(mac, "returned", "Prüfe C2")
    try await settle(teacher)
    try await sync(anna, tablet)
    check(tablet.page.course?.feedback == "Prüfe C2" && !tablet.readOnly, "Rückgabe \(teacher.notice)")

    // Conflict: changed in the browser and on the tablet.
    let state = (try await anna.call("page", ["id": work.id.uuidString.lowercased()]))["page"] as! JSON
    _ = try await anna.call(
      "save", ["id": work.id.uuidString.lowercased(), "rev": state["rev"]!, "content": [["answer": "Browser"]]])
    tablet.edit { $0.items.append(stroke("00AA00", 700)) }
    let count = tablet.page.items.count
    try await sync(anna, tablet)
    check(tablet.page.course?.answers == ["Browser"], "Neuer Stand geladen")
    let kept = tablet.lib.pages.first { $0.name.hasPrefix("Aufgabe · eigener Stand") }
    check(kept?.items.count == count && kept?.course == nil, "Eigener Stand bleibt erhalten")

    // Own pages of the student.
    let mine = node(tablet, "Mein Heft")!.id
    var note = Sheet(name: "Mitschrift", items: [stroke("0000FF", 100)])
    note.node = mine
    tablet.add(note)
    try await settle(anna)
    try await sync(anna, tablet)
    check(tablet.page.course?.version == 1 && tablet.page.course?.editable == true, "Eigene Seite übertragen")
    check(!tablet.canMove(note.id, to: node(tablet, "Inhaltsbibliothek")!.id), "Bibliothek ist geschützt")

    // Publishing asks first. Taking a page back asks as well.
    mac.open(sheet.id)
    let shelf = node(mac, "Inhaltsbibliothek")!.id
    check(mac.move(ring, to: shelf), "Verschieben")
    check(mac.lib.nodes!.first { $0.id == ring }?.course?.area == "prep", "Erst nach Rückfrage")
    try await confirm(mac, teacher)
    check(mac.lib.nodes!.first { $0.id == ring }?.course?.area == "library", "Veröffentlicht")
    try await sync(anna, tablet)
    check(find(tablet, "Aufgabe", "library") != nil, "Für den Kurs sichtbar")
    check(mac.page.items.count == 2 && !mac.readOnly, "Original weiter bearbeitbar")
    check(mac.move(sheet.id, to: own.node!), "Zurücknehmen")
    try await confirm(mac, teacher)
    check(find(mac, "Aufgabe")!.course == nil || find(mac, "Aufgabe", "student") != nil, "Wieder privat")
    check(mac.lib.pages.contains { $0.name == "Aufgabe" && $0.course == nil && $0.items.count == 2 }, "Original behalten")
    try await sync(anna, tablet)
    check(find(tablet, "Aufgabe", "library") == nil && find(tablet, "Aufgabe", "student") != nil, "Nur die Kopie bleibt")

    // A template that was deleted elsewhere stays in the archive.
    _ = try await setup.call("deleteNode", ["id": board1.id.uuidString.lowercased()])
    try await sync(teacher, mac)
    check(find(mac, "Tafelbild") == nil && mac.lib.trash?.contains { $0.id == board1.id } == true, "Original im Archiv")
    _ = try await setup.call("restoreNode", ["id": board1.id.uuidString.lowercased()])
    try await sync(teacher, mac)
    check(find(mac, "Tafelbild")?.items.count == 1 && find(mac, "Tafelbild")?.course?.original == true, "Original zurück")

    // Private branch: template in preparation, then distribution.
    let book = mac.newNode(.book, "Reihe", in: nil)!
    let part = mac.newNode(.section, "Einstieg", in: book)!
    _ = part
    teacher.cid = c
    let template = try await teacher.template(mac, book)
    try await sync(teacher, mac)
    check(mac.courseTag(template)?.area == "prep" && mac.courseTag(book) == nil, "Vorlage kopiert")
    check(try await teacher.call("distribute", ["id": template.uuidString.lowercased(), "all": true])["count"] as? Int == 4, "Heft verteilt")

    // Everything survives a restart, also without a connection.
    mac.save()
    let library = Board(root: dirs[0])
    check(library.lib.pages.count == mac.lib.pages.count, "Neustart")
    library.open(work.id)
    check(library.page.items.count == mac.lib.pages.first { $0.id == work.id }!.items.count, "Schülerseite offline lesbar")
    // A backup with course pages can be read again and becomes private.
    let other = board()
    try other.merge(dirs[0])
    check(other.lib.pages.allSatisfy { $0.course == nil } && other.lib.nodes!.allSatisfy { $0.course == nil }, "Sicherung ist privat")
    check(other.lib.pages.count == library.lib.pages.count + 1, "Sicherung vollständig")
    print("Kursnotizbuch, Rechte, Korrektur, Konflikte und Verteilen OK")

    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let target = dirs[0].deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: target) }
    library.relocate(to: library.assets, defaults: defaults)
    precondition(!library.copying && library.root == dirs[0])
    library.relocate(to: target, defaults: defaults)
    try Data("Test".utf8).write(to: library.assets.appendingPathComponent("test.bin"))
    library.edit { $0.name = "Während der Kopie" }
    while library.copying { try await Task.sleep(nanoseconds: 20_000_000) }
    guard let dest = defaults.url(forKey: Board.storageKey) else {
      throw SchoolError(library.transferStatus)
    }
    let migrated = Board(root: dest)
    precondition(migrated.page.name == "Während der Kopie")
    precondition(
      FileManager.default.fileExists(
        atPath: migrated.assets.appendingPathComponent("test.bin").path))
    precondition(FileManager.default.fileExists(atPath: library.file.path))
    print("Ordnerwechsel und parallele Änderungen OK")
    print("Swift ↔ Server, Seitenbilder und lokale Wiederherstellung OK")
    try await daily(setup, first)
    if CommandLine.arguments.count > 2 { try await old(CommandLine.arguments[2], first) }
  }
}
