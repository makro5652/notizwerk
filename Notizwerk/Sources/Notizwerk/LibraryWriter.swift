import Foundation

// Writes the same single JSON file as JSONEncoder, but re-encodes only sheets that changed.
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
}
