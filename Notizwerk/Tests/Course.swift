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
    precondition(client.cid == c && client.sid == s)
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
