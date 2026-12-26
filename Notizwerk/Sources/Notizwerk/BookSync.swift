#if !os(macOS)
  import BackgroundTasks
#endif
import CoreImage
import CryptoKit
import PDFKit
import Security
import SwiftUI

// The access of this device, kept in the keychain. Can be blocked on the server at any time.
enum DeviceKey {
  private static func query(_ server: String) -> [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: "de.tafelwerk.notizwerk.zugang", kSecAttrAccount: server]
  }
  static func read(_ server: String) -> String? {
    var q = query(server)
    q[kSecReturnData] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }
  static func write(_ server: String, _ token: String?) {
    SecItemDelete(query(server) as CFDictionary)
    guard let token else { return }
    var q = query(server)
    q[kSecValueData] = Data(token.utf8)
    q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    SecItemAdd(q as CFDictionary, nil)
  }
  @MainActor static var name: String {
    #if os(macOS)
      Host.current().localizedName ?? "Mac"
    #else
      UIDevice.current.name
    #endif
  }
}

enum SyncLight {
  case good, busy, bad
  var color: Color { self == .good ? .green : self == .busy ? .yellow : .red }
  var name: String { self == .good ? "Synchron" : self == .busy ? "Wird aktualisiert" : "Nicht synchron" }
}
struct SyncDot: View {
  let light: SyncLight
  var body: some View {
    Circle().fill(light.color).frame(width: 11, height: 11).overlay(Circle().stroke(.primary.opacity(0.3), lineWidth: 1))
      .accessibilityLabel(light.name)
  }
}

// Keeps chosen private notebooks in step with the server: fetch, combine, send.
@MainActor final class BookSyncer: ObservableObject {
  weak var board: Board?
  weak var school: School?
  @Published var status = ""
  @Published var progress: Double?
  @Published var remote = [JSON]()
  @Published var used = 0.0
  @Published var quota = 0.0
  @Published private(set) var running = false
  @Published private(set) var pending = true  // Something here is not on the server yet.
  @Published private(set) var failed = false  // Stays until a round succeeds.
  @Published private var pictureFailed: Date?
  private(set) static weak var current: BookSyncer?
  private(set) var halted = false  // Refused because of the licence. Until the user asks for it or comes back.
  private var refused = Set<String>(), refusal = ""  // Media the server has no room for.
  @Published private(set) var web = [String: String]()  // Notebooks shown in the browser, with their shared address.
  var device = DeviceKey.name
  private var seen = -1, done = -1, changedAt = Date.distantPast, checked = Date.distantPast
  private let scan = SyncScan()
  private let files = MediaIndex()

  func attach(_ board: Board, _ school: School) {
    objectWillChange.send()  // The light needs both.
    self.board = board
    self.school = school
    Self.current = self
  }
  func key(_ id: UUID) -> String { id.uuidString }
  var online: Bool { school?.user.isEmpty == false }
  func isOn(_ id: UUID) -> Bool { board?.lib.sync?[key(id)] != nil }
  // Another account on this device must not touch the notebook.
  func foreign(_ id: UUID) -> Bool {
    guard let s = board?.lib.sync?[key(id)], online else { return false }
    return s.account != school?.account
  }
  private var active: [String: BookSync] {
    guard let board, let school, online else { return [:] }
    return (board.lib.sync ?? [:]).filter { $0.value.account == school.account }
  }

  // MARK: When

