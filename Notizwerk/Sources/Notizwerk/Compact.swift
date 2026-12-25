import SwiftUI

// The "Kompakt" layout: one slim bar on top, the tools along one edge, everything else in menus
// and popovers. Nothing that comes and goes may change the size of the canvas.

let compactBar = Color(nsColor: .dynamic(light: "F3F5F7", dark: "30343F"))

enum CompactPop: Equatable { case pen, erase, text, view, overview, tabs }

extension Desk {
  var compactLayout: some View {
    VStack(spacing: 0) {
      if !m.focusMode { compactTop }
      if toolEdge == "oben" { compactTools(.horizontal) }
      HStack(spacing: 0) {
        if toolEdge == "links" { compactTools(.vertical) }
        if compactSide && sidePinned && !narrow { side.frame(width: previews ? 270 : 222) }
        VStack(spacing: 0) {
          // The course bar is the one bar that may take room from the sheet.
          if !m.privacy && !m.focusMode { CourseBar(m: m, school: school) }
          compactCanvas
        }
        if toolEdge == "rechts" { compactTools(.vertical) }
      }
      if toolEdge == "unten" { compactTools(.horizontal) }
    }
    .onGeometryChange(for: CGFloat.self) {
      $0.safeAreaInsets.top
    } action: {
      topInset = $0
    }
    .background(compactBar.ignoresSafeArea())
    // The sheet reaches the lower edge of the screen and keeps its size under the keyboard.
    .ignoresSafeArea(toolEdge == "unten" ? .keyboard : .all, edges: .bottom)
    .onAppear {
      if !UserDefaults.standard.bool(forKey: "NWKompaktStart") {
        m.showSide = false
        UserDefaults.standard.set(true, forKey: "NWKompaktStart")
      }
    }
    #if !os(macOS)
      .onReceive(
        NotificationCenter.default.publisher(
          for: UIResponder.keyboardWillChangeFrameNotification)
      ) { note in
        guard let canvas = m.canvas, let window = canvas.window,
          let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else { return }
        let keys = canvas.convert(end, from: window.screen.coordinateSpace)
        canvas.coveredBottom = max(0, canvas.bounds.maxY - keys.minY)
        DispatchQueue.main.async { m.exposeEditor() }
      }
    #endif
  }
  var compactSide: Bool {
    !m.privacy && !m.focusMode && !m.studio && m.showSide && !choosingBook
  }

  var compactCanvas: some View {
    Surface(board: m).frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
      .overlay { TextBarLayer(m: m, state: m.textBar) }
      .overlay(alignment: .bottom) { undoNotice.padding(.bottom, narrow ? 52 : 0) }
      .overlay(alignment: toolEdge == "rechts" ? .bottomLeading : .bottomTrailing) { compactHUD }
      .overlay(alignment: .top) { compactPanels }
      .overlay(alignment: .topTrailing) {
        if m.focusMode {
          icon("rectangle.compress.vertical", "Fokus beenden") { m.toggleFocus() }
            .background(.regularMaterial, in: Circle()).padding(8)
        }
      }
      .overlay(alignment: .trailing) {
        if m.studio && !m.focusMode {
          BrushStudio(m: m).compositingGroup().shadow(color: .black.opacity(0.25), radius: 12, x: -4)
        }
      }
      .overlay(alignment: .leading) { compactFloatingSide }
  }

