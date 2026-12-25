import SwiftUI

// Notebook, section and page as three named menus from left to right.
extension Desk {
  var placePicker: some View {
    let o = m.outline
    let book = o.shelf(m.page.node)
    let section = o.nodes[m.page.node ?? UUID()].flatMap { $0.id == book?.id ? nil : $0 }
    return ViewThatFits(in: .horizontal) {
      HStack(spacing: 6) {
        picker("Notizbuch", book?.title ?? "Notizbuch", "book.closed.fill", tint: m.bookHex(m.page.book)) {
          bookChoices(o)
        }
        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
        picker("Abschnitt", section?.title ?? "Ohne Abschnitt") { sectionChoices(o, book) }
          .help(o.path(m.page.node))
        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
        picker("Seite", m.page.name) { pageChoices(o) }
      }.frame(minWidth: 330, idealWidth: 330, maxWidth: 780)
      picker("Notizbuch, Abschnitt und Seite", m.page.name) {
        Menu("Notizbuch") { bookChoices(o) }
        Menu("Abschnitt") { sectionChoices(o, book) }
        Menu("Seite") { pageChoices(o) }
      }
    }.popover(isPresented: popped(.tabs)) { compactTabs }
      .padding(.horizontal, 4).frame(maxWidth: .infinity, alignment: .leading)
      .background {
        Button("Alle Notizbücher") { allBooks() }.keyboardShortcut("o", modifiers: [.command, .shift])
          .opacity(0).allowsHitTesting(false).accessibilityHidden(true)
      }
  }

  private func picker<Content: View>(
    _ kind: String, _ title: String, _ symbol: String? = nil, tint: String = "000000",
    @ViewBuilder _ content: () -> Content
  ) -> some View {
    Menu(content: content) {
      HStack(spacing: 6) {
        if let symbol {
          Image(systemName: symbol).foregroundStyle(Color(nsColor: NSColor(hex: tint)))
        }
        VStack(alignment: .leading, spacing: 0) {
          Text(kind).font(.system(size: 10)).foregroundStyle(.secondary)
          Text(title).font(.system(size: 13, weight: .semibold))
        }.lineLimit(1).truncationMode(.tail)
        Spacer(minLength: 0)
        Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
      }.padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 38)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
    }.menuOrder(.fixed).menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
      .help(kind + " wählen · " + title).accessibilityLabel(kind).accessibilityValue(title)
  }

  private func allBooks() {
    m.studio = false
    showBooks()
  }

  // An empty place gets its first page, as in the book list.
  private func visit(_ n: Node) {
    m.studio = false
    choosingBook = false
    if !m.open(n.id) { m.newPage(in: n.id) }
  }

  private func choice(_ n: Node, _ title: String, _ o: Outline, here: Bool) -> some View {
    let empty = o.treePages(n.id).isEmpty
    return Button {
      visit(n)
    } label: {
      let text = empty ? title + " (leer, neue Seite anlegen)" : title
      if here { Label(text, systemImage: "checkmark") } else { Text(text) }
    }.disabled(empty && m.courseTag(n.id)?.writable == false)
  }

  @ViewBuilder private func bookChoices(_ o: Outline) -> some View {
    let current = o.shelf(m.page.node)?.id
    ForEach(o.shelves) { n in
      choice(n, n.parent == nil ? n.title : o.path(n.id), o, here: n.id == current)
    }
    Divider()
    Button("Neues Notizbuch …") { newBook() }
    Button("Alle Notizbücher anzeigen …") { allBooks() }
  }

  @ViewBuilder private func sectionChoices(_ o: Outline, _ book: Node?) -> some View {
    if let book {
      if o.pages[book.id]?.isEmpty == false { direct(book, o) }
      ForEach(o.children[book.id] ?? []) { branchChoice($0, o) }
      if m.courseTag(book.id)?.writable != false {
        Divider()
        Button("Neuer Abschnitt …") { create(.section, in: book.id) }
      }
    }
  }

  // Pages that lie beside the sections. Opening the node itself could land in a section.
  private func direct(_ n: Node, _ o: Outline) -> some View {
    Button {
      m.studio = false
      choosingBook = false
      if let i = o.pages[n.id]?.first { m.go(i) }
    } label: {
      if m.page.node == n.id {
        Label("Ohne Abschnitt", systemImage: "checkmark")
      } else {
        Text("Ohne Abschnitt")
      }
    }
  }

  // Folders open as submenus. AnyView because the function calls itself.
  private func branchChoice(_ n: Node, _ o: Outline) -> AnyView {
    let inside = o.children[n.id] ?? []
    if inside.isEmpty { return AnyView(choice(n, n.title, o, here: m.page.node == n.id)) }
    return AnyView(
      Menu(n.title) {
        if o.pages[n.id]?.isEmpty == false { direct(n, o) }
        ForEach(inside) { branchChoice($0, o) }
      })
  }

  @ViewBuilder private func pageChoices(_ o: Outline) -> some View {
    ForEach(m.page.node.flatMap { o.pages[$0] } ?? [], id: \.self) { i in
      Button {
        m.studio = false
        m.go(i)
      } label: {
        if i == m.current {
          Label(m.lib.pages[i].name, systemImage: "checkmark")
        } else {
          Text(m.lib.pages[i].name)
        }
      }
    }
    Divider()
    if m.courseTag(m.page.node)?.writable != false {
      Button("Neue Seite") { m.newPage(in: m.page.node) }
    }
    Button("Seite umbenennen …") { rename() }
    Button("Angeheftete Seiten …") { leave { pop = .tabs } }
  }

  // Symbol with its name below, for people who do not know the symbols yet.
  func named(_ symbol: String, _ title: String, _ hint: String, _ action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) { namedLabel(symbol, title) }.buttonStyle(.plain).help(hint)
      .accessibilityLabel(hint)
  }
  func namedLabel(_ symbol: String, _ title: String) -> some View {
    VStack(spacing: 2) {
      Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(height: 18)
      Text(title).font(.system(size: 10)).lineLimit(1).fixedSize()
    }.padding(.horizontal, 3).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
  }
}
