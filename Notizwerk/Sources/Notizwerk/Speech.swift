import AVFoundation
import NaturalLanguage
import PDFKit
import SwiftUI
import Vision

// Read aloud exactly what was chosen: marked text, selected objects, a dragged area or the page.

struct Spoken: Equatable { var text: String, language: String }
// The texts of one object stay together, objects are read by their place on the sheet.
struct TextBlock { var frame: CGRect, texts: [String] }
struct Passage {
  var blocks = [TextBlock]()
  // Everything without a text layer, drawn for the local text recognition.
  var scan: (image: CGImage, frame: CGRect)?
}

final class Reading: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
  static let tempoKey = "NWVorleseTempo"
  static let tempos: [(name: String, rate: Float)] = [("Langsam", 0.4), ("Normal", 0.5), ("Schnell", 0.57)]
  @Published var picking = false  // The next drag on the sheet chooses the area.
  @Published var recognizing = false
  @Published var speaking = false
  @Published var paused = false
  @Published var tempo = UserDefaults.standard.object(forKey: Reading.tempoKey) as? Int ?? 1 {
    didSet {
      UserDefaults.standard.set(tempo, forKey: Reading.tempoKey)
      // A queued utterance keeps its rate, so the rest starts again. While paused only on "Weiter".
      if paused { stale = true } else if speaking { restart() }
    }
  }
  private let speaker = AVSpeechSynthesizer()
  private var pieces = [Spoken](), queue = [AVSpeechUtterance](), index = 0
  private var stale = false
  private(set) var generation = 0  // Recognition that finishes after a stop is dropped.
  var active: Bool { picking || recognizing || speaking }

  override init() {
    super.init()
    speaker.delegate = self
  }
  func speak(_ list: [Spoken]) {
    stop()
    guard !list.isEmpty else { return }
    pieces = list
    let rate = Self.tempos[min(max(0, tempo), Self.tempos.count - 1)].rate
    queue = list.map { piece in
      let u = AVSpeechUtterance(string: piece.text)
      u.voice = Self.voice(piece.language)
      u.rate = rate
      return u
    }
    speaking = true
    queue.forEach(speaker.speak)
  }
  func stop() {
    generation += 1
    picking = false
    recognizing = false
    speaking = false
    paused = false
    stale = false
    pieces = []
    queue = []
    index = 0
    if speaker.isSpeaking || speaker.isPaused { speaker.stopSpeaking(at: .immediate) }
  }
  func togglePause() {
    paused.toggle()
    if paused {
      speaker.pauseSpeaking(at: .immediate)
    } else if stale {
      restart()
    } else {
      speaker.continueSpeaking()
    }
  }
  private func restart() { speak(Array(pieces.dropFirst(index))) }
  // The best installed voice. Standard voices include joke voices, so there the system chooses.
  static func voice(_ language: String) -> AVSpeechSynthesisVoice? {
    let region = language == "en" ? "en-GB" : "de-DE"
    let better = AVSpeechSynthesisVoice.speechVoices().filter {
      $0.language.hasPrefix(language) && $0.quality.rawValue > AVSpeechSynthesisVoiceQuality.default.rawValue
    }
    return better.max {
      ($0.quality.rawValue, $0.language == region ? 1 : 0) < ($1.quality.rawValue, $1.language == region ? 1 : 0)
    } ?? AVSpeechSynthesisVoice(language: region)
  }
  static func language(_ text: String) -> String {
    // Too little to tell, the lessons are German.
    guard text.count >= 15, text.split(whereSeparator: \.isWhitespace).count >= 3 else { return "de" }
    let r = NLLanguageRecognizer()
    r.languageConstraints = [.german, .english]
    r.processString(text)
    return r.dominantLanguage == .english ? "en" : "de"
  }
  func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) {
    DispatchQueue.main.async { if let i = self.queue.firstIndex(of: u) { self.index = i } }
  }
  func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
    DispatchQueue.main.async { if u === self.queue.last { self.stop() } }
  }
}

extension Board {
  // MARK: Commands

