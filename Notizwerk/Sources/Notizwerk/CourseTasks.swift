import CryptoKit
import SwiftUI

// What a course means for daily work: tasks, new pages, what can be shared, random choice.
// Computed only when the course data changes, never while writing.

struct Work: Identifiable, Equatable {
  let id: UUID  // The page in the student book.
  var owner: String, name: String, title: String
  var state: String?
  var due: Double?, handed: Double?
  var done: Bool { state == "submitted" || state == "reviewed" }
  var given: Bool { done || state == "returned" }  // Has been handed in at least once.
  func overdue(_ now: Date = .now) -> Bool { !done && (due.map { $0 < now.timeIntervalSince1970 } ?? false) }
  var late: Bool { handed.flatMap { h in due.map { h > $0 } } ?? false }
}
struct CourseTask: Identifiable, Equatable {
  let id: String  // The template page.
  var title: String
  var works: [Work]  // Sorted by name.
  var due: Double? { works.compactMap(\.due).max() }
  var ready: Int { works.filter(\.done).count }
  var waiting: Int { works.filter { $0.state == "submitted" }.count }
  func overdue(_ now: Date = .now) -> Int { works.filter { $0.overdue(now) }.count }
  func summary(_ now: Date = .now) -> String {
    let back = works.filter { $0.state == "returned" }.count
    return "\(ready) von \(works.count) abgegeben"
      + (overdue(now) > 0 ? ", \(overdue(now)) überfällig" : "") + (back > 0 ? ", \(back) zur Überarbeitung" : "")
  }
}
struct Overview: Equatable {
  var tasks = [CourseTask]()  // Teachers.
  var mine = [Work]()  // Pupils.
  var source = [UUID: String]()  // Task of a page.
  var fresh = [UUID: [UUID]]()  // New page and the places above it.
  var badge: Int { tasks.isEmpty ? mine.filter { !$0.done }.count : tasks.reduce(0) { $0 + $1.waiting } }

  init() {}
  init(_ d: JSON, me: String, staff: Bool, heading: (String) -> UUID) {
    let rows = d.rows("nodes")
    let byID = Dictionary(rows.map { ($0.text("id"), $0) }, uniquingKeysWith: { a, _ in a })
    var names = [String: String]()
    for p in d.rows("members") where p.text("role") == "student" { names[p.text("id")] = p.text("name") }
    var groups = [String: [Work]]()
    for r in rows where r.text("kind") == "page" {
      guard let id = UUID(uuidString: r.text("id")) else { continue }
      if r["fresh"] as? Bool == true {
        var trail = [UUID]()
        var parent = r.text("parent")
        while let row = byID[parent], trail.count < 40 {
          if let up = UUID(uuidString: parent) { trail.append(up) }
          parent = row.text("parent")
        }
        let area = r.text("area")
        if area == "student" {
          trail.append(heading("student" + r.text("owner")))
          if staff { trail.append(heading("students")) }
        } else {
          trail.append(heading(area))
        }
        fresh[id] = trail
      }
      guard r.text("area") == "student" else { continue }
      let work = Work(
        id: id, owner: r.text("owner"), name: names[r.text("owner")] ?? "", title: r.text("title"),
        state: r["state"] as? String, due: r["due"] as? Double, handed: r["handed"] as? Double)
      if staff {
        let key = r.text("source")
        // Copies of pupils who left the course are not counted.
        guard !key.isEmpty, names[work.owner] != nil else { continue }
        groups[key, default: []].append(work)
        source[id] = key
      } else if work.owner == me, r["fixed"] as? Bool == true {
        mine.append(work)
      }
    }
    tasks = groups.map { key, works in
      CourseTask(
        id: key, title: byID[key]?.text("title") ?? works[0].title,
        works: works.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
    }.sorted { ($0.due ?? .infinity, $0.title) < ($1.due ?? .infinity, $1.title) }
    // Open before done, then by due date. That puts overdue work on top.
    mine.sort { ($0.done ? 1 : 0, $0.due ?? .infinity, $0.title) < ($1.done ? 1 : 0, $1.due ?? .infinity, $1.title) }
  }
}

enum ShortDate {
  static let format: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "de_DE")
    f.dateFormat = "EE, dd.MM., HH:mm"
    return f
  }()
  static func text(_ seconds: Double) -> String { format.string(from: Date(timeIntervalSince1970: seconds)) }
  // A week from now at 23:59.
  static func suggestion(_ now: Date = .now) -> Date {
    let calendar = Calendar.current
    let day = calendar.date(byAdding: .day, value: 7, to: now) ?? now
    return calendar.date(bySettingHour: 23, minute: 59, second: 0, of: day) ?? day
  }
}

