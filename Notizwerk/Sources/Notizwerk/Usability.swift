import SwiftUI

struct SheetPreview: View {
  let page: Sheet
  let folder: URL
  @State private var picture: NSImage?
  @State private var refresh = UUID()
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 5).fill(.white)
      if let picture {
        Image(nsImage: picture).resizable().scaledToFit().padding(2)
      } else {
        Image(systemName: page.paper == .free ? "infinity" : "doc.text").foregroundStyle(teal)
      }
    }.frame(width: 92, height: 100).overlay(
      RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.22))
    )
    .onChange(of: page, initial: true) { _, _ in refresh = UUID() }
    .task(id: refresh) {
      // Full pages take a while to draw. Do not repeat that after every single stroke.
      do { try await Task.sleep(nanoseconds: picture == nil ? 260_000_000 : 900_000_000) } catch {
        return
      }
      guard !Task.isCancelled else { return }
      let (page, folder) = (page, folder)
      let result = await Task.detached(priority: .utility) { Paint(folder).miniature(page) }.value
      if !Task.isCancelled { picture = result }
    }
  }
}
extension Paint {
  func miniature(_ sheet: Sheet) -> NSImage? {
    let objects = sheet.items.filter { sheet.visible($0) && !$0.hidden && $0.kind != .frame }

    let b =
      sheet.paper == .free && !sheet.extent.isNull
      ? sheet.extent.insetBy(dx: -10, dy: -10) : CGRect(origin: .zero, size: sheet.paper.size)
    let size = CGSize(width: 230, height: 250)
    let z = min(size.width / max(1, b.width), size.height / max(1, b.height))
    guard
      let c = CGContext(
        data: nil, width: 230, height: 250, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    c.translateBy(x: size.width / 2, y: size.height / 2)
    c.scaleBy(x: z, y: -z)
    c.translateBy(x: -b.midX, y: -b.midY)
    c.clip(to: b)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    paper(sheet.grid, b, z, sheet.tint)
    for t in objects where t.bounds.intersects(b) { draw(t) }
    return c.makeImage().map { NSImage(cgImage: $0, size: size) }
  }
}
extension Sheet {
  func matches(_ q: String, place: String = "") -> Bool {
    if q.isEmpty { return true }
    if [place, name, tags ?? "", pdfText ?? ""].contains(where: {
      $0.localizedCaseInsensitiveContains(q)
    }) {
      return true
    }
    return items.contains { $0.value.localizedCaseInsensitiveContains(q) }
  }
  func snippet(_ q: String) -> String {
    if !q.isEmpty {
      for source in [tags ?? "", pdfText ?? ""] + items.map({ $0.value }) {
        if let hit = source.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) {
          let begin =
            source.index(hit.lowerBound, offsetBy: -9, limitedBy: source.startIndex)
            ?? source.startIndex
          return (begin == source.startIndex ? "" : "…")
            + source[begin...].prefix(55).replacingOccurrences(of: "\n", with: " ")
        }
      }
    }
    return paper.rawValue
  }
}
extension Desk {
  func pageLine(_ page: Sheet, filter: String, number: Int) -> some View {
    let active = m.page.id == page.id
    return HStack(spacing: 5) {
      // No button: buttons swallow the mouse and the row could not be dragged.
      HStack(spacing: 8) {
          if previews {
            SheetPreview(page: page, folder: m.assets)
          } else {
            Image(systemName: page.paper == .free ? "infinity" : "doc.text").frame(width: 19)
          }
          VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
              Text(String(format: "%02d", number)).font(.caption.monospacedDigit().bold())
                .foregroundStyle(active ? teal : Color.secondary)
              if school.news.contains(page.id) { NewDot() }
            }
            Text(page.name).font(.callout.weight(.semibold)).lineLimit(3).minimumScaleFactor(0.9)
              .help(page.name)
            if !filter.isEmpty {
              Text(page.snippet(filter)).font(.caption).lineLimit(2).foregroundStyle(.secondary)
            } else if stars {
              Text(m.outline.path(page.node)).font(.caption).lineLimit(1).foregroundStyle(.secondary)
            }
          }
          Spacer(minLength: 1)
      }.contentShape(Rectangle()).onTapGesture { choose(page) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(page) }
      Button {
        if let i = m.lib.pages.firstIndex(where: { $0.id == page.id }) {
          m.finishInline()
          m.checkpoint()
          m.lib.pages[i].star = page.star != true
          m.changed()
        }
      } label: {
        Image(systemName: page.star == true ? "star.fill" : "star").foregroundStyle(
          page.star == true ? Color.orange : Color.secondary.opacity(0.6)
        ).frame(width: 28, height: 44).contentShape(Rectangle())
      }.buttonStyle(.plain).help("Favorit umschalten")
    }.padding(7).background(
      active ? teal.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 9)
    )
    .overlay(alignment: .leading) {
      if active { Capsule().fill(teal).frame(width: 3).padding(.vertical, 9) }
    }
    .draggable(page.id.uuidString)
    .dropDestination(for: String.self) { items, _ in drop(items, on: page) }
    .contextMenu { pageMenu(page) }
    .swipeMenu { pageMenu(page) }
  }
  @ViewBuilder func pageMenu(_ page: Sheet) -> some View {
    Button("Umbenennen") {
      m.finishInline()
      m.naming = .rename(page.id)
    }
    Button("Eine Seite nach oben") {
      activate(page)
      m.movePage(-1)
    }
    Button("Eine Seite nach unten") {
      activate(page)
      m.movePage(1)
    }
    Button("Duplizieren") {
      var s = page
      s.id = UUID()
      s.assignment = nil
      s.course = nil
      for i in s.items.indices { s.items[i].locked = s.items[i].locked && s.items[i].kind != .pen }
      s.name += " Kopie"
      m.add(s)
    }
    if page.course?.tag.area != "student" && page.course?.tag.staff != false {
      Button("Verteilen …") { share(page.id) }
      Button("Mit Code zeigen …") { share(page.id, code: true) }
    }
    Button("Verschieben nach …") { m.pick = .move(page.id) }.disabled(
      page.course.map { !$0.tag.writable || $0.tag.fixed } ?? false)
    Button("Link kopieren") { m.copyLink(page.id) }
    Button("Seite löschen", role: .destructive) {
      activate(page)
      m.removePage()
    }.disabled(m.lib.pages.count < 2 || page.course.map { !$0.tag.writable || $0.tag.fixed } ?? false)
  }
  func choose(_ s: Sheet) {
    m.tapped = s.id
    activate(s)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if m.tapped == s.id { m.tapped = nil } }
    m.canvas?.window?.makeFirstResponder(m.canvas)
  }
  func activate(_ s: Sheet) {
    if let i = m.lib.pages.firstIndex(where: { $0.id == s.id }) { m.go(i) }
  }
  var chemistry: some View {
    Menu {
      ForEach(Chemistry.allCases, id: \.self) { kind in
        Button(kind.rawValue) { m.addChemistry(kind) }
      }
    } label: {
      Label("Chemie", systemImage: "atom")
    }.fixedSize().help("Strukturformeln und Bindungen")
  }
  var focusTools: some View {
    HStack(spacing: 3) {
      ForEach(
        [Tool.select, .lasso, .pen, .marker, .erase, .text, .hexagon, .hand, .laser], id: \.self
      ) { t in
        icon(t.icon, t.rawValue) { m.chooseTool(t) }.background(
          m.tool == t ? teal.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 7))
      }
      Divider().frame(height: 18)
      ForEach(["101820", "0033A0", "DA291C", "00843D", "FEDD00"], id: \.self) { hex in
        Button {
          m.ink.color = hex
          if ![Tool.pen, .marker, .felt].contains(m.tool) { m.chooseTool(.pen) }
        } label: {
          Circle().fill(Color(nsColor: NSColor(hex: hex))).frame(width: 17, height: 17).padding(3)
            .overlay(Circle().stroke(m.ink.color == hex ? Color.primary : .clear))
        }.buttonStyle(.plain).accessibilityLabel(Palette.name(hex))
      }
      icon("arrow.uturn.backward", "Rückgängig") { m.undo() }.disabled(m.past.isEmpty)
      icon("arrow.uturn.forward", "Wiederholen") { m.undo(true) }.disabled(m.future.isEmpty)
      Spacer()
      if m.annotated != nil { Button("Beschriftung beenden") { m.endMarks() } }
      chemistry
      screenButton
      icon("rectangle.compress.vertical", "Fokus beenden") { m.toggleFocus() }
    }.padding(.horizontal, 14).frame(height: 46)
  }
}
