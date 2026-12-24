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
    m.openBook(book)
    m.showSide = true
    m.canvas?.window?.makeFirstResponder(m.canvas)
  }
  func newBook() {
    choosingBook = false
    m.showSide = true
    m.prompt("Neues Notizheft") { name in
      if m.lib.pages.contains(where: { $0.book == name }) {
        switchBook(name)
      } else {
        query = ""
        stars = false
        m.add(Sheet(book: name))
      }
    }
  }
  var bookRail: some View {
    let books = Set(m.lib.pages.map(\.book))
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
      BookBadge(name: book, hex: m.bookHex(book)).padding(3)
        .overlay(
          RoundedRectangle(cornerRadius: 10).stroke(
            active ? Color.white : Color.clear, lineWidth: 2)
        )
    }.buttonStyle(.plain).help(book + (active ? " · Seiten ein-/ausklappen" : ""))
      .accessibilityLabel(book)
      .contextMenu {
        Button(m.pinnedBooks.contains(book) ? "Heft lösen" : "Heft anheften") { m.togglePin(book) }
        Button("Neue Seite") {
          switchBook(book)
          m.add(Sheet(book: book))
        }
      }
  }
  var bookDirectory: some View {
    let grouped = Dictionary(grouping: m.lib.pages, by: { $0.book })
    let q = bookQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    let names = grouped.keys.filter { q.isEmpty || $0.localizedStandardContains(q) }.sorted {
      $0.localizedStandardCompare($1) == .orderedAscending
    }
    let pinned = m.pinnedBooks.filter { names.contains($0) }
    let other = names.filter { !pinned.contains($0) }
    return VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Notizhefte").font(.title3.bold())
        Text(String(names.count)).foregroundStyle(.secondary)
        Spacer()
        icon("xmark", "Zurück zur Seite") { choosingBook = false }
      }
      TextField("Heft suchen", text: $bookQuery).textFieldStyle(.roundedBorder).focused($searching)
        .onSubmit { if let first = (pinned + other).first { switchBook(first) } }.onExitCommand {
          choosingBook = false
        }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 6) {
          if names.isEmpty { Text("Kein passendes Heft").foregroundStyle(.secondary) }
          if !pinned.isEmpty {
            Text("Angeheftet").font(.caption.bold()).foregroundStyle(.secondary)
            ForEach(pinned, id: \.self) { book in
              directoryRow(book, count: grouped[book]?.count ?? 0)
            }
          }
          if !other.isEmpty {
            Text("A – Z").font(.caption.bold()).foregroundStyle(.secondary)
            ForEach(other, id: \.self) { book in
              directoryRow(book, count: grouped[book]?.count ?? 0)
            }
          }
        }
      }
      Button {
        newBook()
      } label: {
        Label("Neues Heft", systemImage: "plus").frame(maxWidth: .infinity)
      }.buttonStyle(.borderedProminent).controlSize(.large)
    }.padding(14).background(teal.opacity(0.04))
  }
  func directoryRow(_ book: String, count: Int) -> some View {
    let pinned = m.pinnedBooks.contains(book)
    return HStack {
      Button {
        switchBook(book)
      } label: {
        HStack {
          BookBadge(name: book, hex: m.bookHex(book))
          VStack(alignment: .leading, spacing: 2) {
            Text(book).fontWeight(.medium).lineLimit(2)
            Text(count == 1 ? "1 Seite" : "\(count) Seiten").font(.caption).foregroundStyle(
              .secondary)
          }
          Spacer(minLength: 0)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).help(book)
      icon(pinned ? "pin.fill" : "pin", pinned ? "Heft lösen" : "Heft anheften") {
        m.togglePin(book)
      }.foregroundStyle(pinned ? teal : Color.secondary)
    }.padding(6).background(
      book == m.page.book ? teal.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 10))
  }
  var pageHeader: some View {
    let book = m.page.book
    let pinned = m.pinnedBooks.contains(book)
    let pages = m.lib.pages.filter { $0.book == book }
    let sections = Set(pages.compactMap(\.section)).sorted()
    return VStack(spacing: 10) {
      HStack(spacing: 4) {
        ColorPicker("", selection: bookColor(book), supportsOpacity: false).labelsHidden()
          .controlSize(.mini).help("Heftfarbe")
        Button {
          showBooks()
        } label: {
          HStack(spacing: 4) {
            Text(book).font(.headline).lineLimit(1)
            Image(systemName: "chevron.down").font(.caption)
          }
        }.buttonStyle(.plain).help("Heft wechseln · " + book)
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
        if !sections.isEmpty {
          Menu("Abschnitt") {
            ForEach(sections, id: \.self) { section in
              Button(section) {
                if let page = pages.first(where: { $0.section == section }) {
                  query = ""
                  stars = false
                  activate(page)
                }
              }
            }
          }.menuStyle(.borderlessButton).fixedSize()
        } else {
          Text(pages.count == 1 ? "1 Seite" : "\(pages.count) Seiten").font(.caption)
            .foregroundStyle(.secondary)
        }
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
    let grouped = Dictionary(
      grouping: m.lib.pages.filter { global || $0.book == m.page.book }, by: { $0.book })
    let shown = grouped.mapValues { pages in
      pages.enumerated().filter {
        (!stars || $0.element.star == true) && $0.element.matches(filter)
      }
    }
    let books = shown.keys.filter { shown[$0]?.isEmpty == false }.sorted {
      $0.localizedStandardCompare($1) == .orderedAscending
    }
    return ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 5) {
          if books.isEmpty {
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
                  Text(book).lineLimit(1)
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
        }
      }.onChange(of: m.page.id, initial: true) { _, id in
        DispatchQueue.main.async { proxy.scrollTo(id) }
      }
      .onChange(of: global) { _, flag in
        if !flag { DispatchQueue.main.async { proxy.scrollTo(m.page.id) } }
      }
      .onChange(of: previews) { _, _ in DispatchQueue.main.async { proxy.scrollTo(m.page.id) } }
    }
  }
}

extension Desk {
  func toggleWindow() {
    m.canvas?.window?.toggleFullScreen(nil)
  }
  var screenButton: some View {
    icon(
      fullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
      fullScreen ? "Vollbild beenden" : "Vollbild ohne Seitenleiste"
    ) { toggleWindow() }
  }
}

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
