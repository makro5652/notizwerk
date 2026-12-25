import SwiftUI

struct GridTools: View {
  @ObservedObject var s: GridSession
  func paint(_ key: WritableKeyPath<CellStyle, String>) -> Binding<String> {
    Binding(get: { s.current[keyPath: key] }, set: { c in s.modify { $0[keyPath: key] = c } })
  }
  func toggle(_ symbol: String, _ help: String, _ key: WritableKeyPath<CellStyle, Bool>)
    -> some View
  {
    Button {
      let b = !s.current[keyPath: key]
      s.modify { $0[keyPath: key] = b }
    } label: {
      Image(systemName: symbol).frame(width: 20, height: 20).background(
        s.current[keyPath: key] ? teal.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 4)
      )
    }.buttonStyle(.plain).help(help).accessibilityLabel(help)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("Tabelle").font(.title2.bold())
        Text(s.columnName(s.column) + String(s.row + 1)).bold().foregroundStyle(teal)
        Picker("Tab am Ende", selection: $s.extend) {
          Text("Zeile").tag(false)
          Text("Spalte").tag(true)
        }.fixedSize()
        Spacer()
        Button { s.read?() } label: { Label("Vorlesen", systemImage: "speaker.wave.2") }
          .help("Markierten Text oder die Zelle vorlesen")
        Button("+ Zeile") { s.add(false) }
        Button("+ Spalte") { s.add(true) }
        Menu("Entfernen") {
          Button("Zeile entfernen") { s.remove(false) }.disabled(s.grid.rows < 2)
          Button("Spalte entfernen") { s.remove(true) }.disabled(s.grid.cols < 2)
        }.fixedSize()
        Button("Fertig") { s.finish?() }.buttonStyle(.borderedProminent)
      }
      HStack {
        Picker("Format für", selection: $s.scope) {
          ForEach(["Zelle", "Zeile", "Spalte", "Tabelle"], id: \.self) { v in Text(v).tag(v) }
        }.pickerStyle(.segmented).fixedSize().onChange(of: s.scope) { _, _ in s.refresh() }
        Spacer()
        Stepper(
          "Spaltenbreite \(Int(s.grid.widths[s.column])) pt",
          value: Binding(
            get: { s.grid.widths[s.column] },
            set: { v in
              s.sync()
              s.objectWillChange.send()
              s.grid.widths[s.column] = v
              s.rebuild()
              s.focus()
            }), in: 45...600, step: 10)
      }
      HStack(spacing: 10) {
        Menu(s.current.face) {
          ForEach(typefaces, id: \.self) { family in
            Button(family) { s.modify { $0.face = family } }
          }
        }.frame(width: 132)
        Stepper(
          "\(Int(s.current.size)) pt",
          value: Binding(get: { s.current.size }, set: { v in s.modify { $0.size = v } }),
          in: 7...72
        ).fixedSize()
        toggle("bold", "Fett", \.bold)
        toggle("italic", "Kursiv", \.italic)
        toggle("underline", "Unterstreichen", \.underline)
        Divider().frame(height: 22)
        ForEach(0..<3, id: \.self) { n in
          Button {
            s.modify { $0.align = n }
          } label: {
            Image(systemName: ["text.alignleft", "text.aligncenter", "text.alignright"][n])
          }.buttonStyle(.plain)
        }
        Text("Text")
        PaletteButton(title: "Textfarbe", hex: paint(\.fg), size: 22)
        Text("Füllung")
        PaletteButton(title: "Füllfarbe", hex: paint(\.bg), size: 22)
      }

    }.padding(.vertical, 6).padding(.horizontal, 12).frame(minWidth: 720)
  }
}
