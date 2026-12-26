import CryptoKit
import Foundation

// Keeps the library on disk: one complete JSON file and next to it a list of changes since then.
// The complete file is the same as from JSONEncoder, only sheets that changed are encoded again.
// Not thread-safe. Board uses it exclusively on its serial disk queue.
final class LibraryWriter {
  private var cache = [UUID: (sheet: Sheet, data: Data)]()
  private(set) var encodedSheets = 0

  func encode(_ library: Library) throws -> Data {
    encodedSheets = 0
    var shell = library
    var groups: [(key: String, sheets: [Sheet])] = [("pages", library.pages)]
    shell.pages = []
    if let list = library.trash {
      groups.append(("trash", list))
      shell.trash = []
    }
    if let list = library.versions {
      groups.append(("versions", list))
      shell.versions = []
    }
    if let list = library.templates {
      groups.append(("templates", list))
      shell.templates = []
    }
    let frame = try JSONEncoder().encode(shell)
    var slots = [(range: Range<Data.Index>, key: String, sheets: [Sheet])]()
    for group in groups {
      // Quotes inside user text are escaped, so the marker can only match the real key.
      let marker = Data("\"\(group.key)\":[]".utf8)
      guard let range = frame.range(of: marker),
        frame.range(of: marker, in: range.upperBound..<frame.endIndex) == nil
      else {
        encodedSheets = groups.reduce(0) { $0 + $1.sheets.count }
        return try JSONEncoder().encode(library)
      }
      slots.append((range, group.key, group.sheets))
    }
    var next = [UUID: (sheet: Sheet, data: Data)]()
    var result = Data()
    var position = frame.startIndex
    for slot in slots.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
      result.append(frame[position..<slot.range.lowerBound])
      result.append(Data("\"\(slot.key)\":[".utf8))
      for (i, sheet) in slot.sheets.enumerated() {
        if i > 0 { result.append(UInt8(ascii: ",")) }
        let data: Data
        if let old = cache[sheet.id], old.sheet == sheet {
          data = old.data
        } else {
          data = try JSONEncoder().encode(sheet)
          encodedSheets += 1
        }
        next[sheet.id] = (sheet, data)
        result.append(data)
      }
      result.append(UInt8(ascii: "]"))
      position = slot.range.upperBound
    }
    result.append(frame[position...])
    cache = next
    return result
  }

  // MARK: Changes since the last complete file

  // One line of the list. Unchanged sheets are named by their position before the change.
  private struct Step: Codable {
    var frame: Library, lists: [String: [Int]], sheets: [Sheet]
  }
  static let journalName = "Aenderungen.jsonl"
  private static func journal(_ url: URL) -> URL {
    url.deletingLastPathComponent().appendingPathComponent(journalName)
  }
  private static func sum<D: DataProtocol>(_ data: D) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }
  // What is on disk. Without it, or if anything looks different there, everything is written.
  private var last: (url: URL, library: Library, whole: Int, list: Int)?

  func save(_ library: Library, to url: URL, whole: Bool) throws {
    if !whole, let last, last.url == url, last.list < last.whole + 4 << 20,
      let size = try? append(library, last)
    {
      self.last = (url, library, last.whole, size)
      return
    }
    if let last, last.url == url, last.list == 65, last.library == library, Self.size(url) == last.whole { return }
    last = nil
    let data = try encode(library)
    try Self.replace(url, data)
    let head = Data((Self.sum(data) + "\n").utf8)
    try head.write(to: Self.journal(url), options: .atomic)
    last = (url, library, data.count, head.count)
  }
  private static func size(_ url: URL) -> Int? {
    (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int
  }
  // The list belongs to exactly one complete file, so a crash in between is harmless.
  private static func replace(_ url: URL, _ data: Data) throws {
    try data.write(to: url, options: .atomic)
    let file = try FileHandle(forUpdating: url)
    try file.synchronize()
    try file.close()
  }
  private func append(_ library: Library, _ last: (url: URL, library: Library, whole: Int, list: Int)) throws -> Int {
    guard Self.size(last.url) == last.whole else { throw CocoaError(.fileWriteUnknown) }
    var step = Step(frame: library, lists: [:], sheets: [])
    for (key, path) in Library.sheetLists {
      guard let list = library[keyPath: path] else { continue }
      let old = last.library[keyPath: path] ?? []
      let places = Dictionary(old.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
      step.frame[keyPath: path] = []
      step.lists[key] = list.enumerated().map { i, sheet in
        if old.indices.contains(i), old[i] == sheet { return i }
        if let n = places[sheet.id], old[n] == sheet { return n }
        step.sheets.append(sheet)
        return -1
      }
    }
    let body = try JSONEncoder().encode(step)
    let file = try FileHandle(forWritingTo: Self.journal(last.url))
    defer { try? file.close() }
    guard try file.seekToEnd() == UInt64(last.list) else { throw CocoaError(.fileWriteUnknown) }
    let line = Data((Self.sum(body) + " ").utf8) + body + Data("\n".utf8)
    try file.write(contentsOf: line)
    try file.synchronize()
    return last.list + line.count
  }
  // Reads the complete file and adds the changes. They are part of the complete file afterwards.
  static func load(_ url: URL) throws -> (library: Library, data: Data) {
    let fm = FileManager.default
    var data = try Data(contentsOf: url)
    var library = try JSONDecoder().decode(Library.self, from: data)
    let list = journal(url)
    guard fm.fileExists(atPath: list.path) else { return (library, data) }
    var lines = try Data(contentsOf: list).split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
    let head = lines.removeFirst()
    let rest = lines.popLast() ?? Data()  // Not empty: the last line was cut off by a crash.
    var clean = rest.isEmpty
    if lines.isEmpty && clean { return (library, data) }
    if head == Data(sum(data).utf8) {
      var steps = 0
      for line in lines {
        guard line.count > 65, line.prefix(64) == Data(sum(line.dropFirst(65)).utf8),
          let step = try? JSONDecoder().decode(Step.self, from: Data(line.dropFirst(65))),
          let next = apply(step, library)
        else {
          clean = false
          break
        }
        library = next
        steps += 1
      }
      if steps > 0 { data = try JSONEncoder().encode(library) }
    } else {
      clean = false
    }
    // Changes that do not fit are set aside, never thrown away.
    if !clean {
      let aside = url.deletingLastPathComponent().appendingPathComponent("Aenderungen-ungenutzt.jsonl")
      try? fm.removeItem(at: aside)
      try fm.copyItem(at: list, to: aside)
    }
    try replace(url, data)
    try fm.removeItem(at: list)
    return (library, data)
  }
  private static func apply(_ step: Step, _ before: Library) -> Library? {
    var result = step.frame
    var fresh = step.sheets[...]
    for (key, path) in Library.sheetLists {
      guard let places = step.lists[key] else { continue }
      let old = before[keyPath: path] ?? []
      var list = [Sheet]()
      for n in places {
        guard let sheet = n < 0 ? fresh.popFirst() : old.indices.contains(n) ? old[n] : nil else { return nil }
        list.append(sheet)
      }
      result[keyPath: path] = list
    }
    return result
  }
}
extension Library {
  fileprivate var pageList: [Sheet]? {
    get { pages }
    set { pages = newValue ?? [] }
  }
  fileprivate static let sheetLists: [(String, WritableKeyPath<Library, [Sheet]?>)] = [
    ("pages", \.pageList), ("trash", \.trash), ("versions", \.versions), ("templates", \.templates),
  ]
}