extension School {
  func digest(_ course: String) {
    let value = details[course].map {
      Overview($0, me: user.text("id"), staff: teacher) { heading(course, $0) }
    }
    guard overview[course] != value else { return }
    overview[course] = value
    markNews()
  }
  func markNews() {
    var result = Set<UUID>()
    for o in overview.values {
      for (page, trail) in o.fresh where !unseen.contains(page) {
        result.insert(page)
        result.formUnion(trail)
      }
    }
    if result != news { news = result }
  }
  // Only for pages the user really opened. Sent with the next sync.
  func opened(_ page: UUID) {
    guard !user.isEmpty, overview.values.contains(where: { $0.fresh[page] != nil }) else { return }
    unseen.insert(page)
    markNews()
  }
  // Failures stay silent, the next sync tries again. The first call also tells the age of the server.
  func sendSeen() async {
    guard !user.isEmpty, modern != false, modern == nil || !unseen.isEmpty else { return }
    let batch = Array(unseen.prefix(200))
    do {
      _ = try await call("seen", ["ids": batch.map { $0.uuidString.lowercased() }])
      modern = true
      for key in overview.keys { for page in batch { overview[key]?.fresh[page] = nil } }
      unseen.subtract(batch)
      markNews()
    } catch let e as SchoolError where e.errorDescription == Self.oldServer {
      modern = false
    } catch {}
  }
  func task(_ page: UUID) -> (course: String, task: CourseTask)? {
    for (course, o) in overview {
      if let key = o.source[page], let task = o.tasks.first(where: { $0.id == key }) { return (course, task) }
    }
    return nil
  }
  func work(_ page: UUID) -> Work? {
    task(page)?.task.works.first { $0.id == page } ?? overview.values.lazy.flatMap(\.mine).first { $0.id == page }
  }
  // Handed in work of the same task, for correcting in one go.
  func submissions(_ page: UUID) -> [Work] { task(page)?.task.works.filter(\.given) ?? [] }
  // The next one that still waits for a correction.
  func nextWaiting(after page: UUID) -> UUID? {
    let list = submissions(page)
    let at = list.firstIndex { $0.id == page } ?? -1
    return (list.dropFirst(at + 1) + list.prefix(max(0, at))).first { $0.state == "submitted" }?.id
  }
  // Courses that are no longer listed, for instance archived ones, are not synced any more.
  func active(_ course: String) -> Bool { courses.contains { $0.text("id") == course } }
  var owns: Bool { user.text("role") == "admin" || detail["course"].flatMap { ($0 as? JSON)?.text("owner") } == user.text("id") }

  // Text snippets for feedback, per account and only on this device.
  var snippets: [String] {
    get { UserDefaults.standard.stringArray(forKey: "NWBausteine|" + account) ?? [] }
    set {
      objectWillChange.send()
      UserDefaults.standard.set(newValue, forKey: "NWBausteine|" + account)
    }
  }

  // MARK: Templates of private content

  private func handoutKey(_ source: UUID) -> String { account + cid + "|" + source.uuidString }
  // The template made before from this private page or folder, if it still exists.
  func handout(_ board: Board, _ source: UUID) -> UUID? {
    guard let id = board.lib.handouts?[handoutKey(source)]?.components(separatedBy: "|").first.flatMap(UUID.init(uuidString:))
    else { return nil }
    let tag = board.lib.pages.first { $0.id == id }?.course?.tag ?? board.courseTag(id)
    return tag?.course == cid && tag?.account == account && tag?.writable == true ? id : nil
  }
  func contentMark(_ board: Board, _ source: UUID) -> String {
    let o = board.outline
    let pages = o.nodes[source] == nil ? board.lib.pages.indices.filter { board.lib.pages[$0].id == source } : o.treePages(source)
    var text = o.branch(source).map(\.title).joined(separator: "\u{1}")
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    for s in pages.map({ board.lib.pages[$0] }) {
      text += "\u{1}" + s.name + s.paper.rawValue + s.grid.rawValue + (s.tint ?? "")
      text += (try? String(data: encoder.encode(s.items), encoding: .utf8)) ?? ""
    }
    return Data(SHA256.hash(data: Data(text.utf8))).base64EncodedString()
  }
  func unchangedHandout(_ board: Board, _ source: UUID) -> UUID? {
    guard let id = handout(board, source),
      board.lib.handouts?[handoutKey(source)]?.hasSuffix("|" + contentMark(board, source)) == true
    else { return nil }
    return id
  }
  func keepHandout(_ board: Board, _ source: UUID, _ template: UUID) {
    var list = board.lib.handouts ?? [:]
    list[handoutKey(source)] = template.uuidString + "|" + contentMark(board, source)
    board.lib.handouts = list
    board.changed()
  }
}