  var floating: Bool {
    !m.privacy && !m.focusMode && !m.studio
      && (choosingBook || (m.showSide && (!sidePinned || narrow)))
  }
  @ViewBuilder var compactFloatingSide: some View {
    if floating {
      VStack(spacing: 0) {
        if choosingBook {
          bookDirectory
        } else {
          side
          if !narrow {
            Button {
              sidePinned = true
            } label: {
              Label("Spalte anheften", systemImage: "pin").frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(teal)
          }
        }
      }.frame(width: 290).background(Color(nsColor: .windowBackgroundColor))
        .compositingGroup().shadow(color: .black.opacity(0.25), radius: 12, x: 4)
    }
  }

  // MARK: Top bar

  var compactTop: some View {
    HStack(spacing: 4) {
      if !m.privacy {
        icon("sidebar.left", "Seiten ein- oder ausklappen") {
          m.studio = false
          togglePages()
        }.keyboardShortcut("s", modifiers: [.control, .command])
        icon("books.vertical", "Alle Hefte") {
          m.studio = false
          showBooks()
        }.keyboardShortcut("o", modifiers: [.command, .shift])
        compactTitle
        icon("magnifyingglass", "Suche") {
          m.finishInline()
          jump = true
        }.keyboardShortcut("k", modifiers: [.command, .shift])
      } else {
        Spacer()
        Button("Ansicht beenden") { togglePrivacy() }.frame(minHeight: 44)
      }
      courseButtons
      icon("square.grid.2x2", "Übersicht") {
        m.finishInline()
        pop = .overview
      }.popover(isPresented: popped(.overview)) { compactOverview }
      icon("rectangle.inset.filled", "Ansicht") { pop = .view }
        .popover(isPresented: popped(.view)) { fitted { compactView } }
      compactMore
    }.padding(.horizontal, 6).frame(height: 44)
      // A tall status bar has room below its text. Without this an 11 inch iPad stays under 88 %.
      .padding(.top, -min(8, max(0, topInset - 24)))
      .background(compactBar.ignoresSafeArea(edges: .top))
  }

  var compactTitle: some View {
    HStack(spacing: 0) {
      Button {
        rename()
      } label: {
        (Text(narrow ? "" : m.outline.path(m.page.node) + "  ›  ").foregroundColor(.secondary)
          + Text(m.page.name).bold())
          .lineLimit(1).truncationMode(.head).frame(maxWidth: .infinity, minHeight: 44)
          .contentShape(Rectangle())
      }.buttonStyle(.plain).help(m.page.name + " · umbenennen")
        .accessibilityLabel("Seitenname " + m.page.name)
      icon("chevron.down", "Angeheftete Seiten") { pop = .tabs }
        .popover(isPresented: popped(.tabs)) { compactTabs }
    }.frame(height: 36).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
      .padding(.horizontal, 4).frame(maxWidth: .infinity)
  }

  var compactTabs: some View {
    VStack(alignment: .leading, spacing: 4) {
      ForEach(m.tabs, id: \.self) { id in
        if let i = m.lib.pages.firstIndex(where: { $0.id == id }) {
          HStack {
            Button {
              pop = nil
              m.go(i)
            } label: {
              Text(m.lib.pages[i].name).lineLimit(1).bold(i == m.current)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
            icon("xmark", "Tab schließen") { m.tabs.removeAll { $0 == id } }
          }
        }
      }
      row(
        m.tabs.contains(m.page.id) ? "Seite lösen" : "Seite als Tab anheften",
        m.tabs.contains(m.page.id) ? "pin.slash" : "pin"
      ) { m.pin() }
    }.padding(12).frame(width: 300).presentationCompactAdaptation(.popover)
  }

  // Thumbnails draw everything, so private objects are taken out first in the class view.
  func classCopy(_ page: Sheet) -> Sheet {
    var page = page
    if m.privacy { page.items.removeAll { $0.hidden } }
    return page
  }

  var compactOverview: some View {
    let ids = m.treePages(m.page.book)
    return VStack(spacing: 8) {
      HStack {
        Text(m.privacy ? "Übersicht" : m.bookTitle(m.page.book)).font(.headline).lineLimit(1)
        Spacer()
        Button {
          pop = nil
          m.newPage()
        } label: {
          Label("Neue Seite", systemImage: "plus").frame(minHeight: 44)
        }
      }
      ScrollViewReader { proxy in
        ScrollView {
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
            ForEach(Array(ids.enumerated()), id: \.element) { number, i in
              let page = m.lib.pages[i]
              Button {
                pop = nil
                m.go(i)
              } label: {
                VStack(spacing: 3) {
                  SheetPreview(page: classCopy(page), folder: m.assets).overlay(
                    RoundedRectangle(cornerRadius: 5).stroke(
                      i == m.current ? teal : .clear, lineWidth: 3))
                  Text(m.privacy ? "\(number + 1)" : "\(number + 1) · " + page.name).font(.caption)
                    .lineLimit(1)
                }.contentShape(Rectangle())
              }.buttonStyle(.plain).id(i)
                .accessibilityLabel("Seite \(number + 1)")
            }
          }.padding(4)
        }.onAppear { proxy.scrollTo(m.current) }
      }
    }.padding(14).frame(width: 440, height: 500).presentationCompactAdaptation(.popover)
  }

  var compactMore: some View {
    Menu {
      if !m.privacy {
        Button {
          m.finishInline()
          courses = true
        } label: {
          Label("Kurse", systemImage: "person.2")
        }
        Button {
          m.finishInline()
          syncing = true
        } label: {
          Label("Abgleich …", systemImage: "arrow.triangle.2.circlepath")
        }
      }
      Menu {
        exportItems
      } label: {
        Label("Exportieren", systemImage: "square.and.arrow.up")
      }
      Button {
        m.backup()
      } label: {
        Label("Alle Notizbücher sichern …", systemImage: "externaldrive")
      }
      Button {
        m.importBackup()
      } label: {
        Label("Sicherung laden …", systemImage: "arrow.down.doc")
      }
      Divider()
      Menu {
        Button("Seite als Vorlage speichern") { m.template() }
        ForEach(m.lib.templates ?? []) { s in Button(s.name) { m.restore(s) } }
      } label: {
        Label("Vorlagen", systemImage: "doc.on.doc")
      }
      if !m.privacy {
        Menu {
          Button("Version sichern") { m.snapshot() }
          ForEach((m.lib.versions ?? []).reversed()) { s in Button(s.name) { m.restore(s) } }
        } label: {
          Label("Versionen", systemImage: "clock.arrow.circlepath")
        }
        Button {
          archive = true
        } label: {
          Label("Archiv …", systemImage: "archivebox")
        }
      }
      Button {
        m.study = true
      } label: {
        Label("Lernkarten", systemImage: "rectangle.stack")
      }
      Divider()
      Button {
        m.prompt("Schlagwörter", m.page.tags ?? "") { str in m.edit { $0.tags = str } }
      } label: {
        Label("Tags", systemImage: "tag")
      }
      Button {
        m.edit { $0.star = !($0.star ?? false) }
      } label: {
        Label(
          m.page.star == true ? "Favorit entfernen" : "Favorit",
          systemImage: m.page.star == true ? "star.fill" : "star")
      }
      Button {
        m.readAloud()
      } label: {
        Label("Vorlesen", systemImage: "speaker.wave.2")
      }
      if !m.privacy {
        Button {
          m.recognize()
        } label: {
          Label(m.scanning ? "Erkenne …" : "Text erkennen", systemImage: "text.viewfinder")
        }.disabled(m.scanning)
      }
      Button {
        m.record()
      } label: {
        Label(
          m.recording ? "Aufnahme stoppen" : "Aufnahme",
          systemImage: m.recording ? "stop.circle.fill" : "mic")
      }
      Button {
        help = true
      } label: {
        Label("Kurzhilfe", systemImage: "questionmark.circle")
      }
      Divider()
      Button(role: .destructive) {
        m.removePage()
      } label: {
        Label("Seite löschen", systemImage: "trash")
      }.disabled(
        m.lib.pages.count < 2 || m.page.course.map { !$0.tag.writable || $0.tag.fixed } ?? false)
    } label: {
      Image(systemName: "ellipsis.circle").font(.system(size: 17, weight: .medium))
        .frame(width: 44, height: 44).contentShape(Rectangle())
    }.menuOrder(.fixed).menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
      .help("Mehr").accessibilityLabel("Mehr")
      .popover(isPresented: $help) { fitted { Text(helpText).padding(20).frame(width: 380) } }
  }

  // MARK: Tools

  func compactTools(_ axis: Axis) -> some View {
    let layout =
      axis == .vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 2))
    return ScrollView(axis == .vertical ? .vertical : .horizontal, showsIndicators: false) {
      layout {
        ForEach([Tool.select, .lasso, .hand], id: \.self) { compactTool($0) }
        compactTool(.pen, .pen, also: [.felt])
        compactTool(.marker, .pen)
        compactTool(.erase, .erase)
        compactTool(.text, .text)
        shapeMenu
        insertMenu
        compactTool(.laser)
        icon("arrow.uturn.backward", "Rückgängig") { m.performUndo(false) }.disabled(
          m.past.isEmpty && !m.editingInline)
        icon("arrow.uturn.forward", "Wiederholen") { m.performUndo(true) }.disabled(
          m.future.isEmpty && !m.editingInline)
        PaletteButton(title: "Stiftfarbe", hex: $m.ink.color).frame(width: 44, height: 44)
          .help("Stiftfarbe")
      }.padding(2)
    }.scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
      .frame(width: axis == .vertical ? 48 : nil, height: axis == .horizontal ? 48 : nil)
      .background(compactBar)
  }
  // Tapping the active tool opens its settings.
  @ViewBuilder func compactTool(_ t: Tool, _ settings: CompactPop? = nil, also: [Tool] = [])
    -> some View
  {
    let active = m.tool == t || also.contains(m.tool)
    let button = Button {
      if active, let settings {
        compactAnchor = t
        pop = settings
      } else {
        m.chooseTool(t)
      }
    } label: {
      toolFace(t.icon, active)
    }.buttonStyle(.plain).help(t.rawValue).accessibilityLabel(t.rawValue)
      .accessibilityAddTraits(active ? .isSelected : [])
    if let settings {
      button.popover(
        isPresented: Binding(
          get: { pop == settings && compactAnchor == t }, set: { if !$0 { pop = nil } }),
        arrowEdge: popEdge
      ) {
        fitted {
          switch settings {
          case .erase: eraserSettings
          case .text: textSettings
          default: compactPen
          }
        }
      }
    } else {
      button
    }
  }
  var popEdge: Edge {
    switch toolEdge {
    case "rechts": return .trailing
    case "oben": return .top
    case "unten": return .bottom
    default: return .leading
    }
  }
  func toolFace(_ symbol: String, _ active: Bool) -> some View {
    Image(systemName: symbol).font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44)
      .foregroundStyle(active ? Color.white : Color.primary)
      .background(
        active ? Color(nsColor: NSColor(hex: "007984")) : .clear,
        in: RoundedRectangle(cornerRadius: 8)
      ).contentShape(Rectangle())
  }
  func toolMenu<Content: View>(
    _ title: String, _ symbol: String, _ active: Bool, @ViewBuilder _ content: () -> Content
  ) -> some View {
    Menu {
      content()
    } label: {
      toolFace(symbol, active)
    }.menuOrder(.fixed).menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
      .frame(width: 44, height: 44).help(title).accessibilityLabel(title)
  }
  var shapeMenu: some View {
    let shapes = [Tool.line, .arrow, .rect, .oval, .triangle, .square, .pentagon, .hexagon]
    return toolMenu(
      "Formen", shapes.contains(m.tool) ? m.tool.icon : "square.on.circle", shapes.contains(m.tool)
    ) {
      Toggle("Freihand erkennen", isOn: $m.autoShapes)
      Divider()
      ForEach(shapes, id: \.self) { t in
        Button {
          m.chooseTool(t)
        } label: {
          Label(t.rawValue, systemImage: t.icon)
        }
      }
      ForEach(["Raute", "Parallelogramm"], id: \.self) { s in Button(s) { m.polygon(s) } }
      Button("Koordinatensystem") { m.axes() }
    }
  }
  var insertMenu: some View {
    toolMenu("Einfügen", "plus.circle", [.space, .frame].contains(m.tool)) {
      menuRow("Seite", "doc.badge.plus") { m.newPage() }
      menuRow("Bild …", "photo") { m.choose(.image) }
      menuRow("PDF als Objekt oder Seiten …", "doc.richtext") { m.choose(.pdf) }
      menuRow("Datei …", "paperclip") { m.attach() }
      menuRow("Audio …", "waveform") { m.choose(.audio) }
      menuRow(m.recording ? "Aufnahme stoppen" : "Aufnahme", "mic") { m.record() }
      menuRow("Link / YouTube …", "link") { m.link() }
      menuRow("Zwischenablage", "doc.on.clipboard") { m.paste() }
      Divider()
      menuRow("Tabelle", "tablecells") { m.table() }
      menuRow("Formel", "function") { m.formula() }
      chemistry
      menuRow("Datum", "calendar") {
        m.textItem(Date.now.formatted(date: .long, time: .omitted))
      }
      menuRow("Zeit", "clock") { m.textItem(Date.now.formatted()) }
      Menu {
        ForEach(["⭐️", "💡", "✅", "❓", "⚠️", "🧪", "🔬", "🧬", "📝"], id: \.self) { s in
          Button(s) { m.textItem(s, 48) }
        }
        Divider()
        stickerItems
      } label: {
        Label("Sticker", systemImage: "face.smiling")
      }
      menuRow("Schnellnotiz", "bolt") {
        m.add(m.headed(Sheet(book: "Schnellnotizen", name: Date.now.formatted())))
        m.tool = .text
      }
      Divider()
      menuRow("Platz einfügen", Tool.space.icon) { m.chooseTool(.space) }
      menuRow("Druckrahmen", "printer") { m.chooseTool(.frame) }
    }
  }
  func menuRow(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) { Label(title, systemImage: symbol) }
  }

  // MARK: Popover contents

  // Takes its natural height and scrolls only if the screen is too small for that.
  func fitted<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    let inner = content()
    return ViewThatFits(in: .vertical) {
      inner
      ScrollView { inner }
    }.presentationCompactAdaptation(.popover)
  }
  func row(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Label(title, systemImage: symbol).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
  var compactPen: some View {
    VStack(alignment: .leading, spacing: 0) {
      presetStrip.padding([.horizontal, .top], 20)
      penSettings.frame(width: 340)
      VStack(alignment: .leading, spacing: 0) {
        Divider()
        Menu {
          Button("Aktuellen Stift speichern …") {
            pop = nil
            m.prompt("Stiftname") { s in
              m.checkpoint()
              m.lib.presets[s] = m.savedPen
              m.changed()
            }
          }
          ForEach(m.lib.presets.keys.sorted(), id: \.self) { s in
            Button(s) { if let ink = m.lib.presets[s] { m.usePen(ink) } }
          }
        } label: {
          Label("Gespeicherte Stifte", systemImage: "star").frame(minHeight: 44)
        }.tint(.primary)
        row("Filzstift", Tool.felt.icon) {
          pop = nil
          m.chooseTool(.felt)
        }
        row("Pinselstudio", "paintbrush.pointed.fill") {
          pop = nil
          m.toggleStudio()
        }
      }.padding([.horizontal, .bottom], 20)
    }.frame(width: 340)
  }
  var eraserSettings: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(["Alles", "Teilstück", "Handschrift", "Textmarker", "Formen"], id: \.self) { s in
        row(s, m.eraseMode == s ? "checkmark.circle.fill" : "circle") { m.eraseMode = s }
      }
      if !m.privacy {
        Divider()
        Menu {
          ForEach(Board.types.keys.sorted(), id: \.self) { s in
            Menu(s) {
              Button("Auf dieser Seite") { m.clearType(s, book: false) }
              Button("Im ganzen Heft") { m.clearType(s, book: true) }
            }
          }
        } label: {
          Label("Nach Typ entfernen", systemImage: "trash").frame(minHeight: 44)
        }.tint(.primary)
      }
    }.padding(16).frame(width: 250)
  }
  var textSettings: some View {
    VStack(alignment: .leading, spacing: 10) {
      Menu {
        ForEach(
          ["System", "Helvetica Neue", "Georgia", "Avenir Next", "Menlo", "Chalkboard SE"],
          id: \.self
        ) { f in Button(f) { m.face = f } }
      } label: {
        Label("Schrift · " + m.face, systemImage: "textformat").frame(minHeight: 44)
      }.tint(.primary)
      Stepper("\(Int(m.fontSize)) pt", value: $m.fontSize, in: 8...100)
      HStack {
        Toggle(isOn: $m.bold) { Image(systemName: "bold").frame(width: 30, height: 30) }
          .accessibilityLabel("Fett")
        Toggle(isOn: $m.italic) { Image(systemName: "italic").frame(width: 30, height: 30) }
          .accessibilityLabel("Kursiv")
        Toggle(isOn: $m.underline) { Image(systemName: "underline").frame(width: 30, height: 30) }
          .accessibilityLabel("Unterstrichen")
      }.toggleStyle(.button)
      Divider()
      ForEach(
        [("Aufzählung", "list.bullet", "• "), ("Nummerierung", "list.number", "1. "),
          ("Aufgaben", "checklist", "☐ ")], id: \.0
      ) { title, symbol, prefix in
        row(title, symbol) {
          pop = nil
          m.write(at: m.middle, prefix: prefix)
        }
      }
    }.padding(16).frame(width: 260)
  }
  func wide(_ title: String) -> some View {
    Text(title).lineLimit(1).fixedSize().frame(maxWidth: .infinity, minHeight: 30)
  }
  var compactView: some View {
    VStack(alignment: .leading, spacing: 8) {
      // These leave the popover. It has to be gone before something else can appear.
      row(m.privacy ? "Ansicht beenden" : "Klassenansicht", "eye") { leave { togglePrivacy() } }
      row(m.focusMode ? "Fokus beenden" : "Fokus", "rectangle.expand.vertical") {
        leave { m.toggleFocus() }
      }
      #if os(macOS)
        row(fullScreen ? "Vollbild beenden" : "Vollbild", "arrow.up.left.and.arrow.down.right") {
          leave { toggleWindow() }
        }
        row("Präsentieren", "display") { leave { m.present() } }
      #endif
      row("Unterrichtstimer", "timer") { leave { timerAsked = true } }
      row("Vorlesen", "speaker.wave.2") { leave { m.readAloud() } }
      row("Bereich vorlesen", "rectangle.dashed") { leave { m.pickReadingArea() } }
      row("Ganze Seite vorlesen", "doc.plaintext") { leave { m.readPage() } }
      Divider()
      Text("Werkzeugleiste").font(.caption).foregroundStyle(.secondary)
      HStack {
        ForEach(
          [("links", "rectangle.leadinghalf.inset.filled"), ("oben", "rectangle.tophalf.inset.filled"),
            ("rechts", "rectangle.trailinghalf.inset.filled"),
            ("unten", "rectangle.bottomhalf.inset.filled")], id: \.0
        ) { edge, symbol in
          Button {
            toolEdge = edge
          } label: {
            toolFace(symbol, toolEdge == edge).frame(maxWidth: .infinity)
          }.buttonStyle(.plain).accessibilityLabel("Werkzeuge " + edge)
        }
      }
      Picker(
        "Papier",
        selection: Binding(
          get: { m.page.paper },
          set: { p in
            m.edit { $0.paper = p }
            m.fit()
          })
      ) { ForEach(Paper.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
        .labelsHidden()
      Picker(
        "Raster",
        selection: Binding(get: { m.page.grid }, set: { g in m.edit { $0.grid = g } })
      ) { ForEach(Grid.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
        .labelsHidden()
      HStack {
        Text("Blattfarbe")
        Spacer()
        PaletteButton(
          title: "Blattfarbe",
          hex: Binding(get: { m.page.tint ?? "FFFFFF" }, set: { c in m.edit { $0.tint = c } })
        ).frame(width: 44, height: 44)
      }
      HStack {
        Button { m.fit() } label: { wide("Alles zeigen") }
        Button { m.fitWidth() } label: { wide("Breite") }
        Menu {
          ForEach([25, 50, 75, 100, 125, 150, 200, 400], id: \.self) { pct in
            Button("\(pct) %") { m.zoom(Double(pct) / 100 / m.scale) }
          }
        } label: {
          wide("Zoom")
        }
      }.buttonStyle(.bordered)
      Divider()
      if !m.privacy {
        Toggle("Einrasten", isOn: $m.snap)
        Toggle("Überschrift mit Datum auf neuen Seiten", isOn: $m.headings)
          .fixedSize(horizontal: false, vertical: true)
        Toggle("Seitenspalte anheften", isOn: $sidePinned)
      }
      #if !os(macOS)
        Toggle("Mit dem Finger zeichnen", isOn: $fingerDraws)
      #endif
      if !m.privacy { layersMenu.frame(minHeight: 44).disabled(m.editingInline) }
      HStack {
        Text("Design")
        Spacer()
        Picker("Design", selection: $design) {
          ForEach(visualStyles, id: \.self) { Text($0) }
        }.labelsHidden().fixedSize()
      }
      Picker("Darstellung", selection: $appearance) {
        Text("Hell").tag("Aqua")
        Text("Dunkel").tag("Dunkel")
        Text("System").tag("System")
      }.pickerStyle(.segmented).labelsHidden()
    }.padding(16).frame(width: 340)
  }
  func leave(_ action: @escaping () -> Void) {
    pop = nil
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: action)
  }
  func popped(_ value: CompactPop) -> Binding<Bool> {
    Binding(get: { pop == value }, set: { if !$0 && pop == value { pop = nil } })
  }

  // MARK: Floating

  var compactHUD: some View {
    let ids = m.treePages(m.page.book)
    let number = (ids.firstIndex(of: m.current) ?? 0) + 1
    return VStack(alignment: toolEdge == "rechts" ? .leading : .trailing, spacing: 6) {
      if let player = m.player {
        HStack {
          icon(player.isPlaying ? "pause.fill" : "play.fill", "Wiedergabe") {
            if player.isPlaying {
              player.pause()
              m.playing = nil
            } else {
              player.play()
              m.playing =
                m.page.items.first {
                  $0.kind == .audio && $0.asset == player.url?.lastPathComponent
                }?.id
            }
          }
          AudioControls(m: m, player: player)
          Toggle("Verlauf", isOn: $m.replay).toggleStyle(.button)
          icon("stop.fill", "Audio beenden") { m.stop() }
        }.chip()
      }
      HStack(spacing: 2) {
        if m.recording {
          Button("● Aufnahme stoppen") { m.finishRecording() }.foregroundStyle(.red).frame(
            minHeight: 44
          ).padding(.horizontal, 8)
        }
        if m.copying { ProgressView().controlSize(.small).help("Bibliothek wird kopiert") }
        if m.projector != nil {
          Button(m.blackout ? "Einblenden" : "Abdunkeln") {
            m.blackout.toggle()
            m.projector?.contentView?.needsDisplay = true
          }.frame(minHeight: 44)
        }
        if let job = m.page.assignment {
          Text(job.body).lineLimit(1).help(job.body).frame(maxWidth: 170)
        }
        if m.status.contains("fehler") || m.status.contains("gesperrt") {
          Label(m.status, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            .lineLimit(1).padding(.horizontal, 8)
        }
        LessonClock(ask: $timerAsked)
        ZoomTap(m: m, level: m.zoomLevel)
        icon("chevron.left", "Vorige Seite") { m.neighbor(-1) }.disabled(number <= 1)
        Text("\(number) / \(ids.count)").monospacedDigit().fixedSize()
        icon("chevron.right", "Nächste Seite") { m.neighbor(1) }.disabled(number >= ids.count)
      }.chip()
    // The corner of an iPad window carries the system's resize handle.
    }.font(.callout).padding(.vertical, 14).padding(.horizontal, 22)
  }

  // Bars that appear only when needed. They float, so the sheet does not move.
  var compactPanels: some View {
    VStack(spacing: 6) {
      ReadingBar(reading: m.reading)
      if let draft = m.equation { FormulaBar(draft, board: m).id(draft.id).panel() }
      if let editor = m.editor { EditBox(editor) { m.editor = nil }.id(editor.id).panel() }
      if let pending = m.incoming.first {
        HStack {
          Image(systemName: "doc.richtext")
          Text(pending.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
          Spacer()
          Button("Als Objekt") { m.resolvePDF(true) }.buttonStyle(.borderedProminent)
          Button("Als neue Seiten") { m.resolvePDF(false) }
          Button("Abbrechen") { m.incoming.removeFirst() }
        }.padding(.horizontal, 16).padding(.vertical, 8).panel()
      }
      if let word = m.writing {
        ScrollView(.horizontal, showsIndicators: false) { WordTools(session: word).fixedSize() }
          .frame(height: editorHeight).panel()
      } else if let grid = m.spreadsheet {
        ScrollView(.horizontal, showsIndicators: false) { GridTools(s: grid).fixedSize() }
          .frame(height: editorHeight + 5).panel()
      } else {
        if let item = m.annotated {
          HStack {
            mediaBar(item)
          }.padding(.horizontal, 12).frame(height: 46).panel()
        }
        if !m.selection.isEmpty && m.tool == .select { selectionBar.panel() }
      }
    }.padding(8).padding(.leading, floating ? 290 : 0).padding(.trailing, m.focusMode ? 52 : 0)
      .onGeometryChange(for: CGFloat.self) {
        $0.size.height
      } action: { height in
        // Edited text must not end up behind these bars.
        m.canvas?.coveredTop = height > 16 ? height : 0
        DispatchQueue.main.async { m.exposeEditor() }
      }
  }
}

extension View {
  fileprivate func panel() -> some View {
    background(compactBar, in: RoundedRectangle(cornerRadius: 12))
      .clipShape(RoundedRectangle(cornerRadius: 12)).shadow(color: .black.opacity(0.25), radius: 8)
  }
  fileprivate func chip() -> some View {
    padding(.horizontal, 4).background(
      .regularMaterial.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
  }
}

// Tap shows 100 %, a long press shows everything.
struct ZoomTap: View {
  let m: Board
  @ObservedObject var level: ZoomLevel
  var body: some View {
    Text("\(level.percent) %").monospacedDigit().frame(minWidth: 56, minHeight: 44)
      .contentShape(Rectangle())
      .onTapGesture { m.zoom(1 / m.scale) }
      .onLongPressGesture { m.fit() }
      .help("Tippen: 100 % · Halten: Alles zeigen")
      .accessibilityAddTraits(.isButton).accessibilityAction { m.zoom(1 / m.scale) }
      .accessibilityAction(named: "Alles zeigen") { m.fit() }
  }
}
