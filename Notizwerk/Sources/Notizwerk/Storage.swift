import SwiftUI

private func storageError(_ message: String) -> NSError {
  NSError(domain: "Notizwerk.Storage", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
}
let visualStyles = ["Aqua Modern", "Aqua Klassik", "Revu", "Kompakt"]
#if os(macOS)
struct StorageSettings: View {
  @AppStorage("NWDesign") var design = "Aqua Modern"

  @AppStorage("AquaTheme") var appearance = "Aqua"
  @ObservedObject var m: Board
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Picker("Design", selection: $design) {
        ForEach(visualStyles, id: \.self) { Text($0) }
      }.pickerStyle(.segmented)
      Picker("Darstellung", selection: $appearance) {
        ForEach(["Aqua", "Dunkel", "System"], id: \.self) { Text($0) }
      }.pickerStyle(.segmented).disabled(design == "Revu")
      Divider()
      Label("Lokale Bibliothek", systemImage: "externaldrive").font(.title2.bold())
      Text(m.root.path).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
      HStack {
        Button("Im Finder zeigen") { NSWorkspace.shared.open(m.root) }
        Button("Speicherordner wählen …") {
          let panel = NSOpenPanel()
          panel.canChooseFiles = false
          panel.canChooseDirectories = true
          panel.canCreateDirectories = true
          panel.allowsMultipleSelection = false
          panel.message =
            "Notizwerk erstellt hier einen neuen Unterordner „Notizwerk-Bibliothek“. Bestehende Daten bleiben unverändert."
          if panel.runModal() == .OK, let parent = panel.url { m.relocate(to: parent) }
        }.buttonStyle(.borderedProminent).disabled(m.copying || m.damaged || m.recording)
      }
      HStack {
        Button("Alle Notizbücher sichern …") { m.backup() }
        Button("Sicherung laden …") { m.importBackup() }
      }.disabled(m.copying || m.damaged)
      if m.copying { ProgressView().progressViewStyle(.linear) }
      if !m.transferStatus.isEmpty { Text(m.transferStatus).textSelection(.enabled) }
      Text(
        m.recording
          ? "Vor dem Wechsel die Aufnahme beenden."
          : "Hefte, Medien und Sicherungsstände werden im Hintergrund kopiert und geprüft. Bis zum Abschluss bleibt der alte Ort aktiv. Die bisherige Kopie bleibt erhalten und wird anschließend nicht weiter aktualisiert."
      ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }.padding(24).frame(width: 510)
  }
}
#endif

extension Board {
  func relocate(to parent: URL, defaults: UserDefaults = .standard) {
    guard !copying, !damaged, !recording else { return }
    finishInline()
    save()
    guard status == "Gesichert" else {
      transferStatus = "Zuerst die Bibliothek sichern."
      return
    }
    let source = root.resolvingSymlinksInPath().standardizedFileURL
    let folder = parent.resolvingSymlinksInPath().standardizedFileURL
    let destination = folder.appendingPathComponent("Notizwerk-Bibliothek", isDirectory: true)
    let stage = folder.appendingPathComponent(".Notizwerk-" + UUID().uuidString, isDirectory: true)
    let fm = FileManager.default
    var relation = FileManager.URLRelationship.other
    do {
      try fm.getRelationship(&relation, ofDirectoryAt: source, toItemAt: folder)
      guard relation == .other, !fm.fileExists(atPath: destination.path) else {
        throw storageError(
          "Bitte einen anderen Ordner außerhalb der Bibliothek wählen. Vorhandene Bibliotheken werden nicht überschrieben."
        )
      }
      try fm.createDirectory(
        at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    } catch {
      transferStatus = error.localizedDescription
      return
    }
    copying = true
    transferStatus = "Kopiere Medien und Bibliothek …"
    Task { @MainActor in
      defer { copying = false }
      do {
        var copied = Set<String>()
        while true {
          let batch = copied
          copied = try await Task.detached(priority: .utility) {
            try Board.copyFiles(from: source, to: stage, already: batch)
          }.value
          guard !recording else {
            throw storageError(
              "Während des Kopierens wurde eine Aufnahme gestartet. Bitte nach der Aufnahme erneut versuchen."
            )
          }
          // Imports use unique filenames. Catch media added while the previous batch was in flight.
          let current = try fm.contentsOfDirectory(atPath: assets.path)
          if current.allSatisfy({ copied.contains("Medien/" + $0) }) { break }
        }
        finishInline()
        save()
        guard status == "Gesichert" else {
          throw storageError("Speichern am bisherigen Ort ist fehlgeschlagen.")
        }
        let stickers = fm.fileExists(atPath: stickerFile.path) ? [stickerFile] : []
        for src in [file, workspaceFile] + stickers {
          let dst = stage.appendingPathComponent(src.lastPathComponent)
          try fm.copyItem(at: src, to: dst)
          guard fm.contentsEqual(atPath: src.path, andPath: dst.path) else {
            throw storageError("Prüfung der Bibliothek fehlgeschlagen.")
          }
        }
        _ = try JSONDecoder().decode(
          Library.self, from: Data(contentsOf: stage.appendingPathComponent("Bibliothek.json")))
        try fm.moveItem(at: stage, to: destination)
        defaults.set(destination, forKey: Board.storageKey)
        root = destination
        canvas?.paint = Paint(assets, screen: true)
        canvas?.needsDisplay = true
        transferStatus = "Kopie geprüft. Ab jetzt wird am neuen Ort gespeichert."
      } catch {
        transferStatus = "Wechsel abgebrochen. " + error.localizedDescription
        try? fm.removeItem(at: stage)
      }
    }
  }
  static func copyFiles(from source: URL, to stage: URL, already: Set<String>) throws -> Set<String>
  {
    let fm = FileManager.default
    var done = already
    func walk(_ dir: URL, _ prefix: String) throws {
      for file in try fm.contentsOfDirectory(
        at: dir,
        includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey])
      {
        let name = prefix + file.lastPathComponent
        if done.contains(name) || name == "Bibliothek.json" || name == "Fenster.json"
          || name == "Sticker.json" || name == LibraryWriter.journalName || file.lastPathComponent.hasPrefix(".dat.nosync")
        {
          continue
        }
        let info = try file.resourceValues(forKeys: [
          .isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey,
        ])
        guard info.isSymbolicLink != true else {
          throw storageError("Symbolischen Link vor dem Wechsel prüfen. " + name)
        }
        let out = stage.appendingPathComponent(name)
        if info.isDirectory == true {
          try fm.createDirectory(at: out, withIntermediateDirectories: true)
          try walk(file, name + "/")
        } else {
          guard info.isRegularFile == true else {
            throw storageError("Unbekannter Dateityp. " + name)
          }
          try fm.copyItem(at: file, to: out)
          guard fm.contentsEqual(atPath: file.path, andPath: out.path) else {
            throw storageError("Dateiprüfung fehlgeschlagen. " + name)
          }
          done.insert(name)
        }
      }
    }
    try walk(source, "")
    return done
  }
}
