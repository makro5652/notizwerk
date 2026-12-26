import AppKit

func check(_ ok: Bool, _ text: String, line: Int = #line) {
  guard ok else {
    print("FEHLER Zeile \(line): \(text)")
    exit(1)
  }
}
@MainActor final class Device {
  let m: Board, school = School(), sync = BookSyncer(), dir: URL
  init(_ name: String) {
    dir = FileManager.default.temporaryDirectory.appendingPathComponent("SyncTest-" + UUID().uuidString)
    m = Board(root: dir)
    sync.device = name
  }
  func login(_ user: String, _ password: String, _ server: String = CommandLine.arguments[1]) async throws {
    school.server = server
    school.take(try await school.call("login", ["login": user, "password": password]))
    sync.attach(m, school)
  }
  func run(line: Int = #line) async {
    await sync.run()
    check(sync.status.hasPrefix("Abgeglichen") || sync.status.isEmpty, sync.status, line: line)
    check(m.error == nil, m.error ?? "", line: line)
  }
  func page(_ name: String) -> Sheet? { m.lib.pages.first { $0.name == name } }
  func pages(_ book: UUID) -> [String] { m.outline.treePages(book).map { m.lib.pages[$0].name } }
  func edit(_ name: String, _ f: (inout Sheet) -> Void) {
    m.go(m.lib.pages.firstIndex { $0.name == name }!)
    m.edit(f)
  }
  func add(_ name: String, in node: UUID) -> UUID {
    var s = Sheet(name: name)
    s.node = node
    m.rearrange { $0.pages.append(s) }
    return s.id
  }
}
extension School {
  static func fresh(_ server: String) -> School {
    let s = School()
    s.server = server
    return s
  }
}
func stroke(_ y: CGFloat, _ color: String = "112233") -> Item {
  var t = Item(kind: .pen)
  t.ink.color = color
  t.points = (0...12).map { CGPoint(x: 10.123 + CGFloat($0) * 7.7, y: y + 0.1) }
  t.finish()
  return t
}
// What the licence refuses is not asked again and again, and nothing here gets lost.
@MainActor func licence(_ old: School, _ password: String) async throws {
  check(School().server == School.home && School.saved == nil, "Voreingestellter Server")
  check(old.license.text("plan") == "bestand" && old.allows("courses") && !old.booksFull, "Bestehende Einrichtung ohne Grenzen")
  let without = School()
  check(without.license.isEmpty && without.allows("courses") && !without.booksFull, "Server ohne Tarife: alles wie bisher")
  let c = Device("Tarif"), gate = CommandLine.arguments[2]
  defer { try? FileManager.default.removeItem(at: c.dir) }
  // Sets what is refused, returns how often that happened so far.
  @discardableResult func deny(_ ops: String) async throws -> Int {
    let (d, _) = try await URLSession.shared.data(from: URL(string: gate + "/test?" + ops)!)
    return (try JSONSerialization.jsonObject(with: d) as! JSON)["refused"] as! Int
  }
  try await c.login("lehrer", password, gate)
  let s = c.school
  check(s.booksText == "2 von 2" && s.booksFull && s.allows("sync") && !s.allows("courses"), "Tarif gelesen")
  let book = c.m.newNode(.book, "Tarif", in: nil)!
  func mark(_ id: UUID) -> SyncMark? { c.m.lib.sync?[book.uuidString]?.marks[id.uuidString] }

  try await deny("bookOn")
  do {
    try await c.sync.turnOn(book, "Tarif")
    check(false, "Heft über der Grenze")
  } catch { check(SchoolError.refused(error) && error.localizedDescription.contains("Tarif"), "\(error)") }
  check(!c.sync.isOn(book) && c.m.outline.nodes[book] != nil, "Heft bleibt nur hier")
  try await deny("")
  func light(_ l: SyncLight, _ what: String, line: Int = #line) {
    let now = c.sync.light(book)
    check(now?.light == l, "Licht \(what): \(String(describing: now))", line: line)
  }
  light(.bad, "nicht eingeschaltet")
  try await c.sync.turnOn(book, "Tarif")
  light(.good, "eingeschaltet")

  // No room for a picture: text still goes out, the page with the picture waits.
  var before = try await deny("upload")
  let picture = UUID().uuidString + ".png"
  try Data(repeating: 7, count: 5000).write(to: c.m.assets.appendingPathComponent(picture))
  let text = c.add("Text", in: book), image = c.add("Bild", in: book)
  c.edit("Bild") { $0.items = [Item(kind: .image, box: CGRect(x: 0, y: 0, width: 9, height: 9), asset: picture)] }
  await c.sync.run()
  check(mark(text) != nil && mark(image) == nil && c.sync.status.contains("nicht gesendet"), c.sync.status)
  light(.bad, "Bild fehlt")
  await c.sync.run(again: false)
  var count = try await deny("")
  check(count == before + 1 && c.page("Bild")?.items.count == 1, "Bild nur einmal versucht")
  await c.run()
  check(mark(image) != nil, "Nachgeholt")
  light(.good, "nachgeholt")

  // Refused altogether: waits instead of trying every second.
  before = try await deny("pull")
  c.edit("Text") { $0.items.append(stroke(10)) }
  c.sync.tick()
  light(.busy, "geschrieben")
  let pages = c.m.lib.pages
  await c.sync.run()
  c.sync.tick()
  try await Task.sleep(nanoseconds: 4_500_000_000)
  c.sync.tick()
  try await Task.sleep(nanoseconds: 300_000_000)
  count = try await deny("")
  check(c.sync.halted && count == before + 1 && c.m.lib.pages == pages, "Keine Wiederholung: \(count - before)")
  await c.run()
  check(!c.sync.halted, "Weiter nach Aufforderung")
  light(.good, "nach Aufforderung")
  // Written during a transfer: not yet on the server, so not green either.
  c.edit("Text") { $0.items.append(stroke(20)) }
  let round = Task { await c.sync.run() }
  while !c.sync.running { await Task.yield() }
  try await Task.sleep(nanoseconds: 1_000_000)
  c.edit("Text") { $0.items.append(stroke(30)) }
  await round.value
  let after = c.sync.light(book)?.light
  try await deny("push")
  await c.sync.run()
  check(after != .good || !c.sync.halted, "Grün, obwohl noch etwas fehlte")
  try await deny("")
  await c.run()
  light(.good, "danach")
  c.school.server = "http://127.0.0.1:9"
  await c.sync.run()
  light(.bad, "ohne Verbindung")
  c.school.server = gate
  await c.run()
  light(.good, "wieder verbunden")

  // The same for a course.
  s.attach(c.m)
  s.cid = try await s.call("createCourse", ["title": "Tarif"]).text("id")
  try await s.sync(c.m, all: true)
  before = try await deny("createNode")
  // The new section starts a round by itself.
  let section = c.m.newNode(.section, "Neu", in: s.heading(s.cid, "prep"))!
  for _ in 0..<100 where s.busy || s.refused.isEmpty { try await Task.sleep(nanoseconds: 50_000_000) }
  check(s.refused[section] != nil && c.m.error?.contains("Tarif") == true, "Abschnitt abgelehnt und gemeldet")
  try await s.sync(c.m)
  count = try await deny("")
  check(count == before + 1 && c.m.outline.nodes[section] != nil, "Kurs fragt nur einmal: \(count - before)")
  try await s.sync(c.m, all: true)
  check(c.m.outline.nodes[section]?.course != nil && s.refused.isEmpty, "Kurs nachgeholt")
  print("✓ Tarif und Status 402")
}
@main struct SyncTest {
  @MainActor static func main() async throws {
    setvbuf(stdout, nil, _IONBF, 0)
    let (a, b) = (Device("Mac"), Device("iPad"))
    defer { for d in [a, b] { try? FileManager.default.removeItem(at: d.dir) } }
    let password = ProcessInfo.processInfo.environment["TEST_PASS"]!
    try await a.login("lehrer", password)
    try await b.login("lehrer", password)

    // A notebook with everything in it.
    let bio = a.m.newNode(.book, "Bio", in: nil)!
    let cells = a.m.newNode(.section, "Zelle", in: bio)!
    let secret = a.m.newNode(.book, "Nur hier", in: nil)!
    let first = a.add("Mikroskop", in: cells)
    _ = a.add("Privates", in: secret)
    let picture = UUID().uuidString + ".png"
    var bytes = Data(count: 9_000_000)
    bytes.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, 9_000_000) }
    try bytes.write(to: a.m.assets.appendingPathComponent(picture))
    a.edit("Mikroskop") { $0.items = [stroke(10), Item(kind: .image, box: CGRect(x: 0, y: 0, width: 9, height: 9), asset: picture)] }
    a.m.lib.cards = [Card(book: a.m.bookNode(bio.uuidString)!.tag, front: "ATP?", back: "Energie")]
    a.m.lib.colors = [a.m.bookNode(bio.uuidString)!.tag: "AA0000"]
    a.m.changed()

    // Nothing leaves the device before the switch is on.
    await a.run()
    try await a.sync.refresh()
    check(a.sync.remote.isEmpty, "Heft ohne Schalter auf dem Server")
    try await a.sync.turnOn(bio, "Bio")
    check(a.sync.remote.map { $0.text("title") } == ["Bio"], "Nur das eingeschaltete Heft")
    check(!a.m.lib.pages.isEmpty && a.m.lib.sync?.count == 1, "Schalter gemerkt")

    // The second device sees it in the list, and gets it only on request.
    await b.run()
    check(b.page("Mikroskop") == nil, "Ungefragt geladen")
    try await b.sync.refresh()
    check(b.sync.remote.count == 1, "Liste")
    try await b.sync.turnOn(bio, "Bio")
    check(b.page("Mikroskop")?.items == a.page("Mikroskop")?.items, "Seite gleich, bis auf die letzte Stelle")
    check(b.pages(bio) == a.pages(bio), "Reihenfolge")
    check(b.m.outline.nodes[cells]?.parent == bio && b.m.outline.nodes[bio]?.title == "Bio", "Gliederung")
    check(try Data(contentsOf: b.m.assets.appendingPathComponent(picture)) == bytes, "Bild")
    check(b.m.lib.cards?.first?.front == "ATP?" && b.m.lib.cards?.first?.book == b.page("Mikroskop")?.book, "Lernkarte")
    check(b.m.bookHex(b.page("Mikroskop")!.book) == "AA0000", "Farbe")
    check(b.page("Privates") == nil, "Fremdes Heft übertragen")
    print("✓ Erstes Übertragen mit Bild, Karten, Farbe und Gliederung")

    // Quiet rounds send nothing.
    let quiet = (a.m.lib.sync, b.m.lib.sync)
    await b.run()
    await a.run()
    await b.run()
    await a.run()
    check(a.m.lib.sync?.mapValues(\.marks) == quiet.0?.mapValues(\.marks) && b.m.lib.sync?.mapValues(\.marks) == quiet.1?.mapValues(\.marks), "Ruhe ohne Änderung")

    // Different pages, then different objects of one page.
    let second = b.add("Zellkern", in: cells)
    a.edit("Mikroskop") { $0.items.append(stroke(20)) }
    await a.run()
    b.edit("Mikroskop") { $0.items.append(stroke(30)) }
    await b.run()
    await a.run()
    check(a.page("Mikroskop")?.items.count == 4 && a.page("Mikroskop") == b.page("Mikroskop").map { s in var s = s; s.book = a.page("Mikroskop")!.book; return s }, "Beide Striche auf beiden Geräten")
    check(a.page("Zellkern") != nil && a.pages(bio) == b.pages(bio), "Neue Seite")
    check(!a.pages(bio).contains { $0.contains("Stand vom") }, "Unnötige Kopie")
    // Deleting an object there and adding one here.
    let old = a.page("Mikroskop")!.items[0].id
    a.edit("Mikroskop") { $0.items.removeAll { $0.id == old } }
    b.edit("Mikroskop") { $0.items.append(stroke(40)) }
    await a.run()
    await b.run()
    await a.run()
    check(a.page("Mikroskop")?.items.count == 4 && a.page("Mikroskop")?.items.contains { $0.id == old } == false, "Gelöschtes Objekt bleibt gelöscht")
    check(a.page("Mikroskop")?.items == b.page("Mikroskop")?.items, "Gleich nach dem Zusammenführen")
    print("✓ Änderungen auf derselben Seite werden vereint")

    // The same object changed at both places: nothing is lost.
    a.edit("Mikroskop") { $0.items[1].ink.color = "FF0000" }
    b.edit("Mikroskop") { $0.items[1].ink.color = "00FF00" }
    await a.run()
    await b.run()
    await a.run()
    check(a.page("Mikroskop")?.items[1].ink.color == "FF0000" && b.page("Mikroskop")?.items[1].ink.color == "FF0000", "Server gilt")
    check(a.page("Mikroskop · Stand vom iPad")?.items[1].ink.color == "00FF00", "Eigener Stand als Kopie")
    check(a.pages(bio) == b.pages(bio), "Kopie auf beiden")
    print("✓ Widerspruch bleibt als Kopie erhalten")

    // Undo does not take back the work of the other device.
    a.edit("Zellkern") { $0.items.append(stroke(50)) }
    b.edit("Mikroskop") { $0.items.append(stroke(60)) }
    await b.run()
    await a.run()
    let count = a.page("Mikroskop")!.items.count
    a.m.undo()
    check(a.page("Zellkern")?.items.isEmpty == true && a.page("Mikroskop")?.items.count == count, "Rückgängig nur für Eigenes")
    await a.run()
    await b.run()
    check(b.page("Mikroskop")?.items.count == count && b.page("Zellkern")?.items.isEmpty == true, "Rückgängig wandert mit")
    a.m.undo(true)
    await a.run()
    await b.run()
    check(b.page("Zellkern")?.items.count == 1, "Wiederholen wandert mit")
    print("✓ Rückgängig")

    // Moving, renaming, sorting.
    let genes = b.m.newNode(.section, "Genetik", in: bio)!
    b.m.move(second, to: genes)
    b.m.renameNode(cells, "Cytologie")
    b.m.move(genes, to: bio, before: cells)
    await b.run()
    await a.run()
    check(a.page("Zellkern")?.node == genes && a.m.outline.nodes[cells]?.title == "Cytologie", "Verschoben und umbenannt")
    check(a.m.outline.children[bio]?.map(\.title) == ["Genetik", "Cytologie"], "Sortiert")
    check(a.pages(bio) == b.pages(bio), "Reihenfolge nach Verschieben")
    print("✓ Gliederung")

    // Deleting a section while the other device still writes in it.
    let doomed = a.m.newNode(.section, "Alt", in: bio)!
    let kept = a.add("Bleibt", in: doomed)
    _ = a.add("Geht", in: doomed)
    await a.run()
    await b.run()
    a.m.deleteNode(doomed)
    b.edit("Bleibt") { $0.items.append(stroke(5)) }
    await a.run()
    await b.run()
    check(b.page("Bleibt") != nil && b.page("Geht") == nil && b.m.outline.nodes[doomed] != nil, "Beschriebenes überlebt")
    check(b.m.lib.trash?.contains { $0.name == "Geht" } == true, "Rest im Archiv")
    await a.run()
    check(a.page("Bleibt")?.items.count == 1 && a.page("Bleibt")?.node == doomed && a.page("Geht") == nil, "Kommt mit Abschnitt zurück")
    check(a.m.lib.trash?.contains { $0.id == kept } != true, "Nicht zugleich im Archiv")
    a.m.deleteNode(doomed)
    await a.run()
    await b.run()
    check(b.page("Bleibt") == nil && b.m.trashRoots.contains { $0.id == doomed }, "Ganzer Abschnitt im Archiv")
    b.m.restoreNode(doomed)
    await b.run()
    await a.run()
    check(a.page("Bleibt") != nil && a.m.outline.nodes[doomed] != nil, "Zurückgeholt")
    print("✓ Löschen, Archiv und Zurückholen")

    // The whole notebook.
    a.m.deleteNode(bio)
    await a.run()
    await b.run()
    check(b.m.outline.nodes[bio] == nil && b.m.trashRoots.contains { $0.id == bio }, "Heft im Archiv")
    try await b.sync.refresh()
    check(b.sync.remote.isEmpty, "Gelöschtes Heft nicht mehr angeboten")
    b.m.restoreNode(bio)
    await b.run()
    await a.run()
    check(a.page("Mikroskop")?.items == b.page("Mikroskop")?.items && a.pages(bio) == b.pages(bio), "Heft zurück")
    check(a.m.lib.trashNodes?.contains { $0.id == bio } != true, "Archiv leer")
    print("✓ Ganzes Heft löschen und zurückholen")

    // Leaving a synchronised notebook asks first.
    check(a.m.move(first, to: secret) && a.m.question != nil && a.page("Mikroskop")?.node == cells, "Rückfrage beim Verschieben")
    a.m.question?.action()
    a.m.question = nil
    await a.run()
    await b.run()
    check(a.page("Mikroskop")?.node == secret && b.page("Mikroskop") == nil, "Nur noch auf diesem Gerät")
    check(b.m.lib.trash?.contains { $0.id == first } == true, "Drüben im Archiv")

    // A restart in between, and a state that was never saved.
    a.m.save()
    let restarted = Board(root: a.dir)
    check(restarted.lib == a.m.lib, "Stand übersteht den Neustart")
    let before = b.m.lib
    b.edit("Zellkern") { $0.items.append(stroke(70)) }
    await b.run()
    b.m.lib = before
    b.m.changed()
    await b.run()
    await a.run()
    check(a.page("Zellkern")?.items.count == 2 && b.page("Zellkern")?.items.count == 2, "Verlorener Stand schadet nicht")

    // In the browser: only finished pictures, without private objects.
    let web = a.m.newNode(.book, "Web", in: nil)!
    let shownPage = a.add("Sichtbar", in: web)
    a.edit("Sichtbar") {
      var open = Item(kind: .text, box: CGRect(x: 40, y: 40, width: 300, height: 30), value: "Zellatmung")
      open.ink.width = 18
      var secret = open
      secret.id = UUID()
      secret.box.origin.y = 100
      secret.value = "Musterlösung"
      secret.hidden = true
      $0.items = [open, secret]
    }
    try await a.sync.turnOn(web, "Web")
    check(!a.sync.isShown(web), "Im Browser nur auf Wunsch")
    try await a.sync.show(web, true)
    check(a.sync.isShown(web) && a.sync.address(web) == nil && a.sync.web.count == 1, "Nur dieses Heft, noch ohne Freigabe")
    var seen = try await a.school.call("webBook", ["book": web.uuidString.lowercased()])
    // A new notebook starts with an empty page of its own.
    func own() -> JSON { seen.rows("pages").first { $0.text("id") == shownPage.uuidString.lowercased() } ?? [:] }
    let text = own().text("text")
    check(text.contains("Zellatmung") && !text.contains("Muster"), "Privates fehlt: " + text)
    check(seen.rows("pages").count == 2, "Alle Seiten des Hefts")
    a.edit("Sichtbar") { $0.name = "Atmung" }
    await a.run()
    await a.sync.showInBrowser()
    seen = try await a.school.call("webBook", ["book": web.uuidString.lowercased()])
    check(own().text("title") == "Atmung", "Änderung erscheint")
    // Written on in the browser: the picture says where its objects are, the app understands the result.
    let id = web.uuidString.lowercased(), pid = shownPage.uuidString.lowercased()
    let raw = try await a.school.call("webPage", ["book": id, "id": pid])
    let shown = raw["shown"] as? JSON ?? [:]
    let sheets = try JSONSerialization.jsonObject(with: Data(shown.text("sheets").utf8)) as! [JSON]
    let page = a.page("Atmung")!
    check(sheets.count == 1 && sheets[0]["items"] as? [String] == [page.items[0].id.uuidString], "Nur Sichtbares im Bild")
    check((sheets[0]["box"] as? [Double])?.first == 0 && shown.text("body") == raw.text("body"), "Endlose Seite beginnt links oben")
    var content = try JSONSerialization.jsonObject(with: Data(raw.text("body").utf8)) as! JSON
    var inner = content["page"] as! JSON
    let browser = try JSONSerialization.jsonObject(with: Data(ProcessInfo.processInfo.environment["BROWSER_PAGE"]!.utf8)) as! JSON
    var made = browser["page"] as! JSON
    inner["items"] = (inner["items"] as! [Any]) + (made["items"] as! [Any])
    content["page"] = inner
    made["node"] = web.uuidString
    func body(_ x: JSON) throws -> String { String(decoding: try JSONSerialization.data(withJSONObject: x), as: UTF8.self) }
    let fresh = made.text("id").lowercased()
    _ = try await a.school.call("push", ["book": id, "born": seen["born"]!, "entries": [
      ["id": pid, "kind": "page", "base": raw["rev"]!, "body": try body(content), "files": [Any]()],
      ["id": fresh, "kind": "page", "base": 0, "body": try body(["v": 1, "page": made]), "files": [Any]()],
    ]])
    await a.run()
    let written = a.page("Atmung")!.items
    check(written.count == 6 && written[1].hidden, "Aus dem Browser, Privates bleibt: \(written.count)")
    let line = written.last!
    check(line.kind == .marker && line.points.count == 3 && line.hit(CGPoint(x: 150, y: 210), 4), "Strich liegt richtig")
    let sheet = a.page("Im Browser")!
    check(sheet.titleItem?.value == "Im Browser" && sheet.items.count == 4 && sheet.node == web, "Neue Seite aus dem Browser")
    await a.run()
    await a.sync.showInBrowser()
    let after = try await a.school.call("webPage", ["book": id, "id": pid])
    check((after["shown"] as? JSON)?.text("body") == after.text("body"), "Neues Bild nach dem Abgleich: " + a.sync.status)
    print("✓ Im Browser geschrieben")
    try await a.sync.share(web, "Glucose1")
    check(a.sync.address(web)?.contains("/heft#") == true && BookSyncer.code(a.sync.address(web)!) != nil, "Adresse und QR-Code")
    try await a.sync.share(web, nil)
    check(a.sync.address(web) == nil && a.sync.isShown(web), "Freigabe beendet")
    try await a.sync.show(web, false)
    check(!a.sync.isShown(web), "Nicht mehr im Browser")
    print("✓ Browseransicht")

    // Signed in without a password after a restart. Only in the test's own keychain entry.
    defer { DeviceKey.write(a.school.server, nil) }
    await a.school.remember(true)
    let again = School()
    again.server = a.school.server
    let back = try await again.resume()
    check(back && again.user.text("login") == "lehrer", "Angemeldet bleiben")
    _ = try await a.school.call("unlinkDevice", ["id": a.school.device!])
    let blocked = try await School.fresh(a.school.server).resume()
    check(!blocked && DeviceKey.read(a.school.server) == nil, "Gesperrtes Gerät")
    print("✓ Angemeldet bleiben")

    // Switching off.
    try await b.sync.turnOff(bio, everywhere: false)
    b.edit("Zellkern") { $0.items.append(stroke(80)) }
    await b.run()
    await a.run()
    check(a.page("Zellkern")?.items.count == 2, "Ausgeschaltet wird nichts gesendet")
    try await b.sync.turnOn(bio, "Bio")
    await a.run()
    check(a.page("Zellkern")?.items.count == 3 && a.pages(bio) == b.pages(bio), "Wieder eingeschaltet ohne Doppelte")
    try await a.sync.turnOff(bio, everywhere: true)
    await b.run()
    check(!b.sync.isOn(bio) && b.page("Zellkern") != nil && b.m.error == nil, "Überall beendet, Inhalt bleibt")
    print("✓ Schalter")
    try await licence(a.school, password)

    // An older app does not touch what a newer one wrote.
    var newer = try SyncBody(page: Sheet()).encoded()
    newer = Data(String(decoding: newer, as: UTF8.self).replacingOccurrences(of: "\"v\":1", with: "\"v\":2").utf8)
    check((try? SyncBody.decode(newer)) == nil, "Neueres Format")

    // Without the common version nobody loses anything either.
    let base = Sheet(name: "S", items: [stroke(1)])
    var x = base, y = base
    x.items.append(stroke(2))
    y.items.append(stroke(3))
    let (data, clash) = try SyncScan.merge(nil, try SyncBody(page: x).encoded(), try SyncBody(page: y).encoded(), kind: "page")
    check(try SyncBody.decode(data).page?.items.count == 3 && !clash, "Vereinigung ohne Ausgangsstand")
    // A crop is part of the object: it travels and merges like any other change.
    let photo = Sheet(name: "S", items: [Item(kind: .image, box: CGRect(x: 0, y: 0, width: 100, height: 80), asset: "a.png")])
    var cut = photo, drawn = photo, other = photo
    cut.items[0].crop(to: CGRect(x: 0.1, y: 0.1, width: 0.5, height: 0.5))
    drawn.items.append(stroke(4))
    other.items[0].crop(to: CGRect(x: 0.4, y: 0.4, width: 0.5, height: 0.5))
    func body(_ s: Sheet) throws -> Data { try SyncBody(page: s).encoded() }
    check(SyncBody.hash(try body(cut)) != SyncBody.hash(try body(photo)), "Zuschnitt ändert den Fingerabdruck")
    let (both, none) = try SyncScan.merge(try body(photo), try body(cut), try body(drawn), kind: "page")
    let merged = try SyncBody.decode(both).page!
    check(!none && merged.items.count == 2 && merged.items[0] == cut.items[0], "Zuschnitt und Strich zusammengeführt")
    check(try SyncScan.merge(try body(photo), try body(cut), try body(other), kind: "page").1, "Zwei Zuschnitte sind ein Konflikt")
    print("Abgleich in Ordnung")
  }
}
