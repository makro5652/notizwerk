import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

@main struct NotizwerkPad: App {
  @AppStorage("AquaTheme") var appearance = "Aqua"
  @AppStorage("NWDesign") var design = "Aqua Modern"
  @Environment(\.scenePhase) var phase
  @StateObject var m = Board(
    root: CommandLine.arguments.contains("-Test")
      ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) : nil)
  var scheme: ColorScheme? {
    if design == "Revu" { return .dark }
    return appearance == "System" ? nil : (appearance == "Dunkel" ? .dark : .light)
  }
  init() {
    // Kompakt became the default on the iPad. Switch once, after that the choice stays.
    if !UserDefaults.standard.bool(forKey: "NWKompaktGesetzt") {
      UserDefaults.standard.set("Kompakt", forKey: "NWDesign")
      UserDefaults.standard.set(true, forKey: "NWKompaktGesetzt")
    }
    // Playback also works with the mute switch on. Recording needs the same category.
    try? AVAudioSession.sharedInstance().setCategory(
      .playAndRecord, mode: .default, options: [.defaultToSpeaker, .mixWithOthers])
    // Copies handed to the share sheet or a file picker are not needed after a restart.
    let fm = FileManager.default
    for u in (try? fm.contentsOfDirectory(
      at: fm.temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
    { try? fm.removeItem(at: u) }
  }
  var body: some Scene {
    WindowGroup {
      Desk(m: m).tint(teal).preferredColorScheme(scheme)
        .onChange(of: phase) { _, now in
          if now == .active { return }
          m.finishInline()
          if now == .background { m.finishRecording() }
          m.save(whole: now == .background)
          if now == .background { BookSyncer.plan() }
        }
    }.backgroundTask(.appRefresh(BookSyncer.wake)) { await BookSyncer.woken() }.commands {
      CommandGroup(replacing: .newItem) {
        Button("Neue Seite") { m.newPage() }.keyboardShortcut("n")
        Button("PDF importieren …") { m.choose(.pdf) }.keyboardShortcut("o")
        Button("PDF exportieren …") { m.export([m.page]) }.keyboardShortcut("e")
      }
      CommandGroup(replacing: .undoRedo) {
        Button("Rückgängig") { m.performUndo(false) }.keyboardShortcut("z")
        Button("Wiederholen") { m.performUndo(true) }.keyboardShortcut(
          "z", modifiers: [.shift, .command])
      }
      CommandMenu("Tafel") {
        Button("Vorlesen") { m.readAloud() }.keyboardShortcut("l", modifiers: [.command, .option])
        Button("Bereich vorlesen") { m.pickReadingArea() }
        Button("Ganze Seite vorlesen") { m.readPage() }
        Button("Vorige Seite") { m.neighbor(-1) }.keyboardShortcut(
          .leftArrow, modifiers: [.command, .option])
        Button("Nächste Seite") { m.neighbor(1) }.keyboardShortcut(
          .rightArrow, modifiers: [.command, .option])
        Button("Alles zeigen") { m.fit() }.keyboardShortcut("0")
        Button("Duplizieren") { m.duplicate() }.keyboardShortcut("d").disabled(m.selection.isEmpty)
        Button("Link einfügen …") { m.link() }.keyboardShortcut("k")
      }
    }
  }
}

// Part of the palette menu, since there is no settings window.
struct PadSettings: View {
  @AppStorage("AquaTheme") var appearance = "Aqua"
  @AppStorage("NWDesign") var design = "Aqua Modern"
  @AppStorage(PadInput.key) var finger = true
  var body: some View {
    Picker("Darstellung", selection: $appearance) {
      Text("Hell").tag("Aqua")
      Text("Dunkel").tag("Dunkel")
      Text("Wie das iPad").tag("System")
    }.pickerStyle(.inline).disabled(design == "Revu")
    Toggle("Mit dem Finger zeichnen", isOn: $finger)
  }
}

// Document pickers and share sheet. The delegate lives as long as its picker.
final class Files: NSObject, UIDocumentPickerDelegate, PHPickerViewControllerDelegate {
  fileprivate static var running: Files?
  fileprivate var done: ([URL]) -> Void = { _ in }
  static var top: UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var c = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
    while let next = c?.presentedViewController { c = next }
    return c
  }
  private static func show(_ c: UIViewController) {
    if let pop = c.popoverPresentationController, let view = top?.view {
      pop.sourceView = view
      pop.sourceRect = CGRect(x: view.bounds.midX, y: 60, width: 1, height: 1)
    }
    // Menus close first, otherwise nothing can be presented.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { top?.present(c, animated: true) }
  }
  static func open(
    _ types: [UTType], multiple: Bool, _ done: @escaping ([URL]) -> Void
  ) {
    let f = Files()
    f.done = done
    running = f
    let folder = types.contains(.folder)  // Folders cannot be picked as copies.
    func files() {
      let p = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: !folder)
      p.allowsMultipleSelection = multiple
      p.delegate = f
      show(p)
    }
    guard types == [.image] else {
      files()
      return
    }
    let ask = UIAlertController(title: "Bild einfügen", message: nil, preferredStyle: .alert)
    ask.addAction(
      UIAlertAction(title: "Aus Fotos", style: .default) { _ in
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = multiple ? 0 : 1
        let p = PHPickerViewController(configuration: config)
        p.delegate = f
        show(p)
      })
    ask.addAction(UIAlertAction(title: "Aus Dateien", style: .default) { _ in files() })
    ask.addAction(UIAlertAction(title: "Abbrechen", style: .cancel))
    show(ask)
  }
  static func temporary(_ name: String) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
  }
  static func save(_ name: String, _ write: (URL) throws -> Void) throws {
    let url = try temporary(name)
    try write(url)
    show(UIActivityViewController(activityItems: [url], applicationActivities: nil))
  }
  static func saveFolder(_ name: String, _ write: @escaping (URL) throws -> Void) throws {
    let url = try temporary(name)
    try write(url)
    show(UIDocumentPickerViewController(forExporting: [url], asCopy: true))
  }
}
extension Board {
  func pickFiles(
    _ types: [UTType], multiple: Bool = false, prompt: String? = nil,
    _ done: @escaping ([URL]) -> Void
  ) { Files.open(types, multiple: multiple, done) }
  func saveFile(
    _ name: String, type: UTType? = nil, reveal: Bool = false, _ write: (URL) throws -> Void
  ) {
    do { try Files.save(name, write) } catch { self.error = error.localizedDescription }
  }
  func saveFolder(_ name: String, prompt: String, _ write: @escaping (URL) throws -> Void) {
    do { try Files.saveFolder(name, write) } catch { self.error = error.localizedDescription }
  }
}
extension Files {
  func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let open = urls.filter { $0.startAccessingSecurityScopedResource() }
    done(urls)
    for u in open { u.stopAccessingSecurityScopedResource() }
    Self.running = nil
  }
  func picker(_ p: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    p.dismiss(animated: true)
    let group = DispatchGroup()
    var found = [Int: URL]()
    for (i, r) in results.enumerated() {
      group.enter()
      r.itemProvider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
        // Photos are often HEIC. JPEG opens on every device and in the course server.
        let jpeg = data.flatMap(UIImage.init(data:))?.jpegData(compressionQuality: 0.9)
        let url = try? Files.temporary("Foto \(i + 1).jpg")
        DispatchQueue.main.async {
          if let jpeg, let url, (try? jpeg.write(to: url)) != nil { found[i] = url }
          group.leave()
        }
      }
    }
    group.notify(queue: .main) { [self] in
      if !found.isEmpty { done(found.sorted { $0.key < $1.key }.map(\.value)) }
      Self.running = nil
    }
  }
}
