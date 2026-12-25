import SwiftUI

struct WordTools: View {
  @ObservedObject var session: WordSession
  func button(
    _ name: String, _ help: String, _ active: Bool = false, _ action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: name).frame(width: 21, height: 21).background(
        active ? teal.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 4))
    }.buttonStyle(.plain).help(help).accessibilityLabel(help)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("Text").bold()
        Text("\(session.count) Wörter").foregroundStyle(.secondary)
        Text("Breite")
        Slider(
          value: Binding(
            get: { session.width },
            set: {
              session.width = $0
              session.changed?()
            }), in: 65...980
        ).frame(width: 100)
        Text("\(Int(session.width)) pt").monospacedDigit()
        Spacer()
        button("arrow.uturn.backward", "Rückgängig") { session.view.undoManager?.undo() }
        button("arrow.uturn.forward", "Wiederholen") { session.view.undoManager?.redo() }
        Button { session.read?() } label: { Label("Vorlesen", systemImage: "speaker.wave.2") }
          .help("Markierten Text oder das Textfeld vorlesen")
        Button("Suchen & ersetzen") { session.searching.toggle() }.keyboardShortcut("f")
        Button("Fertig") { session.finish?() }.buttonStyle(.borderedProminent)
      }
      if session.searching {
        HStack {
          TextField("Suchen", text: $session.term).frame(width: 155).onSubmit { session.search() }
          TextField("Ersetzen durch", text: $session.replacement).frame(width: 155)
          Button("Weiter") { session.search() }
          Button("Ersetzen") { session.search(true) }
          if session.notFound { Text("Kein Treffer").foregroundStyle(.secondary) }
        }
      } else {
        HStack(spacing: 7) {
          Menu(session.name) {
            ForEach(typefaces, id: \.self) { name in Button(name) { session.family(name) } }
          }.frame(width: 145)
          Menu("\(Int(session.size)) pt") {
            ForEach(
              [8, 9, 10, 11, 12, 14, 16, 18, 20, 22, 24, 26, 28, 32, 36, 40, 48, 54, 64, 72, 96],
              id: \.self
            ) { v in Button("\(v) pt") { session.resize(Double(v)) } }
          }.frame(width: 75)
          Stepper(
            "", onIncrement: { session.resize(session.size + 1) },
            onDecrement: { session.resize(session.size - 1) }
          ).labelsHidden()
          Divider().frame(height: 20)
          button("bold", "Fett", session.flags.contains(.boldFontMask)) {
            session.trait(.boldFontMask)
          }.keyboardShortcut("b")
          button("italic", "Kursiv", session.flags.contains(.italicFontMask)) {
            session.trait(.italicFontMask)
          }.keyboardShortcut("i")
          button("underline", "Unterstrichen", session.under) {
            session.property(.underlineStyle, session.under ? 0 : 1)
          }.keyboardShortcut("u")
          button("strikethrough", "Durchgestrichen", session.strike) {
            session.property(.strikethroughStyle, session.strike ? 0 : 1)
          }
          button("textformat.superscript", "Hochgestellt") { session.script(1) }
          button("textformat.subscript", "Tiefgestellt") { session.script(-1) }
          PaletteButton(
            title: "Schriftfarbe",
            hex: Binding(
              get: { session.color },
              set: { session.property(.foregroundColor, NSColor(hex: $0)) }), size: 22)
          Menu("Markieren") {
            ForEach(Palette.pastel) { c in
              Button(c.name.components(separatedBy: " · ")[0]) {
                session.property(.backgroundColor, NSColor(hex: c.hex))
              }
            }
            Button("Entfernen") { session.property(.backgroundColor, nil) }
          }.fixedSize()
        }
      }
      HStack(spacing: 8) {
        Menu("Stile") {
          ForEach(["Titel", "Überschrift 1", "Überschrift 2", "Standard", "Code"], id: \.self) {
            s in
            Button(s) {
              session.font { _ in
                s == "Code"
                  ? NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
                  : NSFont.systemFont(
                    ofSize: ["Titel": 36, "Überschrift 1": 28, "Überschrift 2": 22][s] ?? 17,
                    weight: s == "Standard" ? .regular : .bold)
              }
            }
          }
          Button("Formatierung löschen") {
            session.format { _ in
              [.font: NSFont.systemFont(ofSize: 17), .foregroundColor: NSColor.black]
            }
          }
        }.fixedSize()
        button("text.alignleft", "Links") { session.paragraph { $0.alignment = .left } }
        button("text.aligncenter", "Zentriert") { session.paragraph { $0.alignment = .center } }
        button("text.alignright", "Rechts") { session.paragraph { $0.alignment = .right } }
        button("text.justify", "Blocksatz") { session.paragraph { $0.alignment = .justified } }
        Divider().frame(height: 20)
        button("list.bullet", "Aufzählung") { session.list("• ") }
        button("list.number", "Nummerierung") { session.list("#") }
        button("checklist", "Aufgaben") { session.list("☐ ") }
        button("list.dash", "Liste entfernen") { session.list("") }
        button("decrease.indent", "Einzug verkleinern") { session.indent(-20) }
        button("increase.indent", "Einzug vergrößern") { session.indent(20) }
        Menu("Zeilenabstand") {
          ForEach([1.0, 1.15, 1.5, 2.0], id: \.self) { v in
            Button(String(format: "%.2g ×", v)) { session.paragraph { $0.lineHeightMultiple = v } }
          }
        }.fixedSize()
      }

    }.padding(.vertical, 6).padding(.horizontal, 12).frame(minWidth: 720)
  }
}
