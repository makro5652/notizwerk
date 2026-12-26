import SwiftUI

struct Mark: View { var body: some View { AquaGlyph(name: "notebook", size: 41) } }
struct Jump {
  let title: String, icon: String, group: String
  let perform: () -> Void
  init(_ title: String, _ icon: String, _ group: String, _ action: @escaping () -> Void) {
    self.title = title
    self.icon = icon
    self.group = group
    self.perform = action
  }
}
extension Desk {
  var jumps: [Jump] {
    var a = [
      Jump("Kursnotizbücher", "person.3", "Unterricht") { courses = true },
      Jump("Abgleich mit dem Server", "arrow.triangle.2.circlepath", "Unterricht") { syncing = true },
      Jump("Konto", "person.crop.circle", "Unterricht") { openAccount() },
      Jump("PDF importieren", "doc.badge.plus", "Einfügen") { m.choose(.pdf) },
      Jump("Tabelle einfügen", "tablecells", "Einfügen") { m.table() },
      Jump("Bild importieren", "photo", "Einfügen") { m.choose(.image) },
      Jump("Neue Seite", "plus", "Seiten") { m.newPage() },
      Jump("A4-Seite anlegen", "doc", "Seiten") { m.newPage(.portrait) },
      Jump("Endlose Tafel anlegen", "infinity", "Seiten") { m.newPage(.free) },
      Jump(
        fullScreen ? "Vollbild beenden" : "Vollbild ohne Seitenleiste",
        "arrow.up.left.and.arrow.down.right", "Ansicht"
      ) { toggleWindow() },
      Jump("Fokusmodus", "viewfinder", "Ansicht") { m.toggleFocus() },
      Jump("Lernkarten", "rectangle.stack", "Unterricht") { m.study = true },
      Jump("Seite als PDF exportieren", "square.and.arrow.up", "Ausgabe") { m.export([m.page]) },
      Jump("Audio importieren", "waveform", "Einfügen") { m.choose(.audio) },
      Jump("Link oder YouTube", "link", "Einfügen") { m.link() },
      Jump("Seitenbreite", "arrow.left.and.right", "Ansicht") { m.fitWidth() },
      Jump("Alles zeigen", "arrow.up.left.and.arrow.down.right", "Ansicht") { m.fit() },
    ]
    #if os(macOS)
      a.append(Jump("Präsentationsfenster", "display", "Unterricht") { m.present() })
    #endif
    for kind in Chemistry.allCases {
      a.append(Jump(kind.rawValue, "atom", "Chemie") { m.addChemistry(kind) })
    }
    for t in Tool.allCases where ![Tool.link, .table, .audio, .pdf, .file, .image].contains(t) {
      a.append(Jump(t.rawValue, t.icon, "Werkzeug") { m.chooseTool(t) })
    }
    for page in m.lib.pages {
      let id = page.id
      a.append(
        Jump(page.name, "doc.text", m.outline.path(page.node) + " · Seite") {
          if let i = m.lib.pages.firstIndex(where: { $0.id == id }) { m.go(i) }
        })
    }
    return a
  }
}
struct JumpPanel: View {
  let items: [Jump]
  @Binding var show: Bool
  var hint = "Seiten, Werkzeuge und Aktionen suchen"
  @State var query = ""
  @State var index = 0
  @FocusState var focused: Bool
  var matches: [Jump] {
    query.isEmpty
      ? items : items.filter { ($0.title + " " + $0.group).localizedStandardContains(query) }
  }
  func execute(_ action: Jump) {
    show = false
    DispatchQueue.main.async { action.perform() }
  }
  var body: some View {
    let hits = matches
    ZStack {
      Color.black.opacity(0.32).onTapGesture { show = false }
      VStack(spacing: 8) {
        HStack(spacing: 12) {
          Image(systemName: "magnifyingglass").foregroundStyle(teal)
          TextField(hint, text: $query).textFieldStyle(.plain)
            .font(.title3).focused($focused)
            .onSubmit { if hits.indices.contains(index) { execute(hits[index]) } }
            .onChange(of: query) { _, _ in index = 0 }
            .onKeyPress(.downArrow) {
              index = max(0, min(index + 1, hits.count - 1))
              return .handled
            }
            .onKeyPress(.upArrow) {
              index = max(0, index - 1)
              return .handled
            }
          Button("Esc") { show = false }.keyboardShortcut(.cancelAction)
        }.padding(10)
        Divider()
        if hits.isEmpty { Text("Keine Treffer").foregroundStyle(.secondary).padding(28) }
        ScrollViewReader { reader in
          ScrollView {
            LazyVStack(spacing: 3) {
              ForEach(hits.indices, id: \.self) { i in
                let item = hits[i]
                Button {
                  execute(item)
                } label: {
                  HStack(spacing: 12) {
                    Image(systemName: item.icon).frame(width: 23).foregroundStyle(teal)
                    Text(item.title).lineLimit(1)
                    Spacer()
                    Text(item.group).lineLimit(1).font(.caption).foregroundStyle(.secondary)
                    if i == index { Image(systemName: "return").foregroundStyle(.secondary) }
                  }.padding(11).background(
                    index == i ? teal.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 10)
                  ).contentShape(Rectangle())
                }.buttonStyle(.plain).id(i)
              }
            }
          }.onChange(of: index) { _, i in reader.show(i) }.onChange(of: query) { _, _ in
            reader.scrollTo(0, anchor: .top)
          }
        }.frame(height: 310)
      }.padding(14).frame(width: 525).background(
        .regularMaterial, in: RoundedRectangle(cornerRadius: 22)
      ).shadow(color: .black.opacity(0.25), radius: 28, y: 12)
    }.onAppear { focused = true }
  }
}
