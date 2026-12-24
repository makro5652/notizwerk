import AppKit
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
    }.frame(width: 46, height: 50).overlay(
      RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.22))
    )
    .onChange(of: page, initial: true) { _, _ in refresh = UUID() }
    .task(id: refresh) {
      do { try await Task.sleep(nanoseconds: 260_000_000) } catch { return }
      guard !Task.isCancelled else { return }
      picture = Paint(folder).miniature(page)
    }
  }
}
extension Paint {
  func miniature(_ sheet: Sheet) -> NSImage? {
    let objects = sheet.items.filter { sheet.visible($0) && !$0.hidden && $0.kind != .frame }
    guard !objects.isEmpty else { return nil }
    let b =
      sheet.paper == .free
      ? sheet.extent.insetBy(dx: -10, dy: -10) : CGRect(origin: .zero, size: sheet.paper.size)
    let size = CGSize(width: 120, height: 132)
    let z = min(size.width / max(1, b.width), size.height / max(1, b.height))
    guard
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 120, pixelsHigh: 132, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0), let c = NSGraphicsContext(bitmapImageRep: rep)?.cgContext
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    c.translateBy(x: size.width / 2, y: size.height / 2)
    c.scaleBy(x: z, y: -z)
    c.translateBy(x: -b.midX, y: -b.midY)
    c.clip(to: b)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    paper(.plain, b, z, sheet.tint)
    for t in objects where t.bounds.intersects(b) { draw(t) }
    let result = NSImage(size: size)
    result.addRepresentation(rep)
    return result
  }
}
extension Sheet {
  func matches(_ q: String) -> Bool {
    if q.isEmpty { return true }
    if [book, name, section ?? "", tags ?? "", pdfText ?? ""].contains(where: {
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
  var libraryList: some View {
    let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let shown = m.lib.pages.filter { (!stars || $0.star == true) && $0.matches(filter) }
    let sections = Dictionary(grouping: shown, by: { $0.book })
    return ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 5) {
          if shown.isEmpty {
            Text(stars ? "Keine passenden Favoriten" : "Keine Treffer").font(.headline)
            Button("Alle Seiten anzeigen") {
              stars = false
              query = ""
            }
          }
          ForEach(sections.keys.sorted(), id: \.self) { book in
            let closed = m.collapsed.contains(book) && filter.isEmpty && !stars
            HStack(spacing: 6) {
              Button {
                if closed { m.collapsed.remove(book) } else { m.collapsed.insert(book) }
              } label: {
                Image(systemName: closed ? "chevron.right" : "chevron.down").font(.caption).frame(
                  width: 13, height: 20)
              }.buttonStyle(.plain).disabled(!filter.isEmpty || stars)
              ColorPicker("", selection: bookColor(book), supportsOpacity: false).labelsHidden()
                .controlSize(.mini).fixedSize().help("Heftfarbe")
              Text(book).font(.headline).lineLimit(1).help(book)
              Spacer()
              icon("plus", "Seite hinzufügen") {
                query = ""
                stars = false
                m.add(Sheet(book: book))
              }
            }.padding(.top, 4)
            if !closed {
              ForEach(sections[book] ?? []) { page in pageRow(page, filter: filter).id(page.id) }
            }
          }
        }
      }.onChange(of: m.page.id, initial: true) { _, id in
        DispatchQueue.main.async { proxy.scrollTo(id, anchor: .center) }
      }
    }
  }
  func pageRow(_ page: Sheet, filter: String) -> some View {
    let active = m.page.id == page.id
    return HStack(spacing: 5) {
      Button {
        if let i = m.lib.pages.firstIndex(where: { $0.id == page.id }) {
          m.go(i)
          m.canvas?.window?.makeFirstResponder(m.canvas)
        }
      } label: {
        HStack(spacing: 8) {
          if previews {
            SheetPreview(page: page, folder: m.assets)
          } else {
            Image(systemName: page.paper == .free ? "infinity" : "doc.text").frame(width: 19)
          }
          VStack(alignment: .leading, spacing: 3) {
            Text(page.name).fontWeight(.medium).lineLimit(2)
            Text(page.section ?? page.snippet(filter)).font(.caption).lineLimit(1).foregroundStyle(
              .secondary)
          }
          Spacer(minLength: 1)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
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
        ).frame(width: 20, height: 30)
      }.buttonStyle(.plain).help("Favorit umschalten")
    }.padding(7).background(
      active ? teal.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 9)
    )
    .contextMenu {
      Button("Umbenennen …") {
        activate(page)
        rename()
      }
      Button("Abschnitt zuweisen …") {
        activate(page)
        m.prompt("Name des Abschnitts", page.section ?? "") { v in m.edit { $0.section = v } }
      }
      if page.section != nil {
        Button("Aus Abschnitt lösen") {
          activate(page)
          m.edit { $0.section = nil }
        }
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
        s.name += " Kopie"
        m.add(s)
      }
      Menu("Verschieben") {
        ForEach(Array(Set(m.lib.pages.map { $0.book })).sorted(), id: \.self) { book in
          Button(book) {
            activate(page)
            m.collapsed.remove(book)
            m.edit { $0.book = book }
          }
        }
      }
      Button("Seite entfernen", role: .destructive) {
        activate(page)
        m.removePage()
      }.disabled(m.lib.pages.count < 2)
    }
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
    HStack(spacing: 7) {
      ForEach(
        [Tool.select, .lasso, .pen, .marker, .erase, .text, .hexagon, .hand, .laser], id: \.self
      ) { t in
        icon(t.icon, t.rawValue) { m.chooseTool(t) }.padding(3).background(
          m.tool == t ? teal.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 7))
      }
      Divider().frame(height: 18)
      ForEach(["202B3C", "194B98", "D33548", "00877A", "FFE044"], id: \.self) { hex in
        Button {
          m.ink.color = hex
          if ![Tool.pen, .marker, .felt].contains(m.tool) { m.chooseTool(.pen) }
        } label: {
          Circle().fill(Color(nsColor: NSColor(hex: hex))).frame(width: 17, height: 17).padding(3)
            .overlay(Circle().stroke(m.ink.color == hex ? Color.primary : .clear))
        }.buttonStyle(.plain).accessibilityLabel("Farbe " + hex)
      }
      icon("arrow.uturn.backward", "Rückgängig") { m.undo() }.disabled(m.past.isEmpty)
      icon("arrow.uturn.forward", "Wiederholen") { m.undo(true) }.disabled(m.future.isEmpty)
      Spacer()
      if m.annotated != nil { Button("Beschriftung beenden") { m.endMarks() } }
      chemistry
      icon("rectangle.compress.vertical", "Fokus beenden") { m.toggleFocus() }
    }.padding(.horizontal, 14).frame(height: 42)
  }
}
