import SwiftUI

final class BrushSampleView: NSView {
  override var isFlipped: Bool { true }
  var ink = Ink() { didSet { if oldValue != ink { needsDisplay = true } } }
  override func draw(_ dirtyRect: NSRect) {
    guard let c = NSGraphicsContext.current?.cgContext else { return }
    var sample = ink
    sample.width = min(bounds.height * 0.48, sample.width)
    let pad = sample.width * 0.65 + 3
    let span = max(1, bounds.width - 2 * pad)
    var item = Item(kind: .pen, ink: sample)
    for i in 0...64 {
      let t = CGFloat(i) / 64
      item.points.append(
        .init(x: pad + t * span, y: bounds.midY + sin(t * 6.28) * bounds.height * 0.19))
    }
    c.saveGState()
    BrushGeometry(item).draw(c, bounds.size)
    c.restoreGState()
  }
}
struct BrushSample: NSViewRepresentable {
  var ink: Ink
  func makeNSView(context: Context) -> BrushSampleView { BrushSampleView() }
  func updateNSView(_ view: BrushSampleView, context: Context) { view.ink = ink }
}
// Equal steps change the width by equal ratios. Fine pens would otherwise share a few pixels.
struct WidthSlider: View {
  @Binding var width: Double
  var body: some View {
    Slider(
      value: Binding(get: { log(min(96, max(0.5, width))) }, set: { width = exp($0) }),
      in: log(0.5)...log(96)
    ).accessibilityLabel("Strichbreite").accessibilityValue(String(format: "%.1f pt", width))
  }
}
struct BrushStudio: View {
  @ObservedObject var m: Board
  @State private var category = 0
  @State private var edit = false
  @State private var name = ""
  @State private var flash = ""
  private var tips: [BrushTip] {
    switch category {
    case 0: return [.nib, .reed, .bristle, .charcoal, .chalk, .wash, .air, .spray]
    default: return [.dot, .dash, .hatch, .wave, .ribbon, .cross, .star, .glow]
    }
  }
  private func parameter(_ key: WritableKeyPath<Ink, Double?>, _ fallback: Double) -> Binding<
    Double
  > {
    Binding(get: { m.ink[keyPath: key] ?? fallback }, set: { m.ink[keyPath: key] = $0 })
  }
  private func slider(
    _ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ percent: Bool = true
  ) -> some View {
    VStack(spacing: 2) {
      HStack {
        Text(title)
        Spacer()
        Text(
          percent
            ? String(format: "%.0f %%", 100 * value.wrappedValue)
            : String(format: "%.1f pt", value.wrappedValue)
        ).monospacedDigit().foregroundStyle(.secondary)
      }.font(.callout)
      Slider(value: value, in: range).controlSize(.small).accessibilityLabel(title)
    }
  }
  var body: some View {
    VStack(spacing: 6) {
      HStack {
        Image(systemName: "paintbrush.pointed.fill")
        Text("Pinselstudio").font(.headline)
        Spacer()
        Button {
          m.studio = false
        } label: {
          Image(systemName: "xmark.circle.fill").font(.system(size: 17)).frame(
            width: 44, height: 44
          ).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(.secondary).keyboardShortcut(.cancelAction)
          .help("Pinselstudio schließen · esc")
          .accessibilityLabel("Pinselstudio schließen")
      }
      HStack(spacing: 6) {
        ForEach([Tool.pen, .pipette, .bucket, .warp, .erase], id: \.self) { tool in
          Button {
            if tool == .pen && m.ink.tip == nil {
              m.activateStudio(.nib)
            } else {
              m.chooseTool(tool)
            }
          } label: {
            Image(systemName: tool == .pen ? "paintbrush.pointed" : tool.icon).font(
              .system(size: 16)
            ).frame(maxWidth: .infinity, minHeight: 44)
              .foregroundStyle(m.tool == tool ? Color.white : Color.primary)
              .background(
                m.tool == tool
                  ? Color(nsColor: NSColor(hex: "007984")) : Color.secondary.opacity(0.09),
                in: RoundedRectangle(cornerRadius: 7))
          }.buttonStyle(.plain).accessibilityLabel(tool == .pen ? "Pinsel" : tool.rawValue)
            .accessibilityAddTraits(m.tool == tool ? .isSelected : []).help(
              tool == .pen ? "Pinsel" : tool.rawValue)
        }
      }
      if m.tool == .warp {
        slider("Verformen · Radius", $m.warpSize, 8...160, false)
        Text("Über Striche der aktiven Ebene ziehen.").font(.caption)
      } else if m.tool == .pipette || m.tool == .bucket {
        Text(
          m.tool == .pipette
            ? "Farbe mit einem Klick aufnehmen."
            : "In eine geschlossene Form klicken. Mit ⌥ die Füllung entfernen."
        ).font(.caption)
      }
      HStack(spacing: 0) {
        PaletteButton(title: "Farbe", hex: $m.ink.color)
        ForEach(["101820", "005EB8", "00A499", "D50032", "FFFFFF"], id: \.self) { hex in
          Button {
            m.ink.color = hex
          } label: {
            Circle().fill(Color(nsColor: NSColor(hex: hex))).frame(width: 22, height: 22).padding(2)
              .overlay(
                Circle().stroke(m.ink.color == hex ? Color.primary : Color.secondary.opacity(0.22))
              )
              .frame(width: 44, height: 44).contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityLabel(Palette.name(hex)).accessibilityAddTraits(m.ink.color == hex ? .isSelected : [])
        }
      }
      if let tip = m.ink.tip, m.tool == .pen {
        HStack {
          Text(tip.rawValue).font(.callout.bold())
          Spacer()

          Text("#" + m.ink.color).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        BrushSample(ink: m.ink).frame(height: 54).background(
          m.ink.color == "FFFFFF" ? Color.gray : Color.white, in: RoundedRectangle(cornerRadius: 9))
        VStack(spacing: 2) {
          HStack {
            Text("Größe")
            Spacer()
            Text(String(format: "%.1f pt", m.ink.width)).monospacedDigit().foregroundStyle(.secondary)
          }.font(.callout)
          WidthSlider(width: $m.ink.width).controlSize(.small)
        }
        slider("Deckkraft", parameter(\.opacity, 1), 0.02...1)
      }
      Picker("Bereich", selection: $edit) {
        Text("Bibliothek").tag(false)
        Text("Einstellungen").tag(true)
      }.pickerStyle(.segmented).labelsHidden()
      ScrollView {
        if !edit {
          Picker("Gruppe", selection: $category) {
            Text("Malen").tag(0)
            Text("Muster").tag(1)
            Text("Eigene").tag(2)
          }.pickerStyle(.segmented).labelsHidden()
          if category == 2 {
            if !flash.isEmpty && m.lib.presets[flash] != nil {
              Label(flash + " gespeichert", systemImage: "checkmark.circle.fill").font(.caption)
            }
            let own = m.lib.presets.keys.sorted().filter { m.lib.presets[$0]?.tip != nil }
            if own.isEmpty {
              Text("Unter Einstellungen kannst du deinen Pinsel speichern.").font(.callout)
                .foregroundStyle(.secondary).padding()
            }
            ForEach(own, id: \.self) { key in
              if let preset = m.lib.presets[key] {
                Button {
                  m.usePen(preset)
                } label: {
                  HStack {
                    Text(key).lineLimit(1)
                    Spacer()
                    BrushSample(ink: preset).frame(width: 106, height: 44).background(
                      Color.white, in: RoundedRectangle(cornerRadius: 6))
                  }
                }.buttonStyle(.plain).contextMenu {
                  Button("Pinsel löschen", role: .destructive) {
                    m.checkpoint()
                    m.lib.presets.removeValue(forKey: key)
                    m.changed()
                  }
                }
              }
            }
          } else {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
              ForEach(tips, id: \.self) { tip in
                Button {
                  m.activateStudio(tip)
                } label: {
                  VStack(spacing: 2) {
                    BrushSample(ink: sample(tip)).frame(height: 36)
                    Text(tip.rawValue).font(.caption.weight(.medium)).foregroundStyle(
                      Color(nsColor: NSColor(hex: "213743")))
                  }.padding(5).background(Color.white, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                      RoundedRectangle(cornerRadius: 8).stroke(
                        m.ink.tip == tip ? Color.accentColor : Color.secondary.opacity(0.18),
                        lineWidth: m.ink.tip == tip ? 2 : 1)
                    ).padding(2)
                }.buttonStyle(.plain).accessibilityLabel(tip.rawValue).accessibilityAddTraits(
                  m.ink.tip == tip ? .isSelected : [])
              }
            }
          }
        } else if let tip = m.ink.tip {
          VStack(alignment: .leading, spacing: 10) {
            Button("Pinsel zurücksetzen") { m.activateStudio(tip) }.buttonStyle(.plain).foregroundStyle(teal)
            slider("Abstand", parameter(\.spacing, 0.17), 0.06...3)
            slider("Verjüngung", parameter(\.taper, 0), 0...1)
            if [.bristle, .wash, .spray, .chalk, .charcoal].contains(tip) {
              slider("Körnung", parameter(\.texture, 0.58), 0...1)
            }
            Toggle("Stiftdruck", isOn: $m.pressure).onChange(of: m.pressure) { _, v in
              m.ink.pressure = v
            }
            Toggle("Glättung", isOn: $m.ink.enabled)
            if m.ink.enabled {
              Slider(value: $m.ink.smooth, in: 0...100).accessibilityLabel("Glättung")
            }
            HStack {
              Toggle("Farbverlauf", isOn: $m.ink.gradient)
              Spacer()
              PaletteButton(title: "Endfarbe", hex: $m.ink.end)
            }
            if m.lib.presets[name.trimmingCharacters(in: .whitespacesAndNewlines)] != nil {
              Text("Dieser Name ist vergeben. Wähle einen anderen Namen.").font(.callout)
            }
            HStack {
              TextField("Pinselname", text: $name)
              Button("Speichern") {
                let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
                m.checkpoint()
                m.lib.presets[key] = m.savedPen
                m.changed()
                flash = key
                name = ""
                category = 2
                edit = false
              }.disabled(
                name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  || m.lib.presets[name.trimmingCharacters(in: .whitespacesAndNewlines)] != nil)
            }
          }
        } else {
          Button("Studiopinsel wählen") { edit = false }
        }
      }
      Divider()
      Picker("Spiegeln", selection: $m.symmetry) {
        ForEach(["Aus", "Links/rechts", "Oben/unten", "Vierfach"], id: \.self) { Text($0) }
      }.disabled(m.annotated != nil)
    }.padding(.horizontal, 12).padding(.bottom, 12).frame(width: 292).background(
      Color(nsColor: .windowBackgroundColor))
  }
  private func sample(_ tip: BrushTip) -> Ink {
    var style = tip.style
    style.color = tip == .glow ? "7754CF" : "184E66"
    return style
  }
}
