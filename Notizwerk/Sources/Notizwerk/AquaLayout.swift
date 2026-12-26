import SwiftUI

// "Aqua Modern" and "Aqua Klassik": one bar with the tabs, one row of tools, then only the sheet.
// Whatever comes and goes floats above it, as in "Kompakt", so the sheet keeps its size.
extension Desk {
  var aqua: Bool { design.hasPrefix("Aqua") }
  var aquaLayout: some View {
    VStack(spacing: 0) {
      if m.focusMode {
        focusTools
      } else {
        aquaTop.environment(\.narrow, slim)
        tabStrip.background(AquaChrome())
        if !rowHidden {
          Divider()
          aquaRow
        }
      }
      Divider()
      HStack(spacing: 0) {
        if aquaSide && !narrow {
          bookRail
          if choosingBook {
            bookDirectory.frame(width: 256)
          } else {
            side.frame(width: previews ? 270 : 222)
          }
          Divider()
        }
        VStack(spacing: 0) {
          if !m.privacy && !m.focusMode { CourseBar(m: m, school: school) }
          compactCanvas
        }
      }
    }
  }
  // The books belong to the column of pages. Both leave together.
  var aquaSide: Bool {
    !m.privacy && !m.focusMode && !fullScreen && !m.studio && (m.showSide || choosingBook)
  }

  var aquaTop: some View {
    HStack(spacing: slim ? 0 : 4) {
      if !m.privacy {
        if !fullScreen {
          icon("sidebar.left", "Seiten ein- oder ausklappen") {
            m.studio = false
            togglePages()
          }.keyboardShortcut("s", modifiers: [.control, .command])
          Button {
            m.studio = false
            choosingBook = false
            showBooks()
          } label: {
            AquaGlyph(name: "notebook", size: 26).frame(width: 40, height: 44)
              .contentShape(Rectangle())
          }.buttonStyle(.plain).help("Alle Hefte").accessibilityLabel("Alle Hefte")
        }
        Button {
          rename()
        } label: {
          VStack(alignment: .leading, spacing: 0) {
            let path = m.outline.path(m.page.node)
            if !path.isEmpty { Text(path).font(.caption2).foregroundStyle(.secondary) }
            Text(m.page.name).font(.callout.bold())
          }.lineLimit(1).truncationMode(.tail)
            .frame(minWidth: 60, maxWidth: 230, alignment: .leading)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.trailing, 6).help(m.page.name + " · umbenennen")
      }
      ribbonTabs
      Spacer(minLength: 4)
      if m.recording {
        Button { m.finishRecording() } label: {
          Label("Aufnahme stoppen", systemImage: "stop.circle.fill").labelStyle(.iconOnly)
            .frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(.red).help("Aufnahme stoppen")
      }
      courseButtons
      icon("arrow.uturn.backward", "Rückgängig") { m.performUndo(false) }
        .disabled(m.past.isEmpty && !m.editingInline)
      icon("arrow.uturn.forward", "Wiederholen") { m.performUndo(true) }
        .disabled(m.future.isEmpty && !m.editingInline)
      if m.privacy {
        Button("Ansicht beenden") { togglePrivacy() }.fixedSize()
      } else {
        icon("magnifyingglass", "Seiten und Befehle finden · ⇧⌘K") {
          m.finishInline()
          jump = true
        }.keyboardShortcut("k", modifiers: [.command, .shift])
        icon("person.2.crop.square.stack", "Klassenansicht") { togglePrivacy() }
      }
      compactMore
    }.padding(.horizontal, 8).frame(height: 44).background(AquaChrome())
  }

  // One row for the chosen tab. A second click on the tab hides it.
  var aquaRow: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: m.ribbon == "Zeichnen" ? 2 : 13) {
        switch m.ribbon {
        case "Start": startTools
        case "Einfügen": insertTools
        case "Ansicht":
          viewTools
          designMenu
          if !m.privacy {
            tile(m.tabs.contains(m.page.id) ? "pin.fill" : "pin", "Anheften") { m.pin() }
            layersMenu.disabled(m.editingInline)
          }
        default: aquaTools
        }
      }.fixedSize().padding(.horizontal, 12).frame(height: 46)
    }.frame(height: 46).background(Color(nsColor: .controlBackgroundColor))
  }
  @ViewBuilder var aquaTools: some View {
    ForEach([Tool.select, .lasso, .hand], id: \.self) { compactTool($0) }
    compactTool(.pen, .pen, also: [.felt])
    compactTool(.marker, .pen)
    compactTool(.erase, .erase)
    compactTool(.text, .text)
    shapeMenu
    insertMenu
    compactTool(.laser)
    Divider().frame(height: 22).padding(.horizontal, 6)
    PaletteButton(title: "Stiftfarbe", hex: $m.ink.color).frame(width: 44, height: 44)
      .help("Stiftfarbe")
    WidthSlider(width: $m.ink.width).frame(width: 100)
    Text(String(format: "%.1f pt", m.ink.width)).font(.callout).monospacedDigit()
      .frame(width: 54, alignment: .trailing)
    Divider().frame(height: 22).padding(.horizontal, 6)
    presetStrip
    icon("paintbrush.pointed.fill", "Pinselstudio · ⇧B") { m.toggleStudio() }
  }
}
