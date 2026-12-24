import SwiftUI

struct Mark: View {
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 10).fill(
        LinearGradient(
          colors: [Color.indigo, Color.purple], startPoint: .topLeading, endPoint: .bottomTrailing))
      Path { p in
        p.move(to: CGPoint(x: 8, y: 25))
        p.addLine(to: CGPoint(x: 13, y: 10))
        p.addLine(to: CGPoint(x: 21, y: 25))
        p.addLine(to: CGPoint(x: 26, y: 10))
      }.stroke(.white, style: StrokeStyle(lineWidth: 3.6, lineCap: .round, lineJoin: .round))
      Circle().fill(.mint).frame(width: 6, height: 6).offset(x: 9, y: -7)
    }.frame(width: 34, height: 34).shadow(color: .indigo.opacity(0.32), radius: 7)
  }
}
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
      Jump("PDF importieren", "doc.badge.plus", "Einfügen") { m.choose(.pdf) },
      Jump("Tabelle einfügen", "tablecells", "Einfügen") { m.table() },
      Jump("Bild importieren", "photo", "Einfügen") { m.choose(.image) },
      Jump("A4-Seite anlegen", "doc", "Seiten") {
        m.add(Sheet(book: m.page.book, paper: .portrait))
      },
      Jump("Endlose Tafel anlegen", "infinity", "Seiten") { m.add(Sheet(book: m.page.book)) },
      Jump(
        fullScreen ? "Vollbild beenden" : "Vollbild ohne Seitenleiste",
        "arrow.up.left.and.arrow.down.right", "Ansicht"
      ) { toggleWindow() },
      Jump("Fokusmodus", "viewfinder", "Ansicht") { m.toggleFocus() },
      Jump("Präsentationsfenster", "display", "Unterricht") { m.present() },
      Jump("Lernkarten", "rectangle.stack", "Unterricht") { m.study = true },
      Jump("Seite als PDF exportieren", "square.and.arrow.up", "Ausgabe") { m.export([m.page]) },
      Jump("Audio importieren", "waveform", "Einfügen") { m.choose(.audio) },
      Jump("Link oder YouTube", "link", "Einfügen") { m.link() },
      Jump("Seitenbreite", "arrow.left.and.right", "Ansicht") { m.fitWidth() },
      Jump("Alles zeigen", "arrow.up.left.and.arrow.down.right", "Ansicht") { m.fit() },
    ]
    for kind in Chemistry.allCases {
      a.append(Jump(kind.rawValue, "atom", "Chemie") { m.addChemistry(kind) })
    }
    for t in Tool.allCases where ![Tool.link, .table, .audio, .pdf, .file, .image].contains(t) {
      a.append(Jump(t.rawValue, t.icon, "Werkzeug") { m.chooseTool(t) })
    }
    for page in m.lib.pages {
      let id = page.id
      a.append(
        Jump(page.name, "doc.text", page.book + " · Seite") {
          if let i = m.lib.pages.firstIndex(where: { $0.id == id }) { m.go(i) }
        })
    }
    return a
  }
}
struct JumpPanel: View {
  let items: [Jump]
  @Binding var show: Bool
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
          TextField("Seiten, Werkzeuge und Aktionen suchen", text: $query).textFieldStyle(.plain)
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
          }.onChange(of: index) { _, i in reader.scrollTo(i) }.onChange(of: query) { _, _ in
            reader.scrollTo(0, anchor: .top)
          }
        }.frame(height: 310)
      }.padding(14).frame(width: 525).background(
        .regularMaterial, in: RoundedRectangle(cornerRadius: 22)
      ).shadow(color: .black.opacity(0.25), radius: 28, y: 12)
    }.onAppear { focused = true }
  }
}
