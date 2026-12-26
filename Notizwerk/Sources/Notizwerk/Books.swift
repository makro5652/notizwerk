import SwiftUI

struct BookBadge: View {
  @AppStorage("NWDesign") var design = "Aqua Modern"

  let name: String, hex: String
  var body: some View {
    let words = name.split(whereSeparator: { $0.isWhitespace })
    let letters =
      words.count > 1
      ? String(words[0].prefix(1)) + String(words[1].prefix(1)) : String(name.prefix(2))
    let color = Color(nsColor: NSColor(hex: hex))
    return ZStack(alignment: .leading) {
      RoundedRectangle(cornerRadius: design == "Revu" ? 1 : 8).fill(color).overlay(alignment: .top)
      {
        RoundedRectangle(cornerRadius: 6).fill(
          LinearGradient(
            colors: [.white.opacity(0.65), .white.opacity(0.06)], startPoint: .top,
            endPoint: .bottom)
        ).frame(height: 16).padding(2).opacity(design == "Aqua Klassik" ? 1 : 0)
      }
      Rectangle().fill(.white.opacity(0.4)).frame(width: 1.5).padding(.leading, 5).padding(
        .vertical, 3)
      Text(letters.uppercased()).font(.system(size: 12, weight: .bold, design: .rounded))
        .minimumScaleFactor(0.6).lineLimit(1).foregroundStyle(.white).shadow(
          color: .black.opacity(0.55), radius: 1
        ).frame(maxWidth: .infinity).padding(.leading, 4)
    }.frame(width: 35, height: 37).overlay(
      RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.19)))
  }
}

