import SwiftUI

struct TreeRow: Identifiable {
  let id: UUID
  let depth: Int
  var node: Node?
  var page: Int?
  var count = 0
}

extension Desk {
  // Visible rows below the open book.
  func rows(_ o: Outline) -> [TreeRow] {
    guard let root = m.bookNode(m.page.book) else { return [] }
    var result = [TreeRow]()
    func add(_ id: UUID, _ depth: Int) {
      for i in o.pages[id] ?? [] {
        result.append(TreeRow(id: m.lib.pages[i].id, depth: depth, page: i))
      }
      for n in o.children[id] ?? [] {
        result.append(TreeRow(id: n.id, depth: depth, node: n, count: o.treePages(n.id).count))
        if !m.collapsed.contains(n.tag) { add(n.id, depth + 1) }
      }
    }
    add(root.id, 0)
    return result
  }
  // The three areas and what was handed out stay in place.
  func movable(_ n: Node) -> Bool {
    guard let t = n.course else { return true }
    if t.heading { return n.kind == .book }
    return t.writable && !t.fixed
  }
  func distribute(_ id: UUID) {
    guard !school.user.isEmpty, school.teacher, !school.courses.isEmpty else {
      m.error = "Zum Verteilen bitte als Lehrkraft im Kurs anmelden."
      return
    }
    m.finishInline()
    if let course = m.courseTag(id)?.course ?? m.lib.pages.first(where: { $0.id == id })?.course?.tag.course {
      school.cid = course
    }
    sending = id
  }
  func showCode(_ id: UUID) {
    guard !school.user.isEmpty, school.teacher else {
      m.error = "Dafür bitte als Lehrkraft im Kurs anmelden."
      return
    }
    m.finishInline()
    coding = id
  }
  func toggle(_ n: Node) {
    m.place = n.id
    if m.collapsed.contains(n.tag) { m.collapsed.remove(n.tag) } else { m.collapsed.insert(n.tag) }
  }
  func nodeRow(_ n: Node, count: Int) -> some View {
    let open = !m.collapsed.contains(n.tag)
    let inside = m.outline.chain(m.page.node).contains { $0.id == n.id }
    return HStack(spacing: 6) {
      Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption2.bold())
        .foregroundStyle(.secondary).frame(width: 11)
      Image(systemName: n.kind.icon).foregroundStyle(Color(nsColor: NSColor(hex: m.bookHex(n.tag))))
        .frame(width: 17)
      Text(n.title).font(.callout.weight(inside ? .bold : .medium)).lineLimit(2)
      Spacer(minLength: 2)
      Text(count == 0 ? "leer" : String(count)).font(.caption).foregroundStyle(.secondary)
    }.padding(.vertical, 6).padding(.horizontal, 5).contentShape(Rectangle())
      .background(m.place == n.id ? teal.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 9))
      .onTapGesture { toggle(n) }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(n.kind.rawValue) \(n.title), \(count) Seiten")
      .accessibilityAddTraits(.isButton).accessibilityAction { toggle(n) }
      .help(n.kind.rawValue + " · " + n.title)
      .draggable(n.id.uuidString)
      .dropDestination(for: String.self) { items, _ in drop(items, on: n) }
      .contextMenu { nodeMenu(n) }
      .swipeMenu { nodeMenu(n) }
  }
  func drop(_ items: [String], on n: Node) -> Bool {
    guard let id = items.first.flatMap(UUID.init(uuidString:)) else { return false }
    if m.move(id, to: n.id) {
      m.collapsed.remove(n.tag)
      return true
    }
    // A section dropped on a section is sorted in front of it.
    return m.outline.nodes[id] != nil && m.move(id, to: n.parent, before: n.id)
  }
  func drop(_ items: [String], on page: Sheet) -> Bool {
    guard let id = items.first.flatMap(UUID.init(uuidString:)) else { return false }
    return m.move(id, to: page.node, before: page.id)
  }
  func create(_ kind: NodeKind, in parent: UUID?) {
    m.prompt(["Heft": "Neues Heft"][kind.rawValue] ?? "Neuer " + kind.rawValue) {
      query = ""
      stars = false
      if let id = m.newNode(kind, $0, in: parent) {
        for n in m.outline.chain(id) { m.collapsed.remove(n.tag) }
        if kind != .folder { choosingBook = false }
      }
    }
  }
  @ViewBuilder func createMenu(in parent: UUID?) -> some View {
    if parent != nil { Button("Neuer Abschnitt …") { create(.section, in: parent) } }
    Button("Neuer Ordner …") { create(.folder, in: parent) }
    Button("Neues Heft …") { create(.book, in: parent) }
  }
  @ViewBuilder func nodeMenu(_ n: Node) -> some View {
    let tag = m.courseTag(n.id)
    if tag?.writable != false {
    Button("Neue Seite") {
      choosingBook = false
      m.showSide = true
      m.newPage(in: n.id)
    }
    if n.kind != .section { createMenu(in: n.id) }
    Divider()
    }
    if (tag == nil || n.course?.area == "library" || n.course?.area == "prep") && n.course?.heading != true {
      Button("Verteilen …") { distribute(n.id) }
      if tag != nil { Button("Mit Code zeigen …") { showCode(n.id) } }
    }
    if movable(n) {
    Button("Umbenennen …") {
      m.prompt(n.kind.rawValue + " umbenennen", n.title) { m.renameNode(n.id, $0) }
    }
    Button("Verschieben nach …") { m.pick = .move(n.id) }
    Button("Nach oben") { m.shiftNode(n.id, -1) }
    Button("Nach unten") { m.shiftNode(n.id, 1) }
    }
    if tag == nil { Button("Duplizieren") { m.duplicateNode(n.id) } }
    if tag == nil && m.outline.shelf(n.id)?.id == n.id && n.kind == .book { Button("Abgleich …") { syncing = true } }
    Button("Link kopieren") { m.copyLink(n.id) }
    Button("Als PDF …") {
      m.export(m.outline.treePages(n.id).map { m.lib.pages[$0] }, name: n.title)
    }
    if movable(n) {
      Divider()
      Button(n.kind.rawValue + " löschen", role: .destructive) { m.deleteNode(n.id) }
    }
  }

  // Search panel for link targets and new places.
  func targets(_ pick: Pick) -> [Jump] {
    let o = m.outline
    let nodes = (o.children[nil] ?? []).flatMap { o.branch($0.id) }
    switch pick {
    case .link:
      return [Jump("Webadresse oder YouTube …", "globe", "Link") { m.webLink() }]
        + nodes.map { n in
          Jump(n.title, n.kind.icon, o.path(n.parent)) { m.insertLink(n.id) }
        }
        + m.lib.pages.map { s in
          Jump(s.name, "doc.text", o.path(s.node)) { m.insertLink(s.id) }
        }
    case .move(let id):
      return (m.canMove(id, to: nil)
        ? [Jump("Oberste Ebene", "tray.full", "") { m.move(id, to: nil) }] : [])
        + nodes.filter { m.canMove(id, to: $0.id) }.map { n in
          Jump(n.title, n.kind.icon, o.path(n.parent)) {
            m.collapsed.remove(n.tag)
            m.move(id, to: n.id)
          }
        }
    }
  }
  // Folders and books outside of other books.
  func directory(_ o: Outline) -> [TreeRow] {
    var result = [TreeRow]()
    func add(_ list: [Node], _ depth: Int) {
      for n in list {
        result.append(TreeRow(id: n.id, depth: depth, node: n, count: o.treePages(n.id).count))
        if n.kind == .folder && !m.collapsed.contains(n.tag) {
          add((o.children[n.id] ?? []).filter { $0.kind != .section }, depth + 1)
        }
      }
    }
    add(o.children[nil] ?? [], 0)
    return result
  }
  func folderRow(_ n: Node, count: Int) -> some View {
    nodeRow(n, count: count).padding(4)
  }
}

