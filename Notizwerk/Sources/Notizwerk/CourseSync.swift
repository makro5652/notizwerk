import CryptoKit
import SwiftUI

// Keeps the course notebooks of the library in step with the server. Never drops own work:
// what cannot be sent any more is kept as a private copy.
extension School {
  var account: String { server + "|" + user.text("id") + "|" }
  func book(_ board: Board, _ course: String) -> String? {
    user.isEmpty ? nil : board.lib.courseBooks?[account + course]
  }
  func courseID(_ board: Board) -> String? {
    guard !user.isEmpty, let t = board.courseTag(board.page.node), t.account == account else { return nil }
    return t.course
  }
  static let oldServer =
    "Der Kursserver ist zu alt dafür. Bitte zuerst den Server aktualisieren."
  nonisolated static func stable(_ name: String) -> UUID {
    let b = Array(SHA256.hash(data: Data(name.utf8)))
    return b.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
  }
  func heading(_ course: String, _ part: String) -> UUID {
    Self.stable(account + course + "|" + part)
  }
  // Brings a deleted course book back, from the archive if it is still there.
  func openBook(_ board: Board, _ course: String) {
    guard let name = book(board, course) else { return }
    if board.bookNode(name) == nil {
      if let old = board.trashRoots.first(where: { root in
        board.archived(root.id).contains { $0.tag == name }
      }) {
        board.restoreNode(old.id)
      } else {
        board.lib.courseBooks?[account + course] = nil
        ensureBooks(board)
        if let d = details[course] { mirror(board, d) }
      }
    }
    if let n = book(board, course).flatMap(board.bookNode) {
      board.collapsed.remove(n.tag)
      if !board.open(n.id) {
        var s = Sheet(paper: .portrait)
        s.node = n.id
        board.add(s)
      }
    }
  }
  func ensureBooks(_ board: Board) {
    guard !user.isEmpty, !board.damaged, !board.copying else { return }
    board.adopt()
    var names = Set((board.lib.nodes ?? []).map(\.tag))
    var bindings = board.lib.courseBooks ?? [:]
    var nodes = [Node]()
    for course in courses {
      let id = course.text("id")
      let key = account + id
      if bindings[key] != nil { continue }  // Deleted course books stay deleted.
      let base = "Kurs · " + course.text("title")
      var name = base
      var n = 1
      while names.contains(name) || bindings.values.contains(name) {
        n += 1
        name = base + " (\(n))"
      }
      names.insert(name)
      bindings[key] = name
      nodes.append(
        Node(
          kind: .book, title: name, key: name,
          course: CourseTag(account: account, course: id, staff: teacher, heading: true)))
    }
    if !nodes.isEmpty {
      board.lib.courseBooks = bindings
      board.lib.nodes = (board.lib.nodes ?? []) + nodes
      board.changed()
    }
  }

  // MARK: Server → library

