import SwiftUI

// The one color control of the app: a dot that opens the palette.
struct PaletteButton: View {
  let title: String
  @Binding var hex: String
  var size: CGFloat = 26
  var body: some View {
    ColorPicker(
      title,
      selection: Binding(
        get: { Color(nsColor: NSColor(hex: hex)) }, set: { hex = NSColor($0).hex }),
      supportsOpacity: false
    ).labelsHidden()
  }
}
