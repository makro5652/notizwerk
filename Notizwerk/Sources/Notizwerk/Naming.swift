import SwiftUI

struct NameField: View {
  let hint: String
  @State var text: String
  let done: (String) -> Void  // Empty: nothing changes.
  @State private var finished = false
  @State private var opened = Date.now
  @FocusState private var focused: Bool
  private func finish(_ value: String) {
    guard !finished else { return }
    finished = true
    let name = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(150))
    DispatchQueue.main.async { done(name) }
  }
  private func focus(after delay: Double) {
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { if !finished { focused = true } }
  }
  var body: some View {
    TextField(hint, text: $text).textFieldStyle(.roundedBorder).focused($focused)
      .accessibilityLabel("Name")
      .onSubmit { finish(text) }.onEscape { finish("") }
      .onChange(of: focused) { was, now in
        guard was && !now else { return }
        // A menu that is still closing takes the keyboard away once.
        if Date.now.timeIntervalSince(opened) < 1.5 { focus(after: 0.3) } else { finish(text) }
      }
      .onAppear {
        opened = .now
        focus(after: 0)
      }
      // Also when the column closes. A list that only scrolls must not discard an empty row.
      .onDisappear { if !text.isEmpty { finish(text) } }
  }
}
// Keeps the row in view. On the iPad it moves up, above the keyboard.
struct NamingInView: ViewModifier {
  let naming: Naming?
  let proxy: ScrollViewProxy
  func body(content: Content) -> some View {
    content.onChange(of: naming, initial: true) { _, _ in
      guard let naming else { return }
      #if os(macOS)
        DispatchQueue.main.async { proxy.scrollTo(naming.row) }
      #else
        DispatchQueue.main.async { proxy.scrollTo(naming.row, anchor: UnitPoint(x: 0.5, y: 0.08)) }
      #endif
    }
  }
}
extension ScrollViewProxy {
  // iPad: scrolling "just far enough" can make a lazy list lay itself out forever, the app hangs.
  func show<ID: Hashable>(_ id: ID) {
    #if os(macOS)
      scrollTo(id)
    #else
      scrollTo(id, anchor: .center)
    #endif
  }
}
extension View {
  // The keyboard would leave no height for the column. It covers it instead while a name is typed.
  @ViewBuilder func behindKeyboard(_ on: Bool) -> some View {
    #if os(macOS)
      self
    #else
      ignoresSafeArea(on ? .keyboard : [], edges: .bottom)
    #endif
  }
  // iPad: a lazy list whose height the keyboard changed starts anew after a name was typed.
  @ViewBuilder func freshList(_ round: Int) -> some View {
    #if os(macOS)
      self
    #else
      id(round)
    #endif
  }
  // Room to move the last row up.
  func namingRoom(_ on: Bool) -> some View {
    #if os(macOS)
      self
    #else
      padding(.bottom, on ? 450 : 0)
    #endif
  }
}
extension Desk {
  func create(_ kind: NodeKind, in parent: UUID?) {
    m.finishInline()
    m.studio = false
    query = ""
    stars = false
    bookQuery = ""
    let parent = m.landing(parent)
    if kind != .book, let shelf = m.outline.shelf(parent), shelf.tag != m.page.book { m.open(shelf.id) }
    let chain = m.outline.chain(parent)
    for n in chain { m.collapsed.remove(n.tag) }
    choosingBook = !chain.contains { $0.tag == m.page.book }
    m.showSide = true
    m.naming = .create(kind, parent)
  }
  func rename(_ n: Node) {
    m.finishInline()
    if !choosingBook && !m.outline.chain(n.id).contains(where: { $0.tag == m.page.book }) {
      bookQuery = ""
      choosingBook = true
    }
    m.showSide = true
    m.naming = .rename(n.id)
  }
  // The title on the sheet names the page. Pages without one are named in the list.
  func rename() {
    if let t = m.page.titleItem, m.page.visible(t), !m.readOnly {
      if let c = m.canvas, !c.bounds.contains(CGPoint(x: t.box.minX * m.scale + m.offset.x, y: t.box.minY * m.scale + m.offset.y)) {
        m.standardView()
      }
      m.editTitle()
    } else {
      m.finishInline()
      m.studio = false
      query = ""
      stars = false
      choosingBook = false
      for n in m.outline.chain(m.page.node) { m.collapsed.remove(n.tag) }
      m.showSide = true
      m.naming = .rename(m.page.id)
    }
  }
  func nameField(_ naming: Naming, _ old: String = "") -> some View {
    var hint = "Name"
    if case .create(let kind, _) = naming { hint = (kind == .book ? "Neues " : "Neuer ") + kind.rawValue }
    return NameField(hint: hint, text: old) { name in
      if m.naming == naming { m.naming = nil }
      if name.isEmpty || name == old { return }
      switch naming {
      case .rename(let id):
        if m.outline.nodes[id] != nil { m.renameNode(id, name) } else { m.renamePage(name, of: id) }
      case .create(let kind, let parent):
        if kind == .book, parent == nil,
          let same = m.lib.nodes?.first(where: { $0.kind == .book && $0.parent == nil && $0.title == name })
        {
          switchBook(same.tag)
        } else if let id = m.newNode(kind, name, in: parent) {
          for n in m.outline.chain(id) { m.collapsed.remove(n.tag) }
          if kind != .folder { choosingBook = false }
        }
      }
    }
    .id(m.listRound)  // A list may keep the finished field of the same place. Every name gets a new one.
    .id(naming.row)
  }
  func nameRow(_ naming: Naming, _ icon: String, _ old: String = "") -> some View {
    HStack(spacing: 6) {
      Image(systemName: icon).foregroundStyle(teal).frame(width: 19)
      nameField(naming, old)
    }.padding(6).background(teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
  }
  // The empty row of something new, at the end of its place.
  func draft(in parent: UUID?, _ depth: Int) -> [TreeRow] {
    guard let naming = m.naming, case .create(let kind, parent) = naming else { return [] }
    return [TreeRow(id: naming.row, depth: depth, draft: kind)]
  }
  @ViewBuilder func nodeRow(_ n: Node, count: Int) -> some View {
    if m.naming == .rename(n.id) { nameRow(.rename(n.id), n.kind.icon, n.title) } else { nodeLine(n, count: count) }
  }
  @ViewBuilder func pageRow(_ page: Sheet, filter: String, number: Int) -> some View {
    if m.naming == .rename(page.id) {
      nameRow(.rename(page.id), "doc.text", page.name)
    } else {
      pageLine(page, filter: filter, number: number)
    }
  }
}
