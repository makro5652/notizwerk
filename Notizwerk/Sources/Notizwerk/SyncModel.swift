import CryptoKit
import Foundation

// What this device knows about a notebook on the server. Lives in the library file, so that
// content and state can never drift apart.
struct SyncMark: Codable, Equatable {
  var rev: Int
  var hash: String?  // nil: deleted
}
struct BookSync: Codable, Equatable {
  var account: String, born: Int
  var cursor = 0
  var marks = [String: SyncMark]()
}
// One entry on the server. Raise the version when a new field must not get lost in older apps.
struct SyncBody: Codable {
  static let version = 1
  var v = SyncBody.version
  var node: Node?, color: String?
  var page: Sheet?
  var card: Card?
  var order: [UUID]?
  var kind: String { node != nil ? "node" : page != nil ? "page" : card != nil ? "card" : "order" }
  func encoded() throws -> Data {
    let e = JSONEncoder()
    e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return try e.encode(self)
  }
  static func decode(_ data: Data) throws -> SyncBody {
    struct Head: Decodable { var v: Int }
    guard try JSONDecoder().decode(Head.self, from: data).v <= version else {
      throw SchoolError("Ein Heft enthält Neueres. Bitte Notizwerk auf diesem Gerät aktualisieren.")
    }
    return try JSONDecoder().decode(SyncBody.self, from: data)
  }
  static func hash(_ data: Data) -> String {
    SHA256.hash(data: data).prefix(16).map { String(format: "%02x", $0) }.joined()
  }
}
struct SyncRow {
  var id: UUID, rev: Int
  var body: Data?
}
struct SyncPull {
  var book: UUID, since: Int
  var rows: [SyncRow]
}
struct SyncPlan {
  var sets = [(book: UUID, id: UUID, body: SyncBody)]()
  var drops = [UUID: Set<UUID>]()
  var sync: [String: BookSync]
  var bases = [(id: UUID, data: Data)]()
  var copies = 0
}

// Finds out what a notebook consists of. Remembers pages, hashing full ones takes a moment.
// Not thread-safe, used by one sync round at a time.
final class SyncScan {
  private var seen = [UUID: (sheet: Sheet, hash: String)]()

  static func orderID(_ book: UUID) -> UUID { School.stable("Reihenfolge|" + book.uuidString) }
  func bodies(_ lib: Library, _ o: Outline, _ book: UUID) -> [UUID: SyncBody] {
    guard let root = o.nodes[book], o.shelf(book)?.id == book else { return [:] }
    var result = [UUID: SyncBody]()
    var order = [UUID]()
    for var n in o.branch(book) {
      let color = lib.colors?[n.tag]
      n.key = nil
      n.deleted = nil
      if n.id == book { n.parent = nil }
      order.append(n.id)
      result[n.id] = SyncBody(node: n, color: color)
    }
    for i in o.treePages(book) where lib.pages[i].course == nil {
      var s = lib.pages[i]
      s.book = ""
      s.section = nil
      order.append(s.id)
      result[s.id] = SyncBody(page: s)
    }
    for var c in lib.cards ?? [] where c.book == root.tag {
      c.book = ""
      result[c.id] = SyncBody(card: c)
    }
    result[Self.orderID(book)] = SyncBody(order: order)
    return result
  }
  func hash(_ id: UUID, _ body: SyncBody) throws -> String {
    if let s = body.page, let old = seen[id], old.sheet == s { return old.hash }
    let value = SyncBody.hash(try body.encoded())
    if let s = body.page { seen[id] = (s, value) }
    return value
  }

