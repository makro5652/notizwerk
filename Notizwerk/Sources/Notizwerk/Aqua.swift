import SwiftUI

struct AquaGlyph: View {
  @AppStorage("NWDesign") var design = "Aqua Modern"
  let name: String
  var size: CGFloat = 22
  static let images: [String: NSImage] = {
    var found = [String: NSImage]()
    if let folder = Bundle.main.resourceURL?.appendingPathComponent("Aqua") {
      for url
        in (try? FileManager.default.contentsOfDirectory(
          at: folder, includingPropertiesForKeys: nil)) ?? [] where url.pathExtension == "png"
      {
        found[url.deletingPathExtension().lastPathComponent] = NSImage(contentsOf: url)
      }
    }
    return found
  }()
  static let symbols = [
    "home": "house", "pen": "pencil.tip", "marker": "highlighter", "felt": "paintbrush.pointed",
    "erase": "eraser", "print": "printer", "plus": "plus", "view": "eye", "select": "cursorarrow",
    "users": "person.2", "undo": "arrow.uturn.backward", "text": "textformat",
    "export": "square.and.arrow.up", "save": "square.and.arrow.down", "course": "graduationcap",
    "section": "folder", "key": "key",
  ]
  var body: some View {
    Group {
      if design != "Aqua Klassik", let symbol = Self.symbols[name] {
        Image(systemName: symbol).font(.system(size: size * 0.76, weight: .medium))
      } else if let image = Self.images[
        name == "notebook" && design != "Aqua Klassik" ? "modern" : name]
      {
        Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
      } else {
        Image(systemName: "square.and.pencil").resizable().scaledToFit()
      }
    }.frame(width: size, height: size).accessibilityHidden(true)
  }
}
struct AquaChrome: View {
  @AppStorage("NWDesign") var design = "Aqua Modern"

  @Environment(\.colorScheme) var scheme
  var body: some View {
    if design == "Kompakt" {
      compactBar
    } else if design == "Revu" {
      Color(nsColor: NSColor(hex: "2D2D30"))
    } else if design == "Aqua Modern" {
      Color(nsColor: NSColor(hex: scheme == .dark ? "182F39" : "F8FCFC"))
    } else {
      let tones =
        scheme == .dark
        ? ["566D82", "394D60", "263B50", "354C60"] : ["FFFFFF", "E8EEF5", "D4DDE7", "F5F9FC"]
      LinearGradient(
        colors: tones.map { Color(nsColor: NSColor(hex: $0)) }, startPoint: .top, endPoint: .bottom
      )
      .overlay(alignment: .top) { Color.white.opacity(0.55).frame(height: 1) }
    }
  }
}
struct Gel: View {
  @AppStorage("NWDesign") var design = "Aqua Modern"

  var radius: CGFloat = 16
  var body: some View {
    if design == "Revu" {
      Color(nsColor: NSColor(hex: "155982")).overlay(alignment: .bottom) {
        Color.cyan.frame(height: 2)
      }
    } else if design == "Aqua Modern" || design == "Kompakt" {
      RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: NSColor(hex: "007984")))
    } else {
      let shape = RoundedRectangle(cornerRadius: radius)
      shape.fill(
        LinearGradient(
          stops: [
            .init(color: Color(nsColor: NSColor(hex: "97E8FF")), location: 0),
            .init(color: Color(nsColor: NSColor(hex: "309DFF")), location: 0.48),
            .init(color: Color(nsColor: NSColor(hex: "0067D9")), location: 0.51),
            .init(color: Color(nsColor: NSColor(hex: "33C3FF")), location: 1),
          ], startPoint: .top, endPoint: .bottom)
      )
      .overlay(shape.stroke(Color(nsColor: NSColor(hex: "0068C9")), lineWidth: 1))
      .overlay(shape.inset(by: 1).stroke(.white.opacity(0.48), lineWidth: 0.8))
      .shadow(color: .black.opacity(0.13), radius: 1, y: 1)
    }
  }
}
struct AquaButton: ButtonStyle {
  @AppStorage("NWDesign") var design = "Aqua Modern"

  func makeBody(configuration: Configuration) -> some View {
    configuration.label.fontWeight(.semibold).foregroundStyle(.white).shadow(
      color: .black.opacity(design == "Aqua Klassik" ? 0.45 : 0), radius: 1, y: 1
    )
    .padding(.horizontal, 14).frame(height: 30).background(Gel()).brightness(
      configuration.isPressed ? -0.13 : 0)
  }
}
private struct NarrowKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
  // Too little width for labels next to symbols, as on an upright iPad.
  var narrow: Bool {
    get { self[NarrowKey.self] }
    set { self[NarrowKey.self] = newValue }
  }
}
struct AquaLabel: View {
  @Environment(\.narrow) var narrow
  let name: String, art: String
  var body: some View {
    HStack(spacing: 5) {
      AquaGlyph(name: art, size: 19)
      if !narrow { Text(name) }
    }.frame(minWidth: narrow ? 32 : 0, minHeight: narrow ? 44 : 0).fixedSize()
      .accessibilityElement(children: .ignore).accessibilityLabel(name)
  }
}
extension Tool {
  var aquaArt: String? {
    switch self {
    case .select: return "select"
    case .pen: return "pen"
    case .felt: return "felt"
    case .marker: return "marker"
    case .erase: return "erase"
    case .text: return "text"
    case .frame: return "print"
    default: return nil
    }
  }
}