  func dirty(_ board: Board, _ s: Sheet) -> Bool {
    guard let c = s.course, c.loaded != nil || c.original else { return false }
    return c.signature != signature(board, s)
  }
  // Comparing unchanged pages is cheap, hashing full ones is not.
  func signature(_ board: Board, _ s: Sheet) -> String? {
    if let (old, value) = signatures[s.id], old.items == s.items, old.name == s.name,
      old.paper == s.paper, old.grid == s.grid, old.tint == s.tint, old.off == s.off,
      old.course?.answers == s.course?.answers, old.course?.aside == s.course?.aside
    {
      return value
    }
    guard let value = try? board.courseSignature(s) else { return nil }
    signatures[s.id] = (s, value)
    return value
  }
  // Place for pages that must not appear in the course.
  func privateBook(_ l: inout Library, _ course: String) -> UUID {
    let id = heading(course, "privat")
    if l.nodes?.contains(where: { $0.id == id }) == true { return id }
    let title = (l.courseBooks?[account + course] ?? "Kurs") + " (privat)"
    let n = Node(
      id: l.trashNodes?.contains { $0.id == id } == true ? UUID() : id, kind: .book, title: title)
    l.nodes = (l.nodes ?? []) + [n]
    return n.id
  }
  func keepCopy(_ l: inout Library, _ s: Sheet, _ course: String) {
    var copy = Library.copies([], [s]).pages[0]
    copy.name += " · eigener Stand " + Date.now.formatted(date: .numeric, time: .shortened)
    copy.node = privateBook(&l, course)
    l.pages.append(copy)
  }
  func mirror(_ board: Board, _ d: JSON) {
    let id = (d["course"] as? JSON)?.text("id") ?? ""
    guard !id.isEmpty, d["nodes"] != nil, !board.damaged, !board.copying, !board.editingInline, board.canvas?.draft == nil,
      board.canvas?.moving.isEmpty != false, let name = book(board, id), let top = board.bookNode(name)
    else { return }
    var l = board.lib
    let first = top.course?.heading != true || (l.sharedPages?.isEmpty == false)
    let staff = teacher
    let rows = d.rows("nodes")
    let known = Set(rows.compactMap { UUID(uuidString: $0.text("id")) })
    var originals = Set<UUID>()
    if first {
      // Before 0.15 shared pages had another id on the server.
      for (key, link) in l.sharedPages ?? [:] where link.account == account && link.course == id {
        if let old = UUID(uuidString: key), let new = UUID(uuidString: link.remote), known.contains(new) {
          l.renumber(old, new)
          originals.insert(new)
        }
        l.sharedPages?[key] = nil
      }
    }
    // Areas.
    func tag(_ area: String?, _ owner: String? = nil, heading: Bool = true, fixed: Bool = false)
      -> CourseTag
    {
      CourseTag(
        account: account, course: id, staff: staff, area: area, owner: owner, heading: heading,
        fixed: fixed)
    }
    var nodes = [Node]()
    func area(_ part: String, _ title: String, _ parent: UUID, _ t: CourseTag) -> UUID {
      let n = Node(id: heading(id, part), parent: parent, kind: .folder, title: title, course: t)
      nodes.append(n)
      return n.id
    }
    _ = area("library", "Inhaltsbibliothek", top.id, tag("library"))
    if staff {
      _ = area("prep", "Vorbereitung", top.id, tag("prep"))
      let list = area("students", "Schülerhefte", top.id, tag(nil))
      for p in d.rows("members") where p.text("role") == "student" {
        _ = area("student" + p.text("id"), p.text("name"), list, tag("student", p.text("id")))
      }
    } else {
      let me = user.text("id")
      _ = area("student" + me, "Mein Heft", top.id, tag("student", me))
    }
    func parent(_ r: JSON) -> UUID {
      UUID(uuidString: r.text("parent"))
        ?? heading(id, r.text("area") == "student" ? "student" + r.text("owner") : r.text("area"))
    }
    let kinds: [String: NodeKind] = ["book": .book, "folder": .folder, "section": .section]
    for r in rows {
      guard let kind = kinds[r.text("kind")], let nid = UUID(uuidString: r.text("id")) else { continue }
      nodes.append(
        Node(
          id: nid, parent: parent(r), kind: kind, title: r.text("title"),
          course: tag(
            r.text("area"), r["owner"] as? String, heading: false, fixed: r["fixed"] as? Bool == true)))
    }
    // Students who left keep their book on the server, but it is not listed.
    let places = Set(nodes.map(\.id))
    let old = Set((l.nodes ?? []).filter { $0.course?.course == id && $0.course?.account == account }.map(\.id))
    for n in nodes where !old.contains(n.id) && n.course?.heading == true && n.course?.owner != nil && staff {
      board.collapsed.insert(n.tag)
    }
    // Pages.
    var local = [UUID: Sheet]()
    for s in l.pages where s.course?.tag.course == id && s.course?.tag.account == account || originals.contains(s.id) {
      local[s.id] = s
    }
    l.pages.removeAll { local[$0.id] != nil }
    var pages = [Sheet]()
    for r in rows where r.text("kind") == "page" {
      guard let pid = UUID(uuidString: r.text("id")), places.contains(parent(r)) else { continue }
      var s: Sheet
      if let known = local.removeValue(forKey: pid) {
        s = known
      } else if let i = l.trash?.firstIndex(where: { $0.id == pid && $0.course != nil }) {
        s = l.trash!.remove(at: i)
      } else {
        s = Sheet(id: pid, name: r.text("title"), paper: .portrait, grid: .plain)
      }
      let rev = r["rev"] as? Int ?? 0
      let version = r["version"] as? Int ?? 0
      var c = s.course ?? CoursePage(tag: tag(nil))
      c.tag = tag(r.text("area"), r["owner"] as? String, heading: false, fixed: r["fixed"] as? Bool == true)
      if originals.contains(pid) {
        c.original = r["mine"] as? Bool == true
        c.rev = rev
      }
      if c.original && staff && c.rev != rev {
        // Somebody continued from another copy of this library.
        keepCopy(&l, s, id)
        c.original = false
        c.loaded = nil
      }
      c.rev = rev
      c.version = version
      c.state = r["state"] as? String
      c.correction = r["correction"] as? Int ?? 0
      c.stale = r["stale"] as? Bool == true
      if c.title != r.text("title") {
        c.title = r.text("title")
        s.name = c.title
      }
      s.node = parent(r)
      s.course = c
      if !c.editable, !c.original, dirty(board, s) {
        // Handed in elsewhere while this device still had changes.
        keepCopy(&l, s, id)
        s.course?.loaded = nil
        s.items = []
      }
      pages.append(s)
    }
    // Gone from the course: own work goes to the archive, pictures of others are dropped.
    for s in local.values where s.course?.original == true || dirty(board, s) {
      var s = s
      s.node = nil
      l.trash = (l.trash ?? []) + [s]
    }
    l.pages += pages
    l.nodes = (l.nodes ?? []).filter { !old.contains($0.id) || $0.id == top.id }
    if let i = l.nodes?.firstIndex(where: { $0.id == top.id }) { l.nodes![i].course = tag(nil) }
    l.nodes! += nodes
    // Private things directly inside the notebook move to a private book.
    let writable = Set(nodes.filter { $0.course!.writable }.map(\.id))
    let closed = old.union(places).union([top.id]).subtracting(writable)
    for i in l.nodes!.indices where l.nodes![i].course == nil {
      if let p = l.nodes![i].parent, closed.contains(p) {
        let book = privateBook(&l, id)
        l.nodes![i].parent = book
      }
    }
    if first { l.pages.removeAll { $0.node == top.id && $0.course == nil && $0.items.isEmpty && $0.name == "Kursnotizen" } }
    for i in l.pages.indices where l.pages[i].course == nil {
      if let p = l.pages[i].node, closed.contains(p) {
        let book = privateBook(&l, id)
        l.pages[i].node = book
      }
    }
    if first {
      // Sections whose pages all belong to the course now.
      let book = heading(id, "privat")
      let used = Set(l.pages.compactMap(\.node))
      l.nodes!.removeAll { $0.parent == book && $0.kind == .section && !used.contains($0.id) }
    }
    if l.pages.isEmpty { l.pages = [Sheet()] }
    l.adopt()
    guard l != board.lib else { return }
    let open = board.page
    let next =
      l.pages.firstIndex { $0.id == open.id } ?? l.pages.firstIndex { $0.node == open.node }
      ?? l.pages.firstIndex { $0.book == open.book } ?? 0
    let moved = l.pages[next].id != open.id
    board.current = 0
    board.lib = l
    board.current = next
    if moved {
      board.stop()
      board.selection = []
      board.showPosition()
    }
    board.changed()
  }