  // Decides for every change from the server what happens here. Own changes always survive.
  func plan(_ lib: Library, _ pulls: [SyncPull], device: String, base: (UUID) -> Data?) throws -> SyncPlan {
    var plan = SyncPlan(sync: lib.sync ?? [:])
    let o = Outline(lib)
    for pull in pulls {
      guard var state = plan.sync[pull.book.uuidString] else { continue }
      let local = bodies(lib, o, pull.book)
      for row in pull.rows {
        let key = row.id.uuidString
        let mark = state.marks[key]
        guard row.rev > (mark?.rev ?? 0) else { continue }
        let mine = try local[row.id].map { try hash(row.id, $0) }
        guard let data = row.body else {
          state.marks[key] = SyncMark(rev: row.rev, hash: nil)
          // Changed here after it was deleted elsewhere: stays and is sent again.
          if mine != nil && mine == mark?.hash { plan.drops[pull.book, default: []].insert(row.id) }
          continue
        }
        let body = try SyncBody.decode(data)
        let clean = try body.encoded()
        let theirs = SyncBody.hash(clean)
        state.marks[key] = SyncMark(rev: row.rev, hash: theirs)
        plan.bases.append((row.id, clean))
        if mine == theirs { continue }
        guard mine != nil, mine != mark?.hash, body.order == nil, let own = local[row.id], own.kind == body.kind else {
          plan.sets.append((pull.book, row.id, body))
          continue
        }
        let before = base(row.id).flatMap { SyncBody.hash($0) == mark?.hash ? $0 : nil }
        let (merged, clash) = try Self.merge(before, try own.encoded(), clean, kind: body.kind)
        plan.sets.append((pull.book, row.id, try SyncBody.decode(merged)))
        if clash, let page = own.page {
          var copy = Library.copies([], [page]).pages[0]
          copy.name += " · Stand vom " + device
          plan.sets.append((pull.book, copy.id, SyncBody(page: copy)))
          plan.copies += 1
        }
      }
      state.cursor = max(state.cursor, pull.since)
      plan.sync[pull.book.uuidString] = state
    }
    return plan
  }

  // Combines two versions that share an origin. Objects of a page are compared one by one.
  static func merge(_ base: Data?, _ mine: Data, _ theirs: Data, kind: String) throws -> (Data, Bool) {
    func read(_ d: Data) throws -> [String: NSObject] {
      try JSONSerialization.jsonObject(with: d) as? [String: NSObject] ?? [:]
    }
    func fields(_ b: [String: NSObject]?, _ m: [String: NSObject], _ t: [String: NSObject]) -> [String: NSObject] {
      var r = t
      for k in Set(m.keys).union(t.keys) {
        if let b, m[k] != b[k], t[k] == b[k] { r[k] = m[k] }
        if b == nil, t[k] == nil { r[k] = m[k] }
      }
      return r
    }
    let b = try base.map(read)
    let m = try read(mine)
    let t = try read(theirs)
    var result = fields(b, m, t)
    var clash = false
    if let mi = m[kind] as? [String: NSObject], let ti = t[kind] as? [String: NSObject] {
      let bi = b?[kind] as? [String: NSObject]
      var inner = fields(bi, mi, ti)
      if kind == "page" {
        func list(_ d: [String: NSObject]?) -> [[String: NSObject]] { d?["items"] as? [[String: NSObject]] ?? [] }
        func table(_ d: [String: NSObject]?) -> [NSObject: [String: NSObject]] {
          Dictionary(list(d).compactMap { i in i["id"].map { ($0, i) } }, uniquingKeysWith: { a, _ in a })
        }
        let (bt, mt, tt) = (table(bi), table(mi), table(ti))
        var items = [[String: NSObject]]()
        for theirs in list(ti) {
          guard let id = theirs["id"] else { continue }
          let before = bt[id]
          if let own = mt[id] {
            if own == theirs || own == before {
              items.append(theirs)
            } else if theirs == before {
              items.append(own)
            } else {
              clash = true
              items.append(theirs)
            }
          } else if before == nil || before != theirs {
            items.append(theirs)  // New there, or changed there after it was deleted here.
          }
        }
        for own in list(mi) {
          guard let id = own["id"], tt[id] == nil else { continue }
          if bt[id] == nil || bt[id] != own { items.append(own) }
        }
        inner["items"] = items as NSArray
      }
      result[kind] = inner as NSDictionary
    }
    return (try JSONSerialization.data(withJSONObject: result), clash)
  }
}

