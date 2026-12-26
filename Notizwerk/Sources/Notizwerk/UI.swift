import AVFoundation
import PDFKit
import SwiftUI

let teal = Color(nsColor: .dynamic(light: "0069BC", dark: "78D6FF"))
#if os(macOS)
@main struct Notizwerk: App {
  @AppStorage("AquaTheme") var appearance = "Aqua"
  @AppStorage("NWDesign") var design = "Aqua Modern"
  var scheme: ColorScheme? {
    if design == "Revu" { return .dark }
    return appearance == "System" ? nil : (appearance == "Dunkel" ? .dark : .light)
  }
  #if TEST_APP
    @StateObject var m = Board(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(
        "Notizwerk-Tests-" + UUID().uuidString))
  #else
    @StateObject var m = Board()
  #endif
  var body: some Scene {
    Window("Notizwerk", id: "board") {
      Desk(m: m).frame(minWidth: 960, minHeight: 620).tint(teal).preferredColorScheme(scheme)
        .onReceive(
          NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
        ) { _ in
          m.finishInline()
          m.finishRecording()
          m.save()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in
          m.save(whole: false)
        }
    }.defaultSize(width: 1270, height: 830).commands {
      CommandGroup(replacing: .newItem) {
        Group {
          Button("Neue Seite") { m.newPage() }.keyboardShortcut("n")
          Button("Sichern") { m.save() }.keyboardShortcut("s")
          Button("Probestunde laden") { m.example() }
          Button("PDF importieren …") { m.choose(.pdf) }.keyboardShortcut("o")
          Button("PDF exportieren …") { m.export([m.page]) }.keyboardShortcut("e")
          Button("Alle Notizbücher sichern …") { m.backup() }
          Button("Sicherung laden …") { m.importBackup() }
        }
      }
      CommandGroup(replacing: .undoRedo) {
        Button("Rückgängig") { m.performUndo(false) }.keyboardShortcut("z").disabled(
          (m.past.isEmpty && m.writing == nil && m.spreadsheet == nil) || m.editor != nil)
        Button("Wiederholen") { m.performUndo(true) }.keyboardShortcut(
          "z", modifiers: [.shift, .command]
        )
        .disabled((m.future.isEmpty && m.writing == nil && m.spreadsheet == nil) || m.editor != nil)
      }
      CommandMenu("Tafel") {
        Button("Vorlesen") { m.readAloud() }.keyboardShortcut("l", modifiers: [.command, .option])
        Button("Bereich vorlesen") { m.pickReadingArea() }
        Button("Ganze Seite vorlesen") { m.readPage() }
        Divider()
        Group {
          Button("Präsentationsfenster") { m.present() }.keyboardShortcut(
            "p", modifiers: [.command, .shift])
          Button("Vorige Seite") { m.neighbor(-1) }.keyboardShortcut(
            .leftArrow, modifiers: [.command, .option])
          Button("Nächste Seite") { m.neighbor(1) }.keyboardShortcut(
            .rightArrow, modifiers: [.command, .option])
          Button("Fokusmodus") { m.toggleFocus() }.keyboardShortcut(
            "f", modifiers: [.command, .shift])
          Button("Gruppieren") { m.groupSelection(true) }.keyboardShortcut("g").disabled(
            m.selected.count < 2)
          Button("Gruppe lösen") { m.groupSelection(false) }.keyboardShortcut(
            "g", modifiers: [.command, .shift]
          ).disabled(!m.grouped)
          Button("Auswahl einpassen") { m.focusSelection() }.keyboardShortcut("2").disabled(
            m.selected.isEmpty)
          Button("Alles zeigen") { m.fit() }.keyboardShortcut("0")
          Button("Duplizieren") { m.duplicate() }.keyboardShortcut("d").disabled(
            m.selection.isEmpty)
          Button("Bild einfügen …") { m.choose(.image) }.keyboardShortcut(
            "i", modifiers: [.command, .shift])
          Button("Pinselstudio") { m.toggleStudio() }.keyboardShortcut(
            "b", modifiers: [.command, .shift])
          Button("Formel einfügen …") { m.formula() }.keyboardShortcut(
            "m", modifiers: [.control, .command]
          ).disabled(m.equation != nil)
          Button("Audio einfügen …") { m.choose(.audio) }
          Button("Link einfügen …") { m.link() }.keyboardShortcut("k")
          Button("Aus Zwischenablage einfügen") { m.paste() }
        }.disabled(m.writing != nil || m.spreadsheet != nil)
      }
    }
    Settings {
      StorageSettings(m: m).preferredColorScheme(scheme)
    }
  }
}
#endif
struct EditBox: View {
  let editor: Editor
  @State var text: String
  let done: () -> Void
  @FocusState var focus: Bool
  init(_ e: Editor, done: @escaping () -> Void) {
    editor = e
    self.done = done
    _text = State(initialValue: e.text)
  }
  func submit() {
    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { return }
    done()
    editor.apply(value)
  }
  var body: some View {
    HStack {
      Text(editor.title).bold().lineLimit(1)
      TextField(editor.title, text: $text, axis: .vertical).lineLimit(1...4).textFieldStyle(
        .roundedBorder
      ).focused($focus).onAppear { focus = true }.onSubmit { submit() }
      Button("Abbrechen") { done() }.keyboardShortcut(.cancelAction)
      Button("Speichern") { submit() }.buttonStyle(.borderedProminent)
    }.padding(.horizontal, 16).padding(.vertical, 8)
  }
}
struct ZoomButton: View {
  let m: Board
  @ObservedObject var level: ZoomLevel
  var body: some View {
    Button("\(level.percent) %") { m.zoom(1 / m.scale) }.buttonStyle(.plain).monospacedDigit()
  }
}
struct Desk: View {
  @ObservedObject var m: Board
  @StateObject var school = School()
  @StateObject var sync = BookSyncer()
  @State var syncing = false
  @Environment(\.scenePhase) var phase
  @State var courses = false
  @State var account = false  // Together with courses: the account instead of the courses.
  @State var sharing: ShareRequest?
  @State var courseSheet: CourseSheet?
  @State var jump = false
  @State var archive = false
  @State var preview: PDFDocument?
  @AppStorage("NWDesign") var design = "Aqua Modern"
  @State var fullScreen = false
  @State var narrow = false
  @State var tight = false  // The course buttons need the room of the labels.
  @State var choosingBook = false
  @State var bookQuery = ""
  @State var stars = false
  @AppStorage("Seitenvorschau") var previews = true
  @FocusState var searching: Bool
  @State var query = ""
  @State var settings = false
  @State var help = false
  // State of the "Kompakt" layout.
  @State var pop: CompactPop?
  @State var compactAnchor = Tool.pen
  @State var timerAsked = false
  @State var topInset = CGFloat.zero
  @AppStorage("NWZeileAus") var rowHidden = false
  @AppStorage("NWToolEdge") var toolEdge = "links"
  @AppStorage("NWSidePinned") var sidePinned = false
  @AppStorage("AquaTheme") var appearance = "Aqua"
  #if !os(macOS)
    @AppStorage(PadInput.key) var fingerDraws = true
  #endif
  @ViewBuilder var layout: some View {
    if design == "Kompakt" { compactLayout } else if aqua { aquaLayout } else { classicLayout }
  }
  var classicLayout: some View {
    VStack(spacing: 0) {
      if !m.focusMode {
        top.environment(\.narrow, slim)
        Divider()
      }
      HStack(spacing: 0) {
        if !m.privacy && !m.focusMode && !fullScreen && !m.studio {
          bookRail
          if choosingBook {
            if !narrow { bookDirectory.frame(width: 256) }
          } else if m.showSide && !narrow {
            side.frame(width: previews ? 270 : 222)
          }
          Divider()
        }
        VStack(spacing: 0) {
          if !m.focusMode {
            ribbon
            Divider()
          } else {
            focusTools
            Divider()
          }
          if let draft = m.equation { FormulaBar(draft, board: m).id(draft.id) }
          if let editor = m.editor { EditBox(editor) { m.editor = nil }.id(editor.id) }
          if let pending = m.incoming.first {
            HStack {
              Image(systemName: "doc.richtext")
              Text(pending.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
              Spacer()
              Button("Als Objekt") { m.resolvePDF(true) }.buttonStyle(.borderedProminent)
              Button("Als neue Seiten") { m.resolvePDF(false) }
              Button("Abbrechen") { m.incoming.removeFirst() }
            }.padding(.horizontal, 16).padding(.vertical, 8).background(teal.opacity(0.1))
          }
          if !m.privacy && !m.focusMode {
            CourseBar(m: m, school: school)
          }
          Surface(board: m).frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            .overlay(alignment: .bottom) { undoNotice }
            .overlay { TextBarLayer(m: m, state: m.textBar) }
            .overlay(alignment: .top) { ReadingBar(reading: m.reading) }
          if showBottom {
            Divider()
            bottom
          }
        }.overlay(alignment: .leading) { floatingSide }
        if m.studio && !m.focusMode {
          Divider()
          BrushStudio(m: m)
        }
        if verticalTools {
          Divider()
          revuTools
        }
      }
    }
  }
  // Four parts, because the compiler gives up on one long chain on slower machines.
  var body: some View {
    watched
      .sheet(isPresented: $m.study) { StudyPanel(m: m) }
      .modifier(DrawingSheets(m: m))
      .sheet(isPresented: $archive) { ArchiveView(m: m, show: $archive) }
      .confirmationDialog(
        "Das Ziel dieses Links liegt im Archiv.",
        isPresented: Binding(get: { m.lost != nil }, set: { if !$0 { m.lost = nil } }),
        titleVisibility: .visible
      ) {
        Button("Zurückholen und öffnen") {
          if let id = m.lost { m.recover(id) }
          m.lost = nil
        }
        Button("Abbrechen", role: .cancel) { m.lost = nil }
      }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in m.purgeArchive() }
      .sheet(item: $m.clip) { PlayerSheet(clip: $0) }

      .alert(
        "Notizwerk",
        isPresented: Binding(get: { m.error != nil }, set: { if !$0 { m.error = nil } })
      ) {
        Button("OK") { m.error = nil }
      } message: {
        Text(m.error ?? "")
      }
      .onChange(of: m.page.book) { _, _ in
        m.rememberBook()
        if !courses, sharing == nil, courseSheet == nil, let id = school.courseID(m), school.cid != id {
          school.cid = id
          school.act { try await school.refresh() }
        }
      }
      .onChange(of: m.privacy) { _, v in if v { choosingBook = false } }
      .onChange(of: m.current) { _, _ in
        if narrow { m.showSide = false }
        if !m.page.matches(query, place: m.outline.path(m.page.node)) { query = "" }
        if m.page.star != true { stars = false }
      }
      .onChange(of: m.tool) { _, t in
        if m.reading.picking { m.reading.stop() }
        if t != .select { m.selection = [] }
        if ![Tool.pen, .marker, .felt, .erase, .hand].contains(t) { m.annotationID = nil }
      }
      .onReceive(Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()) { _ in
        if m.replay && m.player != nil { m.canvas?.needsDisplay = true }
        if m.playing != nil && m.player?.isPlaying != true { m.playing = nil }
      }
  }
  var covered: some View {
    layout.background(Color(nsColor: .windowBackgroundColor))
      .onChange(of: design) { _, _ in
        m.finishInline()
        pop = nil
        m.canvas?.needsDisplay = true
      }
      .modifier(WindowMode(board: m, fullScreen: $fullScreen))
      .onGeometryChange(for: Bool.self) {
        $0.size.width < 1180
      } action: {
        tight = $0
      }
      .onGeometryChange(for: Bool.self) {
        $0.size.width < 950
      } action: {
        narrow = $0
        if $0 { m.showSide = false }
      }
      .disabled(jump || m.pick != nil || courses || preview != nil)
      .overlay {
        if jump { JumpPanel(items: jumps, show: $jump) }
        if let pick = m.pick {
          JumpPanel(
            items: targets(pick),
            show: Binding(get: { m.pick != nil }, set: { if !$0 { m.pick = nil } }),
            hint: pick == .link ? "Linkziel suchen" : "Verschieben nach")
        }
        if courses {
          SchoolView(m: m, school: school, show: $courses, account: $account) {
            courses = false
            syncing = true
          }.background(Color(nsColor: .windowBackgroundColor))
        }
        if let preview {
          VStack {
            HStack {
              Text("PDF-Vorschau · " + String(preview.pageCount) + " Blatt").font(.headline)
              Spacer()
              Button("Exportieren …") { m.export([m.page]) }
              Button("Schließen") { self.preview = nil }
            }
            PDFPreview(doc: preview)
          }.padding().background(Color(nsColor: .windowBackgroundColor))
        }
      }
      .overlay(alignment: .top) {
        if m.copying {
          ProgressView(m.transferStatus).padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .padding(.top, 70).allowsHitTesting(false)
        }
      }
  }
  var connected: some View {
    covered
      .onAppear {
        school.attach(m)
        sync.attach(m, school)
        if m.fresh && School.saved == nil { openAccount() } else { m.fresh = false }
      }
      .task {
        var wait = 0
        while !Task.isCancelled {
          if school.user.isEmpty && !school.busy && School.saved != nil && !courses {
            // Offline at the start: try again every half minute.
            if wait <= 0 {
              _ = try? await school.resume()
              wait = 30
            }
            wait -= 1
          }
          sync.tick()
          do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
        }
      }
      .onChange(of: phase) { _, now in
        guard now != .inactive else { return }
        school.halted = false
        sync.hurry()
      }
      .sheet(isPresented: $syncing) {
        SyncPanel(m: m, school: school, sync: sync, show: $syncing) { openAccount() }
      }
      .sheet(item: $sharing) { request in
        ShareView(m: m, school: school, request: request) {
          sharing = nil
        } signIn: {
          sharing = nil
          courses = true
        }
      }
      .sheet(item: $courseSheet) { courseSheetView($0) }
      .confirmationDialog(
        m.question?.title ?? "",
        isPresented: Binding(get: { m.question != nil }, set: { if !$0 { m.question = nil } }),
        titleVisibility: .visible, presenting: m.question
      ) { q in
        Button(q.button) { q.action() }
        if let second = q.second {
          Button(second.title, role: .destructive) { second.action() }
        }
        Button("Abbrechen", role: .cancel) {}
      }
  }
  var watched: some View {
    connected
      .onChange(of: m.page.id) { _, _ in
        school.opened(m.page.id)
        guard !school.user.isEmpty, school.outdated(m.page) else { return }
        let id = m.page.id
        school.act { try await school.load(m, id) }
      }
      .onChange(of: courses) { _, open in
        if !open {
          account = false
          m.fresh = false
        }
        if open && !school.busy && !school.user.isEmpty {
          if let id = school.courseID(m) { school.cid = id }
          school.run { try await school.sync(m) }
        }
      }
      .task {
        while !Task.isCancelled {
          do { try await Task.sleep(nanoseconds: 12_000_000_000) } catch { return }
          guard !school.busy, !school.halted, !school.user.isEmpty, !m.copying, !m.editingInline else { continue }
          if !courses, sharing == nil, courseSheet == nil, let id = school.courseID(m), school.cid != id { school.cid = id }
          school.busy = true
          do {
            try await school.sync(m)
            school.syncStatus =
              school.refused.values.first.map { "Nicht alles gesendet · " + $0 }
              ?? "Aktualisiert · " + Date.now.formatted(date: .omitted, time: .shortened)
          } catch {
            school.syncStatus = "Sync pausiert · " + error.localizedDescription
            school.halted = SchoolError.refused(error) && school.refused.isEmpty
          }
          school.busy = false
        }
      }
  }
  func icon(_ name: String, _ hint: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Group {
        if name == "arrow.uturn.backward" || name == "arrow.uturn.forward" {
          AquaGlyph(name: "undo", size: 19).scaleEffect(
            x: name == "arrow.uturn.forward" ? -1 : 1, y: 1)
        } else {
          Image(systemName: name).font(.system(size: 15, weight: .medium))
        }
      }.frame(
        width: 44, height: 44
      )
      .contentShape(Rectangle())
    }.buttonStyle(.plain).help(hint).accessibilityLabel(hint)
  }
  var slim: Bool { narrow || tight && (teacherHere || tasksHere) }
  var top: some View {
    HStack(spacing: 6) {
      if !fullScreen && !m.privacy && !m.studio {
        icon("sidebar.left", "Seiten ein- oder ausklappen") { togglePages() }.keyboardShortcut(
          "s", modifiers: [.control, .command])
      }
      screenButton
      if !m.privacy && !fullScreen {
        Button {
          m.studio = false
          choosingBook = false
          showBooks()
        } label: {
          Mark().frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Alle Hefte").accessibilityLabel("Alle Hefte")
      } else {
        Mark()
      }
      Divider().frame(height: 20)
      if !m.privacy {
        Button {
          rename()
        } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text(m.outline.path(m.page.node)).font(.caption).foregroundStyle(.secondary)
            Text(m.page.name).font(.headline)
          }.lineLimit(1).truncationMode(.tail).frame(minWidth: slim ? 32 : 70, alignment: .leading)
        }.buttonStyle(.plain).help(m.page.name + " · umbenennen")
      }
      Spacer()
      courseButtons
      if !m.privacy {
        Button {
          m.finishInline()
          jump = true
        } label: {
          HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
            if !slim { Text("Suche").fixedSize() }
          }
          .padding(.horizontal, 12).frame(height: 31).background(
            Color(nsColor: .textBackgroundColor), in: Capsule()
          ).overlay(Capsule().stroke(.secondary.opacity(0.42)))
        }.buttonStyle(.plain).keyboardShortcut("k", modifiers: [.command, .shift]).help(
          "Seiten und Befehle finden · ⇧⌘K"
        ).accessibilityLabel("Suche")
        Button {
          m.finishInline()
          courses = true
        } label: {
          AquaLabel(name: "Kurse", art: "users")
        }.buttonStyle(AquaButton())
      }
      icon("arrow.uturn.backward", "Rückgängig") { m.performUndo(false) }.disabled(m.past.isEmpty)
      icon("arrow.uturn.forward", "Wiederholen") { m.performUndo(true) }.disabled(m.future.isEmpty)
      Menu {
        Button("Bild …") { m.choose(.image) }
        Button("Audio …") { m.choose(.audio) }
        Button("Tabelle") { m.table() }
        chemistry
        Button("PDF als Objekt oder Seiten …") { m.choose(.pdf) }
        Button("Link / YouTube …") { m.link() }
        Button("Zwischenablage") { m.paste() }
      } label: {
        AquaLabel(name: "Einfügen", art: "plus")
      }.fixedSize()
      Button {
        togglePrivacy()
      } label: {
        AquaLabel(name: m.privacy ? "Ansicht beenden" : "Klassenansicht", art: "view")
      }.fixedSize()
      Menu {
        exportItems
        Divider()
        Button("Alle Notizbücher sichern …") { m.backup() }
        Button("Sicherung laden …") { m.importBackup() }
      } label: {
        AquaLabel(name: "Export", art: "export")
      }.fixedSize().controlSize(.large)
    }.padding(.horizontal, 16).frame(height: design == "Revu" ? 45 : 60)
      .background { if design == "Revu" { Color.black } else { AquaChrome() } }
  }
  func openAccount() {
    m.finishInline()
    account = true
    courses = true
  }
  func togglePrivacy() {
    m.finishInline()
    m.selection = []
    m.incoming = []
    m.editor = nil
    m.privacy.toggle()
    m.stop()
  }
  @ViewBuilder var exportItems: some View {
    Button("PDF-Vorschau") {
      m.finishInline()
      do { preview = try m.document([m.page]) } catch { m.error = error.localizedDescription }
    }
    Button("Seite als PDF … (\(m.printRects(m.page).count) Blatt)") { m.export([m.page]) }
    Button("Abgeflachtes PDF …") { m.export([m.page], flat: true) }
    Button("Seite ohne Raster …") { m.export([m.page], grid: false) }
    Button("Heft als abgeflachtes PDF …") {
      m.export(
        m.treePages(m.page.book).map { m.lib.pages[$0] }, flat: true,
        name: m.bookTitle(m.page.book))
    }
    Button("Ganzes Heft als PDF …") {
      m.export(
        m.treePages(m.page.book).map { m.lib.pages[$0] }, name: m.bookTitle(m.page.book))
    }
  }
  // The on-screen keyboard leaves little room for the sheet.
  var showBottom: Bool {
    #if os(macOS)
      return true
    #else
      return !m.editingInline
    #endif
  }
  // On a narrow screen the page list covers the sheet instead of squeezing it.
  @ViewBuilder var floatingSide: some View {
    if narrow && !m.privacy && !m.focusMode && !fullScreen && !m.studio
      && (choosingBook || m.showSide)
    {
      Group {
        if choosingBook { bookDirectory } else { side }
      }.frame(width: 290).background(Color(nsColor: .windowBackgroundColor))
        .compositingGroup().shadow(color: .black.opacity(0.25), radius: 12, x: 4)
    }
  }
  var side: some View {
    VStack(alignment: .leading, spacing: 12) {
      pageHeader
      if m.courseTag(m.page.node) != nil {
        HStack {
          Button {
            m.finishInline()
            courses = true
          } label: {
            Label(school.user.isEmpty ? "Verbinden" : "Kurs verwalten", systemImage: "person.2")
          }
          Text(school.syncStatus).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            .help(school.syncStatus)
        }
        if !school.user.isEmpty {
          if school.teacher {
            Button { courseSheet = .raffle } label: { Label("Zufallswahl", systemImage: "dice") }
          } else {
            Button {
              courseSheet = .tasks
            } label: {
              HStack(spacing: 6) {
                Label("Meine Aufgaben", systemImage: "checklist").fixedSize()
                CountBadge(count: openTasks)
              }.frame(maxWidth: .infinity, minHeight: 30).contentShape(Rectangle())
            }.buttonStyle(.bordered).controlSize(.large)
          }
        }
      }
      libraryList
      Divider()
      HStack {
        Button {
          m.study = true
        } label: {
          Label("Lernkarten", systemImage: "rectangle.stack")
        }.buttonStyle(.plain).padding(.leading, 6)
        Button {
          query = ""
          m.example()
        } label: {
          Label("Beispiel", systemImage: "sparkles")
        }.buttonStyle(.plain).foregroundStyle(teal).padding(.leading, 6).help("Probestunde laden")
      }.font(.callout)
      Menu {
        ForEach(Paper.allCases, id: \.self) { p in
          Button(p.rawValue) {
            query = ""
            stars = false
            m.newPage(p)
          }
        }
        Divider()
        Toggle("Überschrift mit Datum auf neuen Seiten", isOn: $m.headings)
      } label: {
        Label("Neue Seite", systemImage: "plus")
      } primaryAction: {
        query = ""
        stars = false
        m.newPage()
      }.controlSize(.large).buttonStyle(.borderedProminent).tint(teal)
    }.padding(14).background(
      LinearGradient(
        colors: [teal.opacity(0.095), teal.opacity(0.02), Color.blue.opacity(0.08)],
        startPoint: .topLeading, endPoint: .bottomTrailing)).behindKeyboard(m.naming != nil)
  }
  var toolOrder: [Tool] {
    [
      .select, .lasso, .hand, .pen, .felt, .marker, .erase, .text, .line, .arrow, .rect, .oval,
      .hexagon, .space, .laser, .frame,
    ]
  }
  var verticalTools: Bool { design == "Revu" && !fullScreen && !m.focusMode && !m.studio }
  var revuTools: some View {
    ScrollView(.vertical, showsIndicators: false) {
      VStack(spacing: 1) {
        ForEach(toolOrder, id: \.self) { t in
          if [.pen, .line, .space].contains(t) { Divider() }
          toolButton(t)
        }
      }.padding(.vertical, 5)
    }.frame(width: 46).background(AquaChrome())
  }
  func toolButton(_ t: Tool) -> some View {
    Button {
      m.chooseTool(t)
    } label: {
      Group {
        if let art = t.aquaArt {
          AquaGlyph(name: art, size: 23)
        } else {
          Image(systemName: t.icon).font(.system(size: 16, weight: .medium))
        }
      }.frame(
        width: 44, height: 44
      ).foregroundStyle(t == m.tool ? Color.white : Color.primary).background(
        t == m.tool
          ? (design == "Revu"
            ? Color(nsColor: NSColor(hex: "155982"))
            : Color(nsColor: NSColor(hex: design == "Aqua Modern" ? "007984" : "0069BC"))) : .clear,
        in: RoundedRectangle(cornerRadius: design == "Revu" ? 0 : 8)
      ).contentShape(Rectangle())
    }.buttonStyle(.plain).help(t.rawValue).accessibilityLabel(t.rawValue)
  }
  var tools: some View {
    GeometryReader { proxy in
      let count = max(1, min(toolOrder.count, Int((proxy.size.width - 424) / 48)))
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 4) {
          if !verticalTools {
            ForEach(Array(toolOrder.prefix(count)), id: \.self) { t in toolButton(t) }
            if count < toolOrder.count {
              Menu {
                ForEach(Array(toolOrder.dropFirst(count)), id: \.self) { t in
                  Button {
                    m.chooseTool(t)
                  } label: {
                    Label(t.rawValue, systemImage: t.icon)
                  }
                }
              } label: {
                Image(systemName: "ellipsis.circle")
              }
              .menuStyle(.borderlessButton).fixedSize().help("Weitere Werkzeuge")
            }
          } else {
            Label(m.tool.rawValue, systemImage: m.tool.icon)
          }
          Divider().frame(height: 22).padding(.horizontal, 4)
          Menu(m.autoShapes ? "Formen ✓" : "Formen") {
            Toggle("Freihand erkennen", isOn: $m.autoShapes)
            ForEach([Tool.triangle, .square, .pentagon, .hexagon], id: \.self) { shape in
              Button(shape.rawValue) { m.tool = shape }
            }
          }.fixedSize()
          chemistry
          Menu {
            Button("Bild …") { m.choose(.image) }
            Button("Audio …") { m.choose(.audio) }
            Button("PDF …") { m.choose(.pdf) }
          } label: {
            Image(systemName: "square.and.arrow.down").frame(width: 44, height: 44)
          }
          .menuStyle(.borderlessButton).fixedSize().help("Importieren").accessibilityLabel(
            "Importieren")
          Spacer()
          Menu {
            Section("Format") {
              ForEach(Paper.allCases, id: \.self) { p in
                Button((p == m.page.paper ? "✓ " : "") + p.rawValue) {
                  m.edit { $0.paper = p }
                  m.standardView()
                }
              }
            }
            Section("Raster") {
              ForEach(Grid.allCases, id: \.self) { g in
                Button((g == m.page.grid ? "✓ " : "") + g.rawValue) { m.edit { $0.grid = g } }
              }
            }
          } label: {
            Image(systemName: "square.grid.3x3").frame(width: 44, height: 44)
          }.menuStyle(.borderlessButton).fixedSize().help(
            "Papier · " + m.page.paper.rawValue + ", " + m.page.grid.rawValue
          ).accessibilityLabel("Papierformat und Raster")
        }.fixedSize().padding(.horizontal, 12).frame(height: 52)
      }
    }.frame(height: 52)
  }
  var presetStrip: some View {
    HStack(spacing: 3) {
      ForEach(PenPreset.defaults.indices, id: \.self) { i in
        let pen = PenPreset.defaults[i]
        let active = m.tool == pen.tool && m.ink == pen.ink && m.pressure == pen.ink.pressure
        Button {
          m.usePen(pen.ink)
        } label: {
          VStack(spacing: 2) {
            Image(systemName: pen.symbol).font(.system(size: 16, weight: .medium)).frame(height: 19)
            Capsule().fill(Color(nsColor: NSColor(hex: pen.ink.color))).frame(width: 20, height: 4)
              .overlay(Capsule().stroke(.secondary.opacity(0.6), lineWidth: 0.5))
          }.frame(width: 44, height: 44).background(
            active ? teal.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 6)
          )
          .overlay(RoundedRectangle(cornerRadius: 6).stroke(active ? teal : Color.clear))
          .contentShape(Rectangle())
        }.buttonStyle(.plain).help(pen.name).accessibilityLabel(pen.name).accessibilityAddTraits(
          active ? .isSelected : [])
      }
    }
  }
  var options: some View {
    GeometryReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 7) {
          if m.tool != .text {
            Button {
              m.toggleStudio()
            } label: {
              Label("Pinsel", systemImage: "paintbrush.pointed.fill").frame(
                minWidth: 80, minHeight: 44
              ).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Pinselstudio · ⇧B")
            presetStrip
            Divider().frame(height: 20)
          }
          if proxy.size.width > 1120 || m.tool == .text {
            ForEach(
              ["101820", "0033A0", "00843D", "DA291C", "FF8200", "8031A7", "FEDD00"], id: \.self
            ) {
              hex in
              Button {
                m.ink.color = hex
              } label: {
                Circle().fill(Color(nsColor: NSColor(hex: hex))).frame(width: 19, height: 19)
                  .padding(3)
                  .overlay(
                    Circle().stroke(
                      m.ink.color == hex ? Color.primary : Color.clear, lineWidth: 1.4))
              }.buttonStyle(.plain).accessibilityLabel(Palette.name(hex))
            }
          }
          PaletteButton(title: "Stiftfarbe", hex: $m.ink.color)
          Divider().frame(height: 18)
          if m.tool == .text {
            Slider(value: $m.fontSize, in: 10...80).frame(width: 110)
            Text("\(Int(m.fontSize)) pt")
          } else {
            if proxy.size.width > 820 {
              WidthSlider(width: $m.ink.width).frame(width: 94)
            }
            if proxy.size.width > 720 {
              Text(String(format: "%.1f pt", m.ink.width)).monospacedDigit()
            }
          }
          Button {
            settings.toggle()
          } label: {
            Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44).contentShape(
              Rectangle())
          }.buttonStyle(.plain).help("Stifteinstellungen").accessibilityLabel("Stifteinstellungen")
            .popover(isPresented: $settings) { penSettings }
          Menu {
            Button("Aktuellen Stift speichern …") {
              m.prompt("Stiftname") { s in
                m.checkpoint()
                m.lib.presets[s] = m.savedPen
                m.changed()
              }
            }
            ForEach(m.lib.presets.keys.sorted(), id: \.self) { s in
              Button(s) {
                if let ink = m.lib.presets[s] {
                  m.usePen(ink)
                }
              }
            }
          } label: {
            Image(systemName: "star").frame(width: 44, height: 44)
          }
          .menuStyle(.borderlessButton).fixedSize().help("Favoriten").accessibilityLabel(
            "Favoriten")
          Spacer()
        }.fixedSize().padding(.horizontal, 12).frame(height: 50)
      }
    }.frame(height: 50)
  }
  func color(_ key: WritableKeyPath<Ink, String>) -> Binding<Color> {
    Binding(
      get: { Color(nsColor: NSColor(hex: m.ink[keyPath: key])) },
      set: { m.ink[keyPath: key] = NSColor($0).hex })
  }
  #if os(macOS)
    var penPressure: String { "Grafiktablett · Stiftdruck" }
    var helpText: String {
      "Auswahl · Kreis zum Drehen, ⇧ rastet alle 15° ein.\nEcken skalieren, Seiten strecken.\n\nB  Stift     M  Marker     E  Radierer     T  Text\nV  Auswahl     H  Hand     L  Laser\n\n⇧B  Pinselstudio · ⇧ ziehen für gerade Striche\nMittlere Maustaste oder Leertaste halten und ziehen.\nMausrad zum Zoomen am Zeiger.\nTrackpad · zwei Finger zum Verschieben, Spreizgeste zum Zoomen.\nMit Auswahl ziehen oder ⇧ für mehrere Objekte.\nDoppelklick auf Text, Audio oder Weblink.\nDruckrahmen bestimmen den PDF-Ausschnitt.\nPrivate Objekte fehlen in Klassenansicht und PDF."
    }
  #else
    var penPressure: String { "Apple Pencil · Stiftdruck" }
    var helpText: String {
      "Stift · schreiben und zeichnen, Druck verändert die Breite.\nDoppeltipp am Stift · Radierer und zurück.\nEin Finger · Seite verschieben, sobald ein Stift benutzt wurde.\n(Umschalten: Ansicht oder Farbpalette oben rechts · Mit dem Finger zeichnen)\nZwei Finger · verschieben und zoomen.\n\nAuswahl · Ecken skalieren, Seiten strecken, Kreis dreht.\nDoppeltipp auf Text, Audio oder Link öffnet ihn.\nDruckrahmen bestimmen den PDF-Ausschnitt.\nPrivate Objekte fehlen in Klassenansicht und PDF.\n\nMit Tastatur: B Stift, M Marker, E Radierer, T Text, V Auswahl, H Hand"
    }
  #endif
  // The stroke as it will look on the sheet.
  var penSample: Ink {
    var ink = m.penInk
    if m.tool == .marker { ink.opacity = Paint.marker }
    return ink
  }
  var penSettings: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Stifteinstellungen").font(.headline)
      BrushSample(ink: penSample).frame(height: 48).background(
        m.ink.color == "FFFFFF" ? Color.gray : Color.white, in: RoundedRectangle(cornerRadius: 8)
      ).accessibilityHidden(true)
      HStack {
        WidthSlider(width: $m.ink.width)
        Text(String(format: "%.1f pt", m.ink.width)).monospacedDigit().frame(width: 58, alignment: .trailing)
      }
      HStack {
        ForEach([0.25, 0.35, 0.5, 0.7, 1.0], id: \.self) { width in
          Button(String(format: "%g", width)) { m.ink.width = width * 72 / 25.4 }
        }
        Text("mm")
      }
      Toggle("Formen erkennen", isOn: $m.autoShapes)
      Toggle(penPressure, isOn: $m.pressure).onChange(of: m.pressure) { _, value in
        m.ink.pressure = value
      }
      Toggle("Glättung", isOn: $m.ink.enabled)
      HStack {
        Slider(value: $m.ink.smooth, in: 0...100)
        Text("\(Int(m.ink.smooth)) %").monospacedDigit()
      }.disabled(!m.ink.enabled)
      Divider()
      Toggle("Farbverlauf", isOn: $m.ink.gradient)
      HStack {
        Text("Start")
        PaletteButton(title: "Startfarbe", hex: $m.ink.color)
        Text("Ende")
        PaletteButton(title: "Endfarbe", hex: $m.ink.end)
      }
    }.padding(20).frame(width: 340)
  }
  @ViewBuilder var undoNotice: some View {
    if let text = m.notice {
      HStack(spacing: 12) {
        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        Text(text).lineLimit(1)
        Button("Rückgängig") { m.performUndo(false) }.frame(minHeight: 44)
      }.padding(.horizontal, 16).background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(.secondary.opacity(0.3))).padding(.bottom, 14)
        .accessibilityElement(children: .contain)
        .task(id: text) {
          do { try await Task.sleep(nanoseconds: 8_000_000_000) } catch { return }
          m.notice = nil
        }
    }
  }
  // Green, yellow or red for the open notebook, in every layout next to the zoom.
  @ViewBuilder var syncLight: some View {
    if !m.privacy, let id = m.outline.shelf(m.page.node)?.id, let s = sync.light(id) {
      Button {
        m.finishInline()
        if m.lib.nodes?.first(where: { $0.id == id })?.course != nil { courses = true } else { syncing = true }
      } label: {
        SyncDot(light: s.light).frame(width: 36, height: 44).contentShape(Rectangle())
      }.buttonStyle(.plain).help(s.light.name + " · " + s.text).accessibilityLabel("Abgleich: " + s.light.name)
        .accessibilityHint(s.text)
    }
  }
  var bottom: some View {
    HStack(spacing: 4) {
      if m.focusMode && m.recording {
        Button("● Stopp") { m.finishRecording() }.foregroundStyle(.red)
      }

      if m.copying { ProgressView().controlSize(.small).help("Bibliothek wird kopiert") }
      if m.projector != nil {
        Button(m.blackout ? "Einblenden" : "Abdunkeln") {
          m.blackout.toggle()
          m.projector?.contentView?.needsDisplay = true
        }
      }
      if let job = m.page.assignment {
        Text(job.body).lineLimit(1).help(job.body).frame(maxWidth: 170)
      }
      icon("chevron.left", "Vorige Seite") { m.neighbor(-1) }
      icon("chevron.right", "Nächste Seite") { m.neighbor(1) }
      Text(m.tool.rawValue).bold()
      if m.player == nil {
        let ids = m.treePages(m.page.book).map { m.lib.pages[$0].id }
        Text("\((ids.firstIndex(of:m.page.id) ?? 0)+1) / \(ids.count)").monospacedDigit()
          .foregroundStyle(.secondary)
      }
      if let player = m.player {
        icon(player.isPlaying ? "pause.fill" : "play.fill", "Wiedergabe") {
          if player.isPlaying {
            player.pause()
            m.playing = nil
          } else {
            player.play()
            m.playing =
              m.page.items.first { $0.kind == .audio && $0.asset == player.url?.lastPathComponent }?
              .id
          }
        }
        AudioControls(m: m, player: player)
        Toggle("Verlauf", isOn: $m.replay).toggleStyle(.button)
        icon("stop.fill", "Audio beenden") { m.stop() }
      }
      Spacer()
      if !m.studio { LessonClock() }
      if m.player == nil {
        if m.status == "Sichere …" {
          ProgressView().controlSize(.small).accessibilityLabel("Wird gespeichert")
        } else if m.status == "Gesichert" {
          Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(
            true)
        } else if m.status.contains("fehler") || m.status.contains("gesperrt") {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        Text(m.status).lineLimit(1).help(m.status)
      }
      icon("minus", "Verkleinern") { m.zoom(0.8) }
      ZoomButton(m: m, level: m.zoomLevel)
      icon("plus", "Vergrößern") { m.zoom(1.25) }
      icon("arrow.up.left.and.arrow.down.right", "Alles zeigen") { m.fit() }
      syncLight
      icon("dot.viewfinder", "Ansicht zentrieren") { m.standardView() }
      icon("questionmark.circle", "Kurzhilfe") { help.toggle() }.popover(isPresented: $help) {
        Text(
          helpText
        ).padding(20)
      }
    }.font(.callout).padding(.horizontal, 12).frame(height: 44).background(AquaChrome())
  }
}
