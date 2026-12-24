import AppKit

@main struct CourseTest {
  @MainActor static func main() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let m = Board(root: dir)
    let client = School()
    client.server = CommandLine.arguments[1]
    let login = try await client.call(
      "login", ["login": "admin", "password": ProcessInfo.processInfo.environment["TEST_PASS"]!])
    client.user = login["user"] as! JSON
    let c = try await client.call("createCourse", ["title": "Chemie"]).text("id")
    let s = try await client.call("section", ["course": c, "title": "Ringe"]).text("id")
    try await client.refresh()
    precondition(client.cid == c && client.detail.rows("sections").count == 2)
    client.sid = s
    client.board = m
    try await client.refresh()
    try await client.refresh()
    precondition(m.lib.pages.count == 2)
    guard let name = client.book(m, c) else { fatalError("Kursheft fehlt") }
    m.openBook(name)
    try await client.sharePage(m, page: m.page)
    try await client.sync(m)
    precondition(client.detail.rows("live").count == 1)
    let id = client.detail.rows("live")[0].text("id")
    m.page.name = "Tafelbild"
    try await client.sync(m)
    try await client.sync(m)
    let remote = try await client.call("readPage", ["section": s, "id": id])
    precondition(remote.text("title") == "Tafelbild" && remote["rev"] as? Int == 2)
    let doc = try client.preview(remote)
    precondition(doc.pageCount == 1)
    _ = try await client.call("unlinkPage", ["section": s, "id": id])
    try await client.sync(m)
    precondition(m.lib.sharedPages?.isEmpty == true)
    let pass = UUID().uuidString
    _ = try await client.call(
      "createUser", ["login": "testkind", "name": "Test", "role": "student", "password": pass])
    let student = School()
    student.server = client.server
    _ = try await student.call("login", ["login": "testkind", "password": pass])
    let auth = try await student.call("password", ["current": pass, "password": UUID().uuidString])
    student.user = auth["user"] as! JSON
    _ = try await client.call(
      "member", ["course": c, "user": student.user.text("id"), "add": true])
    student.board = m
    try await student.refresh()
    let job = try await student.call("note", ["section": s, "title": "Versuch"]).text("id")
    let data = try await student.call("job", ["id": job])
    try m.receive(
      data, server: student.server, user: student.user.text("id"), book: student.book(m, c)!,
      section: "Ringe")
    let assignment = m.page.assignment!
    m.lib.autoDrafts = [assignment.batch.uuidString: try student.draftSignature(m, assignment)]
    m.page.assignment?.answer = "Beobachtung"
    try await student.sync(m)
    try await student.sync(m)
    let viewed = try await client.call("job", ["id": job])
    precondition(viewed.rows("content")[0].text("answer") == "Beobachtung")
    precondition((viewed["job"] as? JSON)?["rev"] as? Int == 1)
    print("Kursheft, Freigabe, Vorschau, Widerruf und automatischer Schülerentwurf OK")
    let p = Sheet(
      name: "A4", paper: .portrait,
      items: [Item(kind: .text, box: CGRect(x: 100, y: 100, width: 120, height: 60), value: "Test")]
    )
    let pictures = try m.snapshots([p])
    let mat = try await client.call("publish", ["section": s, "title": "Test", "pages": pictures])
      .text("id")
    let result = try await client.call("material", ["section": s, "material": mat])
    let fake: JSON = [
      "job": ["id": "test", "name": "A", "rev": 0, "title": "Test"], "pages": result.rows("pages"),
      "content": [
        [
          "answer": "OK",
          "strokes": [["color": "#123456", "width": 2.5, "points": [[0.2, 0.3], [0.5, 0.6]]]],
        ]
      ],
    ]
    try m.receive(fake, server: client.server, user: "test", book: "Kurs", section: "Ringe")
    precondition(m.page.items.count == 2 && m.page.items[0].locked)
    let saved = Board(root: dir)
    precondition(saved.page.assignment?.answer == "OK")
    let images = try saved.snapshots([saved.page])
    precondition(images.count == 1 && images[0].text("image").hasPrefix("data:image/jpeg;"))
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let target = dir.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: target) }
    saved.relocate(to: saved.assets, defaults: defaults)
    precondition(!saved.copying && saved.root == dir)
    saved.relocate(to: target, defaults: defaults)
    try Data("Test".utf8).write(to: saved.assets.appendingPathComponent("test.bin"))
    saved.edit { $0.name = "Während der Kopie" }
    while saved.copying { try await Task.sleep(nanoseconds: 20_000_000) }
    guard let dest = defaults.url(forKey: Board.storageKey) else {
      throw SchoolError(saved.transferStatus)
    }
    let migrated = Board(root: dest)
    precondition(migrated.page.name == "Während der Kopie")
    precondition(
      FileManager.default.fileExists(
        atPath: migrated.assets.appendingPathComponent("test.bin").path))
    precondition(FileManager.default.fileExists(atPath: m.file.path))
    print("Ordnerwechsel und parallele Änderungen OK")
    print("Swift ↔ Server, Seitenbilder und lokale Wiederherstellung OK")
  }
}
