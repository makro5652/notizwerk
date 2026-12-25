import AVFoundation
import PDFKit
import SwiftUI
import Vision
import WebKit

struct Clip: Identifiable {
  let id: String
  let url: URL
  init?(_ str: String) {
    guard let u = URL(string: str), let host = u.host?.lowercased(),
      ["youtu.be", "www.youtube.com", "youtube.com", "m.youtube.com", "music.youtube.com"].contains(
        host)
    else { return nil }
    let parts = u.pathComponents
    let candidate =
      host == "youtu.be"
      ? u.lastPathComponent
      : parts.count > 2 && ["shorts", "embed", "live"].contains(parts[1])
        ? parts[2]
        : URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: {
          $0.name == "v"
        })?.value
    guard let candidate,
      candidate.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil
    else { return nil }
    id = candidate
    url = u
  }
}
struct PlayerSurface: NSViewRepresentable {
  let clip: Clip
  func makeNSView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    let web = WKWebView(frame: .zero, configuration: config)
    var req = URLRequest(
      url: URL(string: "https://www.youtube-nocookie.com/embed/" + clip.id + "?playsinline=1")!)
    req.setValue("https://de.tafelwerk.editor/", forHTTPHeaderField: "Referer")
    web.load(req)
    return web
  }
  func updateNSView(_ view: WKWebView, context: Context) {}
}
struct PlayerSheet: View {
  let clip: Clip
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack {
      PlayerSurface(clip: clip).frame(width: 768, height: 432)
      HStack {
        Button("Im Browser öffnen") { NSWorkspace.shared.open(clip.url) }
        Spacer()
        Button("Schließen") { dismiss() }.keyboardShortcut(.cancelAction)
      }.padding()
    }
  }
}
extension Board {
  func recognize() {
    let selectedIDs = selection
    let s = page
    let list = s.items.filter {
      (selectedIDs.isEmpty || selectedIDs.contains($0.id)) && s.visible($0)
        && (!privacy || !$0.hidden)
    }
    var text = list.filter { $0.kind == .text || $0.kind == .table }.map { $0.value }
    let pdf = Paint(assets)
    for t in list where t.kind == .pdf {
      if let content = pdf.pdf(t.asset)?.page(at: t.index - 1)?.string, !content.isEmpty {
        text.append(content)
      }
    }
    let scan = list.filter { $0.isStroke || $0.kind == .image || ($0.kind == .pdf && text.isEmpty) }
    if scan.isEmpty {
      prompt("Seitentext", text.joined(separator: "\n")) { [self] s in textItem(s) }
      return
    }
    let b = scan.reduce(CGRect.null) { $0.union($1.bounds) }.insetBy(dx: -10, dy: -10)
    guard let image = Self.picture(scan, pdf, b) else { return }
    let top = text.joined(separator: "\n")
    scanning = true
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      do {
        let result = try top + "\n" + Board.read(image).joined(separator: "\n")
        DispatchQueue.main.async { [weak self] in
          guard let self else { return }
          self.scanning = false
          guard self.page.id == s.id, !self.privacy else { return }
          self.prompt("Erkannter Text · als Textfeld übernehmen", result) { [weak self] in
            self?.textItem($0)
          }
        }
      } catch {
        DispatchQueue.main.async { [weak self] in
          self?.scanning = false
          self?.error = error.localizedDescription
        }
      }
    }
  }
  // The objects alone on white, large enough to be read.
  static func picture(_ items: [Item], _ paint: Paint, _ b: CGRect) -> CGImage? {
    let z = min(3, 3000 / max(b.width, b.height))
    guard
      let bitmap = CGContext(
        data: nil, width: max(1, Int(b.width * z)), height: max(1, Int(b.height * z)),
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    bitmap.translateBy(x: 0, y: b.height * z)
    bitmap.scaleBy(x: z, y: -z)
    bitmap.translateBy(x: -b.minX, y: -b.minY)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: true)
    paint.paper(.plain, b, z)
    for t in items { paint.draw(t) }
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.makeImage()
  }
  // Local recognition of printed and handwritten German and English. Takes a moment.
  static func read(_ image: CGImage) throws -> [String] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["de-DE", "en-US"]
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
  }
  func readAloud() {
    if speaker.isSpeaking {
      speaker.stopSpeaking(at: .immediate)
      return
    }
    let s = page
    let items = s.items.filter {
      (selection.isEmpty || selection.contains($0.id)) && (!privacy || !$0.hidden) && s.visible($0)
    }
    let paint = Paint(assets)
    let text = items.compactMap { t -> String? in
      if t.kind == .pdf { return paint.pdf(t.asset)?.page(at: t.index - 1)?.string }
      return [.text, .table].contains(t.kind) ? t.value : nil
    }.joined(separator: "\n")
    guard !text.isEmpty else {
      error = "Keine lesbaren Textfelder vorhanden."
      return
    }
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = AVSpeechSynthesisVoice(language: "de-DE")
    speaker.speak(utterance)
  }
}