struct ArchiveView: View {
  @ObservedObject var m: Board
  @Binding var show: Bool
  @State var doomed: [UUID]?
  var body: some View {
    let roots = m.trashRoots
    let pages = m.loosePages
    return VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("Archiv", systemImage: "archivebox").font(.title2.bold())
        Spacer()
        Button("Archiv leeren …") { doomed = roots.map(\.id) }.disabled(roots.isEmpty)
        Button("Fertig") { show = false }.keyboardShortcut(.cancelAction)
      }
      Text(
        "Gelöschte Hefte werden nach 30 Tagen automatisch endgültig gelöscht. Abschnitte, Ordner ohne Hefte und einzelne Seiten bleiben ohne Frist."
      ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 8) {
          if roots.isEmpty && pages.isEmpty {
            Text("Das Archiv ist leer.").foregroundStyle(.secondary)
          }
          ForEach(roots) { n in
            HStack {
              Image(systemName: n.kind.icon).frame(width: 22)
              VStack(alignment: .leading) {
                Text(n.title).fontWeight(.medium)
                Text(
                  n.kind.rawValue
                    + (m.daysLeft(n.id).map { $0 == 1 ? " · noch 1 Tag" : " · noch \($0) Tage" }
                      ?? "")
                ).font(.caption).foregroundStyle(.secondary)
              }
              Spacer()
              Button("Zurückholen") { m.restoreNode(n.id) }
              Button("Endgültig löschen …", role: .destructive) { doomed = [n.id] }
            }
          }
          if !pages.isEmpty { Text("Einzelne Seiten").font(.headline).padding(.top, 6) }
          ForEach(pages) { s in
            HStack {
              Image(systemName: "doc.text").frame(width: 22)
              Text(s.name)
              Spacer()
              Button("Zurückholen") { m.restore(s, trash: true) }
            }
          }
        }
      }
    }.padding(20).frame(width: 580, height: 430)
      .confirmationDialog(
        doomed?.count == 1 ? "Endgültig löschen?" : "Archiv endgültig leeren?",
        isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }),
        titleVisibility: .visible
      ) {
        Button("Endgültig löschen", role: .destructive) {
          if let doomed { m.erase(doomed) }
          doomed = nil
        }
        Button("Abbrechen", role: .cancel) { doomed = nil }
      } message: {
        Text("Das lässt sich nicht rückgängig machen.")
      }
  }
}

