import AVFoundation
import AppKit
import PDFKit
import UniformTypeIdentifiers

extension Board {
  var middle: CGPoint {
    CGPoint(
      x: ((canvas?.bounds.midX ?? 400) - offset.x) / scale,
      y: ((canvas?.bounds.midY ?? 300) - offset.y) / scale)
  }
  func choose(_ type: UTType) {
    let p = NSOpenPanel()
    p.allowedContentTypes = [type]
    p.allowsMultipleSelection = true
    if p.runModal() == .OK { receive(p.urls, at: middle) }
  }
  func receive(_ urls: [URL], at p: CGPoint) {
    finishInline()
    for (i, u) in urls.enumerated() {
      let embed = false
      if u.pathExtension.lowercased() == "pdf" {
        incoming.append(
          PendingPDF(
            url: u, pageID: page.id,
            point: CGPoint(x: p.x + CGFloat(i * 24), y: p.y + CGFloat(i * 24))))
        continue
      }
      do {
        try load(
          u, at: CGPoint(x: p.x + CGFloat(i * 28), y: p.y + CGFloat(i * 28)), embedded: embed)
      } catch {
        self.error = u.lastPathComponent + " – " + error.localizedDescription
      }
    }
  }
  func load(_ u: URL, at p: CGPoint, embedded: Bool = false) throws {
    let type = UTType(filenameExtension: u.pathExtension) ?? .data
    let fileName = UUID().uuidString + "." + u.pathExtension
    let path = assets.appendingPathComponent(fileName)
    let title = u.deletingPathExtension().lastPathComponent
    if type.conforms(to: .pdf) || u.pathExtension.lowercased() == "pdf" {
      guard let pdf = PDFDocument(url: u), !pdf.isLocked, pdf.pageCount > 0 else {
        throw CocoaError(.fileReadCorruptFile)
      }
      if embedded {
        guard let first = pdf.page(at: 0) else { throw CocoaError(.fileReadCorruptFile) }
        let size = first.bounds(for: .cropBox).size
        guard min(size.width, size.height) > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let z = min(420 / size.width, 500 / size.height)
        let w = size.width * z
        let h = size.height * z
        try FileManager.default.copyItem(at: u, to: path)
        insert(
          Item(
            kind: .pdf, box: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h),
            value: title, asset: fileName, pdfCount: pdf.pageCount))
        return
      }
      var batch = [Sheet]()
      for n in 0..<pdf.pageCount {
        guard let pg = pdf.page(at: n) else { throw CocoaError(.fileReadCorruptFile) }
        let size = pg.bounds(for: .cropBox).size
        let paper: Paper = size.width > size.height ? .landscape : .portrait
        let z = min(paper.size.width / size.width, paper.size.height / size.height)
        let b = CGRect(
          x: (paper.size.width - size.width * z) / 2, y: (paper.size.height - size.height * z) / 2,
          width: size.width * z, height: size.height * z)
        let bg = Item(kind: .pdf, box: b, asset: fileName, index: n + 1, locked: true)
        batch.append(
          Sheet(
            book: page.book, name: "\(title) · \(n+1)", paper: paper, grid: .plain, items: [bg],
            node: page.node, pdfText: pg.string))
      }
      try FileManager.default.copyItem(at: u, to: path)
      checkpoint()
      let start = lib.pages.count
      lib.pages += batch
      go(start)
      tool = .pen
      changed()
    } else if type.conforms(to: .audio)
      || ["wav", "mp3", "m4a", "aac", "aiff", "caf", "flac"].contains(u.pathExtension.lowercased())
    {
      _ = try AVAudioPlayer(contentsOf: u)
      try FileManager.default.copyItem(at: u, to: path)
      insert(
        Item(
          kind: .audio, box: CGRect(x: p.x - 145, y: p.y - 28, width: 290, height: 56),
          value: title, asset: fileName))
    } else {
      guard let image = NSImage(contentsOf: u), image.size.width > 0, image.size.height > 0 else {
        throw CocoaError(.fileReadUnsupportedScheme)
      }
      let z = min(1, 400 / image.size.width, 480 / image.size.height)
      let w = image.size.width * z
      let h = image.size.height * z
      try FileManager.default.copyItem(at: u, to: path)
      insert(
        Item(
          kind: .image, box: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h),
          asset: fileName))
    }
  }
  func paste() {
    if pasteItems() { return }
    let pb = NSPasteboard.general
    if let files = pb.readObjects(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty
    {
      receive(files, at: middle)
    } else if let data = pb.data(forType: .png) ?? pb.data(forType: .tiff) {
      let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString + (pb.data(forType: .png) != nil ? ".png" : ".tiff"))
      do {
        try data.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }
        try load(tmp, at: middle)
      } catch { self.error = error.localizedDescription }
    } else if let text = pb.string(forType: .string), let id = NodeLink.target(text) {
      insertLink(id)
    } else if let text = pb.string(forType: .string) {
      var item = Item(kind: .text, box: CGRect(origin: middle, size: .zero), ink: ink, value: text)
      item.ink.width = fontSize
      item.box.size = (text as NSString).size(withAttributes: [
        .font: NSFont.systemFont(ofSize: fontSize)
      ])
      insert(item)
    }
  }
  func link() {
    finishInline()
    pick = .link
  }
  func webLink() {
    prompt("Link oder YouTube-Adresse", "https://") { [self] str in
      guard let url = URL(string: str), ["https", "http"].contains(url.scheme?.lowercased()),
        url.host != nil
      else {
        error = "Bitte eine vollständige Webadresse eingeben."
        return
      }
      insert(
        Item(
          kind: .link, box: CGRect(x: middle.x - 165, y: middle.y - 28, width: 330, height: 56),
          value: str))
    }
  }
  func backup() {
    save()
    let p = NSOpenPanel()
    p.canChooseFiles = false
    p.canChooseDirectories = true
    p.canCreateDirectories = true
    p.prompt = "Sicherung hier erstellen"
    if p.runModal() == .OK, let folder = p.url {
      let url = folder.appendingPathComponent("Notizwerk-" + UUID().uuidString.prefix(8))
      do {
        try FileManager.default.copyItem(at: root, to: url)
        NSWorkspace.shared.activateFileViewerSelecting([url])
      } catch { self.error = error.localizedDescription }
    }
  }
}
