#if os(macOS)
  import SwiftUI
  import UniformTypeIdentifiers

  // Mac side of the few things that differ on the iPad. See iPad/ for the counterpart.
  extension Board {
    func pickFiles(
      _ types: [UTType], multiple: Bool = false, prompt: String? = nil,
      _ done: @escaping ([URL]) -> Void
    ) {
      let p = NSOpenPanel()
      if types == [.folder] {
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.canCreateDirectories = true
      } else {
        p.allowedContentTypes = types
        p.canChooseDirectories = types.contains(.folder)
      }
      p.allowsMultipleSelection = multiple
      if let prompt { p.prompt = prompt }
      if p.runModal() == .OK { done(p.urls) }
    }
    func saveFile(
      _ name: String, type: UTType? = nil, reveal: Bool = false, _ write: (URL) throws -> Void
    ) {
      let p = NSSavePanel()
      if let type { p.allowedContentTypes = [type] }
      p.nameFieldStringValue = name
      guard p.runModal() == .OK, let url = p.url else { return }
      do {
        try write(url)
        if reveal { NSWorkspace.shared.activateFileViewerSelecting([url]) }
      } catch { self.error = error.localizedDescription }
    }
    func saveFolder(_ name: String, prompt: String, _ write: @escaping (URL) throws -> Void) {
      pickFiles([.folder], prompt: prompt) { [self] urls in
        guard let url = urls.first?.appendingPathComponent(name) else { return }
        do {
          try write(url)
          NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch { self.error = error.localizedDescription }
      }
    }
  }
  func inLight(_ draw: () -> Void) { NSAppearance(named: .aqua)!.performAsCurrentDrawingAppearance(draw) }
  extension NSView {
    func outline(_ width: CGFloat, _ color: NSColor, fill: NSColor? = nil) {
      wantsLayer = true
      layer?.borderWidth = width
      layer?.borderColor = color.cgColor
      if let fill { layer?.backgroundColor = fill.cgColor }
    }
    // Shows content of the given size scaled into the frame.
    func fit(_ rect: CGRect, content size: CGSize, angle: CGFloat = 0) {
      // A turned view rotates around its origin, so the origin is turned around the middle first.
      var frame = rect
      frame.origin = rect.origin.applying(
        CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: angle).translatedBy(x: -rect.midX, y: -rect.midY))
      let degrees = angle * 180 / .pi
      if self.frame != frame { self.frame = frame }
      if bounds.size != size { bounds = CGRect(origin: .zero, size: size) }
      if frameRotation != degrees { frameRotation = degrees }
    }
  }
  extension View {
    func onEscape(_ f: @escaping () -> Void) -> some View { onExitCommand(perform: f) }
  }
  extension NSImage {
    func jpeg(_ quality: Double) -> Data? {
      tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.representation(
        using: .jpeg, properties: [.compressionFactor: quality])
    }
  }
  extension NSColor {
    static func dynamic(light: String, dark: String) -> NSColor {
      NSColor(name: nil) {
        NSColor(hex: $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light)
      }
    }
  }
  extension Canvas {
    func sample(at p: CGPoint) -> NSColor? {
      let rect = CGRect(x: floor(p.x), y: floor(p.y), width: 1, height: 1)
      guard let sample = bitmapImageRepForCachingDisplay(in: rect) else { return nil }
      cacheDisplay(in: rect, to: sample)
      return sample.colorAt(x: 0, y: 0)
    }
    @objc func copy(_ sender: Any?) { copySelection() }
    @objc func cut(_ sender: Any?) {
      copySelection()
      m.delete()
    }
    @objc func paste(_ sender: Any?) { m.paste() }
  }
#endif