  func readAloud() {
    if editingInline { return say(Self.blocks(marked())) }
    if selection.isEmpty { return pickReadingArea() }
    read(readable().filter { selection.contains($0.id) })
  }
  func readPage() {
    finishInline()
    read(readable())
  }
  func pickReadingArea() {
    finishInline()
    reading.stop()
    reading.picking = true
    if let canvas { canvas.window?.invalidateCursorRects(for: canvas) }
  }
  func readArea(_ area: CGRect) {
    reading.picking = false
    read(readable(), area: area)
    if let canvas { canvas.window?.invalidateCursorRects(for: canvas) }
  }

  // MARK: What is read

  // Private objects in the class view and hidden layers are never read.
  func readable() -> [Item] {
    let s = page
    return s.items.filter { s.visible($0) && (!privacy || !$0.hidden) }
  }
  // The marked part of the edited text field or cell, without a marking all of it.
  func marked() -> String {
    guard let id = editingID, !(privacy && page.items.contains { $0.id == id && $0.hidden }) else { return "" }
    var text = "", range: NSRange?
    if let w = writing {
      (text, range) = (w.view.string, w.view.selectedRange())
    } else if let g = spreadsheet {
      let field = g.fields[g.row][g.column]
      (text, range) = (field.stringValue, field.currentEditor()?.selectedRange)
    }
    guard let range, range.length > 0, NSMaxRange(range) <= (text as NSString).length else { return text }
    return (text as NSString).substring(with: range)
  }
  static func blocks(_ text: String) -> [TextBlock] {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.isEmpty ? [] : [TextBlock(frame: .zero, texts: [t])]
  }
  // Text of the given objects. With an area only what lies inside it.
  func passage(_ items: [Item], area: CGRect? = nil) -> Passage {
    var result = Passage()
    let paint = Paint(assets)
    var drawn = [(item: Item, marksOnly: Bool)]()
    for t in items {
      if let area, !t.bounds.intersects(area) { continue }
      var texts = [String]()
      switch t.kind {
      case .text where t.formula != true: texts = [Self.inside(area, t)]
      case .table: texts = Self.cells(area, t)
      case .pdf:
        if let page = paint.pdf(t.asset)?.page(at: t.index - 1) { texts = [Self.inside(area, t, page)] }
      default: break
      }
      texts = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
      if !texts.isEmpty { result.blocks.append(TextBlock(frame: t.bounds, texts: texts)) }
      // Only what gave no text is recognized, so nothing is read twice.
      if t.kind == .pen || t.kind == .felt || t.kind == .image || (t.kind == .pdf && texts.isEmpty) {
        drawn.append((t, false))
      } else if t.kind == .pdf, t.marks?[t.index]?.isEmpty == false {
        drawn.append((t, true))
      }
    }
    var b = drawn.reduce(CGRect.null) { $0.union($1.item.bounds) }.insetBy(dx: -10, dy: -10)
    if let area { b = b.intersection(area) }
    if drawn.isEmpty || b.isNull || b.width < 2 || b.height < 2 { return result }
    let z = min(4, 3000 / max(b.width, b.height))
    guard
      let c = CGContext(
        data: nil, width: max(1, Int(b.width * z)), height: max(1, Int(b.height * z)),
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return result }
    c.translateBy(x: 0, y: b.height * z)
    c.scaleBy(x: z, y: -z)
    c.translateBy(x: -b.minX, y: -b.minY)
    c.clip(to: b)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    paint.paper(.plain, b, z)
    for (t, marksOnly) in drawn {
      if !marksOnly {
        paint.draw(t)
        continue
      }
      c.saveGState()
      c.concatenate(t.mediaMatrix)
      for mark in t.marks?[t.index] ?? [] { paint.draw(mark) }
      c.restoreGState()
    }
    NSGraphicsContext.restoreGraphicsState()
    if let image = c.makeImage() { result.scan = (image, b) }
    return result
  }
  // Words whose middle passes the test, with the punctuation around them.
  private static func words(_ text: String, _ inside: @escaping (NSRange) -> Bool) -> String {
    let s = text as NSString
    var out = ""
    s.enumerateSubstrings(in: NSRange(location: 0, length: s.length), options: [.byWords, .substringNotRequired]) {
      _, word, around, _ in
      if inside(word) { out += s.substring(with: around) }
    }
    return out
  }
  // Words of laid out text inside the area. place maps layout coordinates to the sheet.
  private static func words(
    _ text: NSAttributedString, width: CGFloat, in area: CGRect, place: CGAffineTransform
  ) -> String {
    let storage = NSTextStorage(attributedString: text)
    let layout = NSLayoutManager()
    let box = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
    box.lineFragmentPadding = 0
    layout.addTextContainer(box)
    storage.addLayoutManager(layout)
    return withExtendedLifetime(storage) {
      words(text.string) { r in
        let glyphs = layout.glyphRange(forCharacterRange: r, actualCharacterRange: nil)
        return area.contains(layout.boundingRect(forGlyphRange: glyphs, in: box).center.applying(place))
      }
    }
  }
  private static func inside(_ area: CGRect?, _ t: Item) -> String {
    guard let area else { return t.value }
    // Signs and emoji have no words. Then the middle of the field decides.
    if t.value.rangeOfCharacter(from: .alphanumerics) == nil {
      return area.contains(t.box.center.applying(t.transform)) ? t.value : ""
    }
    return words(
      t.styled, width: t.textWidth ?? .greatestFiniteMagnitude, in: area,
      place: CGAffineTransform(translationX: t.box.minX, y: t.box.minY).concatenating(t.transform))
  }
  private static func cells(_ area: CGRect?, _ t: Item) -> [String] {
    let grid = t.cells ?? CellGrid(t)
    guard let area else { return grid.data.flatMap { $0.map(\.value) } }
    let heights = grid.heights
    let place = CGAffineTransform(translationX: t.box.minX, y: t.box.minY)
    let fit = CGAffineTransform(
      scaleX: t.box.width / max(1, grid.widths.reduce(0, +)), y: t.box.height / max(1, heights.reduce(0, +)))
    var result = [String]()
    var y = 0.0
    for (i, row) in grid.data.enumerated() {
      var x = 0.0
      for (j, cell) in row.enumerated() {
        result.append(
          words(
            NSAttributedString(string: cell.value, attributes: cell.style.attrs), width: grid.widths[j] - 14,
            in: area,
            place: CGAffineTransform(translationX: x + 7, y: y + 6).concatenating(fit).concatenating(place)
              .concatenating(t.transform)))
        x += grid.widths[j]
      }
      y += heights[i]
    }
    return result
  }
  private static func inside(_ area: CGRect?, _ t: Item, _ page: PDFPage) -> String {
    var text = page.string ?? ""
    if let area {
      guard let ref = page.pageRef else { return "" }
      // The same way drawPDF places the page, so scaled and turned objects match.
      let place = ref.getDrawingTransform(
        .cropBox, rect: CGRect(origin: .zero, size: t.box.size), rotate: 0, preserveAspectRatio: true
      ).concatenating(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: t.box.minX, ty: t.box.maxY))
        .concatenating(t.transform)
      text = words(text) { r in
        guard let found = page.selection(for: r)?.bounds(for: page) else { return false }
        let p = found.center.applying(place)
        // A page that is cut off by its object is only read where it shows.
        return area.contains(p) && t.box.contains(p.applying(t.transform.inverted()))
      }
    }
    // Line breaks inside a sentence would be read as pauses.
    return text.replacingOccurrences(of: "-\n", with: "")
      .replacingOccurrences(of: "(?<![.!?:])\n", with: " ", options: .regularExpression)
  }
  // Runs off the main thread.
  static func recognized(_ image: CGImage, _ frame: CGRect) throws -> [TextBlock] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["de-DE", "en-US"]
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { line in
      guard let text = line.topCandidates(1).first?.string else { return nil }
      let r = line.boundingBox  // Parts of the image, origin at the bottom left.
      return TextBlock(
        frame: CGRect(
          x: frame.minX + r.minX * frame.width, y: frame.minY + (1 - r.maxY) * frame.height,
          width: r.width * frame.width, height: r.height * frame.height),
        texts: [text])
    }
  }
  // Top to bottom, then left to right. Objects that start at about the same height form a row.
  static func spoken(_ blocks: [TextBlock]) -> [Spoken] {
    var rows = [[TextBlock]]()
    for b in blocks.sorted(by: { $0.frame.minY < $1.frame.minY }) {
      if let first = rows.last?.first, b.frame.minY - first.frame.minY <= min(b.frame.height, first.frame.height) / 2 {
        rows[rows.count - 1].append(b)
      } else {
        rows.append([b])
      }
    }
    return rows.flatMap { $0.sorted { $0.frame.minX < $1.frame.minX } }.flatMap(\.texts)
      .map { Spoken(text: $0, language: Reading.language($0)) }
  }

  // MARK: Speaking

  private func read(_ items: [Item], area: CGRect? = nil) {
    reading.stop()
    let found = passage(items, area: area)
    guard let scan = found.scan else { return say(found.blocks) }
    reading.recognizing = true
    let (run, sheet, reading) = (reading.generation, page.id, reading)
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let result = Result { try Board.recognized(scan.image, scan.frame) }
      DispatchQueue.main.async {
        guard let self, reading.generation == run, self.page.id == sheet else { return }
        reading.recognizing = false
        switch result {
        case .success(let lines): self.say(found.blocks + lines)
        case .failure(let e):
          self.error = "Texterkennung fehlgeschlagen. " + e.localizedDescription
          if !found.blocks.isEmpty { self.say(found.blocks) }
        }
      }
    }
  }
  private func say(_ blocks: [TextBlock]) {
    let list = Self.spoken(blocks)
    if list.isEmpty {
      reading.stop()
      error = "Hier wurde kein Text zum Vorlesen gefunden. Formeln werden nicht vorgelesen."
      return
    }
    reading.speak(list)
  }
}