  // The light of a notebook. Nil without an account: nobody asked for a sync.
  func light(_ id: UUID?) -> (light: SyncLight, text: String)? {
    guard let board, let school, let id, School.saved != nil || online || board.lib.sync != nil else { return nil }
    if board.lib.nodes?.first(where: { $0.id == id })?.course != nil {
      guard online else { return (.bad, "Nicht angemeldet") }
      let text = school.syncStatus
      return (text.hasPrefix("Aktualisiert") ? .good : text.isEmpty ? .busy : .bad, text.isEmpty ? "Kurs wird aktualisiert" : text)
    }
    guard isOn(id) else { return (.bad, "Dieses Heft liegt nur auf diesem Gerät") }
    guard online else { return (.bad, "Nicht angemeldet. Dieses Heft wird gerade nicht abgeglichen") }
    if foreign(id) { return (.bad, "Dieses Heft gehört zu einem anderen Konto") }
    if board.damaged { return (.bad, "Abgleich pausiert · Speichern gesperrt") }
    if progress != nil { return (.busy, status) }
    if failed || pictureFailed != nil { return (.bad, status) }
    return pending ? (.busy, "Wird gleich abgeglichen") : (.good, status)
  }
  private func look() {
    let now = board?.generation != done
    if pending != now { pending = now }
  }
  // Keeps the system from slowing down or suspending the app during a round.
  private func awake() -> () -> Void {
    #if os(macOS)
      let activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "Abgleich der Hefte")
      return { ProcessInfo.processInfo.endActivity(activity) }
    #else
      var id = UIBackgroundTaskIdentifier.invalid
      let end = {
        if id != .invalid { UIApplication.shared.endBackgroundTask(id) }
        id = .invalid
      }
      id = UIApplication.shared.beginBackgroundTask { end() }
      return end
    #endif
  }
  #if os(macOS)
    // Between the rounds too, as long as notebooks are kept in step. Otherwise a hidden app nearly stops.
    private var alert: NSObjectProtocol?
    private func stayAlert(_ on: Bool) {
      if on, alert == nil {
        alert = ProcessInfo.processInfo.beginActivity(
          options: .userInitiatedAllowingIdleSystemSleep, reason: "Abgleich der Hefte")
      } else if !on, let old = alert {
        ProcessInfo.processInfo.endActivity(old)
        alert = nil
      }
    }
  #else
    static let wake = "de.tafelwerk.notizwerk.abgleich"
    // The system decides when, at the earliest after a quarter of an hour.
    static func plan() {
      guard current?.active.isEmpty == false else { return }
      let request = BGAppRefreshTaskRequest(identifier: wake)
      request.earliestBeginDate = Date(timeIntervalSinceNow: 900)
      try? BGTaskScheduler.shared.submit(request)
    }
    // Woken up while the app is not on screen.
    static func woken() async {
      plan()
      guard let sync = current, !sync.halted else { return }
      if !sync.online { _ = try? await sync.school?.resume() }
      await sync.run(again: false)
    }
  #endif

  // Called every second. Sends after a pause in writing and looks for news now and then.
  func tick() {
    look()
    #if os(macOS)
      stayAlert(!active.isEmpty)
    #endif
    guard let board, !running, !halted, !active.isEmpty, idle else { return }
    if board.generation != seen {
      seen = board.generation
      changedAt = .now
    }
    if let at = pictureFailed, Date.now.timeIntervalSince(at) > 300 { pictured = -1 }
    if seen == done, pictured != seen, Date.now.timeIntervalSince(changedAt) > 30 {
      Task { await showInBrowser() }
      return
    }
    let mine = seen != done && Date.now.timeIntervalSince(changedAt) > 4
    guard mine || Date.now.timeIntervalSince(checked) > 20 else { return }
    Task { await run(again: false) }
  }
  // The app is about to be suspended, or is back.
  func hurry() {
    checked = .distantPast
    guard !active.isEmpty else { return }
    let end = awake()
    Task {
      await run()
      end()
    }
  }
  private var idle: Bool {
    guard let board else { return false }
    return !board.damaged && !board.copying && !board.editingInline && board.canvas?.draft == nil
      && board.canvas?.moving.isEmpty != false
  }
  // Waits until nobody is drawing. Gives up after a while, the next round tries again.
  private func pause() async throws {
    for _ in 0..<100 {
      if idle { return }
      try await Task.sleep(nanoseconds: 200_000_000)
    }
    throw CancellationError()
  }
  // Again: also what was refused before.
  func run(again: Bool = true) async {
    guard !running, online, let board else { return }
    running = true
    let end = awake()
    if again {
      halted = false
      refused = []
      if pictureFailed != nil { pictured = -1 }
    }
    defer {
      running = false
      progress = nil
      checked = .now
      look()
      #if !os(macOS)
        // Suspended before the delayed saving would come.
        if UIApplication.shared.applicationState == .background, board.status == "Sichere …" { board.save(whole: false) }
      #endif
      end()
    }
    do {
      let start = board.generation
      for _ in 0..<5 {
        try await fetch()
        if try await send() { break }
      }
      // Whatever was written in the meantime starts the next round.
      done = max(start, applied)
      failed = !refused.isEmpty
      status =
        active.isEmpty
        ? ""
        : refused.isEmpty
          ? "Abgeglichen · " + Date.now.formatted(date: .omitted, time: .shortened)
          : "Seiten mit neuen Medien nicht gesendet · " + refusal
    } catch is CancellationError {
      status = "Wartet auf eine Schreibpause"
    } catch {
      failed = true
      halted = SchoolError.refused(error)
      status = "Abgleich pausiert · " + error.localizedDescription
    }
  }
  private var applied = -1

  // MARK: Switches

  func refresh() async throws {
    guard let school else { return }
    await school.renew()
    let d = try await school.call("books")
    remote = d.rows("books")
    used = (d["used"] as? NSNumber)?.doubleValue ?? 0
    quota = (d["quota"] as? NSNumber)?.doubleValue ?? 0
  }
  func turnOn(_ id: UUID, _ title: String) async throws {
    guard let board, let school, !board.damaged else { return }
    try keepSafe(board)
    let d = try await school.call("bookOn", ["book": key(id).lowercased(), "title": title])
    guard let born = d["born"] as? Int else { throw SchoolError("Serverantwort ungültig.") }
    board.lib.sync = (board.lib.sync ?? [:]).merging([key(id): BookSync(account: school.account, born: born)]) { $1 }
    board.changed()
    await run()
    try await refresh()
  }
  func turnOff(_ id: UUID, everywhere: Bool) async throws {
    guard let board, let school else { return }
    if everywhere { _ = try await school.call("bookOff", ["book": key(id).lowercased()]) }
    board.lib.sync?[key(id)] = nil
    if board.lib.sync?.isEmpty == true { board.lib.sync = nil }
    board.changed()
    try await refresh()
  }
  // One copy per day before a notebook is combined for the first time.
  private func keepSafe(_ board: Board) throws {
    board.save()
    guard board.status == "Gesichert" else { throw SchoolError("Speichern ist fehlgeschlagen.") }
    let copy = board.root.appendingPathComponent("Stand-vor-Abgleich-" + Backup.stamp("yyyyMMdd") + ".json")
    if !FileManager.default.fileExists(atPath: copy.path) {
      try FileManager.default.copyItem(at: board.file, to: copy)
    }
  }

  // MARK: Server → library

  private func fetch() async throws {
    guard let board, let school else { return }
    var since = active.mapValues { ($0.cursor, $0.born) }
    guard !since.isEmpty else { return }
    var pulls = [String: SyncPull]()
    var wanted = [String: (hash: String, page: Bool)]()
    var gone = [String]()
    var more = true
    while more {
      let d = try await school.call(
        "pull", ["books": since.map { ["id": $0.key.lowercased(), "since": $0.value.0, "born": $0.value.1] }])
      more = d["more"] as? Bool == true
      for b in d.rows("books") {
        let id = b.text("id").uppercased()
        guard let uuid = UUID(uuidString: id), let old = since[id] else { continue }
        if b["gone"] as? Bool == true {
          gone.append(id)
          since[id] = nil
          continue
        }
        let cursor = b["since"] as? Int ?? old.0
        since[id] = (cursor, old.1)
        for e in b.rows("entries") {
          guard let eid = UUID(uuidString: e.text("id")), let rev = e["rev"] as? Int else { continue }
          let body = (e["body"] as? String).map { Data($0.utf8) }
          pulls[id, default: SyncPull(book: uuid, since: cursor, rows: [])].rows.append(SyncRow(id: eid, rev: rev, body: body))
          for f in e.rows("files") where body != nil { wanted[f.text("name")] = (f.text("hash"), true) }
        }
        pulls[id]?.since = cursor
      }
      if since.isEmpty { more = false }
    }
    for id in gone {
      let title = board.lib.nodes?.first { $0.id.uuidString == id }?.title
      board.lib.sync?[id] = nil
      if let title { board.notice = "„\(title)“ wird nicht mehr abgeglichen. Es bleibt auf diesem Gerät" }
      board.changed()
    }
    guard !pulls.isEmpty else { return }
    try await download(wanted.mapValues(\.hash))
    let list = Array(pulls.values)
    let folder = bases(board)
    let (scan, device) = (scan, device)
    while true {
      try await pause()
      let lib = board.lib
      let plan = try await Task.detached(priority: .utility) {
        try scan.plan(lib, list, device: device) { try? Data(contentsOf: Self.file(folder, $0)) }
      }.value
      // Somebody kept writing while this was worked out: once more with the new state.
      guard idle, board.lib == lib else { continue }
      apply(plan, board)
      try await keep(plan.bases, folder)
      return
    }
  }
  private func apply(_ plan: SyncPlan, _ board: Board) {
    var l = board.lib
    l.sync = plan.sync
    if plan.sets.isEmpty && plan.drops.isEmpty {
      if l != board.lib {
        board.lib = l
        board.changed()
      }
      applied = board.generation
      return
    }
    l.apply(plan)
    let open = board.page
    let next =
      l.pages.firstIndex { $0.id == open.id } ?? l.pages.firstIndex { $0.node == open.node }
      ?? l.pages.firstIndex { $0.book == open.book } ?? 0
    let moved = l.pages[next].id != open.id
    if moved || l.pages[next].items != open.items {
      board.stop()
      board.selection = []
      board.annotationID = nil
    }
    // Older steps get the same changes. Otherwise undoing would take back the work of another device.
    board.past = board.past.map { old in
      var old = old
      old.apply(plan)
      return old
    }
    board.future = board.future.map { old in
      var old = old
      old.apply(plan)
      return old
    }
    board.current = 0
    board.lib = l
    board.current = next
    if moved { board.showPosition() }
    if plan.copies > 0 {
      board.notice =
        plan.copies == 1
        ? "Eine Seite wurde an zwei Geräten geändert. Dein Stand liegt als Kopie daneben"
        : "\(plan.copies) Seiten wurden an zwei Geräten geändert. Dein Stand liegt jeweils als Kopie daneben"
    }
    board.canvas?.needsDisplay = true
    board.changed()
    applied = board.generation
  }

  // MARK: Library → server

  private struct Outgoing {
    var book: String, id: UUID, kind: String, base: Int, body: Data?, hash: String?, media: Set<String>
    var rank: Int { body == nil ? 4 : kind == "node" ? 0 : kind == "card" ? 1 : kind == "page" ? 2 : 3 }
  }
  // False if something changed on the server in the meantime.
  private func send() async throws -> Bool {
    guard let board, let school else { return true }
    try await pause()
    let lib = board.lib
    var own = board.generation
    let states = active
    let scan = scan
    var list = try await Task.detached(priority: .utility) { () throws -> [Outgoing] in
      let o = Outline(lib)
      var list = [Outgoing]()
      for (book, state) in states {
        let local = scan.bodies(lib, o, UUID(uuidString: book)!)
        for (id, body) in local {
          let mark = state.marks[id.uuidString]
          let hash = try scan.hash(id, body)
          if hash == mark?.hash { continue }
          list.append(
            Outgoing(
              book: book, id: id, kind: body.kind, base: mark?.rev ?? 0, body: try body.encoded(), hash: hash,
              media: body.page?.media ?? []))
        }
        for (id, mark) in state.marks where mark.hash != nil {
          guard let uuid = UUID(uuidString: id), local[uuid] == nil else { continue }
          list.append(Outgoing(book: book, id: uuid, kind: "page", base: mark.rev, body: nil, hash: nil, media: []))
        }
      }
      return list.sorted { ($0.book, $0.rank, $0.id.uuidString) < ($1.book, $1.rank, $1.id.uuidString) }
    }.value.filter { $0.media.isDisjoint(with: refused) }
    guard !list.isEmpty else { return true }
    let known = try await upload(list.reduce(into: Set<String>()) { $0.formUnion($1.media) })
    // Without room for new media everything else still goes out.
    list.removeAll { !$0.media.isDisjoint(with: refused) }
    let folder = bases(board)
    var clean = true
    var rest = list[...]
    var sent = 0
    while let first = rest.first {
      // A few megabytes at a time, one notebook after the other.
      var size = 0
      let part = rest.prefix { e in
        size += e.body?.count ?? 0
        return e.book == first.book && (size < 6_000_000 || e.id == first.id)
      }.prefix(1000)
      rest = rest.dropFirst(part.count)
      let title = lib.nodes?.first { $0.id.uuidString == first.book }?.title
      var args: JSON = [
        "book": first.book.lowercased(), "born": states[first.book]!.born,
        "entries": part.map { e -> JSON in
          [
            "id": e.id.uuidString.lowercased(), "kind": e.kind, "base": e.base,
            "body": e.body.map { String(decoding: $0, as: UTF8.self) as Any } ?? NSNull(),
            "files": e.media.sorted().compactMap { n in known[n].map { ["name": n, "hash": $0] } },
          ]
        },
      ]
      if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { args["title"] = String(title.prefix(300)) }
      let d = try await school.call("push", args)
      let results = Dictionary(d.rows("results").map { ($0.text("id").uppercased(), $0) }, uniquingKeysWith: { a, _ in a })
      var state = board.lib.sync?[first.book]
      var all = true
      var last = 0
      for e in part {
        guard let rev = results[e.id.uuidString]?["rev"] as? Int else {
          all = false
          continue
        }
        state?.marks[e.id.uuidString] = SyncMark(rev: rev, hash: e.hash)
        last = max(last, rev)
      }
      // Nothing from others in between: there is no need to fetch the own entries again.
      if all, let c = state?.cursor, let before = d["before"] as? Int, before <= c { state?.cursor = max(c, last) }
      if state != nil {
        board.lib.sync![first.book] = state
        // Whatever somebody changed during the transfer is not sent yet.
        let untouched = board.generation == own
        board.changed()
        if untouched {
          own = board.generation
          applied = own
        }
      }
      try await keep(part.compactMap { e in e.body.map { (e.id, $0) } }, folder)
      clean = clean && all
      sent += part.count
      progress = Double(sent) / Double(list.count)
    }
    return clean
  }

  // MARK: Media

  // Uploads what the server lacks. Returns the hash of every file that exists here.
  private func upload(_ names: Set<String>) async throws -> [String: String] {
    guard let board, let school, !names.isEmpty else { return [:] }
    status = "Medien werden geprüft …"
    let (files, folder) = (files, board.assets)
    let known = try await Task.detached(priority: .utility) { try files.hashes(names, folder) }.value
    var missing = [(hash: String, offset: Int)]()
    var chunk = 8 << 20
    let hashes = Array(Set(known.values))
    for start in stride(from: 0, to: hashes.count, by: 2000) {
      let d = try await school.call("blobs", ["hashes": Array(hashes[start..<min(start + 2000, hashes.count)])])
      missing += d.rows("missing").map { ($0.text("hash"), $0["offset"] as? Int ?? 0) }
      chunk = d["chunk"] as? Int ?? chunk
    }
    let place = Dictionary(known.map { ($1, folder.appendingPathComponent($0)) }, uniquingKeysWith: { a, _ in a })
    try await transfer(missing, "Medien werden gesendet") { [chunk] item in
      guard let url = place[item.hash] else { return }
      let handle = try FileHandle(forReadingFrom: url)
      defer { try? handle.close() }
      let size = Int(try handle.seekToEnd())
      var offset = item.offset
      repeat {
        try handle.seek(toOffset: UInt64(offset))
        let data = try handle.read(upToCount: chunk) ?? Data()
        do { try await school.sendBlob(item.hash, offset, size, data) } catch let error where SchoolError.refused(error) {
          await self.refuse(known.filter { $0.value == item.hash }.map(\.key), error)
          return
        }
        offset += data.count
        if data.isEmpty && offset < size { throw SchoolError("Datei konnte nicht gelesen werden.") }
      } while offset < size
    }
    return known
  }
  private func refuse(_ names: [String], _ error: Error) {
    refused.formUnion(names)
    refusal = error.localizedDescription
  }
  private func download(_ wanted: [String: String]) async throws {
    guard let board, let school else { return }
    let folder = board.assets
    let list = wanted.filter { name, _ in
      !name.contains("/") && !name.hasPrefix(".")
        && !FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path)
    }.map { (name: $0.key, hash: $0.value) }
    try await transfer(list, "Medien werden geladen") { item in
      let tmp = try await school.loadBlob(item.hash)
      defer { try? FileManager.default.removeItem(at: tmp) }
      guard try MediaIndex.hash(tmp) == item.hash else { throw SchoolError("Eine Datei kam beschädigt an.") }
      try? FileManager.default.moveItem(at: tmp, to: folder.appendingPathComponent(item.name))
      guard FileManager.default.fileExists(atPath: folder.appendingPathComponent(item.name).path) else {
        throw SchoolError("Eine Datei ließ sich nicht speichern. Ist noch Platz frei?")
      }
    }
  }
  // Four at a time.
  private func transfer<T: Sendable>(_ list: [T], _ title: String, _ step: @escaping @Sendable (T) async throws -> Void) async throws {
    guard !list.isEmpty else { return }
    var ready = 0
    var next = list.makeIterator()
    try await withThrowingTaskGroup(of: Void.self) { group in
      for _ in 0..<4 { if let item = next.next() { group.addTask { try await step(item) } } }
      while try await group.next() != nil {
        ready += 1
        status = "\(title) · \(ready) von \(list.count)"
        progress = Double(ready) / Double(list.count)
        if let item = next.next() { group.addTask { try await step(item) } }
      }
    }
  }

  // MARK: Browser

  private var pictured = -1
  func isShown(_ id: UUID) -> Bool { web[key(id)] != nil }
  func address(_ id: UUID) -> String? {
    guard let link = web[key(id)], !link.isEmpty, let school else { return nil }
    return school.server + "/heft#" + link
  }
  // QR code of an address.
  static func code(_ text: String) -> CGImage? {
    let f = CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data(text.utf8), "inputCorrectionLevel": "M"])
    return f?.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
  }
  func loadWeb() async throws {
    guard let school else { return }
    web = Dictionary(
      try await school.call("webState").rows("books").map { ($0.text("id").uppercased(), $0.text("link")) },
      uniquingKeysWith: { a, _ in a })
  }
  func show(_ id: UUID, _ on: Bool) async throws {
    _ = try await school?.call("webOn", ["book": key(id).lowercased(), "on": on])
    try await loadWeb()
    pictured = -1
    if on { await showInBrowser() }
  }
  // Without a password sharing ends.
  func share(_ id: UUID, _ password: String?) async throws {
    _ = try await school?.call("share", ["book": key(id).lowercased(), "password": password as Any? ?? NSNull()])
    try await loadWeb()
  }
  // Renders every page that changed since its last picture. Private objects are not part of it.
  func showInBrowser() async {
    guard !running, online, let board, let school else { return }
    running = true
    let end = awake()
    defer {
      running = false
      progress = nil
      end()
    }
    let start = board.generation
    // Set first: a switch used meanwhile resets it, and the next round starts.
    pictured = start
    pictureFailed = nil
    do {
      try await loadWeb()
      let o = board.outline
      for (book, state) in active where web[book] != nil {
        let id = book.lowercased()
        let there = Dictionary(
          try await school.call("webViews", ["book": id]).rows("views").map { ($0.text("id").uppercased(), $0.text("source")) },
          uniquingKeysWith: { a, _ in a })
        // The number in front changes when pages have to be rendered again by a newer app.
        let list = o.treePages(UUID(uuidString: book)!).map { board.lib.pages[$0] }.compactMap { s in
          state.marks[s.id.uuidString].flatMap { m in m.hash.map { (sheet: s, source: "2-" + $0, rev: m.rev) } }
        }.filter { there[$0.sheet.id.uuidString] != $0.source }
        for (n, e) in list.enumerated() {
          try await pause()
          // Somebody went on writing: later, with the new state.
          guard board.generation == start else {
            pictured = -1
            return
          }
          let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
          defer { try? FileManager.default.removeItem(at: tmp) }
          let (sheet, assets) = (e.sheet, board.assets)
          let (hash, size, text, sheets) = try await Task.detached(priority: .utility) {
            var sheets = [[String: Any]]()
            try Board.writePDF(tmp, [sheet], assets) { b, ids in
              sheets.append([
                "box": [b.minX, b.minY, b.width, b.height].map(Double.init), "items": ids.map(\.uuidString),
              ])
            }
            // Only what can be seen in the picture can be found.
            return (try MediaIndex.hash(tmp), try tmp.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0,
              String((PDFDocument(url: tmp)?.string ?? "").prefix(50_000)),
              try JSONSerialization.data(withJSONObject: sheets))
          }.value
          let missing = try await school.call("blobs", ["hashes": [hash]])
          if let m = missing.rows("missing").first {
            let chunk = missing["chunk"] as? Int ?? 8 << 20
            let handle = try FileHandle(forReadingFrom: tmp)
            defer { try? handle.close() }
            var offset = m["offset"] as? Int ?? 0
            while offset < size {
              try handle.seek(toOffset: UInt64(offset))
              guard let part = try handle.read(upToCount: chunk), !part.isEmpty else { break }
              try await school.sendBlob(hash, offset, size, part)
              offset += part.count
            }
          }
          _ = try await school.call(
            "putViews",
            [
              "book": id,
              "pages": [
                [
                  "id": e.sheet.id.uuidString.lowercased(), "source": e.source, "title": String(e.sheet.name.prefix(500)),
                  "node": (e.sheet.node?.uuidString ?? book).lowercased(), "text": text, "hash": hash,
                  // Which state of the page this is, and where its objects are. Needed to write on it.
                  "rev": e.rev, "sheets": String(decoding: sheets, as: UTF8.self),
                ]
              ],
            ])
          status = "Browseransicht · \(n + 1) von \(list.count)"
          progress = Double(n + 1) / Double(list.count)
        }
      }
      if progress != nil { status = "Browseransicht ist aktuell" }
    } catch is CancellationError {
      pictured = -1
    } catch {
      // Not again every second.
      pictureFailed = .now
      status = "Browseransicht pausiert · " + error.localizedDescription
    }
  }

  // MARK: Last common version of every entry, needed to combine two changes.

  private func bases(_ board: Board) -> URL { board.root.appendingPathComponent("Abgleich") }
  nonisolated private static func file(_ folder: URL, _ id: UUID) -> URL {
    folder.appendingPathComponent(id.uuidString + ".json")
  }
  private func keep(_ list: [(id: UUID, data: Data)], _ folder: URL) async throws {
    guard !list.isEmpty else { return }
    try await Task.detached(priority: .utility) {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      for e in list { try e.data.write(to: Self.file(folder, e.id), options: .atomic) }
    }.value
  }
}