  // Fetches the content of a page if this device shows an older one.
  func outdated(_ s: Sheet) -> Bool {
    guard let c = s.course, c.tag.account == account, !(c.original && c.tag.staff) else { return false }
    return c.loaded != c.version || c.loadedCorrection != c.correction || c.shown != c.rev
  }
  func load(_ board: Board, _ id: UUID) async throws {
    // Archived courses keep their pages as they are on this device.
    guard board.lib.pages.contains(where: { $0.id == id && outdated($0) && active($0.course!.tag.course) }) else { return }
    let data = try await call("page", ["id": id.uuidString.lowercased()])
    guard !board.editingInline, let i = board.lib.pages.firstIndex(where: { $0.id == id }),
      var c = board.lib.pages[i].course, let info = data["page"] as? JSON
    else { return }
    var s = board.lib.pages[i]
    let parts = try contents(board, data)
    let correction = data["correction"] as? JSON
    let version = info["version"] as? Int ?? 0
    let mark = correction?["rev"] as? Int ?? 0
    let foreign = c.correcting ? mark != c.loadedCorrection : version != c.loaded
    let fresh = c.loaded == nil || foreign
    let same = c.loaded == version && c.loadedCorrection == mark
    var l = board.lib
    if fresh && dirty(board, s) { keepCopy(&l, s, c.tag.course) }
    if !same {
    let own = fresh ? (c.correcting ? parts.marks : parts.content) : board.ownItems(s)
    let aside = c.correcting ? parts.content : c.tag.area == "student" ? parts.marks : []
    // The background belongs to the page of the student, everyone else only sees it.
    var items = c.correcting || fresh ? parts.frames : []
    items += c.correcting ? aside : own
    items += c.correcting ? own : aside
    s.items = items
    let locked = c.correcting ? parts.frames + aside : aside
    c.aside = locked.map(\.id)
    for j in s.items.indices where c.aside.contains(s.items[j].id) || !(c.correcting || c.tag.writable) {
      s.items[j].locked = true
    }
    if fresh || c.correcting {
      s.paper = parts.paper
      s.grid = .plain
      s.tint = nil
    }
    }
    c.bodies = data.rows("pages").map { $0.text("body") }
    if fresh || c.correcting { c.answers = data.rows("content").map { $0.text("answer") } }
    c.feedback = data.text("feedback")
    c.rev = info["rev"] as? Int ?? c.rev
    c.shown = c.rev
    c.state = info["state"] as? String
    c.version = version
    c.loaded = version
    c.correction = mark
    c.loadedCorrection = mark
    c.stale = correction?["stale"] as? Bool == true
    s.course = c
    if fresh {
      let value = try board.courseSignature(s)
      s.course?.signature = value
    }
    guard let j = l.pages.firstIndex(where: { $0.id == id }) else { return }
    l.pages[j] = s
    // Older steps would bring back a replaced background.
    if !same {
      board.past = []
      board.future = []
    }
    board.lib = l
    if id == board.page.id && fresh { board.standardView() }
    board.changed()
  }
  func contents(_ board: Board, _ data: JSON) throws -> (
    paper: Paper, frames: [Item], content: [Item], marks: [Item]
  ) {
    let pages = data.rows("pages")
    let work = data.rows("content")
    let red = (data["correction"] as? JSON)?.rows("content") ?? []
    guard !pages.isEmpty, work.count == pages.count else { throw SchoolError("Blätter unvollständig.") }
    let wide = pages.map { $0["landscape"] as? Bool == true }
    let paper: Paper = pages.count > 1 ? .free : wide[0] ? .landscape : .portrait
    var frames = [Item]()
    var content = [Item]()
    var marks = [Item]()
    var y = 0.0
    for (i, p) in pages.enumerated() {
      let size = wide[i] ? Paper.landscape.size : a4
      let b = CGRect(origin: CGPoint(x: 0, y: y), size: size)
      y += size.height + 24
      if pages.count > 1 { frames.append(Item(kind: .frame, box: b, locked: true)) }
      let src = work[i].text("snapshot").isEmpty ? p.text("image") : work[i].text("snapshot")
      if let t = try picture(board, src, b) { content.append(t) }
      content += strokes(work[i], b)
      if red.indices.contains(i) {
        if var t = try picture(board, red[i].text("snapshot"), b) {
          t.locked = false
          marks.append(t)
        }
        marks += strokes(red[i], b)
      }
      for k in data.rows("links") where k["page"] as? Int == i {
        let v = ["x", "y", "w", "h"].map { CGFloat((k[$0] as? NSNumber)?.doubleValue ?? 0) }
        content.append(
          Item(
            kind: .link,
            box: CGRect(
              x: b.minX + v[0] * b.width, y: b.minY + v[1] * b.height, width: v[2] * b.width,
              height: v[3] * b.height),
            value: NodeLink.prefix + k.text("target"), asset: Board.linkMark, locked: true))
      }
    }
    return (paper, frames, content, marks)
  }
  private func picture(_ board: Board, _ src: String, _ b: CGRect) throws -> Item? {
    guard !src.isEmpty else { return nil }
    guard let raw = src.components(separatedBy: ",").last, let bytes = Data(base64Encoded: raw),
      let img = NSImage(data: bytes), img.size.width > 0, img.size.height > 0
    else { throw SchoolError("Bild konnte nicht gelesen werden.") }
    // The same picture is stored once, however often it is loaded.
    let name =
      Self.stable(src).uuidString + (src.hasPrefix("data:image/png") ? ".png" : ".jpg")
    let file = board.assets.appendingPathComponent(name)
    if !FileManager.default.fileExists(atPath: file.path) { try bytes.write(to: file, options: .atomic) }
    let z = min(b.width / img.size.width, b.height / img.size.height)
    let (w, h) = (z * img.size.width, z * img.size.height)
    return Item(
      kind: .image, box: CGRect(x: b.midX - w / 2, y: b.midY - h / 2, width: w, height: h),
      asset: name, locked: true)
  }
  private func strokes(_ layer: JSON, _ b: CGRect) -> [Item] {
    let number = { (x: Any?) in CGFloat((x as? NSNumber)?.doubleValue ?? 0) }
    return layer.rows("strokes").map { stroke in
      var t = Item(kind: .pen)
      t.ink.width = number(stroke["width"]) * b.width / 800
      t.ink.enabled = false
      t.ink.color = String(stroke.text("color").dropFirst())
      t.points = (stroke["points"] as? [[NSNumber]] ?? []).compactMap {
        $0.count == 2
          ? CGPoint(
            x: b.minX + $0[0].doubleValue * b.width, y: b.minY + $0[1].doubleValue * b.height) : nil
      }
      t.finish()
      return t
    }
      + layer.rows("texts").map { label in
        let x = b.minX + number(label["x"]) * b.width
        let y = b.minY + number(label["y"]) * b.height
        var t = Item(
          kind: .text, box: CGRect(x: x, y: y, width: max(10, b.maxX - x), height: 60),
          value: label.text("text"))
        t.ink.color = String(label.text("color").dropFirst())
        t.ink.width = number(label["size"]) * b.width / 800
        return t
      }
  }

