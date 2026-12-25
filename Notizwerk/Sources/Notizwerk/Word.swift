import SwiftUI

struct WordTools: View {
  @ObservedObject var session: WordSession
  private var m: Board? { session.board }
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("Text").bold()
        Text("\(session.count) Wörter").foregroundStyle(.secondary)
        Spacer()
        FormatButton("arrow.uturn.backward", "Rückgängig") { session.view.undoManager?.undo() }
        FormatButton("arrow.uturn.forward", "Wiederholen") { session.view.undoManager?.redo() }
        Button { session.read?() } label: { Label("Vorlesen", systemImage: "speaker.wave.2") }
          .help("Markierten Text oder das Textfeld vorlesen")
        Button("Suchen & ersetzen") { session.searching.toggle() }.keyboardShortcut("f")
        Button("Ohne Formatierung einfügen") { session.pastePlain() }.keyboardShortcut("v", modifiers: [.command, .shift])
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
      } else if let m {
        HStack(spacing: 3) {
          Menu(session.mixedName ? "–" : session.name) {
            ForEach(typefaces, id: \.self) { name in Button(name) { m.formatText { $0.family(name) } } }
          }.frame(width: 145)
          SizeControl(m: m, session: session)
          Divider().frame(height: 20)
          MarkButtons(m: m, session: session).background(shortcuts(m))
          FormatButton("textformat.superscript", "Hochgestellt", session.sup) { let on = !session.sup; m.formatText { $0.script(1, on) } }
          FormatButton("textformat.subscript", "Tiefgestellt", session.sub) { let on = !session.sub; m.formatText { $0.script(-1, on) } }
          ColorButtons(m: m, session: session)
          LinkButton(m: m, session: session)
          PainterButton(m: m, state: m.textBar)
          FormatButton("eraser", "Formatierung löschen") { m.formatText { $0.clearFormat() } }
        }
      }
      if let m {
        HStack(spacing: 3) {
          Menu("Stile") {
            ForEach(TextRules.styles, id: \.self) { s in Button(s) { m.formatText { $0.style(s) } } }
          }.fixedSize()
          FormatButton("text.alignleft", "Links") { session.paragraph { $0.alignment = .left } }
          FormatButton("text.aligncenter", "Zentriert") { session.paragraph { $0.alignment = .center } }
          FormatButton("text.alignright", "Rechts") { session.paragraph { $0.alignment = .right } }
          FormatButton("text.justify", "Blocksatz") { session.paragraph { $0.alignment = .justified } }
          Divider().frame(height: 20)
          FormatButton("list.bullet", "Aufzählung") { session.list("• ") }
          FormatButton("list.number", "Nummerierung") { session.list("#") }
          FormatButton("checklist", "Aufgaben") { session.list("☐ ") }
          FormatButton("list.dash", "Liste entfernen") { session.list("") }
          FormatButton("decrease.indent", "Einzug verkleinern") { session.indent(-20) }
          FormatButton("increase.indent", "Einzug vergrößern") { session.indent(20) }
          Menu("Zeilenabstand") {
            ForEach([1.0, 1.15, 1.5, 2.0], id: \.self) { v in
              Button(String(format: "%.2g ×", v)) { session.paragraph { $0.lineHeightMultiple = v } }
            }
          }.fixedSize()
          FormatButton("square.split.1x2", "Block am Cursor teilen") { m.splitText() }
        }
      }
    }.padding(.vertical, 6).padding(.horizontal, 12).frame(minWidth: 720)
  }
  // Present as long as a block is written, whatever else is on screen.
  private func shortcuts(_ m: Board) -> some View {
    ZStack {
      Button("Fett") { let on = !session.flags.contains(.boldFontMask); m.formatText { $0.set(.boldFontMask, on) } }.keyboardShortcut("b")
      Button("Kursiv") { let on = !session.flags.contains(.italicFontMask); m.formatText { $0.set(.italicFontMask, on) } }.keyboardShortcut("i")
      Button("Unterstrichen") { let on = !session.under; m.formatText { $0.property(.underlineStyle, on ? 1 : 0) } }.keyboardShortcut("u")
      Button("Größer") { m.formatText { $0.larger(true) } }.keyboardShortcut(".", modifiers: [.command, .shift])
      Button("Kleiner") { m.formatText { $0.larger(false) } }.keyboardShortcut(",", modifiers: [.command, .shift])
    }.opacity(0).accessibilityHidden(true)
  }
}