extension Desk {
  func togglePages() {
    if choosingBook { choosingBook = false } else { m.showSide.toggle() }
  }
  func showBooks() {
    m.finishInline()
    bookQuery = ""
    choosingBook.toggle()
    if choosingBook { DispatchQueue.main.async { searching = true } }
  }
  func switchBook(_ book: String) {
    query = ""
    stars = false
    bookQuery = ""
    choosingBook = false
    if let n = m.bookNode(book), !m.open(n.id) {
      m.newPage(in: n.id)
    }
    m.showSide = true
    m.canvas?.window?.makeFirstResponder(m.canvas)
  }
  func newBook() { create(.book, in: nil) }
  var bookRail: some View {
    let books = Set((m.lib.nodes ?? []).map(\.tag))
    let pins = m.pinnedBooks.filter(books.contains)
    let recent = ([m.page.book] + m.recentBooks.filter { $0 != m.page.book }).filter {
      books.contains($0) && !pins.contains($0)
    }
    return VStack(spacing: 10) {
      Button {
        showBooks()
      } label: {
        VStack(spacing: 3) {
          AquaGlyph(name: "notebook", size: 26)
          Text("Hefte").font(.caption2.bold())
        }.frame(width: 44, height: 48).background(
          .white.opacity(choosingBook ? 0.23 : 0.07), in: RoundedRectangle(cornerRadius: 10))
      }.buttonStyle(.plain).keyboardShortcut("o", modifiers: [.command, .shift]).help(
        "Alle Hefte durchsuchen  ⇧⌘O")
      ScrollView(.vertical, showsIndicators: false) {
        VStack(spacing: 10) {
          if !pins.isEmpty {
            Image(systemName: "pin.fill").font(.caption).foregroundStyle(.mint).help("Angeheftet")
            ForEach(pins, id: \.self) { railBook($0) }
            Divider()
          }
          if !recent.isEmpty {
            Image(systemName: "clock").font(.caption).foregroundStyle(.secondary).help(
              "Zuletzt geöffnet")
            ForEach(recent, id: \.self) { railBook($0) }
          }
        }.frame(width: 54).padding(.vertical, 4)
      }
      Button {
        newBook()
      } label: {
        Image(systemName: "plus").font(.headline).frame(width: 36, height: 35).background(
          .white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
      }.buttonStyle(.plain).help("Neues Heft").accessibilityLabel("Neues Heft")
    }.padding(.vertical, 10).frame(width: 54).background(
      LinearGradient(
        colors: (design == "Revu"
          ? ["222225", "222225"]
          : design == "Aqua Modern" ? ["143943", "10313C"] : ["164579", "167CBD"]).map {
            Color(nsColor: NSColor(hex: $0))
          },
        startPoint: .top, endPoint: .bottom)
    ).foregroundStyle(.white).environment(\.colorScheme, .dark)
  }
  func railBook(_ book: String) -> some View {
    let active = book == m.page.book
    return Button {
      if active && !choosingBook { m.showSide.toggle() } else { switchBook(book) }
    } label: {
      BookBadge(name: m.bookTitle(book), hex: m.bookHex(book)).padding(3)
        .overlay(
          RoundedRectangle(cornerRadius: 10).stroke(
            active ? Color.white : Color.clear, lineWidth: 2)
        )
    }.buttonStyle(.plain).help(m.bookTitle(book) + (active ? " · Seiten ein-/ausklappen" : ""))
      .accessibilityLabel(m.bookTitle(book))
      .contextMenu {
        Button(m.pinnedBooks.contains(book) ? "Heft lösen" : "Heft anheften") { m.togglePin(book) }
        if let n = m.bookNode(book) { nodeMenu(n) }
      }
  }
  var bookDirectory: some View {
    let o = m.outline
    let q = bookQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    let books = (m.lib.nodes ?? []).filter {
      $0.kind == .book && (q.isEmpty || $0.title.localizedStandardContains(q))
    }
    let pinned = books.filter { m.pinnedBooks.contains($0.tag) }
    let tree = q.isEmpty ? directory(o) : books.map {
      TreeRow(id: $0.id, depth: 0, node: $0, count: o.treePages($0.id).count)
    }
    return VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Notizhefte").font(.title3.bold())
        Text(String(books.count)).foregroundStyle(.secondary)
        Spacer()
        icon("xmark", "Zurück zur Seite") { choosingBook = false }
      }
      TextField("Heft suchen", text: $bookQuery).textFieldStyle(.roundedBorder).focused($searching)
        .onSubmit { if let first = books.first { switchBook(first.tag) } }.onEscape {
          choosingBook = false
        }
      ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 6) {
          if tree.isEmpty { Text("Kein passendes Heft").foregroundStyle(.secondary) }
          if !pinned.isEmpty && q.isEmpty {
            Text("Angeheftet").font(.caption.bold()).foregroundStyle(.secondary)
            ForEach(pinned) { directoryRow($0, count: o.treePages($0.id).count) }
            Text("Alle Hefte").font(.caption.bold()).foregroundStyle(.secondary)
          }
          ForEach(tree) { row in
            if let n = row.node {
              Group {
                if m.naming == .rename(n.id) {
                  nameRow(.rename(n.id), n.kind.icon, n.title)
                } else if n.kind == .book {
                  directoryRow(n, count: row.count, place: q.isEmpty ? "" : o.path(n.parent))
                } else {
                  folderRow(n, count: row.count)
                }
              }.padding(.leading, CGFloat(min(row.depth, 6)) * 13)
            } else if let kind = row.draft, let naming = m.naming {
              nameRow(naming, kind.icon).padding(.leading, CGFloat(min(row.depth, 6)) * 13)
            }
          }
        }.namingRoom(m.naming != nil)
      }.modifier(NamingInView(naming: m.naming, proxy: proxy))
      }.freshList(m.listRound)
      Button {
        newBook()
      } label: {
        Label("Neues Heft", systemImage: "plus").frame(maxWidth: .infinity)
      }.buttonStyle(.borderedProminent).controlSize(.large)
      HStack {
        Button("Neuer Ordner") { create(.folder, in: nil) }
        Spacer()
        Button("Abgleich …") { syncing = true }
        Spacer()
        Button("Archiv …") { archive = true }
      }.buttonStyle(.plain).foregroundStyle(teal)
    }.padding(14).background(teal.opacity(0.04)).behindKeyboard(m.naming != nil)
  }
  func directoryRow(_ n: Node, count: Int, place: String = "") -> some View {
    let pinned = m.pinnedBooks.contains(n.tag)
    let pages = count == 1 ? "1 Seite" : "\(count) Seiten"
    return HStack {
      HStack {
        BookBadge(name: n.title, hex: m.bookHex(n.tag))
        VStack(alignment: .leading, spacing: 2) {
          Text(n.title).fontWeight(.medium).lineLimit(2)
          HStack(spacing: 4) {
            if sync.isOn(n.id) {
              Image(systemName: "arrow.triangle.2.circlepath").accessibilityLabel("Wird abgeglichen")
            }
            Text(place.isEmpty ? pages : place + " · " + pages)
          }.font(.caption).foregroundStyle(.secondary)
        }
        Spacer(minLength: 0)
      }.contentShape(Rectangle()).onTapGesture { switchBook(n.tag) }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
        .accessibilityAction { switchBook(n.tag) }.help(n.title)
      icon(pinned ? "pin.fill" : "pin", pinned ? "Heft lösen" : "Heft anheften") {
        m.togglePin(n.tag)
      }.foregroundStyle(pinned ? teal : Color.secondary)
    }.padding(6).background(
      n.tag == m.page.book ? teal.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 10)
    )
    .draggable(n.id.uuidString)
    .dropDestination(for: String.self) { items, _ in drop(items, on: n) }
    .contextMenu { nodeMenu(n) }
    .swipeMenu { nodeMenu(n) }
  }
  var pageHeader: some View {
    let book = m.page.book
    let pinned = m.pinnedBooks.contains(book)
    let count = m.treePages(book).count
    let chain = m.outline.chain(m.page.node)
    let place = chain.last { $0.kind != .section }?.id
    return VStack(spacing: 10) {
      HStack(spacing: 4) {
        PaletteButton(title: "Heftfarbe", hex: bookColor(book), size: 16)
        if let n = m.bookNode(book), m.naming == .rename(n.id) {
          nameField(.rename(n.id), n.title)
        } else {
        Button {
          showBooks()
        } label: {
          HStack(spacing: 4) {
            Text(m.bookTitle(book)).font(.headline).lineLimit(1)
            Image(systemName: "chevron.down").font(.caption)
          }
        }.buttonStyle(.plain).help("Heft wechseln · " + m.bookTitle(book))
          .contextMenu { if let n = m.bookNode(book) { nodeMenu(n) } }
        }
        Spacer(minLength: 0)
        icon(pinned ? "pin.fill" : "pin", pinned ? "Heft lösen" : "Heft anheften") {
          m.togglePin(book)
        }.foregroundStyle(pinned ? teal : Color.secondary)
        icon("chevron.left", "Seiten einklappen") { togglePages() }
      }
      HStack(spacing: 4) {
        TextField("In allen Heften suchen", text: $query).textFieldStyle(.roundedBorder)
        if !query.isEmpty { icon("xmark.circle", "Suche löschen") { query = "" } }
        icon(stars ? "star.fill" : "star", "Favoriten aller Hefte") { stars.toggle() }
          .foregroundStyle(stars ? Color.orange : Color.secondary)
      }
      HStack {
        Menu("Gliedern") { createMenu(in: place) }.menuStyle(.borderlessButton).fixedSize()
          .help("Abschnitt, Ordner oder Heft an dieser Stelle anlegen")
        Text(count == 1 ? "1 Seite" : "\(count) Seiten").font(.caption).foregroundStyle(.secondary)
        Spacer()
        Button {
          previews.toggle()
        } label: {
          Label(
            previews ? "Liste" : "Vorschau",
            systemImage: previews ? "list.bullet" : "rectangle.stack")
        }.buttonStyle(.plain).foregroundStyle(teal).help("Seitenvorschau umschalten")
      }
    }
  }
  var libraryList: some View {
    let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let global = !filter.isEmpty || stars
    let o = m.outline
    let grouped = global ? Dictionary(grouping: m.lib.pages, by: { $0.book }) : [:]
    let shown = grouped.mapValues { pages in
      pages.enumerated().filter {
        (!stars || $0.element.star == true) && $0.element.matches(filter, place: o.path($0.element.node))
      }
    }
    let books = shown.keys.filter { shown[$0]?.isEmpty == false }.sorted {
      m.bookTitle($0).localizedStandardCompare(m.bookTitle($1)) == .orderedAscending
    }
    let tree = global ? [] : rows(o)
    let numbers = Dictionary(
      m.treePages(m.page.book).enumerated().map { ($0.element, $0.offset + 1) },
      uniquingKeysWith: { a, _ in a })
    return ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 5) {
          ForEach(tree) { row in
            Group {
              if let n = row.node {
                nodeRow(n, count: row.count)
              } else if let i = row.page, m.lib.pages.indices.contains(i) {
                pageRow(m.lib.pages[i], filter: filter, number: numbers[i] ?? 1)
              } else if let kind = row.draft, let naming = m.naming {
                nameRow(naming, kind.icon)
              }
            }.padding(.leading, CGFloat(min(row.depth, 6)) * 11)
          }
          if global && books.isEmpty {
            Text(stars ? "Keine passenden Favoriten" : "Keine Treffer").font(.headline)
            Button("Alle Seiten anzeigen") {
              stars = false
              query = ""
            }
          }
          ForEach(books, id: \.self) { book in
            if global {
              Button {
                if m.collapsed.contains(book) {
                  m.collapsed.remove(book)
                } else {
                  m.collapsed.insert(book)
                }
              } label: {
                HStack {
                  Image(systemName: m.collapsed.contains(book) ? "chevron.right" : "chevron.down")
                  Text(m.bookTitle(book)).lineLimit(1)
                  Spacer()
                  Text(String(shown[book]?.count ?? 0))
                }
              }.buttonStyle(.plain).font(.headline).padding(.vertical, 5)
            }
            if !global || !m.collapsed.contains(book) {
              ForEach(shown[book] ?? [], id: \.element.id) { entry in
                pageRow(entry.element, filter: filter, number: entry.offset + 1).id(
                  entry.element.id)
              }
            }
          }
        }.namingRoom(m.naming != nil)
      }.onChange(of: m.page.id, initial: true) { _, id in
        if m.tapped != id { DispatchQueue.main.async { proxy.show(id) } }
      }
      .modifier(NamingInView(naming: m.naming, proxy: proxy))
      .onChange(of: global) { _, flag in
        if !flag { DispatchQueue.main.async { proxy.show(m.page.id) } }
      }
      .onChange(of: previews) { _, _ in DispatchQueue.main.async { proxy.show(m.page.id) } }
    }.freshList(m.listRound)
  }
}

extension Desk {
  func toggleWindow() {
    #if os(macOS)
      m.canvas?.window?.toggleFullScreen(nil)
    #else
      fullScreen.toggle()
    #endif
  }
  var screenButton: some View {
    icon(
      fullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
      fullScreen ? "Vollbild beenden" : "Vollbild ohne Seitenleiste"
    ) { toggleWindow() }
  }
}

#if os(macOS)
struct WindowMode: ViewModifier {
  @ObservedObject var board: Board
  @Binding var fullScreen: Bool
  func body(content: Content) -> some View {
    content.onReceive(
      NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)
    ) { note in
      guard let window = note.object as? NSWindow, window === board.canvas?.window else { return }
      fullScreen = true
    }.onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) {
      note in
      guard let window = note.object as? NSWindow, window === board.canvas?.window else { return }
      fullScreen = false
    }.onAppear {
      DispatchQueue.main.async {
        if let window = board.canvas?.window { fullScreen = window.styleMask.contains(.fullScreen) }
      }
    }
  }
}
#else
struct WindowMode: ViewModifier {
  let board: Board
  @Binding var fullScreen: Bool
  func body(content: Content) -> some View { content }
}
#endif