// Content hashes of media files. Files never change under the same name, size and date tell.
final class MediaIndex: @unchecked Sendable {
  private var known = [String: (size: Int, date: Date, hash: String)]()
  static func hash(_ url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var sum = SHA256()
    while try autoreleasepool(invoking: {
      guard let part = try handle.read(upToCount: 1 << 20), !part.isEmpty else { return false }
      sum.update(data: part)
      return true
    }) {}
    return sum.finalize().map { String(format: "%02x", $0) }.joined()
  }
  // Used by one sync round at a time.
  func hashes(_ names: Set<String>, _ folder: URL) throws -> [String: String] {
    var result = [String: String]()
    for name in names {
      let url = folder.appendingPathComponent(name)
      guard let v = try? FileManager.default.attributesOfItem(atPath: url.path), let size = v[.size] as? Int,
        let date = v[.modificationDate] as? Date
      else { continue }  // Was already missing on this device.
      if let old = known[name], old.size == size, old.date == date {
        result[name] = old.hash
      } else {
        let h = try Self.hash(url)
        known[name] = (size, date, h)
        result[name] = h
      }
    }
    return result
  }
}

extension School {
  private func blob(_ hash: String, _ more: String = "") throws -> URLRequest {
    guard let u = URL(string: server + "/blob?hash=" + hash + more) else { throw SchoolError("Serveradresse prüfen.") }
    var r = URLRequest(url: u)
    r.setValue("1", forHTTPHeaderField: "X-Notizwerk")
    r.timeoutInterval = 300
    return r
  }
  nonisolated func sendBlob(_ hash: String, _ offset: Int, _ size: Int, _ data: Data) async throws {
    var (r, session) = try await (blob(hash, "&offset=\(offset)&size=\(size)"), self.session)
    r.httpMethod = "POST"
    r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
    let (answer, response) = try await session.upload(for: r, from: data)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw SchoolError(
        (try? JSONSerialization.jsonObject(with: answer) as? JSON)?.text("error") ?? "Datei wurde nicht angenommen.",
        status: (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
  }
  // The result lies next to the system's temporary files and belongs to the caller.
  nonisolated func loadBlob(_ hash: String) async throws -> URL {
    let (r, session) = try await (blob(hash), self.session)
    let (url, response) = try await session.download(for: r)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      try? FileManager.default.removeItem(at: url)
      throw SchoolError("Eine Datei fehlt auf dem Server.")
    }
    return url
  }
  // Signs in again without asking for the password, if this device was allowed to.
  @discardableResult func resume() async throws -> Bool {
    guard let token = DeviceKey.read(server) else { return false }
    do {
      let d = try await call("resume", ["token": token])
      guard d["user"] is JSON else { return false }
      take(d)
      return true
    } catch let e as SchoolError where e.status == 401 {
      DeviceKey.write(server, nil)
      return false
    }
  }
  func remember(_ on: Bool) async {
    let d = on ? try? await call("linkDevice", ["name": String(DeviceKey.name.prefix(80))]) : nil
    DeviceKey.write(server, d?["token"] as? String)
    device = d?["id"] as? String
  }
}
