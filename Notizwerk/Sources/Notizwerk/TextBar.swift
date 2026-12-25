import SwiftUI

// Formatting controls, shared by the bar at the marked text and the tools above the sheet.

#if os(macOS)
  private let target: CGFloat = 28
#else
  private let target: CGFloat = 40
#endif

struct FormatButton: View {
  let symbol: String, help: String
  var active = false
  let action: () -> Void
  init(_ symbol: String, _ help: String, _ active: Bool = false, _ action: @escaping () -> Void) {
    self.symbol = symbol
    self.help = help
    self.active = active
    self.action = action
  }
  var body: some View {
    Button(action: action) {
      Image(systemName: symbol).frame(width: target, height: target)
        .background(active ? teal.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
    }.buttonStyle(.plain).help(help).accessibilityLabel(help).accessibilityAddTraits(active ? .isSelected : [])
  }
}

// Any size can be typed. A dash stands for different sizes, A− and A+ keep their ratio.
struct SizeControl: View {
  let m: Board
  @ObservedObject var session: WordSession
  @State private var text = ""
  @FocusState private var typing: Bool
  private var shown: String {
    session.mixedSize ? "" : session.size.formatted(.number.precision(.fractionLength(0...1)))
  }
  private func apply() {
    if let v = Double(text.replacingOccurrences(of: ",", with: ".")), v >= 1 {
      m.formatText { $0.resize(v) }
    }
    text = shown
  }
  var body: some View {
    HStack(spacing: 1) {
      TextField("–", text: $text).multilineTextAlignment(.center).textFieldStyle(.roundedBorder)
        .frame(width: 46).focused($typing).onSubmit { apply() }
        .accessibilityLabel("Schriftgröße").accessibilityValue(session.mixedSize ? "gemischt" : shown)
        #if !os(macOS)
          .keyboardType(.decimalPad)
          .onChange(of: typing) { _, now in if !now && text != shown { apply() } }
        #endif
      Menu {
        ForEach(TextRules.sizes, id: \.self) { v in Button("\(Int(v)) pt") { m.formatText { $0.resize(v) } } }
      } label: {
        Image(systemName: "chevron.down").font(.caption2).frame(width: 16, height: target).contentShape(Rectangle())
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Schriftgrößen")
      FormatButton("textformat.size.smaller", "Schrift verkleinern (⇧⌘,)") { m.formatText { $0.larger(false) } }
      FormatButton("textformat.size.larger", "Schrift vergrößern (⇧⌘.)") { m.formatText { $0.larger(true) } }
    }.onChange(of: shown, initial: true) { _, v in text = v }
  }
}

struct MarkButtons: View {
  let m: Board
  @ObservedObject var session: WordSession
  var body: some View {
    let bold = session.flags.contains(.boldFontMask), italic = session.flags.contains(.italicFontMask)
    let under = session.under, strike = session.strike
    FormatButton("bold", "Fett", bold) { m.formatText { $0.set(.boldFontMask, !bold) } }
    FormatButton("italic", "Kursiv", italic) { m.formatText { $0.set(.italicFontMask, !italic) } }
    FormatButton("underline", "Unterstrichen", under) { m.formatText { $0.property(.underlineStyle, under ? 0 : 1) } }
    FormatButton("strikethrough", "Durchgestrichen", strike) {
      m.formatText { $0.property(.strikethroughStyle, strike ? 0 : 1) }
    }
  }
}

struct ColorButtons: View {
  let m: Board
  @ObservedObject var session: WordSession
  var body: some View {
    PaletteButton(
      title: session.mixedColor ? "Schriftfarbe (gemischt)" : "Schriftfarbe",
      hex: Binding(
        get: { session.color },
        set: { hex in m.formatText { $0.property(.foregroundColor, NSColor(hex: hex)) } }), size: 20
    ).overlay { if session.mixedColor { Image(systemName: "minus").foregroundStyle(.white).shadow(radius: 1).allowsHitTesting(false) } }
    Menu {
      ForEach(Palette.pastel) { c in
        Button(c.name.components(separatedBy: " · ")[0]) { m.formatText { $0.property(.backgroundColor, NSColor(hex: c.hex)) } }
      }
      Button("Entfernen") { m.formatText { $0.property(.backgroundColor, nil) } }
    } label: {
      Image(systemName: "highlighter").frame(width: target, height: target).contentShape(Rectangle())
    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Textmarker").accessibilityLabel("Textmarker")
  }
}

struct LinkButton: View {
  let m: Board
  @ObservedObject var session: WordSession
  @State private var open = false
  @State private var address = ""
  @State private var wrong = false
  private func apply(_ value: String) {
    var ok = true
    m.formatText { ok = $0.link(value) && ok }
    wrong = !ok
    if ok { open = false }
  }
  var body: some View {
    FormatButton("link", "Weblink", session.linked != nil) {
      address = session.linked?.absoluteString ?? ""
      wrong = false
      open = true
    }.popover(isPresented: $open) {
      VStack(alignment: .leading, spacing: 8) {
        TextField("Adresse oder E-Mail", text: $address).textFieldStyle(.roundedBorder).frame(width: 260)
          .onSubmit { apply(address) }
          #if !os(macOS)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
          #endif
        if wrong { Text("Nur Web- und E-Mail-Adressen sind möglich.").font(.caption).foregroundStyle(.red) }
        HStack {
          Button("Entfernen") { apply("") }.disabled(session.linked == nil)
          Button("Öffnen") { if let u = session.linked { m.openLink(u) } }.disabled(session.linked == nil)
          Spacer()
          Button("Setzen") { apply(address) }.buttonStyle(.borderedProminent)
        }
      }.padding(14)
    }
  }
}

// Paragraph styles, rarely used formats and block commands.
struct MoreMenu: View {
  let m: Board
  @ObservedObject var session: WordSession
  var body: some View {
    Menu {
      Menu("Absatzstil") {
        ForEach(TextRules.styles, id: \.self) { s in Button(s) { m.formatText { $0.style(s) } } }
      }
      Menu("Schriftart: " + (session.mixedName ? "–" : session.name)) {
        ForEach(typefaces, id: \.self) { name in Button(name) { m.formatText { $0.family(name) } } }
      }
      Button(session.sup ? "✓ Hochgestellt" : "Hochgestellt") { let on = !session.sup; m.formatText { $0.script(1, on) } }
      Button(session.sub ? "✓ Tiefgestellt" : "Tiefgestellt") { let on = !session.sub; m.formatText { $0.script(-1, on) } }
      Button("Formatierung löschen") { m.formatText { $0.clearFormat() } }
      Divider()
      Button("Nummerierung") { m.formatText { $0.list("#") } }
      Button("Aufgabenkästchen") { m.formatText { $0.list("☐ ") } }
      Button("Liste entfernen") { m.formatText { $0.list("") } }
      if m.writing != nil {
        Divider()
        Button("Ohne Formatierung einfügen") { m.writing?.pastePlain() }
        Button("Block hier teilen") { m.splitText() }
      }
    } label: {
      Image(systemName: "ellipsis.circle").frame(width: target, height: target).contentShape(Rectangle())
    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Weitere Formate").accessibilityLabel("Weitere Formate")
  }
}

struct PainterButton: View {
  let m: Board
  @ObservedObject var state: TextBarState
  var body: some View {
    FormatButton("paintbrush", "Format übertragen: danach Zieltext markieren", state.painter != nil) {
      state.painter = state.painter == nil ? m.writing?.painter : nil
      m.writing?.focus()
    }
  }
}

struct TextBar: View {
  let m: Board
  @ObservedObject var session: WordSession
  let narrow: Bool
  private var size: some View { HStack(spacing: 2) { SizeControl(m: m, session: session); MarkButtons(m: m, session: session) } }
  private var rest: some View {
    HStack(spacing: 2) {
      ColorButtons(m: m, session: session)
      FormatButton("list.bullet", "Aufzählung") { m.formatText { $0.list("• ") } }
      LinkButton(m: m, session: session)
      if m.writing != nil { PainterButton(m: m, state: m.textBar) }
      if m.textBlocks.count > 1 && m.writing == nil {
        FormatButton("arrow.triangle.merge", "Textblöcke zusammenführen") { m.mergeText() }
      }
      FormatButton("speaker.wave.2", "Vorlesen") {
        m.readAloud()
        m.writing?.focus()
      }
      MoreMenu(m: m, session: session)
    }
  }
  var body: some View {
    Group {
      if narrow {
        VStack(spacing: 2) { size; rest }
      } else {
        HStack(spacing: 2) { size; Divider().frame(height: 20); rest }
      }
    }.padding(4).background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.18)))
      .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
      .fixedSize()
      // A click beside the buttons must not leave the keyboard with the bar.
      .contentShape(Rectangle()).onTapGesture { m.writing?.focus() }
      .accessibilityElement(children: .contain).accessibilityLabel("Textleiste")
  }
}

// Lies over the sheet and follows the marked text.
struct TextBarLayer: View {
  let m: Board
  @ObservedObject var state: TextBarState
  @State private var size = CGSize.zero
  var body: some View {
    GeometryReader { g in
      if let anchor = state.anchor, let session = state.session {
        let top = m.canvas?.coveredTop ?? 0
        let area = CGRect(x: 0, y: top, width: g.size.width, height: max(0, g.size.height - top - (m.canvas?.coveredBottom ?? 0)))
        // Scrolled out of sight: no bar.
        if anchor.intersects(area) {
          #if os(macOS)
            let below = false
          #else
            // The system menu shows above the marked text.
            let below = true
          #endif
          let p = TextBarState.place(anchor, size, in: area, below: below)
          TextBar(m: m, session: session, narrow: g.size.width < (target > 30 ? 640 : 520))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .opacity(size == .zero ? 0 : 1)
            .offset(x: p.x, y: p.y)
        }
      }
    }
  }
}