  // MARK: Library → server

  private func remote(_ id: UUID) -> String { id.uuidString.lowercased() }
  func push(_ board: Board, force: Bool = false) async throws {
    if force { refused = [:] }
    let active = Set(courses.map { $0.text("id") })
    func mine(_ t: CourseTag?) -> Bool {
      t.map { $0.account == account && active.contains($0.course) } ?? false
    }
    // New sections and folders, outer ones first.
    var failed = Set(refused.keys)
    var problem: Error?
    while true {
      let tags = Dictionary(
        (board.lib.nodes ?? []).compactMap { n in n.course.map { (n.id, $0) } },
        uniquingKeysWith: { a, _ in a })
      guard
        let n = board.lib.nodes?.first(where: {
          guard $0.course == nil, !failed.contains($0.id), let p = $0.parent, let t = tags[p] else {
            return false
          }
          return mine(t) && t.writable
        }), let parent = n.parent, var t = tags[parent]
      else { break }
      let kind = [NodeKind.book: "book", .folder: "folder", .section: "section"][n.kind]!
      do {
        _ = try await call(
          "createNode",
          board.coursePlace(parent).merging([
            "course": t.course, "id": remote(n.id), "kind": kind, "title": n.title,
          ]) { _, b in b })
      } catch let e as SchoolError where e.status == 409 {
        if board.lib.nodes?.contains(where: { $0.id == n.id && $0.course == nil }) == true {
          board.lib.renumber(n.id, UUID())
        }
        continue
      } catch let e where SchoolError.refused(e) {
        refused[n.id] = e.localizedDescription
        failed.insert(n.id)
        problem = e
        continue
      }
      t.heading = false
      t.fixed = false
      if let i = board.lib.nodes?.firstIndex(where: { $0.id == n.id }) {
        board.lib.nodes![i].course = t
      } else {
        failed.insert(n.id)
      }
    }
    for id in board.lib.pages.map(\.id) where refused[id] == nil {
      do { try await push(board, id, force: force, mine) } catch let e as SchoolError where e.status == 409 {
        continue  // The next comparison with the server decides.
      } catch {
        if SchoolError.refused(error) { refused[id] = error.localizedDescription }
        problem = error
      }
    }
    if let problem { throw problem }
  }
  private func push(_ board: Board, _ id: UUID, force: Bool, _ mine: (CourseTag?) -> Bool) async throws {
    guard let s = board.lib.pages.first(where: { $0.id == id }) else { return }
    if s.course == nil {
      guard let parent = s.node, var t = board.lib.nodes?.first(where: { $0.id == parent })?.course,
        mine(t), t.writable
      else { return }
      t.heading = false
      t.fixed = false
      var args = board.coursePlace(parent).merging([
        "course": t.course, "id": remote(id), "kind": "page", "title": title(s),
      ]) { _, b in b }
      let pictures = try board.coursePictures(s, paper: true)
      if t.staff {
        args["pages"] = sheets(s, pictures, images: true)
        args["links"] = board.courseLinks(s)
      }
      let response: JSON
      do { response = try await call("createNode", args) } catch let e as SchoolError where e.status == 409 {
        // Only a page that really is unknown gets a new id.
        if board.lib.pages.contains(where: { $0.id == id && $0.course == nil }) {
          board.lib.renumber(id, UUID())
        }
        return
      }
      var c = CoursePage(tag: t, rev: response["rev"] as? Int ?? 0, title: title(s), original: true, loaded: 0)
      if !t.staff { c.state = "open" }
      var sent = s
      sent.course = c
      c.signature = t.staff ? signature(board, sent) : nil
      guard let i = board.lib.pages.firstIndex(where: { $0.id == id }) else { return }
      board.lib.pages[i].course = c
      board.changed()
      if !t.staff { try await push(board, id, force: true, mine) }
      return
    }
    guard let c = s.course, mine(c.tag), c.editable, dirty(board, s) else { return }
    // Wait for a pause in writing, sending takes a moment on full pages.
    if !force && id == board.page.id {
      let value = signature(board, s)
      if waiting != value {
        waiting = value
        return
      }
    }
    let done: JSON
    if c.correcting {
      let marks = try board.coursePictures(s, paper: false).map { ["snapshot": $0.image] }
      done = try await call(
        "correct",
        ["id": remote(id), "rev": c.loadedCorrection, "base": c.loaded ?? 0, "content": marks])
    } else if c.tag.staff {
      let pictures = try board.coursePictures(s, paper: true)
      done = try await call(
        "putPage",
        [
          "id": remote(id), "rev": c.rev, "title": title(s),
          "pages": sheets(s, pictures, images: true), "links": board.courseLinks(s),
        ])
    } else {
      done = try await send(board, s, submit: false)
    }
    let value = signature(board, s)
    guard let i = board.lib.pages.firstIndex(where: { $0.id == id }) else { return }
    board.lib.pages[i].course?.signature = value
    if c.correcting {
      board.lib.pages[i].course?.loadedCorrection = done["rev"] as? Int ?? 0
      board.lib.pages[i].course?.correction = done["rev"] as? Int ?? 0
    } else {
      let rev = done["rev"] as? Int ?? c.rev
      board.lib.pages[i].course?.rev = rev
      board.lib.pages[i].course?.shown = rev
      if c.tag.staff { board.lib.pages[i].course?.title = title(s) }
      if let v = done["version"] as? Int {
        board.lib.pages[i].course?.version = v
        board.lib.pages[i].course?.loaded = v
      }
    }
    board.changed()
  }
  private func title(_ s: Sheet) -> String {
    let name = String(s.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(180))
    return name.isEmpty ? "Seite" : name
  }
  private func sheets(_ s: Sheet, _ pictures: [(image: String, landscape: Bool)], images: Bool) -> [JSON] {
    pictures.enumerated().map { i, p in
      [
        "title": title(s), "landscape": p.landscape, "image": images ? p.image : "",
        "body": s.course?.bodies.indices.contains(i) == true ? s.course!.bodies[i] : "",
      ]
    }
  }
  private func send(_ board: Board, _ s: Sheet, submit: Bool) async throws -> JSON {
    guard let c = s.course else { throw SchoolError("Seite fehlt.") }
    let pictures = try board.coursePictures(s, paper: true)
    var args: JSON = [
      "id": remote(s.id), "rev": c.rev, "submit": submit,
      "content": pictures.enumerated().map { i, p in
        ["answer": c.answers.indices.contains(i) ? c.answers[i] : "", "snapshot": p.image]
      },
    ]
    // Own pages may grow. The number of distributed sheets is fixed.
    if !c.tag.fixed { args["sheets"] = sheets(s, pictures, images: false) }
    return try await call("save", args)
  }

