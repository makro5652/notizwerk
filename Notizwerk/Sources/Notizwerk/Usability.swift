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
    }.frame(width: 92, height: 100).overlay(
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

    let b =
      sheet.paper == .free && !sheet.extent.isNull
      ? sheet.extent.insetBy(dx: -10, dy: -10) : CGRect(origin: .zero, size: sheet.paper.size)
    let size = CGSize(width: 230, height: 250)
    let z = min(size.width / max(1, b.width), size.height / max(1, b.height))
    guard
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 230, pixelsHigh: 250, bitsPerSample: 8,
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
    paper(sheet.grid, b, z, sheet.tint)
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
  func pageRow(_ page: Sheet, filter: String, number: Int) -> some View {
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
            Text(String(format: "%02d", number)).font(.caption.monospacedDigit().bold())
              .foregroundStyle(active ? teal : Color.secondary)
            Text(page.name).font(.callout.weight(.semibold)).lineLimit(3).minimumScaleFactor(0.9)
              .help(page.name)
            if !filter.isEmpty {
              Text(page.snippet(filter)).font(.caption).lineLimit(2).foregroundStyle(.secondary)
            } else if let section = page.section {
              Text(section).font(.caption).lineLimit(1).foregroundStyle(.secondary)
            }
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
        ).frame(width: 28, height: 44).contentShape(Rectangle())
      }.buttonStyle(.plain).help("Favorit umschalten")
    }.padding(7).background(
      active ? teal.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 9)
    )
    .overlay(alignment: .leading) {
      if active { Capsule().fill(teal).frame(width: 3).padding(.vertical, 9) }
    }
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
      Button("Seite löschen", role: .destructive) {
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
      screenButton
      icon("rectangle.compress.vertical", "Fokus beenden") { m.toggleFocus() }
    }.padding(.horizontal, 14).frame(height: 46)
  }
}