// MARK: Sharing

struct ShareChoice: Identifiable, Equatable {
  let id: UUID
  var label: String, place: String
}
extension Board {
  // Private content and library or preparation of a course. Never work of pupils or the fixed areas.
  func shareable(_ id: UUID, _ o: Outline, account: String) -> Bool {
    let tag: CourseTag?
    if let s = lib.pages.first(where: { $0.id == id }) {
      tag = s.course?.tag ?? courseTag(s.node, o)
    } else if let n = o.nodes[id] {
      tag = courseTag(id, o)
      if n.course?.heading == true { return false }
    } else {
      return false
    }
    guard let tag else { return true }
    return tag.account == account && tag.staff && (tag.area == "library" || tag.area == "prep")
  }
  private func word(_ kind: NodeKind) -> String {
    kind == .section ? "Abschnitt" : kind == .book ? "Ganzes Heft" : "Ordner"
  }
  // This page, its section, every folder above, the notebook, and what was chosen in the side column.
  func shareChoices(_ source: UUID?, account: String) -> (list: [ShareChoice], selected: UUID?) {
    let o = outline
    var list = [ShareChoice]()
    func add(_ id: UUID, _ label: String, _ parent: UUID?) {
      if shareable(id, o, account: account), !list.contains(where: { $0.id == id }) {
        list.append(ShareChoice(id: id, label: label, place: o.path(parent)))
      }
    }
    add(page.id, "Diese Seite · " + page.name, page.node)
    for n in o.chain(page.node).reversed() { add(n.id, word(n.kind) + " · " + n.title, n.parent) }
    for id in [place, source].compactMap({ $0 }) {
      if let n = o.nodes[id] {
        add(id, word(n.kind) + " · " + n.title, n.parent)
      } else if let s = lib.pages.first(where: { $0.id == id }) {
        add(id, "Seite · " + s.name, s.node)
      }
    }
    let chosen = source ?? (place != page.node ? place : nil) ?? page.id
    return (list, list.contains { $0.id == chosen } ? chosen : list.first?.id)
  }
  // Everything that can be picked from the tree.
  func shareTree(account: String) -> [ShareChoice] {
    let o = outline
    var result = [ShareChoice]()
    func add(_ n: Node) {
      if shareable(n.id, o, account: account) {
        result.append(ShareChoice(id: n.id, label: word(n.kind) + " · " + n.title, place: o.path(n.parent)))
      }
      for i in o.pages[n.id] ?? [] where shareable(lib.pages[i].id, o, account: account) {
        result.append(ShareChoice(id: lib.pages[i].id, label: "Seite · " + lib.pages[i].name, place: o.path(n.id)))
      }
      for child in o.children[n.id] ?? [] { add(child) }
    }
    for n in o.children[nil] ?? [] { add(n) }
    return result
  }
}

// MARK: Random choice

enum Raffle {
  // Nobody twice until everybody who is there had a turn.
  static func draw(
    _ all: [String], drawn: Set<String>, absent: Set<String>, random: (Int) -> Int = { Int.random(in: 0..<$0) }
  ) -> (pick: String?, drawn: Set<String>) {
    let there = all.filter { !absent.contains($0) }
    var done = drawn
    var open = there.filter { !done.contains($0) }
    if open.isEmpty {
      done = []
      open = there
    }
    guard !open.isEmpty else { return (nil, drawn) }
    let pick = open[random(open.count)]
    done.insert(pick)
    return (pick, done)
  }
  static func groups(_ all: [String], size: Int, shuffle: ([String]) -> [String] = { $0.shuffled() }) -> [[String]] {
    guard !all.isEmpty, size > 0 else { return [] }
    let count = max(1, Int((Double(all.count) / Double(size)).rounded()))
    var result = [[String]](repeating: [], count: count)
    for (i, id) in shuffle(all).enumerated() { result[i % count].append(id) }
    return result
  }
  // Free names, existing groups are never overwritten.
  static func titles(_ count: Int, taken: [String]) -> [String] {
    var result = [String]()
    var n = 1
    while result.count < count {
      if !taken.contains("Gruppe \(n)") { result.append("Gruppe \(n)") }
      n += 1
    }
    return result
  }
}
