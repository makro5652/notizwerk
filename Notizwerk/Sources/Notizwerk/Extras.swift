import AVFoundation
import PDFKit
import SwiftUI

extension Item {
  var attributes: [NSAttributedString.Key: Any] {
    var font =
      NSFont(name: face ?? "System", size: ink.width) ?? NSFont.systemFont(ofSize: ink.width)
    if bold == true { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
    if italic == true { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
    return [
      .font: font, .foregroundColor: NSColor(hex: ink.color),
      .underlineStyle: underline == true ? NSUnderlineStyle.single.rawValue : 0,
    ]
  }
  var rows: [[String]] {
    value.components(separatedBy: "\n").map {
      $0.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }
  }
}
extension Board {
  func textItem(_ str: String, _ size: CGFloat = 18) {
    var t = Item(kind: .text, value: str)
    t.ink.width = size
    let s = (str as NSString).size(withAttributes: t.attributes)
    t.box = CGRect(
      x: middle.x - s.width / 2, y: middle.y - s.height / 2, width: s.width + 8,
      height: s.height + 8)
    insert(t)
  }
  func table(_ old: Item? = nil, point: CGPoint? = nil) {
    var t = old ?? Item(kind: .table, box: CGRect(origin: middle, size: .zero), ink: ink)
    let g = t.cells ?? CellGrid(t)
    activeCell = (0, 0)
    if let p = point {
      let local = p.applying(t.transform.inverted())
      activeCell = g.location(local, t.box)
    }
    t.cells = g
    beginTable(t)
  }
  func attach() {
    pickFiles([.item]) { [self] urls in
      guard let url = urls.first else { return }
      do {
        let file = UUID().uuidString + "." + (url.pathExtension.isEmpty ? "bin" : url.pathExtension)
        try FileManager.default.copyItem(at: url, to: assets.appendingPathComponent(file))
        insert(
          Item(
            kind: .file, box: CGRect(x: middle.x - 152, y: middle.y - 28, width: 304, height: 56),
            value: url.lastPathComponent, asset: file))
      } catch { self.error = error.localizedDescription }
    }
  }
  func saveAttachment(_ t: Item) {
    saveFile(t.value) { [self] u in
      try Data(contentsOf: assets.appendingPathComponent(t.asset)).write(to: u, options: .atomic)
    }
  }
  func record() {
    if recording {
      finishRecording()
      return
    }
    AVCaptureDevice.requestAccess(for: .audio) { [weak self] ok in
      DispatchQueue.main.async { [weak self] in
        guard let self, !self.recording else { return }
        guard ok else {
          self.error = "Kein Mikrofonzugriff. Bitte in den Systemeinstellungen prüfen."
          return
        }
        do {
          self.stop()
          let url = self.assets.appendingPathComponent(UUID().uuidString + ".m4a")
          let rec = try AVAudioRecorder(
            url: url,
            settings: [
              AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
              AVEncoderBitRateKey: 96000,
            ])
          guard rec.record() else { throw CocoaError(.fileWriteUnknown) }
          self.recPage = self.page.id
          self.recorder = rec
          self.recording = true
        } catch { self.error = error.localizedDescription }
      }
    }
  }
  func finishRecording() {
    guard let rec = recorder else { return }
    rec.stop()
    recording = false
    recorder = nil
    if let i = lib.pages.firstIndex(where: { $0.id == recPage }) { go(i) }
    insert(
      Item(
        kind: .audio, box: CGRect(x: middle.x - 144, y: middle.y - 28, width: 288, height: 56),
        value: "Aufnahme " + Date.now.formatted(date: .numeric, time: .shortened),
        asset: rec.url.lastPathComponent))
    save()
  }
  func snapshot() {
    var s = page
    s.name += " · " + Date.now.formatted(date: .numeric, time: .standard)
    s.id = UUID()
    checkpoint()
    lib.versions = (lib.versions ?? []) + [s]
    changed()
  }
  func template() {
    var s = page
    s.id = UUID()
    checkpoint()
    lib.templates = (lib.templates ?? []) + [s]
    changed()
  }
  func restore(_ s: Sheet, trash: Bool = false) {
    var copy = s
    // Pages from the trash keep their identity, so links still find them.
    if !trash || lib.pages.contains(where: { $0.id == s.id }) { copy.id = UUID() }
    if !trash { copy.assignment = nil }
    if copy.course != nil {
      copy = Library.copies([], [copy]).pages[0]
      if courseTag(copy.node) == nil { copy.node = nil }
    }
    add(copy)
    if trash {
      lib.trash?.removeAll { $0.id == s.id }
      changed()
    }
  }
  func fitWidth() {
    let b = page.paper == .free ? page.extent : CGRect(origin: .zero, size: page.paper.size)
    guard !b.isNull, b.width > 0, let v = canvas else {
      fit()
      return
    }
    scale = min(12, max(0.001, (v.bounds.width - 50) / b.width))
    offset = CGPoint(x: v.bounds.midX - b.midX * scale, y: 25 - b.minY * scale)
  }
  func polygon(_ kind: String) {
    let p = middle
    let points: [CGPoint]
    switch kind {
    case "Dreieck": points = [.init(x: 0, y: -60), .init(x: 80, y: 60), .init(x: -80, y: 60)]
    case "Raute":
      points = [.init(x: 0, y: -65), .init(x: 85, y: 0), .init(x: 0, y: 65), .init(x: -85, y: 0)]
    default:
      points = [
        .init(x: -40, y: -45), .init(x: 90, y: -45), .init(x: 40, y: 45), .init(x: -90, y: 45),
      ]
    }
    var t = Item(
      kind: .pen, ink: ink,
      points: (points + [points[0]]).map { CGPoint(x: p.x + $0.x, y: p.y + $0.y) })
    t.ink.enabled = false
    t.finish()
    insert(t)
  }
  func axes() {
    let p = middle
    var lines = [Item]()
    func line(_ a: CGPoint, _ b: CGPoint, _ arrow: Bool) {
      var t = Item(kind: arrow ? .arrow : .line, ink: ink, points: [a, b])
      t.finish()
      lines.append(t)
    }
    line(CGPoint(x: p.x - 145, y: p.y), CGPoint(x: p.x + 145, y: p.y), true)
    line(CGPoint(x: p.x, y: p.y + 145), CGPoint(x: p.x, y: p.y - 145), true)
    for i in -6...6 where i != 0 {
      let d = CGFloat(i * 20)
      line(CGPoint(x: p.x + d, y: p.y - 4), CGPoint(x: p.x + d, y: p.y + 4), false)
      line(CGPoint(x: p.x - 4, y: p.y + d), CGPoint(x: p.x + 4, y: p.y + d), false)
    }
    edit { $0.items += lines }
    tool = .select
    selection = Set(lines.map { $0.id })
  }
}
extension Board {
  static let types: [String: [Tool]] = [
    "Handschrift": [.pen, .felt], "Textmarker": [.marker], "Formen": [.rect, .oval, .line, .arrow],
    "Bilder": [.image], "Text": [.text], "Audio": [.audio], "Tabellen": [.table],
  ]
  func erasable(_ t: Item) -> Bool {
    if eraseMode == "Teilstück" { return t.isStroke }
    if eraseMode == "Alles" {
      return [.pen, .marker, .felt, .rect, .oval, .line, .arrow].contains(t.kind)
    }
    return Self.types[eraseMode]?.contains(t.kind) == true
  }
  func clearType(_ type: String, book: Bool) {
    let affected = lib.pages.indices.filter {
      $0 == current || (book && lib.pages[$0].book == page.book)
    }
    let count = affected.reduce(0) { sum, i in
      sum
        + lib.pages[i].items.filter {
          !$0.locked && Self.types[type]?.contains($0.kind) == true
        }.count
    }
    guard count > 0 else {
      status = "Nichts zu entfernen · " + type
      return
    }
    checkpoint()
    stop()
    selection = []
    for i in affected {
      lib.pages[i].items.removeAll { !$0.locked && Self.types[type]?.contains($0.kind) == true }
    }
    changed()
    notice = "\(type) · \(count) \(count == 1 ? "Objekt" : "Objekte") entfernt"
  }
  func newItem(_ original: Item) -> Item {
    var t = original
    t.layer = layer
    t.role = nil
    if recording, let rec = recorder {
      t.recordingID = rec.url.lastPathComponent
      t.second = rec.currentTime
    }
    return t
  }
  func showLayer(_ name: String) {
    selection = []
    edit { s in
      var hidden = s.off ?? []
      if hidden.contains(name) { hidden.removeAll { $0 == name } } else { hidden.append(name) }
      s.off = hidden
      if hidden.contains(layer) { layer = layers.first { !hidden.contains($0) } ?? "Neue Notizen" }
    }
  }
  var layers: [String] {
    Array(
      Set(page.items.map { $0.layer ?? "Notizen" } + ["Material", "Notizen", "Lösungen", layer])
    ).sorted()
  }
  func pin() {
    if tabs.contains(page.id) { tabs.removeAll { $0 == page.id } } else { tabs.append(page.id) }
  }
}
extension Sheet {
  func visible(_ t: Item) -> Bool { off?.contains(t.layer ?? "Notizen") != true }
}