extension View {
  // iPad: a sideways swipe shows the commands of the context menu at once. The Mac has the right click.
  @ViewBuilder func swipeMenu<Items: View>(@ViewBuilder _ items: () -> Items) -> some View {
    #if os(macOS)
      self
    #else
      modifier(SwipeMenu(items: items()))
    #endif
  }
}
#if !os(macOS)
  private struct SwipeMenu<Items: View>: ViewModifier {
    let items: Items
    @State private var open = false
    @GestureState private var pull = 0.0
    // Only clearly sideways movement counts, so that vertical scrolling stays untouched.
    private func sideways(_ size: CGSize) -> Bool { abs(size.width) > 2 * abs(size.height) }
    func body(content: Content) -> some View {
      content.offset(x: pull).animation(.spring(duration: 0.25), value: pull)
        .simultaneousGesture(
          DragGesture(minimumDistance: 20)
            .updating($pull) { v, pull, _ in
              if sideways(v.translation) { pull = max(-36, min(36, v.translation.width / 2)) }
            }
            .onEnded { v in
              if sideways(v.translation) && abs(v.translation.width) > 44 { open = true }
            }
        )
        .popover(isPresented: $open) {
          let list = VStack(alignment: .leading, spacing: 0) { items }
            .buttonStyle(SwipeItem { open = false }).padding(.vertical, 8).frame(width: 270)
          ViewThatFits(in: .vertical) {
            list
            ScrollView { list }
          }.presentationCompactAdaptation(.popover)
        }
    }
  }
  private struct SwipeItem: PrimitiveButtonStyle {
    let close: () -> Void
    func makeBody(configuration: Configuration) -> some View {
      Button {
        close()
        // Dialogs cannot open while the popover is still closing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { configuration.trigger() }
      } label: {
        configuration.label.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          .padding(.horizontal, 16).contentShape(Rectangle())
          .foregroundStyle(configuration.role == .destructive ? Color.red : Color.primary)
      }.buttonStyle(.plain)
    }
  }
#endif