// Floats over the sheet only while something is chosen or read.
struct ReadingBar: View {
  @ObservedObject var reading: Reading
  var body: some View {
    if reading.active {
      HStack(spacing: 4) {
        if reading.picking {
          Label("Bereich zum Vorlesen aufziehen", systemImage: "rectangle.dashed").padding(.horizontal, 8)
          button("Abbrechen", "xmark") { reading.stop() }.keyboardShortcut(.cancelAction)
        } else {
          if reading.recognizing {
            ProgressView().controlSize(.small).padding(.leading, 8)
            Text("Text wird erkannt …").padding(.trailing, 8)
          } else {
            button(reading.paused ? "Weiter" : "Pause", reading.paused ? "play.fill" : "pause.fill") {
              reading.togglePause()
            }
          }
          button("Stopp", "stop.fill") { reading.stop() }
          Menu {
            Picker("Tempo", selection: $reading.tempo) {
              ForEach(Reading.tempos.indices, id: \.self) { Text(Reading.tempos[$0].name).tag($0) }
            }.pickerStyle(.inline)
          } label: {
            Label(Reading.tempos[min(max(0, reading.tempo), 2)].name, systemImage: "speedometer")
          }.fixedSize().accessibilityLabel("Tempo")
        }
      }.lineLimit(1).fixedSize().font(.callout).padding(.horizontal, 6)
        .background(.regularMaterial, in: Capsule()).overlay(Capsule().stroke(.secondary.opacity(0.35)))
        .padding(.top, 6)
    }
  }
  private func button(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Label(title, systemImage: symbol).padding(.horizontal, 6).frame(minHeight: 40).contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
}

#if os(macOS)
  private func readItem(_ target: AnyObject, _ action: Selector, _ title: String = "Vorlesen") -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = target
    return item
  }
  extension Canvas {
    // Right click on a selection.
    override func menu(for event: NSEvent) -> NSMenu? {
      guard m.tool == .select, !m.reading.picking else { return nil }
      if let t = hit(world(local(event))), !m.selection.contains(t.id) { m.selection = m.expandGroups([t.id]) }
      guard !m.selection.isEmpty else { return nil }
      needsDisplay = true
      let menu = NSMenu()
      menu.addItem(readItem(self, #selector(readSelection)))
      return menu
    }
    @objc func readSelection() { m.readAloud() }
  }
  extension WordSession {
    @objc func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
      menu.insertItem(readItem(self, #selector(readMarked)), at: 0)
      return menu
    }
    @objc func readMarked() { read?() }
  }
  extension GridField {
    @objc func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
      menu.insertItem(readItem(self, #selector(readMarked)), at: 0)
      return menu
    }
    @objc func readMarked() { (delegate as? GridSession)?.read?() }
  }
#endif