  // MARK: Steps

  func sync(_ board: Board, all: Bool = false) async throws {
    guard !user.isEmpty, !board.damaged, !board.copying, !board.editingInline else { return }
    if all { halted = false }
    var problem: Error?
    do { try await push(board, force: all) } catch { problem = error }
    await sendSeen()
    try await refresh(all: all)
    if board.page.course != nil { try await load(board, board.page.id) }
    if let problem { throw problem }
  }
  func refresh(all: Bool = false) async throws {
    let answer = try await call("courses")
    // Servers before 0.15 describe courses differently. Leave the library alone.
    guard answer["api"] as? Int == 2 else { throw SchoolError(Self.oldServer) }
    courses = answer.rows("courses")
    if !courses.contains(where: { $0.text("id") == cid }) { cid = courses.first?.text("id") ?? "" }
    if let board { ensureBooks(board) }
    for gone in details.keys where !active(gone) {
      details[gone] = nil
      digest(gone)
    }
    if modern == nil { await sendSeen() }
    rounds += 1
    // The open course is followed closely, the others now and then.
    let every = all || rounds % 10 == 1
    for c in courses.map({ $0.text("id") }) where every || c == cid || details[c] == nil {
      let d = try await call("course", ["course": c])
      details[c] = d
      digest(c)
      if let board { mirror(board, d) }
    }
  }
  // Runs after whatever is in progress, so no step gets lost.
  func act(_ operation: @escaping @MainActor () async throws -> Void) {
    Task {
      while busy { try? await Task.sleep(nanoseconds: 40_000_000) }
      busy = true
      defer { busy = false }
      do { try await operation() } catch {
        notice = error.localizedDescription
        board?.error = error.localizedDescription
      }
    }
  }
  func attach(_ board: Board) {
    self.board = board
    board.courseCall = { [weak self, weak board] op, args in
      guard let self, let board else { return }
      Task { @MainActor in
        guard !self.user.isEmpty else {
          board.error = "Zum Ändern der Kursgliederung bitte im Kurs anmelden."
          return
        }
        self.act {
          _ = try await self.call(op, args)
          try await self.sync(board)
        }
      }
    }
    board.courseSeek = { [weak self, weak board] id in
      Task { @MainActor in
        guard let self, let board else { return }
        if self.user.isEmpty {
          board.error = "Zum Öffnen dieses Links bitte im Kurs anmelden."
        } else {
          self.seek(board, id)
        }
      }
    }
    board.courseChanged = { [weak self, weak board] in
      Task { @MainActor in
        guard let self, let board, !self.user.isEmpty else { return }
        self.act { try await self.sync(board, all: false) }
      }
    }
  }
  func submit(_ board: Board) {
    act { [self] in
      board.finishInline()
      guard let s = board.page.course.map({ _ in board.page }), s.course?.editable == true else { return }
      let done = try await send(board, s, submit: true)
      let value = signature(board, s)
      if let i = board.lib.pages.firstIndex(where: { $0.id == s.id }) {
        board.lib.pages[i].course?.signature = value
        // The sent picture and the local objects show the same.
        board.lib.pages[i].course?.loaded = done["version"] as? Int
        board.lib.pages[i].course?.version = done["version"] as? Int ?? 0
        board.lib.pages[i].course?.rev = done["rev"] as? Int ?? 0
        board.lib.pages[i].course?.shown = done["rev"] as? Int ?? 0
        board.lib.pages[i].course?.state = "submitted"
      }
      try await sync(board)
    }
  }
  func review(_ board: Board, _ state: String, _ feedback: String, then: @escaping () -> Void = {}) {
    act { [self] in
      board.finishInline()
      let id = board.page.id
      try await push(board, force: true)
      guard let s = board.lib.pages.first(where: { $0.id == id }), let c = s.course else { return }
      guard !dirty(board, s) else {
        throw SchoolError("Die Korrektur ist noch nicht übertragen. Die Striche bleiben auf diesem Gerät, bitte noch einmal versuchen.")
      }
      _ = try await call(
        "review", ["id": remote(id), "rev": c.rev, "state": state, "feedback": feedback])
      if let i = board.lib.pages.firstIndex(where: { $0.id == id }) {
        board.lib.pages[i].course?.feedback = feedback
      }
      try await sync(board)
      then()
    }
  }
  // Takes back a submission that nobody has started to correct.
  func withdraw(_ board: Board) {
    act { [self] in
      let id = board.page.id
      guard let c = board.page.course else { return }
      _ = try await call("withdraw", ["id": remote(id), "rev": c.rev])
      try await sync(board)
    }
  }
  // Private pages need a template on the server first. It goes to the preparation area.
  // As long as the source stays the same, there is only one.
  func template(_ board: Board, _ id: UUID) async throws -> UUID {
    if let t = board.lib.pages.first(where: { $0.id == id })?.course?.tag ?? board.courseTag(id), t.writable {
      try await push(board, force: true)
      return id
    }
    if let known = unchangedHandout(board, id) {
      try await push(board, force: true)
      return known
    }
    let o = board.outline
    let copy = Library.copies(
      o.branch(id), (o.nodes[id] == nil ? board.lib.pages.indices.filter { board.lib.pages[$0].id == id } : o.treePages(id)).map { board.lib.pages[$0] })
    guard let new = copy.map[id] else { throw SchoolError("Vorlage fehlt.") }
    let prep = heading(cid, "prep")
    board.rearrange {
      $0.nodes = ($0.nodes ?? []) + copy.nodes.map { n in
        var n = n
        if n.id == new { n.parent = prep }
        return n
      }
      $0.pages += copy.pages.map { s in
        var s = s
        if s.id == new { s.node = prep }
        return s
      }
    }
    // Remembered before sending, so a broken connection does not lead to a second template.
    keepHandout(board, id, new)
    try await push(board, force: true)
    return new
  }
  // Follows links that lead to places this library does not know.
  func seek(_ board: Board, _ id: UUID) {
    act { [self] in
      _ = try await call("find", ["id": remote(id)])
      try await refresh(all: true)
      if !board.open(id) { board.error = "Das Ziel dieses Links gibt es nicht mehr." }
    }
  }
}

extension School {
  // Without a search the list shows who is in the course.
  nonisolated static func find(_ all: [JSON], _ members: Set<String>, _ search: String, _ grade: String) -> [JSON] {
    let words = search.split(whereSeparator: \.isWhitespace)
    if words.isEmpty && grade.isEmpty { return all.filter { members.contains($0.text("id")) } }
    return all.filter { u in
      let text = "\(u.text("name")) \(u.text("login")) \(u.text("class"))"
      return (grade.isEmpty || u.text("class") == grade)
        && words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
  }
}