extension Library {
  mutating func apply(_ plan: SyncPlan) {
    var list = nodes ?? []
    var bin = trashNodes ?? []
    let ids = Set(plan.sets.map(\.id))
    for (book, id, body) in plan.sets {
      guard var n = body.node else { continue }
      if let i = list.firstIndex(where: { $0.id == id }) {
        n.key = list[i].key
        if id == book { n.parent = list[i].parent }
        list[i] = n
      } else {
        if let old = bin.first(where: { $0.id == id }) {
          n.key = old.key
          if id == book { n.parent = old.parent }
        }
        list.append(n)
      }
      if let color = body.color { colors = (colors ?? [:]).merging([n.tag: color]) { _, new in new } }
    }
    bin.removeAll { n in ids.contains(n.id) && list.contains { $0.id == n.id } }
    // Containers that were archived here, but hold something that changed elsewhere.
    var known = Set(list.map(\.id))
    func reach(_ id: UUID?, _ book: UUID) -> UUID {
      guard let id else { return book }
      var next: UUID? = id
      while let i = next, !known.contains(i) {
        guard var n = bin.first(where: { $0.id == i }) else { break }
        bin.removeAll { $0.id == i }
        n.deleted = nil
        if i == book, let p = n.parent, !known.contains(p) { n.parent = nil }
        list.append(n)
        known.insert(i)
        next = n.parent
      }
      if !known.contains(book) {
        list.append(Node(id: book, kind: .book, title: "Wiederhergestellt"))
        known.insert(book)
      }
      return known.contains(id) ? id : book
    }
    for (book, id, body) in plan.sets where body.node != nil && id != book {
      if let i = list.firstIndex(where: { $0.id == id }) { list[i].parent = reach(list[i].parent, book) }
    }
    var places = Dictionary(pages.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
    for (book, id, body) in plan.sets {
      guard var s = body.page else { continue }
      s.node = reach(s.node, book)
      if let i = places[id] {
        pages[i] = s
      } else {
        places[id] = pages.count
        pages.append(s)
      }
    }
    trash?.removeAll { ids.contains($0.id) }
    // Deletions. A container stays as long as something in it stays.
    nodes = list
    trashNodes = bin
    var o = Outline(self)
    for (book, gone) in plan.drops {
      let out = Set(pages.filter { gone.contains($0.id) && o.shelf($0.node)?.id == book }.map(\.id))
      trash = (trash ?? []) + pages.filter { out.contains($0.id) }
      pages.removeAll { out.contains($0.id) }
      cards?.removeAll { gone.contains($0.id) }
      o = Outline(self)
      var left = Set(o.branch(book).map(\.id).filter(gone.contains))
      if o.shelf(book)?.id != book { left = [] }
      let used = Set(pages.compactMap(\.node))
      while let keep = left.first(where: { id in
        used.contains(id) || (o.children[id] ?? []).contains { !left.contains($0.id) }
      }) { left.remove(keep) }
      for var n in nodes ?? [] where left.contains(n.id) {
        n.deleted = n.parent.map(left.contains) == true ? nil : .now
        trashNodes = (trashNodes ?? []) + [n]
      }
      nodes?.removeAll { left.contains($0.id) }
    }
    for (book, id, body) in plan.sets {
      if var c = body.card, let tag = nodes?.first(where: { $0.id == book })?.tag {
        c.book = tag
        if let i = cards?.firstIndex(where: { $0.id == id }) { cards![i] = c } else { cards = (cards ?? []) + [c] }
      }
    }
    if trash?.isEmpty == true { trash = nil }
    if trashNodes?.isEmpty == true { trashNodes = nil }
    if pages.isEmpty { pages = [Sheet()] }
    for (book, _, body) in plan.sets { if let order = body.order { arrange(book, order) } }
    adopt()
  }
  // Sorts a notebook. What the list does not know stays behind its neighbour.
  private mutating func arrange(_ book: UUID, _ order: [UUID]) {
    let rank = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { a, _ in a })
    let o = Outline(self)
    func sorted<T: Identifiable>(_ list: [T], _ slots: [Int]) -> [T] where T.ID == UUID {
      var last = -1
      let ranked = slots.map { i in
        last = rank[list[i].id] ?? last
        return (last, i)
      }.sorted { $0 < $1 }
      var result = list
      for (slot, item) in zip(slots, ranked) { result[slot] = list[item.1] }
      return result
    }
    let inside = Set(o.branch(book).map(\.id))
    nodes = sorted(nodes ?? [], (nodes ?? []).indices.filter { nodes![$0].id != book && inside.contains(nodes![$0].id) })
    pages = sorted(pages, o.treePages(book).sorted())
  }
}
extension Sheet {
  // Names of all media a page needs.
  var media: Set<String> {
    func walk(_ list: [Item]) -> [String] {
      list.flatMap { [$0.asset, $0.recordingID ?? ""] + walk(($0.marks ?? [:]).values.flatMap { $0 }) }
    }
    return Set(walk(items).filter { !$0.isEmpty && $0 != Board.linkMark && !$0.contains("/") && !$0.hasPrefix(".") })
  }
}
